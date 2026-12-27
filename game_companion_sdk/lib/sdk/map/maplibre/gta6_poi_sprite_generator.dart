import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre/maplibre.dart';
import '../../models/game_manifest.dart';
import '../../utils/icon_registry.dart';
import '../../../ui/utils/poi_style_helper.dart';
import 'gta6_poi_geojson_builder.dart';
import 'vector_map_viewport.dart';

/// Generates crisp `@3x` high-DPI category & custom-pin marker sprites via
/// Flutter [ui.PictureRecorder] / [Canvas] and registers them directly into
/// MapLibre's GPU texture atlas via [StyleController.addImageFromUiImage]
/// (zero PNG encode/decode overhead, strict `try/finally` resource disposal).
class Gta6PoiSpriteGenerator {
  /// High-DPI rasterization scale so icons stay tack-sharp on 2x/3x phones and
  /// Retina desktop displays at any pitch or zoom.
  static const double kSpritePixelRatio = 3.0;

  static const double _kDefaultLogicalSize = 42.0;
  static const double _kSelectedLogicalSize = 56.0;
  static const double _kCustomPinLogicalWidth = 44.0;
  static const double _kCustomPinLogicalHeight = 50.0;

  final Set<String> _registeredIds = <String>{};
  static bool _materialFontWarmed = false;

  /// Read-only view of sprite IDs registered on the current style instance.
  Set<String> get registeredIds => Set<String>.unmodifiable(_registeredIds);

  /// Clears local tracking when a new [StyleController] instance attaches.
  void reset() {
    _registeredIds.clear();
  }

  /// Ensures `MaterialIcons-Regular.otf` is loaded into the rasterizer before
  /// [TextPainter] draws icon code points (critical on Flutter Web cold boots
  /// so sprites never rasterize as blank/tofu boxes).
  static Future<void> ensureMaterialIconsFontLoaded() async {
    if (_materialFontWarmed) return;
    try {
      final fontData = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
      await ui.loadFontFromList(
        fontData.buffer.asUint8List(
          fontData.offsetInBytes,
          fontData.lengthInBytes,
        ),
        fontFamily: 'MaterialIcons',
      );
    } catch (_) {
      // Native mobile/desktop engines or headless tests may resolve bundled
      // MaterialIcons directly via the engine font manager; ignore safely.
    }
    _materialFontWarmed = true;
  }

  /// Pre-registers base (`default`, `found`, `selected`) sprites for every
  /// subcategory declared in [manifest] plus the canonical fallback sprite.
  Future<void> registerBaseSprites(
    StyleController style, {
    GameManifest? manifest,
  }) async {
    await ensureMaterialIconsFontLoaded();

    final subCategories = <String>{'default'};
    if (manifest != null) {
      for (final cat in manifest.poiCategories) {
        for (final sub in cat.subcategories) {
          subCategories.add(sub.id);
        }
      }
    }

    for (final sub in subCategories) {
      final poiStyle = getPoiStyleForSubcategory(sub, manifest: manifest);
      await _ensurePoiSprite(
        style,
        subCategory: sub,
        color: poiStyle.color,
        icon: poiStyle.icon,
        isCollected: false,
        isSelected: false,
        hasNote: false,
      );
      await _ensurePoiSprite(
        style,
        subCategory: sub,
        color: poiStyle.color,
        icon: poiStyle.icon,
        isCollected: true,
        isSelected: false,
        hasNote: false,
      );
      await _ensurePoiSprite(
        style,
        subCategory: sub,
        color: poiStyle.color,
        icon: poiStyle.icon,
        isCollected: false,
        isSelected: true,
        hasNote: false,
      );
    }
  }

  /// Ensures every sprite referenced by [pois] (including lazy `_noted`,
  /// `selected_found`, or dynamic OTA subcategories) is uploaded to MapLibre
  /// *before* updating the GeoJSON source.
  ///
  /// Fast-path synchronous scan avoids 3,900+ microtask yields when all
  /// sprites are already cached on the GPU.
  Future<void> ensureSpritesForPois(
    StyleController style,
    List<VectorMapPoiData> pois,
  ) async {
    if (pois.isEmpty) return;

    final missing = <String, VectorMapPoiData>{};
    for (final poi in pois) {
      final spriteId = Gta6PoiSpriteKeys.poiSpriteId(
        poi.subCategory,
        isCollected: poi.isCollected,
        isSelected: poi.isFeatured,
        hasNote: poi.hasPersonalNote,
      );
      if (!_registeredIds.contains(spriteId)) {
        missing.putIfAbsent(spriteId, () => poi);
      }
    }
    if (missing.isEmpty) return;

    await ensureMaterialIconsFontLoaded();
    for (final poi in missing.values) {
      await _ensurePoiSprite(
        style,
        subCategory: poi.subCategory,
        color: poi.color,
        icon: poi.icon,
        isCollected: poi.isCollected,
        isSelected: poi.isFeatured,
        hasNote: poi.hasPersonalNote,
      );
    }
  }

