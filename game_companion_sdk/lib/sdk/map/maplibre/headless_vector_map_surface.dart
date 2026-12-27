import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'gta6_map_style.dart';
import 'vector_map_viewport.dart';

/// Pure-Flutter headless surface implementing [VectorMapViewportController]
/// used automatically when running under `flutter_test` (where no native
/// WebGL/OpenGL MapLibre platform view is registered).
///
/// Spatially projects interactive GPU POI and custom-pin descriptors relative
/// to the current camera center & zoom, preventing overlap in multi-marker
/// widget tests, and faithfully tracks zoom clamping, Day/Night theme, 2D/3D
/// pitch and bearing transitions, recenter, resetNorth, tap, and long-press.
class HeadlessVectorMapSurface extends StatefulWidget {
  final VectorMapSurfaceRequest request;

  const HeadlessVectorMapSurface({
    super.key,
    required this.request,
  });

  @override
  State<HeadlessVectorMapSurface> createState() =>
      _HeadlessVectorMapSurfaceState();
}

class _HeadlessVectorMapSurfaceState extends State<HeadlessVectorMapSurface>
    implements VectorMapViewportController {
  static const double _k3dPitchDegrees = 55.0;
  static const double _k3dDefaultBearing = -18.0;

  late VectorMapCameraState _camera;

  @override
  VectorMapCameraState get currentCamera => _camera;

  @override
  void initState() {
    super.initState();
    _camera = VectorMapCameraState(
      gameX: widget.request.initialCenterX,
      gameY: widget.request.initialCenterY,
      zoom: widget.request.initialZoom,
      pitch: widget.request.is3d ? _k3dPitchDegrees : 0.0,
      bearing: 0.0,
      is3d: widget.request.is3d,
      theme: widget.request.theme,
    );
    widget.request.onControllerReady?.call(this);
  }

  @override
  void didUpdateWidget(covariant HeadlessVectorMapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.request.theme != _camera.theme) {
      setTheme(widget.request.theme);
    }
    if (widget.request.is3d != _camera.is3d) {
      set3dMode(widget.request.is3d);
    }
  }

  @override
  Future<void> animateToGameCoords({
    required double gameX,
    required double gameY,
    double? zoom,
    double? pitch,
    double? bearing,
    Duration duration = const Duration(milliseconds: 420),
  }) async {
    _camera = _camera.copyWith(
      gameX: gameX,
      gameY: gameY,
      zoom: zoom != null ? widget.request.clampZoom(zoom) : _camera.zoom,
      pitch: pitch ?? _camera.pitch,
      bearing: bearing ?? _camera.bearing,
    );
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> zoomBy(double delta) async {
    final targetZoom = widget.request.clampZoom(_camera.zoom + delta);
    if ((targetZoom - _camera.zoom).abs() < 1e-6) return;
    _camera = _camera.copyWith(zoom: targetZoom);
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> set3dMode(bool enabled) async {
    _camera = _camera.copyWith(
      is3d: enabled,
      pitch: enabled ? _k3dPitchDegrees : 0.0,
      bearing: enabled ? _k3dDefaultBearing : 0.0,
    );
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> setTheme(Gta6MapTheme theme) async {
    _camera = _camera.copyWith(theme: theme);
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> recenter({required bool is3d}) async {
    _camera = _camera.copyWith(
      gameX: widget.request.initialCenterX,
      gameY: widget.request.initialCenterY,
      zoom: widget.request.initialZoom,
      pitch: is3d ? _k3dPitchDegrees : 0.0,
      bearing: is3d ? _k3dDefaultBearing : 0.0,
      is3d: is3d,
    );
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> resetNorth() async {
    _camera = _camera.copyWith(bearing: 0.0);
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  Widget _buildPoiHitWidget(VectorMapPoiData poi) {
    final isFeatured = poi.isFeatured;
    return GestureDetector(
      key: Key('map_marker_${poi.id}'),
      onTap: () => widget.request.onPoiTap?.call(poi.id),
      child: Opacity(
        opacity: poi.isCollected && !isFeatured ? 0.45 : 1.0,
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Container(
              decoration: BoxDecoration(
                color: poi.color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white,
                  width: isFeatured ? 3.0 : 2.0,
                ),
              ),
              child: Center(
                child: Icon(
                  poi.icon,
                  key: poi.isShaking
                      ? Key('shaking_marker_icon_${poi.id}')
                      : null,
                  color: Colors.white,
                  size: isFeatured ? 22.0 : 18.0,
                ),
              ),
            ),
            if (poi.isCollected)
              Container(
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(2),
                child: const Icon(
                  Icons.check,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            if (poi.hasPersonalNote)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  key: Key('poi_note_indicator_${poi.id}'),
                  decoration: const BoxDecoration(
                    color: Colors.amber,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(1),
                  child: const Icon(
                    Icons.note_alt_outlined,
                    size: 10,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomPinHitWidget(VectorMapCustomPinData pin) {
    return GestureDetector(
      key: ValueKey<String>('custom_pin_marker_${pin.id}'),
      onTap: () => widget.request.onCustomPinTap?.call(pin.id),
      child: Container(
        decoration: BoxDecoration(
          color: pin.color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.0),
        ),
        child: Center(
          child: Icon(pin.icon, color: Colors.white, size: 18.0),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Gta6MapPalette.forTheme(widget.request.theme);
    // Keep headless widget tree lean when rendering 3,000+ bundled POIs in E2E
    // tests by capping projected test markers to the nearest 80 around camera
    // (always preserving featured/selected/noted POIs first).
    final allPois = widget.request.pois;
    final List<VectorMapPoiData> visiblePois;
    if (allPois.length <= 80) {
      visiblePois = allPois;
    } else {
      final featured = <VectorMapPoiData>[];
      final rest = <VectorMapPoiData>[];
      for (final poi in allPois) {
        if (poi.isFeatured || poi.hasPersonalNote) {
          featured.add(poi);
        } else {
          rest.add(poi);
        }
      }
      rest.sort((a, b) {
        final da = math.pow(a.gameX - _camera.gameX, 2) +
            math.pow(a.gameY - _camera.gameY, 2);
        final db = math.pow(b.gameX - _camera.gameX, 2) +
            math.pow(b.gameY - _camera.gameY, 2);
        return da.compareTo(db);
      });
      visiblePois = <VectorMapPoiData>[
        ...rest.take(math.max(0, 80 - featured.length)),
        ...featured,
      ];
    }

    return GestureDetector(
      key: ValueKey<String>('headless_vector_map_${widget.request.gameId}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.request.onTapGameCoords?.call(
        _camera.gameX,
        _camera.gameY,
      ),
      onLongPress: () => widget.request.onLongPressGameCoords?.call(
        _camera.gameX,
        _camera.gameY,
      ),
      child: ColoredBox(
        color: palette.ocean,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width =
                constraints.maxWidth.isFinite ? constraints.maxWidth : 400.0;
            final height =
                constraints.maxHeight.isFinite ? constraints.maxHeight : 400.0;
            final cx = width / 2.0;
            final cy = height / 2.0;
            // Mild scale factor keeping Leonida markers separated and hit-testable
            // within test viewports without pushing nearby POIs off-screen.
            final pixelsPerMeter = 0.03 * math.pow(1.15, _camera.zoom - 14.0);

            double leftFor(double gx, double size) =>
                (cx + (gx - _camera.gameX) * pixelsPerMeter - size / 2).clamp(
                  12.0,
                  math.max(12.0, width - size - 12.0),
                );
            double topFor(double gy, double size) =>
                (cy - (gy - _camera.gameY) * pixelsPerMeter - size / 2).clamp(
                  72.0,
                  math.max(72.0, height - size - 72.0),
                );

            return Stack(
              children: [
                for (final poi in visiblePois)
                  Positioned(
                    left: leftFor(poi.gameX, poi.isFeatured ? 44.0 : 36.0),
                    top: topFor(poi.gameY, poi.isFeatured ? 44.0 : 36.0),
                    width: poi.isFeatured ? 44.0 : 36.0,
                    height: poi.isFeatured ? 44.0 : 36.0,
                    child: _buildPoiHitWidget(poi),
                  ),
                for (final pin in widget.request.customPins)
                  Positioned(
                    left: leftFor(pin.gameX, 40.0),
                    top: topFor(pin.gameY, 40.0),
                    width: 40.0,
                    height: 40.0,
                    child: _buildCustomPinHitWidget(pin),
                  ),
                for (final marker in widget.request.markers)
                  Positioned(
                    left: leftFor(marker.gameX, marker.size),
                    top: topFor(marker.gameY, marker.size),
                    width: marker.size,
                    height: marker.size,
                    child: marker.child,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
