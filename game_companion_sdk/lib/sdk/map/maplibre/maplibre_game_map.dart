import 'dart:async';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre/maplibre.dart';
import 'gta6_map_style.dart';
import 'vector_map_viewport.dart';

/// Production GPU-accelerated MapLibre widget for GTA 6 (`MapEngine.mapLibre`).
///
/// Architecture & zero-GC loading pipeline:
/// - Builds a lightweight immutable [MapStyle.json] shell **once** at mount
///   (with empty placeholder sources) so [MapOptions.style] never changes
///   identity across Day ↔ Night or 2D ↔ 3D toggles — guaranteeing **zero
///   style reload and zero flash**.
/// - Loads three split `.geojson.gz` assets (`leonida_base`,
///   `leonida_buildings`, `leonida_labels`) in parallel, decompresses them
///   straight to raw UTF-8 strings via [GZipDecoder], and streams them directly
///   into MapLibre's native/WASM GeoJSON parser via
///   [StyleSources.updateGeoJsonData] with **zero Dart `jsonDecode`/`jsonEncode`
///   GC churn**.
class MapLibreGameMap extends StatefulWidget {
  final VectorMapSurfaceRequest request;

  const MapLibreGameMap({
    super.key,
    required this.request,
  });

  @override
  State<MapLibreGameMap> createState() => _MapLibreGameMapState();
}