  /// Lazily rasterizes & registers custom user pin sprites strictly *before*
  /// `updateGeoJsonData` is called on `gta6_custom_pins_source`.
  Future<void> ensureSpritesForCustomPins(
    StyleController style,
    List<VectorMapCustomPinData> pins,
  ) async {
    if (pins.isEmpty) return;

    final missing = <String, VectorMapCustomPinData>{};
    for (final pin in pins) {
      final spriteId = Gta6PoiSpriteKeys.customPinSpriteId(
        pin.iconKey,
        pin.colorHex,
      );
      if (!_registeredIds.contains(spriteId)) {
        missing.putIfAbsent(spriteId, () => pin);
      }
    }
    if (missing.isEmpty) return;

    await ensureMaterialIconsFontLoaded();
    for (final entry in missing.entries) {
      final spriteId = entry.key;
      final pin = entry.value;
      if (_registeredIds.contains(spriteId)) continue;
      final icon = IconRegistry.resolve(pin.iconKey, fallback: pin.icon);
      final color = IconRegistry.parseHexColor(pin.colorHex, fallback: pin.color);
      await _rasterizeAndRegister(
        style,
        id: spriteId,
        logicalWidth: _kCustomPinLogicalWidth,
        logicalHeight: _kCustomPinLogicalHeight,
        painter: (canvas, size) => _paintCustomPin(
          canvas,
          size,
          color: color,
          icon: icon,
        ),
      );
      _registeredIds.add(spriteId);
    }
  }

  Future<void> _ensurePoiSprite(
    StyleController style, {
    required String subCategory,
    required Color color,
    required IconData icon,
    required bool isCollected,
    required bool isSelected,
    required bool hasNote,
  }) async {
    final spriteId = Gta6PoiSpriteKeys.poiSpriteId(
      subCategory,
      isCollected: isCollected,
      isSelected: isSelected,
      hasNote: hasNote,
    );
    if (_registeredIds.contains(spriteId)) return;

    final logicalSize =
        isSelected ? _kSelectedLogicalSize : _kDefaultLogicalSize;
    await _rasterizeAndRegister(
      style,
      id: spriteId,
      logicalWidth: logicalSize,
      logicalHeight: logicalSize,
      painter: (canvas, size) => _paintPoiBadge(
        canvas,
        size,
        color: color,
        icon: icon,
        isCollected: isCollected,
        isSelected: isSelected,
        hasNote: hasNote,
      ),
    );
    _registeredIds.add(spriteId);
  }

  /// Rasterizes into an offscreen `@3x` [ui.Image], uploads straight to
  /// MapLibre, and disposes both [ui.Picture] and [ui.Image] in `try/finally`.
  Future<void> _rasterizeAndRegister(
    StyleController style, {
    required String id,
    required double logicalWidth,
    required double logicalHeight,
    required void Function(Canvas canvas, Size logicalSize) painter,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(kSpritePixelRatio);
    painter(canvas, Size(logicalWidth, logicalHeight));
    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(
        (logicalWidth * kSpritePixelRatio).ceil(),
        (logicalHeight * kSpritePixelRatio).ceil(),
      );
      await style.addImageFromUiImage(
        id: id,
        image: image,
        pixelRatio: kSpritePixelRatio,
        options: const StyleImageOptions(keepUnused: true),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[MapLibre][Sprite] Failed to register "$id": $e');
      }
      rethrow;
    } finally {
      picture.dispose();
      image?.dispose();
    }
  }

  static void _paintPoiBadge(
    Canvas canvas,
    Size size, {
    required Color color,
    required IconData icon,
    required bool isCollected,
    required bool isSelected,
    required bool hasNote,
  }) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final badgeRadius = isSelected ? 20.5 : 15.0;
    final coreAlpha = isCollected && !isSelected ? 0.46 : 1.0;

