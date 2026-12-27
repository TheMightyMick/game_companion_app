import 'dart:async';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre/maplibre.dart';
import 'gta6_map_style.dart';
import 'gta6_poi_geojson_builder.dart';
import 'gta6_poi_sprite_generator.dart';
import 'vector_map_viewport.dart';

/// Production GPU-accelerated MapLibre widget for GTA 6 (`MapEngine.mapLibre`).
///
/// Architecture & zero-GC 60 fps pipeline:
/// - Builds a lightweight immutable [MapStyle.json] shell **once** at mount
///   (with empty placeholder sources) so [MapOptions.style] never changes
///   identity across Day ↔ Night, 2D ↔ 3D, or POI/filter updates — guaranteeing
///   **zero style reload and zero flash**.
/// - Loads three split `.geojson.gz` base assets (`leonida_base`,
///   `leonida_buildings`, `leonida_labels`) in parallel and streams them
///   straight into MapLibre via [StyleSources.updateGeoJsonData].
/// - Renders all POIs, native clusters, selected highlight, and custom user
///   pins **100% on the GPU** via MapLibre GeoJSON sources + `@3x` high-DPI
///   sprites (zero Flutter `WidgetLayer` overlays).
/// - Uses genuine 44dp logical-pixel hit-testing (`QueryGeometry.rect`) across
///   Web (2x/3x DPR) and iOS/Android with deterministic priority resolution and
///   single-tap cluster expansion / stacked-coordinate leaf picking.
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
  final Gta6PoiSpriteGenerator _spriteGenerator = Gta6PoiSpriteGenerator();

  String? _loadError;
  MapController? _mapController;
  StyleController? _styleController;

  late Gta6MapTheme _activeTheme;
  late bool _is3d;
  late VectorMapCameraState _currentCamera;
  int _modeSequence = 0;
  int _poiSyncSequence = 0;
  int _customPinSyncSequence = 0;
  bool _baseSpritesReady = false;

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
      _spriteGenerator.reset();
      _baseSpritesReady = false;

      // Load vector geometry and pre-register @3x POI sprites in parallel so
      // sprites are guaranteed resident before the first POI GeoJSON push.
      final packFuture = _vectorDataFuture;
      final spriteFuture = _spriteGenerator.registerBaseSprites(
        style,
        manifest: widget.request.manifest,
      );

      final pack = await packFuture;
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

      await spriteFuture;
      if (!mounted || !identical(_styleController, style)) return;
      _baseSpritesReady = true;

      await Future.wait<void>(<Future<void>>[
        _syncPoiSources(style, widget.request.pois),
        _syncCustomPinSource(style, widget.request.customPins),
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

  Future<void> _syncPoiSources(
    StyleController style,
    List<VectorMapPoiData> pois,
  ) async {
    final seq = ++_poiSyncSequence;
    // Always await lazy sprite generation (_noted / selected_found / OTA kinds)
    // strictly before pushing GeoJSON so MapLibre never logs missing images.
    await _spriteGenerator.ensureSpritesForPois(style, pois);
    if (!mounted ||
        !identical(_styleController, style) ||
        seq != _poiSyncSequence) {
      return;
    }

    final featuredPoi = Gta6PoiGeoJsonBuilder.resolveFeaturedPoi(pois);
    final clusteredJson = Gta6PoiGeoJsonBuilder.buildClusteredPoisGeoJson(
      pois: pois,
      projection: widget.request.projection,
      excludedFeaturedId: featuredPoi?.id,
    );
    final selectedJson = Gta6PoiGeoJsonBuilder.buildSelectedPoiGeoJson(
      featuredPoi: featuredPoi,
      projection: widget.request.projection,
    );

    await Future.wait<void>(<Future<void>>[
      style.sources.updateGeoJsonData(
        Gta6StyleIds.poisSourceId,
        GeoJsonData.text(clusteredJson),
      ),
      style.sources.updateGeoJsonData(
        Gta6StyleIds.poiSelectedSourceId,
        GeoJsonData.text(selectedJson),
      ),
    ]);
  }

  Future<void> _syncCustomPinSource(
    StyleController style,
    List<VectorMapCustomPinData> customPins,
  ) async {
    final seq = ++_customPinSyncSequence;
    // Refinement #2: always await custom pin sprite registration strictly
    // before updating `gta6_custom_pins_source`.
    await _spriteGenerator.ensureSpritesForCustomPins(style, customPins);
    if (!mounted ||
        !identical(_styleController, style) ||
        seq != _customPinSyncSequence) {
      return;
    }

    final pinsJson = Gta6PoiGeoJsonBuilder.buildCustomPinsGeoJson(
      pins: customPins,
      projection: widget.request.projection,
    );
    await style.sources.updateGeoJsonData(
      Gta6StyleIds.customPinsSourceId,
      GeoJsonData.text(pinsJson),
    );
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

    final style = _styleController;
    if (style != null && _baseSpritesReady) {
      if (!listEquals(oldWidget.request.pois, widget.request.pois)) {
        unawaited(_syncPoiSources(style, widget.request.pois));
      }
      if (!listEquals(oldWidget.request.customPins, widget.request.customPins)) {
        unawaited(_syncCustomPinSource(style, widget.request.customPins));
      }
    }
  }

  Future<void> _handleMapClick(MapEventClick event) async {
    final controller = _mapController;
    if (controller != null) {
      // Genuine 44×44 logical-pixel (dp) touch query box across Web & Mobile HiDPI.
      final hitRect = Rect.fromCenter(
        center: event.screenPoint,
        width: Gta6PoiHitResolver.kMobileTouchTargetDp,
        height: Gta6PoiHitResolver.kMobileTouchTargetDp,
      );
      try {
        final rendered = await controller.queryRenderedFeatures(
          QueryGeometry.rect(hitRect),
          layerIds: Gta6PoiHitResolver.interactiveLayerIds,
        );
        if (!mounted) return;

        if (rendered.isNotEmpty) {
          final candidates = <PoiHitCandidate>[];
          for (final feature in rendered) {
            final layerId = feature.layerId;
            if (layerId == null) continue;
            double distPx = 0.0;
            double? screenX;
            double? screenY;
            double? lon;
            double? lat;
            final geom = feature.geometry;
            if (geom is Point) {
              lon = geom.position.x;
              lat = geom.position.y;
              try {
                final featScreen = controller.toScreenLocation(
                  Geographic(lon: lon, lat: lat),
                );
                screenX = featScreen.dx;
                screenY = featScreen.dy;
                distPx = (featScreen - event.screenPoint).distance;
              } catch (_) {
                distPx = 0.0;
              }
            }
            candidates.add(
              PoiHitCandidate(
                layerId: layerId,
                properties: feature.properties,
                screenDistancePx: distPx,
                screenX: screenX,
                screenY: screenY,
                lon: lon,
                lat: lat,
              ),
            );
          }

          final resolution = Gta6PoiHitResolver.resolve(candidates);
          switch (resolution) {
            case PoiTapSelected(:final poiId):
              widget.request.onPoiTap?.call(poiId);
              return;
            case PoiTapCustomPin(:final pinId):
              widget.request.onCustomPinTap?.call(pinId);
              return;
            case PoiTapIndividual(:final poiId):
              widget.request.onPoiTap?.call(poiId);
              return;
            case PoiTapStacked(:final poiIds):
              widget.request.onStackedPoisTap?.call(poiIds);
              return;
            case PoiTapCluster(:final clusterId, :final lon, :final lat):
              await _handleClusterTap(
                controller,
                clusterId: clusterId,
                fallbackPoint: (lon != null && lat != null)
                    ? Geographic(lon: lon, lat: lat)
                    : event.point,
              );
              return;
            case PoiTapEmpty():
              break;
          }
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[MapLibre][HitTest] Query error: $e');
        }
      }
    }

    if (!event.point.lon.isFinite || !event.point.lat.isFinite) return;
    final game = widget.request.projection.geographicToGame(event.point);
    if (!game.gameX.isFinite || !game.gameY.isFinite) return;
    widget.request.onTapGameCoords?.call(game.gameX, game.gameY);
  }

  Future<void> _handleClusterTap(
    MapController controller, {
    required int clusterId,
    required Geographic fallbackPoint,
  }) async {
    final currentZoom = controller.camera?.zoom ?? _currentCamera.zoom;
    double? expansionZoom;
    try {
      expansionZoom = await controller.getClusterExpansionZoom(
        Gta6StyleIds.poisSourceId,
        clusterId,
      );
    } catch (_) {
      expansionZoom = null;
    }
    if (!mounted) return;

    // Refinement #4: Stacked coordinates at/near maxZoom never dead-end or hide
    // leaves #2+ — inspect leaves and open detail (1) or compact picker (2+).
    if (Gta6ClusterZoomMath.shouldInspectStackedLeaves(
      currentZoom: currentZoom,
      reportedExpansionZoom: expansionZoom,
      maxZoom: widget.request.maxZoom,
    )) {
      try {
        final leaves = await controller.getClusterLeaves(
          Gta6StyleIds.poisSourceId,
          clusterId,
          limit: 25,
        );
        if (!mounted) return;
        final leafIds = <String>[];
        final seen = <String>{};
        for (final leaf in leaves) {
          final id = leaf.properties['id']?.toString();
          if (id != null && id.isNotEmpty && seen.add(id)) {
            leafIds.add(id);
          }
        }
        if (leafIds.length == 1) {
          widget.request.onPoiTap?.call(leafIds.first);
          return;
        }
        if (leafIds.length >= 2) {
          widget.request.onStackedPoisTap?.call(leafIds);
          return;
        }
      } catch (_) {
        // Fall through to zoom animation if leaf query fails.
      }
    }

    // Refinement #5: Guarantee single-tap cluster break above boundary rounding.
    final targetZoom = Gta6ClusterZoomMath.computeExpansionZoom(
      currentZoom: currentZoom,
      reportedExpansionZoom: expansionZoom,
      minZoom: widget.request.minZoom,
      maxZoom: widget.request.maxZoom,
    );
    await controller.animateCamera(
      CameraUpdate.position(
        center: fallbackPoint,
        zoom: targetZoom,
      ),
      animation: const CameraAnimation.ease(
        duration: Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      ),
    );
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
        onClick: (event) => unawaited(_handleMapClick(event)),
        onLongClick: (event) {
          if (!event.point.lon.isFinite || !event.point.lat.isFinite) return;
          final game = widget.request.projection.geographicToGame(event.point);
          if (!game.gameX.isFinite || !game.gameY.isFinite) return;
          widget.request.onLongPressGameCoords?.call(game.gameX, game.gameY);
        },
        onError: (event) {
          if (kDebugMode) {
            debugPrint('[MapLibre][${widget.request.gameId}] $event');
          }
        },
        // 100% GPU-native POI/cluster/custom-pin rendering: zero WidgetLayer!
        children: const <Widget>[],
      ),
    );
  }
}