class _MapLibreGameMapState extends State<MapLibreGameMap>
    implements VectorMapViewportController {
  static const double _k3dPitchDegrees = 55.0;
  static const double _k3dDefaultBearing = -18.0;
  static const double _kMin3dZoom = 13.6;

  /// Compile-time override for local hybrid tile preview or offline mode:
  ///   `flutter run -d chrome --dart-define=GTA6_TILES_BASE_URL=http://localhost:8081`
  ///   `flutter run -d chrome --dart-define=GTA6_TILES_BASE_URL=none`
  static const String _kEnvTilesBaseUrl = String.fromEnvironment(
    'GTA6_TILES_BASE_URL',
  );

  late final MapStyle _initialStyle;
  late final Future<({String base, String buildings, String labels})>
      _vectorDataFuture;
  String? _loadError;
  MapController? _mapController;
  StyleController? _styleController;

  late Gta6MapTheme _activeTheme;
  late bool _is3d;
  late VectorMapCameraState _currentCamera;
  int _modeSequence = 0;

  @override
  VectorMapCameraState get currentCamera => _currentCamera;

  @override
  void initState() {
    super.initState();
    _activeTheme = widget.request.theme;
    _is3d = widget.request.is3d;
    _currentCamera = VectorMapCameraState(
      gameX: widget.request.initialCenterX,
      gameY: widget.request.initialCenterY,
      zoom: widget.request.initialZoom,
      pitch: _is3d ? _k3dPitchDegrees : 0.0,
      bearing: 0.0,
      is3d: _is3d,
      theme: _activeTheme,
    );
    final mapConfig = widget.request.mapConfig;
    final hybridRasterBaseUrl = mapConfig.resolveHybridRasterBaseUrl(
      envOverride: _kEnvTilesBaseUrl,
    );
    _initialStyle = MapStyle.json(
      Gta6MapStyleBuilder.buildStyleJson(
        theme: _activeTheme,
        is3d: _is3d,
        hybridRasterBaseUrl: hybridRasterBaseUrl,
        hybridRasterMinZoom: mapConfig.hybridRasterMinZoom,
        hybridRasterMaxZoom: mapConfig.hybridRasterMaxZoom,
      ),
    );
    _vectorDataFuture = _loadSplitVectorAssets();
  }

  Future<String> _loadGeoJsonAssetText(String assetPath) async {
    final byteData = await rootBundle.load(assetPath);
    final rawBytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    final bytes = assetPath.endsWith('.gz')
        ? const GZipDecoder().decodeBytes(rawBytes)
        : rawBytes;
    return utf8.decode(bytes);
  }

  Future<({String base, String buildings, String labels})>
      _loadSplitVectorAssets() async {
    final cfg = widget.request.mapConfig;
    final basePath = cfg.vectorBaseAsset ?? 'assets/data/leonida_base.geojson.gz';
    final buildingsPath =
        cfg.vectorBuildingsAsset ?? 'assets/data/leonida_buildings.geojson.gz';
    final labelsPath =
        cfg.vectorLabelsAsset ?? 'assets/data/leonida_labels.geojson.gz';

    final results = await Future.wait<String>(<Future<String>>[
      _loadGeoJsonAssetText(basePath),
      _loadGeoJsonAssetText(buildingsPath),
      _loadGeoJsonAssetText(labelsPath),
    ]);
    return (
      base: results[0],
      buildings: results[1],
      labels: results[2],
    );
  }

  Future<void> _hydrateStyleSources(StyleController style) async {
    try {
      final pack = await _vectorDataFuture;
      if (!mounted || !identical(_styleController, style)) return;
      await Future.wait<void>(<Future<void>>[
        style.sources.updateGeoJsonData(
          Gta6StyleIds.baseSourceId,
          GeoJsonData.text(pack.base),
        ),
        style.sources.updateGeoJsonData(
          Gta6StyleIds.buildingsSourceId,
          GeoJsonData.text(pack.buildings),
        ),
        style.sources.updateGeoJsonData(
          Gta6StyleIds.labelsSourceId,
          GeoJsonData.text(pack.labels),
        ),
      ]);
      if (!mounted || !identical(_styleController, style)) return;
      await Gta6MapStyleBuilder.applyToStyleController(
        style,
        theme: _activeTheme,
        is3d: _is3d,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Failed to load Leonida vector map data: $e';
      });
    }
  }

  @override
  void didUpdateWidget(covariant MapLibreGameMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final themeChanged = widget.request.theme != _activeTheme;
    final modeChanged = widget.request.is3d != _is3d;
    if (themeChanged) {
      unawaited(setTheme(widget.request.theme));
    }
    if (modeChanged) {
      unawaited(set3dMode(widget.request.is3d));
    }
  }

  @override
  Future<void> setTheme(Gta6MapTheme theme) async {
    _activeTheme = theme;
    _currentCamera = _currentCamera.copyWith(theme: theme);
    final style = _styleController;
    if (style != null) {
      await Gta6MapStyleBuilder.applyToStyleController(
        style,
        theme: _activeTheme,
        is3d: _is3d,
      );
    }
    if (mounted) {
      widget.request.onCameraChanged?.call(_currentCamera);
    }
  }

  @override
  Future<void> set3dMode(bool enabled) async {
    final seq = ++_modeSequence;
    _is3d = enabled;
    final style = _styleController;
    final controller = _mapController;

    if (enabled) {
      if (style != null) {
        await Gta6MapStyleBuilder.applyToStyleController(
          style,
          theme: _activeTheme,
          is3d: true,
        );
      }
      if (seq != _modeSequence || !mounted) return;
      final currentZoom = controller?.camera?.zoom ?? _currentCamera.zoom;
      final currentBearing =
          controller?.camera?.bearing ?? _currentCamera.bearing;
      final targetZoom = currentZoom < _kMin3dZoom ? _kMin3dZoom : currentZoom;
      final targetBearing =
          currentBearing.abs() < 1.0 ? _k3dDefaultBearing : currentBearing;
      if (controller != null) {
        await controller.animateCamera(
          CameraUpdate.position(
            pitch: _k3dPitchDegrees,
            bearing: targetBearing,
            zoom: targetZoom,
          ),
          animation: const CameraAnimation.ease(
            duration: Duration(milliseconds: 520),
            curve: Curves.easeInOutCubic,
          ),
        );
      }
      if (seq != _modeSequence || !mounted) return;
      _currentCamera = _currentCamera.copyWith(
        pitch: _k3dPitchDegrees,
        bearing: targetBearing,
        zoom: targetZoom,
        is3d: true,
      );
      widget.request.onCameraChanged?.call(_currentCamera);
    } else {
      if (controller != null) {
        await controller.animateCamera(
          const CameraUpdate.position(
            pitch: 0.0,
            bearing: 0.0,
          ),
          animation: const CameraAnimation.ease(
            duration: Duration(milliseconds: 440),
            curve: Curves.easeOutCubic,
          ),
        );
      }
      if (seq != _modeSequence || !mounted) return;
      if (style != null) {
        await Gta6MapStyleBuilder.applyToStyleController(
          style,
          theme: _activeTheme,
          is3d: false,
        );
      }
      if (seq != _modeSequence || !mounted) return;
      _currentCamera = _currentCamera.copyWith(
        pitch: 0.0,
        bearing: 0.0,
        is3d: false,
      );
      widget.request.onCameraChanged?.call(_currentCamera);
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
    final targetZoom = zoom != null ? widget.request.clampZoom(zoom) : null;
    final geo = widget.request.projection.gameToGeographic(gameX, gameY);
    final controller = _mapController;
    if (controller != null) {
      await controller.animateCamera(
        CameraUpdate.position(
          center: geo,
          zoom: targetZoom,
          pitch: pitch,
          bearing: bearing,
        ),
        animation: CameraAnimation.ease(
          duration: duration,
          curve: Curves.easeInOutCubic,
        ),
      );
    }
    _currentCamera = _currentCamera.copyWith(
      gameX: gameX,
      gameY: gameY,
      zoom: targetZoom ?? _currentCamera.zoom,
      pitch: pitch ?? _currentCamera.pitch,
      bearing: bearing ?? _currentCamera.bearing,
    );
    if (mounted) {
      widget.request.onCameraChanged?.call(_currentCamera);
    }
  }

  @override
  Future<void> zoomBy(double delta) async {
    final controller = _mapController;
    final currentZoom = controller?.camera?.zoom ?? _currentCamera.zoom;
    final targetZoom = widget.request.clampZoom(currentZoom + delta);
    if ((targetZoom - currentZoom).abs() < 1e-6) return;
    if (controller != null) {
      await controller.animateCamera(
        CameraUpdate.position(zoom: targetZoom),
        animation: const CameraAnimation.ease(
          duration: Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    _currentCamera = _currentCamera.copyWith(zoom: targetZoom);
    if (mounted) {
      widget.request.onCameraChanged?.call(_currentCamera);
    }
  }

  @override
  Future<void> recenter({required bool is3d}) async {
    await animateToGameCoords(
      gameX: widget.request.initialCenterX,
      gameY: widget.request.initialCenterY,
      zoom: widget.request.initialZoom,
      pitch: is3d ? _k3dPitchDegrees : 0.0,
      bearing: is3d ? _k3dDefaultBearing : 0.0,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  Future<void> resetNorth() async {
    final controller = _mapController;
    if (controller != null) {
      await controller.animateCamera(
        const CameraUpdate.position(bearing: 0.0),
        animation: const CameraAnimation.ease(
          duration: Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    _currentCamera = _currentCamera.copyWith(bearing: 0.0);
    if (mounted) {
      widget.request.onCameraChanged?.call(_currentCamera);
    }
  }

  void _handleCameraPosition(CameraPosition cam) {
    final game = widget.request.projection.geographicToGame(cam.center);
    _currentCamera = VectorMapCameraState(
      gameX: game.gameX,
      gameY: game.gameY,
      zoom: cam.zoom,
      pitch: cam.pitch,
      bearing: cam.bearing,
      is3d: _is3d,
      theme: _activeTheme,
    );
    widget.request.onCameraChanged?.call(_currentCamera);
  }

  GeoBox? _buildMaxBounds() {
    final cfg = widget.request.mapConfig;
    if (cfg.hasVectorBounds) {
      return widget.request.projection.gameBoundsToGeoBox(
        minX: cfg.vectorBoundsMinX!,
        minY: cfg.vectorBoundsMinY!,
        maxX: cfg.vectorBoundsMaxX!,
        maxY: cfg.vectorBoundsMaxY!,
      );
    }
    if (!cfg.hasBaseMapBounds) return null;
    return widget.request.projection.gameBoundsToGeoBox(
      minX: cfg.baseMapLeftX!,
      minY: cfg.baseMapBottomY!,
      maxX: cfg.baseMapRightX!,
      maxY: cfg.baseMapTopY!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Gta6MapPalette.forTheme(_activeTheme);
    if (_loadError != null) {
      return ColoredBox(
        color: palette.ocean,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _loadError!,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final initialCenter = widget.request.projection.gameToGeographic(
      widget.request.initialCenterX,
      widget.request.initialCenterY,
    );

    final widgetMarkers = widget.request.markers
        .map(
          (m) => Marker(
            point: widget.request.projection.gameToGeographic(
              m.gameX,
              m.gameY,
            ),
            size: Size.square(m.size),
            child: m.child,
          ),
        )
        .toList(growable: false);

    return ColoredBox(
      color: palette.ocean,
      child: MapLibreMap(
        options: MapOptions(
          style: _initialStyle,
          loadColor: palette.ocean,
          initCamera: CameraUpdate.position(
            center: initialCenter,
            zoom: widget.request.initialZoom,
            pitch: _is3d ? _k3dPitchDegrees : 0.0,
            bearing: 0.0,
          ),
          minZoom: widget.request.minZoom,
          maxZoom: widget.request.maxZoom,
          minPitch: 0.0,
          maxPitch: const PitchLimit.fixed(65.0),
          bearingLimit: const BearingLimit.free(),
          maxBounds: _buildMaxBounds(),
          movements: MapMovements(
            pan: true,
            zoom: true,
            rotate: widget.request.is3d,
            pitch: widget.request.is3d,
          ),
        ),
        onMapCreated: (controller) {
          _mapController = controller;
          widget.request.onControllerReady?.call(this);
        },
        onStyleLoaded: (style) {
          _styleController = style;
          unawaited(_hydrateStyleSources(style));
        },
        onCameraMove: (event) => _handleCameraPosition(event.camera),
        onCameraMoveEnd: (event) => _handleCameraPosition(event.camera),
        onClick: (event) {
          if (!event.point.lon.isFinite || !event.point.lat.isFinite) return;
          final game = widget.request.projection.geographicToGame(event.point);
          if (!game.gameX.isFinite || !game.gameY.isFinite) return;
          widget.request.onTapGameCoords?.call(game.gameX, game.gameY);
        },
        onError: (event) {
          if (kDebugMode) {
            debugPrint('[MapLibre][${widget.request.gameId}] $event');
          }
        },
        children: [
          if (widgetMarkers.isNotEmpty)
            WidgetLayer(
              allowInteraction: true,
              markers: widgetMarkers,
            ),
        ],
      ),
    );
  }
}