    // 1. Selected outer accent glow + soft shadow
    if (isSelected) {
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.42)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5);
      canvas.drawCircle(center, badgeRadius + 4.5, glowPaint);

      final whiteGlow = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
      canvas.drawCircle(center, badgeRadius + 1.8, whiteGlow);
    } else {
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: isCollected ? 0.22 : 0.36)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
      canvas.drawCircle(
        center + const Offset(0, 1.4),
        badgeRadius + 0.5,
        shadowPaint,
      );
    }

    // 2. Main circular badge fill with subtle top-lit studio sheen
    final fillColor = isCollected && !isSelected
        ? Color.lerp(color, const Color(0xFF475569), 0.45)!.withValues(alpha: coreAlpha)
        : color;
    final fillPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(center.dx, center.dy - badgeRadius),
        Offset(center.dx, center.dy + badgeRadius),
        <Color>[
          Color.lerp(fillColor, Colors.white, 0.16)!,
          fillColor,
          Color.lerp(fillColor, Colors.black, 0.14)!,
        ],
        const <double>[0.0, 0.52, 1.0],
      );
    canvas.drawCircle(center, badgeRadius, fillPaint);

    // 3. Crisp high-contrast border (reads sharply on both Day sand & Night navy)
    final borderWidth = isSelected ? 3.2 : 2.1;
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..color = Colors.white.withValues(alpha: isCollected && !isSelected ? 0.72 : 0.98);
    canvas.drawCircle(center, badgeRadius - borderWidth / 2.0, borderPaint);

    // 4. Centered Material glyph
    final glyphSize = isSelected ? 22.0 : 17.0;
    _drawIconGlyph(
      canvas,
      icon: icon,
      center: center,
      size: glyphSize,
      color: Colors.white.withValues(alpha: isCollected && !isSelected ? 0.85 : 1.0),
    );

    // 5. Found / Collected emerald checkmark badge (top-right)
    if (isCollected) {
      final checkRadius = isSelected ? 7.2 : 6.2;
      final checkCenter = Offset(
        center.dx + badgeRadius * 0.72,
        center.dy - badgeRadius * 0.72,
      );
      canvas.drawCircle(
        checkCenter,
        checkRadius + 1.1,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        checkCenter,
        checkRadius,
        Paint()..color = const Color(0xFF16A34A),
      );
      _drawIconGlyph(
        canvas,
        icon: Icons.check,
        center: checkCenter,
        size: checkRadius * 1.45,
        color: Colors.white,
      );
    }

    // 6. Personal-note amber indicator badge (top-right if uncollected,
    // bottom-right if collected so checkmark & note indicator never overlap).
    if (hasNote) {
      final noteRadius = isSelected ? 6.2 : 5.4;
      final noteCenter = isCollected
          ? Offset(
              center.dx + badgeRadius * 0.72,
              center.dy + badgeRadius * 0.72,
            )
          : Offset(
              center.dx + badgeRadius * 0.72,
              center.dy - badgeRadius * 0.72,
            );
      canvas.drawCircle(
        noteCenter,
        noteRadius + 1.1,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        noteCenter,
        noteRadius,
        Paint()..color = const Color(0xFFF59E0B),
      );
      _drawIconGlyph(
        canvas,
        icon: Icons.edit,
        center: noteCenter,
        size: noteRadius * 1.35,
        color: Colors.white,
      );
    }
  }

  static void _paintCustomPin(
    Canvas canvas,
    Size size, {
    required Color color,
    required IconData icon,
  }) {
    final headCenter = Offset(size.width / 2.0, 20.0);
    const headRadius = 15.5;
    final tip = Offset(size.width / 2.0, size.height - 3.5);

    // Teardrop pin silhouette so custom pins are unmistakably distinct from circular game POIs
    final pinPath = Path()
      ..addOval(Rect.fromCircle(center: headCenter, radius: headRadius))
      ..moveTo(headCenter.dx - headRadius * 0.72, headCenter.dy + headRadius * 0.55)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(headCenter.dx + headRadius * 0.72, headCenter.dy + headRadius * 0.55)
      ..close();

    // Soft ground shadow
    canvas.drawPath(
      pinPath.shift(const Offset(0, 1.8)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.42)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    // Outer white rim
    canvas.drawPath(
      pinPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );

    // Rich custom-color fill
    canvas.drawPath(
      pinPath,
      Paint()
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.linear(
          Offset(headCenter.dx, headCenter.dy - headRadius),
          tip,
          <Color>[
            Color.lerp(color, Colors.white, 0.14)!,
            color,
            Color.lerp(color, Colors.black, 0.18)!,
          ],
          const <double>[0.0, 0.55, 1.0],
        ),
    );

    // Inner subtle specular ring on head
    canvas.drawCircle(
      headCenter,
      headRadius - 1.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.45),
    );

    _drawIconGlyph(
      canvas,
      icon: icon,
      center: headCenter,
      size: 17.5,
      color: Colors.white,
    );
  }

  static void _drawIconGlyph(
    Canvas canvas, {
    required IconData icon,
    required Offset center,
    required double size,
    required Color color,
  }) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: size,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: color,
          height: 1.0,
        ),
      ),
    )..layout();
    painter.paint(
      canvas,
      Offset(
        center.dx - painter.width / 2.0,
        center.dy - painter.height / 2.0,
      ),
    );
    painter.dispose();
  }
}
