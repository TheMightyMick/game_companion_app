import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../games/gtav/fixtures.dart';
import '../../sdk/map/coords_helper.dart';
import '../../sdk/map/game_coordinate_projection.dart';
import '../../sdk/map/game_map.dart';
import '../../sdk/map/map_label_provider.dart';
import '../../sdk/map/maplibre/gta6_map_style.dart';
import '../../sdk/map/maplibre/vector_map_providers.dart';
import '../../sdk/map/maplibre/vector_map_viewport.dart';
import '../../sdk/models/custom_pin.dart';
import '../../sdk/models/game_manifest.dart';
import '../../sdk/models/map_poi.dart';
import '../../sdk/models/map_region_label.dart';
import '../../sdk/registry/game_registry.dart';
import '../../sdk/utils/icon_registry.dart';
import '../../sdk/models/wiki_item.dart';
import '../providers/custom_pin_provider.dart';
import '../../sdk/storage/collection_tracker.dart';
import '../providers/map_providers.dart';
import '../providers/personal_note_provider.dart';
import '../providers/wiki_providers.dart';
import '../../sdk/map/target_map_position_provider.dart';
import '../utils/poi_style_helper.dart';

class MapTab extends ConsumerStatefulWidget {
  const MapTab({super.key});

  @override
  ConsumerState<MapTab> createState() => _MapTabState();
}

class _MapTabState extends ConsumerState<MapTab> with SingleTickerProviderStateMixin {
  static const double _kGta6CompactMarkerZoomThreshold = 5.5;
  static const double _kVectorCompactMarkerZoomThreshold = 15.5;

  final Map<String, MapController> _mapControllers = {};
  final Map<String, VectorMapViewportController> _vectorControllers = {};
  final Map<String, double> _currentZoomByGame = {};
  final Map<String, double> _vectorZoomByGame = {};
  final Map<String, double> _vectorBearingByGame = {};
  final Map<String, double> _vectorPitchByGame = {};
  MapController get _mapController => _mapControllers.putIfAbsent(
        ref.read(currentGameIdProvider),
        MapController.new,
      );
  late final AnimationController _shakeController;
  String? _shakingPoiId;
  String? _deepLinkedPoiId;
  int _shakeSequence = 0;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = ref.read(targetMapPositionProvider);
      if (target != null) {
        _handleTargetMapPosition(target);
      }
    });
  }

  @override
  void dispose() {
    _shakeSequence++;
    if (_shakeController.isAnimating) {
      _shakeController.stop();
    }
    _shakeController.dispose();
    for (final controller in _mapControllers.values) {
      controller.dispose();
    }
    _mapControllers.clear();
    _vectorControllers.clear();
    super.dispose();
  }

  bool _isMapTabActive() {
    if (!mounted) return false;
    final modalRoute = ModalRoute.of(context);
    if (modalRoute != null && !modalRoute.isCurrent) return false;
    if (!TickerMode.of(context)) return false;
    try {
      final loc = GoRouterState.of(context).matchedLocation;
      if (loc.isNotEmpty && loc != '/map') return false;
    } catch (_) {
      // In isolated test environments where GoRouter is not injected
    }
    return true;
  }

  void _cancelShake() {
    _shakeSequence++;
    if (_shakeController.isAnimating) {
      _shakeController.stop();
    }
    _shakeController.reset();
    if (_shakingPoiId != null && mounted) {
      setState(() {
        _shakingPoiId = null;
      });
    }
  }

  void _dismissActiveSnackBar([BuildContext? fallbackContext]) {
    final targetContext = mounted ? context : fallbackContext;
    if (targetContext == null) return;
    final messenger = ScaffoldMessenger.maybeOf(targetContext);
    messenger?.hideCurrentSnackBar();
    messenger?.clearSnackBars();
  }

  void _syncZoomState(
    String gameId,
    double zoom,
    MapCalibration calibration,
  ) {
    final prevZoom = _currentZoomByGame[gameId] ?? calibration.initialZoom;
    _currentZoomByGame[gameId] = zoom;

    final prevHigh = prevZoom >= _kGta6CompactMarkerZoomThreshold;
    final nextHigh = zoom >= _kGta6CompactMarkerZoomThreshold;
    final prevAtMin = prevZoom <= calibration.minZoom + 1e-6;
    final nextAtMin = zoom <= calibration.minZoom + 1e-6;
    final prevAtMax = prevZoom >= calibration.maxZoom - 1e-6;
    final nextAtMax = zoom >= calibration.maxZoom - 1e-6;
    final labels = ref.read(mapRegionLabelsProvider).valueOrNull ?? const [];
    final labelsChanged = labels.any(
      (label) => label.isVisibleAtZoom(prevZoom) != label.isVisibleAtZoom(zoom),
    );

    if (!mounted) return;
    if (prevHigh != nextHigh ||
        prevAtMin != nextAtMin ||
        prevAtMax != nextAtMax ||
        labelsChanged) {
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
        setState(() {});
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      }
    }
  }

  void _syncVectorCameraState(
    String gameId,
    VectorMapCameraState camera,
    GameMapConfig? mapConfig,
  ) {
    final minZoom = mapConfig?.vectorMinZoom ?? 9.2;
    final maxZoom = mapConfig?.vectorMaxZoom ?? 18.5;
    final prevZoom =
        _vectorZoomByGame[gameId] ?? mapConfig?.vectorInitialZoom ?? 13.8;
    final prevBearing = _vectorBearingByGame[gameId] ?? 0.0;
    _vectorZoomByGame[gameId] = camera.zoom;
    _vectorBearingByGame[gameId] = camera.bearing;
    _vectorPitchByGame[gameId] = camera.pitch;

    final prevHigh = prevZoom >= _kVectorCompactMarkerZoomThreshold;
    final nextHigh = camera.zoom >= _kVectorCompactMarkerZoomThreshold;
    final prevAtMin = prevZoom <= minZoom + 1e-6;
    final nextAtMin = camera.zoom <= minZoom + 1e-6;
    final prevAtMax = prevZoom >= maxZoom - 1e-6;
    final nextAtMax = camera.zoom >= maxZoom - 1e-6;
    final prevRotated = prevBearing.abs() > 1.5;
    final nextRotated = camera.bearing.abs() > 1.5;
    final bearingVisiblyChanged =
        nextRotated && (camera.bearing - prevBearing).abs() >= 2.0;

    if (!mounted) return;
    if (prevHigh != nextHigh ||
        prevAtMin != nextAtMin ||
        prevAtMax != nextAtMax ||
        prevRotated != nextRotated ||
        bearingVisiblyChanged) {
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
        setState(() {});
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      }
    }
  }

  void _syncVectorZoomState(
    String gameId,
    double zoom,
    GameMapConfig? mapConfig,
  ) {
    _syncVectorCameraState(
      gameId,
      VectorMapCameraState(
        gameX: 0,
        gameY: 0,
        zoom: zoom,
        bearing: _vectorBearingByGame[gameId] ?? 0.0,
        pitch: _vectorPitchByGame[gameId] ?? 0.0,
      ),
      mapConfig,
    );
  }

  double _resolveVectorTargetZoom(double requestedZoom, GameMapConfig? config) {
    final minZoom = config?.vectorMinZoom ?? 9.2;
    final maxZoom = config?.vectorMaxZoom ?? 18.5;
    // Map legacy CrsSimple zoom values (0..7) into the vector zoom range so
    // Search-to-Map and Find Next Closest jumps frame buildings cleanly.
    final mapped = requestedZoom <= 7.5
        ? minZoom + ((requestedZoom.clamp(0.0, 7.0) / 7.0) * (16.5 - minZoom))
        : requestedZoom;
    return mapped.clamp(minZoom, maxZoom).toDouble();
  }

  void _zoomBy(double delta, MapCalibration calibration, String gameId) {
    _cancelShake();
    final engine = ref.read(effectiveMapEngineProvider);
    if (engine == MapEngine.mapLibre) {
      final controller = _vectorControllers[gameId];
      if (controller != null) {
        unawaited(controller.zoomBy(delta));
      }
      return;
    }
    try {
      final camera = _mapController.camera;
      final targetZoom = calibration.clampZoom(camera.zoom + delta);
      if ((targetZoom - camera.zoom).abs() < 1e-6) return;
      _mapController.move(camera.center, targetZoom);
      _syncZoomState(gameId, targetZoom, calibration);
    } catch (_) {
      // MapController not yet attached
    }
  }

  void _moveCameraToGamePoint({
    required double gameX,
    required double gameY,
    required double zoom,
    required MapCalibration calibration,
    required GameMapConfig? mapConfig,
    required String gameId,
  }) {
    final engine = ref.read(effectiveMapEngineProvider);
    if (engine == MapEngine.mapLibre) {
      final targetZoom = _resolveVectorTargetZoom(zoom, mapConfig);
      final controller = _vectorControllers[gameId];
      if (controller != null) {
        unawaited(
          controller.animateToGameCoords(
            gameX: gameX,
            gameY: gameY,
            zoom: targetZoom,
          ),
        );
      }
      _syncVectorZoomState(gameId, targetZoom, mapConfig);
      return;
    }
    final clampedZoom = calibration.clampZoom(zoom);
    final mapPos = inGameToMapCoordsForGame(gameX, gameY, calibration);
    _mapController.move(mapPos, clampedZoom);
    _syncZoomState(gameId, clampedZoom, calibration);
  }

  void _handleTargetMapPosition(TargetMapPosition target) {
    final gameId = ref.read(currentGameIdProvider);
    final manifest = ref.read(activeGameManifestProvider);
    final mapConfig = manifest?.mapConfig;
    final calibration = mapConfig?.calibration ?? kGtavMapCalibration;
    final engine = ref.read(effectiveMapEngineProvider);
    if (engine == MapEngine.mapLibre) {
      final gameCoords = mapToInGameCoordsForGame(target.position, calibration);
      final targetZoom = _resolveVectorTargetZoom(target.zoom, mapConfig);
      final controller = _vectorControllers[gameId];
      if (controller != null) {
        unawaited(
          controller.animateToGameCoords(
            gameX: gameCoords.gameX,
            gameY: gameCoords.gameY,
            zoom: targetZoom,
          ),
        );
      }
      _syncVectorZoomState(gameId, targetZoom, mapConfig);
    } else {
      final clampedZoom = calibration.clampZoom(target.zoom);
      _mapController.move(target.position, clampedZoom);
      _syncZoomState(gameId, clampedZoom, calibration);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(targetMapPositionProvider) != null) {
        ref.read(targetMapPositionProvider.notifier).state = null;
      }
    });

    if (target.poiId != null) {
      setState(() {
        _deepLinkedPoiId = target.poiId;
      });
    }

    if (target.poiId != null && target.shakeAndOpenCard) {
      _triggerMarkerShakeAndInfoCard(target.poiId!);
    } else if (target.poiId != null) {
      final pois = ref.read(mapPoiProvider).valueOrNull ?? [];
      final targetPoi = pois.cast<MapPointOfInterest?>().firstWhere(
        (p) => p?.id == target.poiId,
        orElse: () => null,
      );
      if (targetPoi != null) {
        ref.read(selectedPoiProvider.notifier).state = targetPoi;
      }
    }
  }

  Future<void> _triggerMarkerShakeAndInfoCard(String poiId) {
    return _triggerMarkerShake(
      poiId,
      openCardOnComplete: true,
      preserveHighlight: false,
    );
  }

  Future<void> _triggerMarkerShake(
    String poiId, {
    required bool openCardOnComplete,
    bool preserveHighlight = false,
  }) async {
    final int currentSequence = ++_shakeSequence;
    if (_shakeController.isAnimating) {
      _shakeController.stop();
    }
    _shakeController.reset();

    List<MapPointOfInterest> pois = ref.read(mapPoiProvider).valueOrNull ?? [];
    if (pois.isEmpty) {
      try {
        pois = await ref.read(mapPoiProvider.future);
      } catch (_) {}
    }

    if (!mounted || _shakeSequence != currentSequence) return;

    // If arriving from another screen (such as /search), wait until the map screen
    // is active and rendered so the user sees the shake animation on arrival.
    int retries = 0;
    while (mounted && _shakeSequence == currentSequence && !_isMapTabActive() && retries < 15) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      retries++;
    }

    if (!mounted || _shakeSequence != currentSequence || !_isMapTabActive()) return;

    final targetPoi = pois.cast<MapPointOfInterest?>().firstWhere(
      (p) => p?.id == poiId,
      orElse: () => null,
    );

    if (targetPoi == null) return;

    ref.read(mapFilterProvider.notifier).enableSubcategory(targetPoi.subCategory);
    ref.read(selectedPoiProvider.notifier).state = targetPoi;
    // Keep original map item icon instead of changing it to target symbol (Icons.my_location)
    if (!preserveHighlight && ref.read(highlightedPoiProvider) != null) {
      ref.read(highlightedPoiProvider.notifier).state = null;
    }

    setState(() {
      _shakingPoiId = targetPoi.id;
    });

    try {
      await _shakeController.forward(from: 0.0);
    } catch (_) {}

    // Only proceed if this shake animation completed naturally without being cancelled,
    // superseded by another target, or interrupted by user interaction or screen departure.
    if (!mounted || _shakeSequence != currentSequence) {
      return;
    }

    if (_shakeController.status != AnimationStatus.completed || !_isMapTabActive()) {
      if (_shakingPoiId != null && mounted) {
        setState(() {
          _shakingPoiId = null;
        });
      }
      return;
    }

    if (_shakingPoiId != null && mounted) {
      setState(() {
        _shakingPoiId = null;
      });
    }

    if (openCardOnComplete) {
      _showPoiDetails(context, ref, targetPoi);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TargetMapPosition?>(targetMapPositionProvider, (previous, next) {
      if (next != null) {
        _handleTargetMapPosition(next);
      }
    });
    // When the user explicitly turns Hide Found ON, clear any lingering
    // deep-link visibility override so collected markers actually hide.
    ref.listen<bool>(hideCollectedPinsProvider, (previous, next) {
      if (next && _deepLinkedPoiId != null && mounted) {
        setState(() {
          _deepLinkedPoiId = null;
        });
      }
    });

    if (_shakingPoiId != null && !_isMapTabActive()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _shakingPoiId != null && !_isMapTabActive()) {
          _cancelShake();
        }
      });
    }

    final currentGameId = ref.watch(currentGameIdProvider);
    final manifest = ref.watch(activeGameManifestProvider);
    final mapConfig = manifest?.mapConfig;
    final calibration = mapConfig?.calibration ?? kGtavMapCalibration;
    final effectiveEngine = ref.watch(effectiveMapEngineProvider);
    final isMapLibreEngine =
        effectiveEngine == MapEngine.mapLibre && mapConfig != null;
    final is3dMode = ref.watch(map3dModeProvider);
    final collectedState = ref.watch(collectionTrackerProvider);
    final filterState = ref.watch(mapFilterProvider);
    final poiAsyncValue = ref.watch(mapPoiProvider);
    final activeLayerId = ref.watch(activeMapLayerIdProvider);
    final activeLayerConfig = ref.watch(activeMapLayerConfigProvider);
    final activeLayer = ref.watch(activeMapLayerProvider);
    final hideCollected = ref.watch(hideCollectedPinsProvider);
    final selectedPoi = ref.watch(selectedPoiProvider);
    final highlightedPoi = ref.watch(highlightedPoiProvider);
    final completionSummary = ref.watch(mapCompletionSummaryProvider);
    final customPins = ref.watch(customPinsProvider);
    final showCustomPins = ref.watch(showCustomPinsProvider);
    final notedPoiIds = ref.watch(notedPoiIdsProvider);
    final regionLabels =
        ref.watch(mapRegionLabelsProvider).valueOrNull ?? const [];
    final vectorSurfaceBuilder = ref.watch(vectorMapSurfaceBuilderProvider);
    final vectorTheme =
        activeLayerId == 'night' ? Gta6MapTheme.night : Gta6MapTheme.day;

    final tileUrlTemplate =
        activeLayerConfig?.urlTemplate ?? activeLayer.urlTemplate;
    final backgroundColor = activeLayerConfig != null
        ? IconRegistry.parseHexColor(activeLayerConfig.backgroundColorHex)
        : activeLayer.backgroundColor;
    final activeLayerIcon = activeLayerConfig != null
        ? IconRegistry.resolve(activeLayerConfig.iconKey)
        : activeLayer.icon;
    final fallbackAsset =
        mapConfig?.fallbackAsset ?? GTAVFixtures.fallbackMapAsset;
    final mapBounds = mapPanBoundsForCalibration(calibration);
    final configuredRegionBounds =
        (mapConfig != null && mapConfig.hasBaseMapBounds)
            ? LatLngBounds(
                inGameToMapCoordsForGame(
                  mapConfig.baseMapLeftX!,
                  mapConfig.baseMapTopY!,
                  calibration,
                ),
                inGameToMapCoordsForGame(
                  mapConfig.baseMapRightX!,
                  mapConfig.baseMapBottomY!,
                  calibration,
                ),
              )
            : null;
    final imageBounds =
        configuredRegionBounds ?? mapBoundsForCalibration(calibration);
    final mapCenter = (mapConfig != null && mapConfig.hasInitialCenter)
        ? inGameToMapCoordsForGame(
            mapConfig.initialCenterX!,
            mapConfig.initialCenterY!,
            calibration,
          )
        : (configuredRegionBounds != null
            ? configuredRegionBounds.center
            : mapCenterForCalibration(calibration));

    final currentZoom = _currentZoomByGame[currentGameId] ?? calibration.initialZoom;
    final currentVectorZoom =
        _vectorZoomByGame[currentGameId] ?? mapConfig?.vectorInitialZoom ?? 13.8;
    final currentVectorBearing = _vectorBearingByGame[currentGameId] ?? 0.0;
    final show3dCompass =
        isMapLibreEngine && is3dMode && currentVectorBearing.abs() > 1.5;
    final vectorMinZoom = mapConfig?.vectorMinZoom ?? 9.2;
    final vectorMaxZoom = mapConfig?.vectorMaxZoom ?? 18.5;
    final isCompactHighZoom = isMapLibreEngine
        ? currentVectorZoom >= _kVectorCompactMarkerZoomThreshold
        : (currentGameId == 'gta6' &&
            currentZoom >= _kGta6CompactMarkerZoomThreshold);
    final atMinZoom = isMapLibreEngine
        ? currentVectorZoom <= vectorMinZoom + 1e-6
        : currentZoom <= calibration.minZoom + 1e-6;
    final atMaxZoom = isMapLibreEngine
        ? currentVectorZoom >= vectorMaxZoom - 1e-6
        : currentZoom >= calibration.maxZoom - 1e-6;

    return Scaffold(
      body: poiAsyncValue.when(
        data: (pois) {
          final filteredPois = pois.where((poi) {
            final isCollected = collectedState.contains(poi.id);
            // Refinement #6: Active deep-link / shaking target stays visible
            // even when Hide Found is ON or its category filter is OFF; an
            // explicit Hide Found toggle clears _deepLinkedPoiId so collected
            // pins hide cleanly when requested.
            final isForceVisible =
                _shakingPoiId == poi.id || _deepLinkedPoiId == poi.id;
            if (hideCollected && isCollected && !isForceVisible) {
              return false;
            }
            final isTargeted = isForceVisible ||
                highlightedPoi?.id == poi.id ||
                selectedPoi?.id == poi.id;
            return isTargeted || filterState.isSubcategoryEnabled(poi.subCategory);
          }).toList();

          int getMarkerSortPriority(MapPointOfInterest poi) {
            final isSel = selectedPoi?.id == poi.id;
            final isHigh = highlightedPoi?.id == poi.id;
            final isShak = _shakingPoiId == poi.id;
            if (isShak && (isSel || isHigh)) return 3;
            if (isSel || isHigh) return 2;
            if (isShak) return 1;
            return 0;
          }

          filteredPois.sort(
            (a, b) => getMarkerSortPriority(a).compareTo(getMarkerSortPriority(b)),
          );

          final poiById = <String, MapPointOfInterest>{
            for (final p in pois) p.id: p,
          };
          final pinById = <String, CustomPin>{
            for (final pin in customPins) pin.id: pin,
          };

          final vectorPois = isMapLibreEngine
              ? filteredPois.map((poi) {
                  final style = getPoiStyle(poi, manifest: manifest);
                  return VectorMapPoiData(
                    id: poi.id,
                    name: poi.name,
                    category: poi.category,
                    subCategory: poi.subCategory,
                    gameX: poi.gameX,
                    gameY: poi.gameY,
                    color: style.color,
                    icon: style.icon,
                    isCollected: collectedState.contains(poi.id),
                    isSelected: selectedPoi?.id == poi.id,
                    isHighlighted: highlightedPoi?.id == poi.id,
                    isShaking: _shakingPoiId == poi.id,
                    hasPersonalNote: notedPoiIds.contains(poi.id),
                  );
                }).toList(growable: false)
              : const <VectorMapPoiData>[];

          final vectorCustomPins = (isMapLibreEngine && showCustomPins)
              ? customPins
                  .map(
                    (pin) => VectorMapCustomPinData(
                      id: pin.id,
                      title: pin.title,
                      gameX: pin.gameX,
                      gameY: pin.gameY,
                      iconKey: pin.iconKey,
                      colorHex: pin.colorHex,
                      icon: IconRegistry.resolve(pin.iconKey),
                      color: IconRegistry.parseHexColor(pin.colorHex),
                    ),
                  )
                  .toList(growable: false)
              : const <VectorMapCustomPinData>[];

          // Flutter Marker widgets are built ONLY for the flutter_map engine
          // (GTA V), avoiding O(N) widget allocation on the GPU MapLibre path.
          final poiMarkers = isMapLibreEngine
              ? const <Marker>[]
              : filteredPois.map((poi) {
                  final isCollected = collectedState.contains(poi.id);
                  final isSelected = selectedPoi?.id == poi.id;
                  final isHighlighted = highlightedPoi?.id == poi.id;
                  final isSelectedOrHighlighted = isSelected || isHighlighted;
                  final isShaking = _shakingPoiId == poi.id;
                  final style = getPoiStyle(poi, manifest: manifest);

                  final markerColor = style.color;
                  final markerIcon = style.icon;
                  final markerSize = isCompactHighZoom
                      ? (isSelectedOrHighlighted ? 42.0 : 32.0)
                      : (isSelectedOrHighlighted ? 50.0 : 40.0);
                  final iconSize = isCompactHighZoom
                      ? (isSelectedOrHighlighted ? 22.0 : 18.0)
                      : (isSelectedOrHighlighted ? 26.0 : 22.0);

                  final markerChild = GestureDetector(
                    key: Key('map_marker_${poi.id}'),
                    onTap: () {
                      _cancelShake();
                      ref.read(selectedPoiProvider.notifier).state = poi;
                      if (ref.read(highlightedPoiProvider)?.id != poi.id) {
                        ref.read(highlightedPoiProvider.notifier).state = null;
                      }
                      _showPoiDetails(context, ref, poi);
                    },
                    child: Opacity(
                      opacity: isCollected ? 0.35 : 1.0,
                      child: Stack(
                        alignment: Alignment.topRight,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: markerColor,
                              shape: BoxShape.circle,
                              boxShadow: isSelectedOrHighlighted
                                  ? [
                                      BoxShadow(
                                        color: markerColor.withValues(alpha: 0.85),
                                        blurRadius: isHighlighted ? 14 : 12,
                                        spreadRadius: isHighlighted ? 4 : 3,
                                      ),
                                      BoxShadow(
                                        color: Colors.white.withValues(
                                            alpha: isHighlighted ? 0.75 : 0.5),
                                        blurRadius: 6,
                                        spreadRadius: isHighlighted ? 2 : 1,
                                      ),
                                    ]
                                  : null,
                              border: isSelectedOrHighlighted
                                  ? Border.all(color: Colors.white, width: 3)
                                  : null,
                            ),
                            child: Center(
                              child: isShaking
                                  ? _ShakingMarkerIcon(
                                      key: Key('shaking_marker_icon_${poi.id}'),
                                      icon: markerIcon,
                                      color: Colors.white,
                                      size: iconSize,
                                      animation: _shakeController,
                                    )
                                  : Icon(
                                      markerIcon,
                                      color: Colors.white,
                                      size: iconSize,
                                    ),
                            ),
                          ),
                          if (isCollected)
                            Container(
                              decoration: const BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                              ),
                              padding: const EdgeInsets.all(2),
                              child: const Icon(
                                Icons.check,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          // Note indicator badge
                          if (notedPoiIds.contains(poi.id) ||
                              ref.read(personalNoteProvider(poi.id)) != null)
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

                  return Marker(
                    point: inGameToMapCoordsForGame(poi.gameX, poi.gameY, calibration),
                    width: markerSize,
                    height: markerSize,
                    child: markerChild,
                  );
                }).toList();

          // Custom pin markers (flutter_map path only)
          final customPinSize = isCompactHighZoom ? 36.0 : 48.0;
          final customPinIconSize = isCompactHighZoom ? 18.0 : 22.0;
          final customPinMarkers = (!isMapLibreEngine && showCustomPins)
              ? customPins.map((pin) {
                  final mapPos = inGameToMapCoordsForGame(
                    pin.gameX,
                    pin.gameY,
                    calibration,
                  );
                  final pinChild = GestureDetector(
                    key: ValueKey<String>('custom_pin_marker_${pin.id}'),
                    onTap: () {
                      _cancelShake();
                      _showCustomPinDetails(context, ref, pin);
                    },
                    child: _buildCustomPinMarker(
                      pin,
                      iconSize: customPinIconSize,
                    ),
                  );
                  return Marker(
                    point: mapPos,
                    width: customPinSize,
                    height: customPinSize,
                    child: pinChild,
                  );
                }).toList()
              : const <Marker>[];

          final labelMarkers = !isMapLibreEngine && currentGameId == 'gta6'
              ? visibleLabelsForZoom(regionLabels, currentZoom)
                  .map(
                    (label) => Marker(
                      point: inGameToMapCoordsForGame(
                        label.gameX,
                        label.gameY,
                        calibration,
                      ),
                      width: label.tier == MapLabelTier.region ? 180.0 : 200.0,
                      height: label.tier == MapLabelTier.region ? 40.0 : 36.0,
                      child: _MapRegionLabelText(
                        key: Key('map_label_${label.id}'),
                        label: label,
                      ),
                    ),
                  )
                  .toList(growable: false)
              : const <Marker>[];

          return Stack(
            children: [
              if (isMapLibreEngine)
                vectorSurfaceBuilder(
                  context,
                  VectorMapSurfaceRequest(
                    gameId: currentGameId,
                    mapConfig: mapConfig,
                    projection: GameCoordinateProjection.gta6,
                    theme: vectorTheme,
                    is3d: is3dMode,
                    pois: vectorPois,
                    customPins: vectorCustomPins,
                    manifest: manifest,
                    onControllerReady: (controller) {
                      _vectorControllers[currentGameId] = controller;
                    },
                    onCameraChanged: (camera) {
                      _syncVectorCameraState(currentGameId, camera, mapConfig);
                    },
                    onPoiTap: (poiId) {
                      final poi = poiById[poiId];
                      if (poi == null) return;
                      _cancelShake();
                      ref.read(selectedPoiProvider.notifier).state = poi;
                      if (ref.read(highlightedPoiProvider)?.id != poi.id) {
                        ref.read(highlightedPoiProvider.notifier).state = null;
                      }
                      _showPoiDetails(context, ref, poi);
                    },
                    onCustomPinTap: (pinId) {
                      final pin = pinById[pinId];
                      if (pin == null) return;
                      _cancelShake();
                      _showCustomPinDetails(context, ref, pin);
                    },
                    onStackedPoisTap: (poiIds) {
                      final stacked = [
                        for (final id in poiIds)
                          if (poiById[id] != null) poiById[id]!,
                      ];
                      if (stacked.isEmpty) return;
                      _cancelShake();
                      if (stacked.length == 1) {
                        final poi = stacked.first;
                        ref.read(selectedPoiProvider.notifier).state = poi;
                        _showPoiDetails(context, ref, poi);
                        return;
                      }
                      _showStackedPoisPickerSheet(context, ref, stacked);
                    },
                    onLongPressGameCoords: (gameX, gameY) {
                      _cancelShake();
                      _showAddCustomPinDialog(
                        context,
                        ref,
                        initialGameX: gameX,
                        initialGameY: gameY,
                      );
                    },
                    onTapGameCoords: (gameX, gameY) {
                      if (kDebugMode) {
                        final pitch = _vectorPitchByGame[currentGameId] ?? 0.0;
                        final bearing =
                            _vectorBearingByGame[currentGameId] ?? 0.0;
                        debugPrint(
                          '[MapTap][$currentGameId] gameX=${gameX.toStringAsFixed(1)}, gameY=${gameY.toStringAsFixed(1)} (pitch=${pitch.toStringAsFixed(1)}°, bearing=${bearing.toStringAsFixed(1)}°)',
                        );
                      }
                      _cancelShake();
                      if (_deepLinkedPoiId != null && mounted) {
                        setState(() {
                          _deepLinkedPoiId = null;
                        });
                      }
                      if (ref.read(selectedPoiProvider) != null) {
                        ref.read(selectedPoiProvider.notifier).state = null;
                      }
                      if (ref.read(highlightedPoiProvider) != null) {
                        ref.read(highlightedPoiProvider.notifier).state = null;
                      }
                    },
                  ),
                )
              else
                GameMap(
                  key: ValueKey<String>('game_map_$currentGameId'),
                  mapController: _mapController,
                  tileUrlTemplate: tileUrlTemplate,
                  backgroundColor: backgroundColor,
                  fallbackAsset: fallbackAsset,
                  baseMapAsset: mapConfig?.baseMapAsset,
                  markers: [...poiMarkers, ...customPinMarkers],
                  labelMarkers: labelMarkers,
                  bounds: mapBounds,
                  imageBounds: imageBounds,
                  tileBounds: currentGameId == 'gta6' ? configuredRegionBounds : null,
                  instantaneousTileDisplay: currentGameId == 'gta6',
                  tileFilterQuality:
                      currentGameId == 'gta6' ? FilterQuality.medium : null,
                  retainAncestorsOnTileError: currentGameId == 'gta6',
                  initialCenter: mapCenter,
                  initialZoom: calibration.initialZoom,
                  minZoom: calibration.minZoom,
                  maxZoom: calibration.maxZoom,
                  minNativeZoom: calibration.minNativeZoom,
                  maxNativeZoom: calibration.maxNativeZoom,
                  onPositionChanged: (camera, _) {
                    _syncZoomState(currentGameId, camera.zoom, calibration);
                  },
                  onTap: (_, latLng) {
                    if (kDebugMode) {
                      final coords = mapToInGameCoordsForGame(latLng, calibration);
                      debugPrint(
                        '[MapTap][$currentGameId] gameX=${coords.gameX.toStringAsFixed(1)}, gameY=${coords.gameY.toStringAsFixed(1)}',
                      );
                    }
                    _cancelShake();
                    if (ref.read(selectedPoiProvider) != null) {
                      ref.read(selectedPoiProvider.notifier).state = null;
                    }
                    if (ref.read(highlightedPoiProvider) != null) {
                      ref.read(highlightedPoiProvider.notifier).state = null;
                    }
                  },
                ),

              // Top Controls Header: Filters & Telemetry Summary
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          // Completion Telemetry Pill
                          ActionChip(
                            avatar: const Icon(Icons.check_circle_outline, size: 18),
                            label: Text(
                              '${completionSummary.collectedCount}/${completionSummary.totalCount} Found (${(completionSummary.percentage * 100).toInt()}%)',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                            onPressed: () {
                              _cancelShake();
                              _showCompletionSummarySheet(
                                  context, ref, completionSummary);
                            },
                          ),
                          const SizedBox(width: 8),

                          // Quick Toggle: Hide / Show Found
                          FilterChip(
                            avatar: Icon(
                              hideCollected ? Icons.visibility_off : Icons.visibility,
                              size: 16,
                            ),
                            label: const Text('Hide Found'),
                            selected: hideCollected,
                            onSelected: (val) {
                              ref.read(hideCollectedPinsProvider.notifier).state = val;
                            },
                          ),
                          const SizedBox(width: 8),

                          if (manifest != null &&
                              manifest.id != 'gtav' &&
                              manifest.poiCategories.isNotEmpty) ...[
                            _buildFilterChip(
                              ref,
                              filterState,
                              'All',
                              manifest.poiCategories.map((c) => c.id).toList(),
                            ),
                            for (final cat in manifest.poiCategories) ...[
                              const SizedBox(width: 8),
                              _buildFilterChip(
                                ref,
                                filterState,
                                cat.label.split(' & ').first,
                                [cat.id],
                              ),
                            ],
                          ] else ...[
                            _buildFilterChip(
                                ref,
                                filterState,
                                'All',
                                const ['collectibles', 'stunts', 'services', 'secrets_world']),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                                ref, filterState, 'Collectibles', const ['collectibles']),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                                ref, filterState, 'Stunts', const ['stunts']),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                                ref, filterState, 'Services', const ['services']),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                                ref, filterState, 'Secrets & World', const ['secrets_world']),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom-Left Floating Controls: Recenter, 3D, Zoom In/Out & Day/Night or Layer Switcher
              Positioned(
                bottom: 16,
                left: 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isMapLibreEngine) ...[
                      if (show3dCompass) ...[
                        FloatingActionButton.small(
                          key: const Key('map_compass_reset_button'),
                          heroTag: 'map_compass_reset',
                          backgroundColor:
                              Theme.of(context).colorScheme.surface,
                          foregroundColor:
                              Theme.of(context).colorScheme.primary,
                          tooltip: 'Reset North',
                          onPressed: () {
                            _cancelShake();
                            final controller =
                                _vectorControllers[currentGameId];
                            if (controller != null) {
                              unawaited(controller.resetNorth());
                            }
                          },
                          child: Transform.rotate(
                            angle: -currentVectorBearing * math.pi / 180.0,
                            child: const Icon(Icons.navigation, size: 18),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      FloatingActionButton.small(
                        key: const Key('map_recenter_button'),
                        heroTag: 'map_recenter',
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        foregroundColor: Theme.of(context).colorScheme.primary,
                        tooltip: 'Recenter Map',
                        onPressed: () {
                          _cancelShake();
                          final controller = _vectorControllers[currentGameId];
                          if (controller != null) {
                            unawaited(controller.recenter(is3d: is3dMode));
                          }
                        },
                        child: const Icon(Icons.my_location),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton.small(
                        key: const Key('map_3d_toggle_button'),
                        heroTag: 'map_3d_toggle',
                        backgroundColor: is3dMode
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.surface,
                        foregroundColor: is3dMode
                            ? Theme.of(context).colorScheme.onPrimary
                            : Theme.of(context).colorScheme.primary,
                        tooltip: is3dMode
                            ? 'Switch to 2D View'
                            : 'Switch to 3D View',
                        onPressed: () {
                          _cancelShake();
                          ref.read(map3dModeProvider.notifier).state =
                              !is3dMode;
                        },
                        child: Text(
                          is3dMode ? '2D' : '3D',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    FloatingActionButton.small(
                      key: const Key('map_zoom_in_button'),
                      heroTag: 'map_zoom_in',
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      foregroundColor: atMaxZoom
                          ? Theme.of(context).disabledColor
                          : Theme.of(context).colorScheme.primary,
                      tooltip: 'Zoom In',
                      onPressed: atMaxZoom
                          ? null
                          : () => _zoomBy(1.0, calibration, currentGameId),
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      key: const Key('map_zoom_out_button'),
                      heroTag: 'map_zoom_out',
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      foregroundColor: atMinZoom
                          ? Theme.of(context).disabledColor
                          : Theme.of(context).colorScheme.primary,
                      tooltip: 'Zoom Out',
                      onPressed: atMinZoom
                          ? null
                          : () => _zoomBy(-1.0, calibration, currentGameId),
                      child: const Icon(Icons.remove),
                    ),
                    const SizedBox(height: 12),
                    if (isMapLibreEngine)
                      FloatingActionButton.small(
                        key: const Key('map_day_night_toggle_button'),
                        heroTag: 'map_day_night_toggle',
                        backgroundColor: vectorTheme == Gta6MapTheme.night
                            ? const Color(0xFF2E356B)
                            : Theme.of(context).colorScheme.surface,
                        foregroundColor: vectorTheme == Gta6MapTheme.night
                            ? const Color(0xFF93C5FD)
                            : Theme.of(context).colorScheme.primary,
                        tooltip: vectorTheme == Gta6MapTheme.night
                            ? 'Switch to Day Mode'
                            : 'Switch to Night Mode',
                        onPressed: () {
                          _cancelShake();
                          ref.read(activeMapLayerIdProvider.notifier).state =
                              vectorTheme == Gta6MapTheme.night
                                  ? 'day'
                                  : 'night';
                        },
                        child: Icon(
                          vectorTheme == Gta6MapTheme.night
                              ? Icons.light_mode
                              : Icons.dark_mode,
                        ),
                      )
                    else
                      FloatingActionButton.small(
                        heroTag: 'map_layer_switcher',
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        foregroundColor: Theme.of(context).colorScheme.primary,
                        tooltip: 'Switch Map Layer',
                        child: Icon(activeLayerIcon),
                        onPressed: () {
                          _cancelShake();
                          _showLayerSwitcherSheet(context, ref);
                        },
                      ),
                  ],
                ),
              ),

              // Empty-Filter Helper State
              if (filterState.enabledSubcategories.isEmpty)
                Positioned(
                  bottom: 16,
                  left: 72,
                  right: 84,
                  child: Center(
                    child: Card(
                      key: const Key('empty_filter_helper_card'),
                      color: const Color(0xFF2A2831).withValues(alpha: 0.95),
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.visibility_off_outlined,
                              size: 16,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'All pins hidden — select a category above or tap Filters',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              key: const Key('reset_default_filters_button'),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFD0BCFF),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                ref
                                    .read(mapFilterProvider.notifier)
                                    .resetToDefaults();
                              },
                            child: const Text('Reset Defaults'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('Error: $error')),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Filter FAB (existing)
          FloatingActionButton(
            key: const Key('map_category_filter'),
            heroTag: 'map_category_filter',
            child: const Icon(Icons.filter_list),
            onPressed: () {
              _cancelShake();
              _showFilterSheet(context, ref);
            },
          ),
          const SizedBox(height: 12),
          // Add Custom Pin FAB
          FloatingActionButton(
            key: const Key('map_add_custom_pin_fab'),
            heroTag: 'map_add_custom_pin_fab',
            child: const Icon(Icons.add_location),
            onPressed: () {
              _showAddCustomPinDialog(context, ref);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(
      WidgetRef ref, MapFilterState filterState, String label, List<String> categories) {
    final notifier = ref.read(mapFilterProvider.notifier);
    final bool isSelected;
    if (label == 'All') {
      isSelected = categories.every((cat) => notifier.isCategoryFullyEnabled(cat));
    } else {
      isSelected = notifier.isCategoryFullyEnabled(categories.first);
    }

    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (bool selected) {
        if (label == 'All') {
          if (selected) {
            notifier.enableAll();
          } else {
            notifier.disableAll();
          }
        } else {
          notifier.toggleCategoryGroup(categories.first);
        }
      },
    );
  }

  void _showLayerSwitcherSheet(BuildContext context, WidgetRef ref) {
    _dismissActiveSnackBar(context);
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, child) {
            final manifest = ref.watch(activeGameManifestProvider);
            final mapConfig = manifest?.mapConfig;
            final activeLayerConfig = ref.watch(activeMapLayerConfigProvider);
            final activeLayer = ref.watch(activeMapLayerProvider);

            if (mapConfig != null && mapConfig.layers.isNotEmpty) {
              final selectedId =
                  activeLayerConfig?.id ?? mapConfig.defaultLayerId;
              return Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Map Style',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    ...mapConfig.layers.map((layer) {
                      final isSelected = layer.id == selectedId;
                      return ListTile(
                        leading: Icon(
                          IconRegistry.resolve(layer.iconKey),
                          color: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        title: Text(
                          layer.displayName,
                          style: TextStyle(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        trailing: isSelected
                            ? Icon(Icons.check,
                                color: Theme.of(context).colorScheme.primary)
                            : null,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        selected: isSelected,
                        onTap: () {
                          ref.read(activeMapLayerIdProvider.notifier).state =
                              layer.id;
                          for (final legacy in MapLayerType.values) {
                            if (legacy.name == layer.id) {
                              ref.read(activeMapLayerProvider.notifier).state =
                                  legacy;
                              break;
                            }
                          }
                          Navigator.pop(ctx);
                        },
                      );
                    }),
                  ],
                ),
              );
            }

            return Container(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Map Style', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  ...MapLayerType.values.map((layer) {
                    final isSelected = layer == activeLayer;
                    return ListTile(
                      leading: Icon(layer.icon,
                          color: isSelected ? Theme.of(context).colorScheme.primary : null),
                      title: Text(layer.displayName,
                          style: TextStyle(
                              fontWeight:
                                  isSelected ? FontWeight.bold : FontWeight.normal)),
                      trailing: isSelected
                          ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                          : null,
                      shape:
                          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      selected: isSelected,
                      onTap: () {
                        ref.read(activeMapLayerProvider.notifier).state = layer;
                        Navigator.pop(ctx);
                      },
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showCompletionSummarySheet(
      BuildContext context, WidgetRef ref, MapCompletionSummary summary) {
    _dismissActiveSnackBar(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, child) {
            final hideCollected = ref.watch(hideCollectedPinsProvider);

            return DraggableScrollableSheet(
              initialChildSize: 0.7,
              maxChildSize: 0.9,
              minChildSize: 0.4,
              expand: false,
              builder: (context, scrollController) {
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(24),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Progress & Checklist',
                            style: Theme.of(context).textTheme.titleLarge),
                        Text(
                          '${(summary.percentage * 100).toInt()}%',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: summary.percentage,
                      minHeight: 10,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${summary.collectedCount} of ${summary.totalCount} items collected',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Divider(height: 32),
                    ...summary.categoryStats.map((cat) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(cat.displayName,
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                                Text(
                                    '${cat.collectedCount}/${cat.totalCount} (${(cat.percentage * 100).toInt()}%)'),
                              ],
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(
                              value: cat.percentage,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            if (cat.subcategoryStats.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              ...cat.subcategoryStats.map((subcat) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 3, horizontal: 8),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        subcat.displayName,
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                      Text(
                                        subcat.isCollectable
                                            ? '${subcat.collectedCount}/${subcat.totalCount} (${subcat.remainingCount} left)'
                                            : '${subcat.totalCount} POIs',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      title: const Text('Hide Collected Pins from Map'),
                      value: hideCollected,
                      contentPadding: EdgeInsets.zero,
                      onChanged: (val) {
                        ref.read(hideCollectedPinsProvider.notifier).state = val;
                      },
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  IconData _getCategoryIcon(String category, {GameManifest? manifest}) {
    final fromManifest = manifest?.findPoiCategory(category);
    if (fromManifest != null) {
      return IconRegistry.resolve(fromManifest.iconKey);
    }
    switch (category) {
      case 'collectibles':
        return Icons.rocket_launch;
      case 'stunts':
        return Icons.sports_motorsports;
      case 'services':
        return Icons.apartment;
      case 'secrets_world':
        return Icons.auto_awesome;
      default:
        return Icons.category;
    }
  }

  void _showFilterSheet(BuildContext context, WidgetRef ref) {
    _dismissActiveSnackBar(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, child) {
            final manifest = ref.watch(activeGameManifestProvider);
            final filterState = ref.watch(mapFilterProvider);
            final filterNotifier = ref.read(mapFilterProvider.notifier);
            final hideCollected = ref.watch(hideCollectedPinsProvider);
            final completionSummary = ref.watch(mapCompletionSummaryProvider);

            final canonicalGroups =
                (manifest != null && manifest.poiCategories.isNotEmpty)
                    ? manifest.poiCategories.map((c) => c.id).toList()
                    : const [
                        'collectibles',
                        'stunts',
                        'services',
                        'secrets_world',
                      ];

            return DraggableScrollableSheet(
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              expand: false,
              builder: (context, scrollController) {
                return Container(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          children: [
                            // Header with Title and Close
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Map Filters & Progress',
                                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () => Navigator.pop(ctx),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Quick Actions: Select All, Clear All
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.select_all, size: 16),
                                  label: const Text('Select All'),
                                  onPressed: () {
                                    filterNotifier.enableAll();
                                  },
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.deselect, size: 16),
                                  label: const Text('Clear All'),
                                  onPressed: () {
                                    filterNotifier.disableAll();
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),

                            // Global Hide Collected Switch
                            SwitchListTile(
                              title: const Text('Hide Collected Pins'),
                              subtitle: const Text('Dim or hide completed collectibles'),
                              value: hideCollected,
                              contentPadding: EdgeInsets.zero,
                              onChanged: (val) {
                                ref.read(hideCollectedPinsProvider.notifier).state = val;
                              },
                            ),
                            const Divider(height: 20),

                            // Custom Pins Switch
                            SwitchListTile(
                              key: const Key('filter_custom_pins_switch'),
                              title: const Text('Custom Pins'),
                              subtitle: const Text('Show your personal annotations'),
                              value: ref.watch(showCustomPinsProvider),
                              contentPadding: EdgeInsets.zero,
                              onChanged: (val) {
                                ref.read(showCustomPinsProvider.notifier).state = val;
                              },
                            ),
                            const Divider(height: 20),

                            // Collapsible accordion groups (ExpansionTile) for active game categories
                            ...canonicalGroups.map((catKey) {
                              final catStats = completionSummary.categoryStats.firstWhere(
                                (c) => c.category == catKey,
                                orElse: () => CategoryCompletionStats(
                                  category: catKey,
                                  displayName: getCategoryDisplayName(
                                    catKey,
                                    manifest: manifest,
                                  ),
                                  totalCount: 0,
                                  collectedCount: 0,
                                  subcategoryStats: [],
                                ),
                              );

                              final isFullyEnabled = filterNotifier.isCategoryFullyEnabled(catKey);
                              final isPartiallyEnabled = filterNotifier.isCategoryPartiallyEnabled(catKey);

                              final manifestSubs =
                                  manifest?.findPoiCategory(catKey)?.subcategories;
                              // Use existing subcategory stats if available, or fallback to manifest/schema definitions
                              final subcategories = catStats.subcategoryStats.isNotEmpty
                                  ? catStats.subcategoryStats
                                  : (manifestSubs != null && manifestSubs.isNotEmpty
                                      ? manifestSubs.map((sub) {
                                          return SubcategoryCompletionStats(
                                            subCategory: sub.id,
                                            displayName: sub.filterLabel,
                                            totalCount: 0,
                                            collectedCount: 0,
                                            isCollectable: sub.isCollectable,
                                          );
                                        }).toList()
                                      : MapFilterState.getSubcategoriesForCategory(catKey).map((subKey) {
                                          return SubcategoryCompletionStats(
                                            subCategory: subKey,
                                            displayName: getSubcategoryDisplayName(
                                              subKey,
                                              manifest: manifest,
                                            ),
                                            totalCount: 0,
                                            collectedCount: 0,
                                            isCollectable: true,
                                          );
                                        }).toList());

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: Theme.of(context).dividerColor.withValues(alpha: 0.3),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: ExpansionTile(
                                  key: PageStorageKey<String>('group_$catKey'),
                                  initiallyExpanded: true,
                                  leading: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary
                                          .withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      _getCategoryIcon(catKey, manifest: manifest),
                                      color: Theme.of(context).colorScheme.primary,
                                      size: 22,
                                    ),
                                  ),
                                  title: Text(
                                    catStats.displayName,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              catStats.totalCount > 0
                                                  ? '${catStats.collectedCount}/${catStats.totalCount} completed'
                                                  : '${subcategories.length} subcategories',
                                              style: Theme.of(context).textTheme.bodySmall,
                                            ),
                                            if (catStats.totalCount > 0)
                                              Text(
                                                '${(catStats.percentage * 100).toInt()}%',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(fontWeight: FontWeight.w600),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        LinearProgressIndicator(
                                          value: catStats.percentage,
                                          minHeight: 4,
                                          borderRadius: BorderRadius.circular(2),
                                        ),
                                      ],
                                    ),
                                  ),
                                  trailing: Tooltip(
                                    message: isFullyEnabled
                                        ? 'Disable all in ${catStats.displayName}'
                                        : 'Enable all in ${catStats.displayName}',
                                    child: Switch(
                                      value: isFullyEnabled || isPartiallyEnabled,
                                      onChanged: (val) {
                                        filterNotifier.toggleCategoryGroup(catKey);
                                      },
                                    ),
                                  ),
                                  children: subcategories.map((subcat) {
                                    final style = getPoiStyleForSubcategory(
                                      subcat.subCategory,
                                      manifest: manifest,
                                    );
                                    final isEnabled =
                                        filterState.isSubcategoryEnabled(subcat.subCategory);

                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 8),
                                      decoration: BoxDecoration(
                                        border: Border(
                                          top: BorderSide(
                                            color: Theme.of(context)
                                                .dividerColor
                                                .withValues(alpha: 0.15),
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(6),
                                                decoration: BoxDecoration(
                                                  color: style.color.withValues(alpha: 0.15),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Icon(style.icon,
                                                    color: style.color, size: 18),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      subcat.displayName,
                                                      style: const TextStyle(
                                                          fontWeight: FontWeight.w600,
                                                          fontSize: 14),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      subcat.isCollectable
                                                          ? '${subcat.collectedCount}/${subcat.totalCount} collected (${subcat.remainingCount} left)'
                                                          : '${subcat.totalCount} locations available',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Switch(
                                                value: isEnabled,
                                                onChanged: (val) {
                                                  filterNotifier
                                                      .toggleSubcategory(subcat.subCategory);
                                                },
                                              ),
                                            ],
                                          ),
                                          if (subcat.isCollectable && subcat.totalCount > 0) ...[
                                            const SizedBox(height: 6),
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(2),
                                              child: LinearProgressIndicator(
                                                value: subcat.percentage,
                                                minHeight: 4,
                                                backgroundColor: Theme.of(context)
                                                    .colorScheme
                                                    .surfaceContainerHighest,
                                                valueColor: AlwaysStoppedAnimation<Color>(
                                                    style.color),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Done'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showPoiDetails(BuildContext context, WidgetRef ref, MapPointOfInterest poi) {
    final hostContext = mounted ? this.context : context;
    final hostRef = this.ref;
    _dismissActiveSnackBar(hostContext);
    if (hostRef.read(selectedPoiProvider)?.id != poi.id) {
      hostRef.read(selectedPoiProvider.notifier).state = poi;
    }

    showModalBottomSheet(
      context: hostContext,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, child) {
            final manifest = ref.watch(activeGameManifestProvider);
            final calibration =
                manifest?.mapConfig?.calibration ?? kGtavMapCalibration;
            final isCollected =
                ref.watch(collectionTrackerProvider).contains(poi.id);

            // Attempt to find a matching WikiItem
            final wikiItemsAsync = ref.watch(wikiItemsProvider);
            final allWikiItems = wikiItemsAsync.valueOrNull ?? [];

            final matchingWiki = allWikiItems.cast<WikiItem?>().firstWhere(
              (wiki) =>
                  wiki != null &&
                  (wiki.title.trim().toLowerCase() == poi.name.trim().toLowerCase() ||
                      wiki.id.trim().toLowerCase() == poi.id.trim().toLowerCase()),
              orElse: () => null,
            );

            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: getPoiStyle(poi, manifest: manifest)
                              .color
                              .withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          getPoiStyle(poi, manifest: manifest).icon,
                          color: getPoiStyle(poi, manifest: manifest).color,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(poi.name,
                                style: Theme.of(context).textTheme.headlineSmall),
                            Text(
                              '${getCategoryDisplayName(poi.category, manifest: manifest)} • ${getSubcategoryDisplayName(poi.subCategory, manifest: manifest)}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Coordinates: ${poi.gameX}, ${poi.gameY}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  Text(poi.description),

                  // Stunt Jump Specifications: Prominently displayed
                  if (poi.subCategory == 'stunt_jumps' ||
                      poi.takeoffDirection != null ||
                      poi.landingZone != null ||
                      poi.vehicleRecommendation != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: Colors.deepOrange.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.sports_motorsports,
                                  color: Colors.deepOrange, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'Stunt Jump Specifications',
                                style:
                                    Theme.of(context).textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.deepOrange,
                                        ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (poi.takeoffDirection != null &&
                              poi.takeoffDirection!.isNotEmpty)
                            _buildSpecRow(context, Icons.north_east,
                                'Takeoff Direction', poi.takeoffDirection!),
                          if (poi.landingZone != null && poi.landingZone!.isNotEmpty)
                            _buildSpecRow(context, Icons.flag_outlined,
                                'Landing Zone', poi.landingZone!),
                          if (poi.vehicleRecommendation != null &&
                              poi.vehicleRecommendation!.isNotEmpty)
                            _buildSpecRow(
                                context,
                                Icons.directions_car_outlined,
                                'Recommended Vehicle',
                                poi.vehicleRecommendation!),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  if (poi.isCollectable)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: Icon(isCollected ? Icons.undo : Icons.check),
                        label: Text(isCollected
                            ? 'Mark as Uncollected'
                            : 'Mark as Collected'),
                        onPressed: () {
                          ref
                              .read(collectionTrackerProvider.notifier)
                              .toggleCollection(poi.id);
                          Navigator.pop(ctx);
                        },
                      ),
                    ),

                  // Route Sequencer: Find Next Closest Uncollected POI
                  if (poi.isCollectable) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.near_me),
                        label: const Text('Find Next Closest'),
                        onPressed: () {
                          final allPois = ref.read(mapPoiProvider).valueOrNull ?? [];
                          final collected = ref.read(collectionTrackerProvider);

                          // Prefer uncollected POIs in the same category first
                          final sameCategory = allPois.where(
                            (p) =>
                                p.isCollectable &&
                                !collected.contains(p.id) &&
                                p.id != poi.id &&
                                p.category == poi.category,
                          );
                          final candidates = sameCategory.isNotEmpty
                              ? sameCategory
                              : allPois.where((p) =>
                                  p.isCollectable &&
                                  !collected.contains(p.id) &&
                                  p.id != poi.id);

                          final nearest = findNearestPoi(poi, candidates);
                          Navigator.pop(ctx);

                          if (nearest != null) {
                            final dist = distanceBetweenInGameCoords(
                              poi.gameX,
                              poi.gameY,
                              nearest.gameX,
                              nearest.gameY,
                            );
                            hostRef
                                .read(mapFilterProvider.notifier)
                                .enableSubcategory(nearest.subCategory);
                            hostRef.read(selectedPoiProvider.notifier).state = nearest;
                            hostRef.read(highlightedPoiProvider.notifier).state = nearest;
                            final activeGameId =
                                hostRef.read(currentGameIdProvider);
                            final activeMapConfig = hostRef
                                .read(activeGameManifestProvider)
                                ?.mapConfig;
                            _moveCameraToGamePoint(
                              gameX: nearest.gameX,
                              gameY: nearest.gameY,
                              zoom: 4.5,
                              calibration: calibration,
                              mapConfig: activeMapConfig,
                              gameId: activeGameId,
                            );
                            _triggerMarkerShake(
                              nearest.id,
                              openCardOnComplete: false,
                              preserveHighlight: true,
                            );

                            final messenger = ScaffoldMessenger.of(hostContext);
                            messenger.hideCurrentSnackBar();
                            messenger.showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                backgroundColor: const Color(0xFF2A2831),
                                content: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: getPoiStyle(nearest).color.withValues(alpha: 0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        getPoiStyle(nearest).icon,
                                        color: getPoiStyle(nearest).color,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            nearest.name,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            'Targeted closest (~${dist.toInt()}m away)',
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.8),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                duration: const Duration(seconds: 4),
                                action: SnackBarAction(
                                  label: 'View',
                                  textColor: const Color(0xFFD0BCFF),
                                  onPressed: () {
                                    _cancelShake();
                                    messenger.hideCurrentSnackBar();
                                    if (mounted) {
                                      hostRef.read(selectedPoiProvider.notifier).state =
                                          nearest;
                                      _moveCameraToGamePoint(
                                        gameX: nearest.gameX,
                                        gameY: nearest.gameY,
                                        zoom: 4.5,
                                        calibration: calibration,
                                        mapConfig: activeMapConfig,
                                        gameId: activeGameId,
                                      );
                                      _showPoiDetails(hostContext, hostRef, nearest);
                                    }
                                  },
                                ),
                              ),
                            );
                          } else {
                            final messenger = ScaffoldMessenger.of(hostContext);
                            messenger.hideCurrentSnackBar();
                            messenger.showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                backgroundColor: const Color(0xFF2A2831),
                                content: const Row(
                                  children: [
                                    Icon(Icons.check_circle_outline, color: Colors.green, size: 20),
                                    SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'All collectables in this category are completed!',
                                        style: TextStyle(color: Colors.white, fontSize: 13),
                                      ),
                                    ),
                                  ],
                                ),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                  if (matchingWiki != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.library_books),
                        label: const Text('Wiki / Lore'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          hostContext.push('/wiki/detail', extra: matchingWiki);
                        },
                      ),
                    ),
                  ],

                  // Personal Notes Section
                  const SizedBox(height: 20),
                  Container(
                    key: const Key('poi_personal_note_section'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)),
                    ),
                    child: _PoiNoteWidget(
                      poiId: poi.id,
                      ref: hostRef,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSpecRow(
      BuildContext context, IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: Theme.of(context).textTheme.bodySmall,
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: value),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- Custom Pin UI helpers ----

  Widget _buildCustomPinMarker(CustomPin pin, {double iconSize = 22.0}) {
    final color = IconRegistry.parseHexColor(pin.colorHex);
    final icon = IconRegistry.resolve(pin.iconKey);
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.6),
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Center(
        child: Icon(
          icon,
          color: Colors.white,
          size: iconSize,
        ),
      ),
    );
  }

  void _showStackedPoisPickerSheet(
    BuildContext context,
    WidgetRef ref,
    List<MapPointOfInterest> stackedPois,
  ) {
    final hostContext = mounted ? this.context : context;
    final hostRef = this.ref;
    _dismissActiveSnackBar(hostContext);

    showModalBottomSheet(
      context: hostContext,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, child) {
            final manifest = ref.watch(activeGameManifestProvider);
            final collectedIds = ref.watch(collectionTrackerProvider);
            return SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.55,
                ),
                child: Column(
                  key: const Key('stacked_pois_picker_sheet'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${stackedPois.length} Locations Here',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: stackedPois.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final poi = stackedPois[index];
                          final style = getPoiStyle(poi, manifest: manifest);
                          final isCollected = collectedIds.contains(poi.id);
                          return ListTile(
                            key: Key('stacked_poi_option_${poi.id}'),
                            leading: CircleAvatar(
                              backgroundColor:
                                  style.color.withValues(alpha: isCollected ? 0.35 : 0.9),
                              child: Icon(
                                style.icon,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            title: Text(
                              poi.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                decoration: isCollected
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            subtitle: Text(
                              poi.region != null && poi.region!.isNotEmpty
                                  ? '${style.label} • ${poi.region}'
                                  : style.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: isCollected
                                ? const Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                    size: 20,
                                  )
                                : const Icon(Icons.chevron_right),
                            onTap: () {
                              Navigator.pop(ctx);
                              hostRef.read(selectedPoiProvider.notifier).state =
                                  poi;
                              if (hostRef.read(highlightedPoiProvider)?.id !=
                                  poi.id) {
                                hostRef
                                    .read(highlightedPoiProvider.notifier)
                                    .state = null;
                              }
                              _showPoiDetails(hostContext, hostRef, poi);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showAddCustomPinDialog(
    BuildContext context,
    WidgetRef ref, {
    double? initialGameX,
    double? initialGameY,
  }) {
    final pinNotifier = ref.read(customPinsProvider.notifier);

    final titleCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String selectedColorHex = '#FF448AFF';
    String selectedIconKey = 'location_on';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Custom Pin'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Title *',
                        hintText: 'e.g. My secret stash',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Note',
                        hintText: 'Optional description',
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 16),
                    const Text('Color'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final hex in _kPinColors)
                          _buildColorOption(
                            hex,
                            selectedColorHex,
                            (h) => setDialogState(() => selectedColorHex = h),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Icon'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final key in IconRegistry.customPinIconKeys)
                          _buildIconOption(
                            key,
                            selectedIconKey,
                            (k) => setDialogState(() => selectedIconKey = k),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: const Key('add_pin_save_button'),
                  onPressed: () async {
                    final title = titleCtrl.text.trim();
                    if (title.isEmpty) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('Title is required')),
                      );
                      return;
                    }
                    final manifest = ref.read(activeGameManifestProvider);
                    final gameId = ref.read(currentGameIdProvider);
                    final mapConfig = manifest?.mapConfig;
                    final calibration =
                        mapConfig?.calibration ?? kGtavMapCalibration;
                    double dropX = initialGameX ??
                        mapConfig?.vectorInitialCenterX ??
                        (calibration.leftX + calibration.worldWidth / 2);
                    double dropY = initialGameY ??
                        mapConfig?.vectorInitialCenterY ??
                        (calibration.topY - calibration.worldHeight / 2);
                    if (initialGameX == null || initialGameY == null) {
                      if (ref.read(effectiveMapEngineProvider) ==
                          MapEngine.mapLibre) {
                        final vecCam = _vectorControllers[gameId]?.currentCamera;
                        if (vecCam != null) {
                          dropX = vecCam.gameX;
                          dropY = vecCam.gameY;
                        }
                      } else {
                        try {
                          final center = _mapController.camera.center;
                          final gameCoords = mapToInGameCoordsForGame(
                            center,
                            calibration,
                            clampToWorld: true,
                          );
                          dropX = gameCoords.gameX;
                          dropY = gameCoords.gameY;
                        } catch (_) {
                          // MapController not yet attached; use calibrated world center
                        }
                      }
                    }
                    await pinNotifier.addPin(CustomPin(
                      id: CustomPin.generateId(),
                      title: title,
                      note: noteCtrl.text.trim(),
                      iconKey: selectedIconKey,
                      colorHex: selectedColorHex,
                      gameX: dropX,
                      gameY: dropY,
                    ));
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static const _kPinColors = [
    '#FF448AFF', // blue
    '#FF44FF8A', // green
    '#FF8A44FF', // purple
    '#FFFF8A44', // orange
    '#FFFF4444', // red
    '#FF44FF8A', // teal
  ];

  Widget _buildColorOption(String hex, String selectedHex, void Function(String) onTap) {
    final color = IconRegistry.parseHexColor(hex);
    return SizedBox(
      width: 40,
      height: 40,
      child: GestureDetector(
        onTap: () => onTap(hex),
        child: Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selectedHex == hex ? Colors.white : Colors.transparent,
              width: 3,
            ),
            boxShadow: selectedHex == hex
                ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8)]
                : null,
          ),
        ),
      ),
    );
  }

  Widget _buildIconOption(String key, String selectedKey, void Function(String) onTap) {
    final icon = IconRegistry.resolve(key);
    return SizedBox(
      width: 48,
      height: 48,
      child: GestureDetector(
        onTap: () => onTap(key),
        child: Icon(
          icon,
          color: selectedKey == key
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurface,
          size: 24,
        ),
      ),
    );
  }

  void _showCustomPinDetails(
      BuildContext context, WidgetRef ref, CustomPin pin) {
    final pinNotifier = ref.read(customPinsProvider.notifier);
    final color = IconRegistry.parseHexColor(pin.colorHex);
    final icon = IconRegistry.resolve(pin.iconKey);
    _dismissActiveSnackBar(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      color: color,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pin.title,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(
                          'Custom Pin',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Coordinates: ${pin.gameX.toStringAsFixed(1)}, ${pin.gameY.toStringAsFixed(1)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (pin.note?.isNotEmpty ?? false) ...[
                const SizedBox(height: 12),
                Text(pin.note!),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit),
                  label: const Text('Edit Pin'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showEditCustomPinDialog(context, ref, pin);
                  },
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  icon: const Icon(Icons.delete),
                  label: const Text('Delete Pin'),
                  onPressed: () async {
                    await pinNotifier.deletePin(pin.id);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEditCustomPinDialog(
      BuildContext context, WidgetRef ref, CustomPin existingPin) {
    final pinNotifier = ref.read(customPinsProvider.notifier);
    final titleCtrl = TextEditingController(text: existingPin.title);
    final noteCtrl = TextEditingController(text: existingPin.note ?? '');
    String selectedColorHex = existingPin.colorHex;
    String selectedIconKey = existingPin.iconKey;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Custom Pin'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Title *',
                        hintText: 'e.g. My secret stash',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Note',
                        hintText: 'Optional description',
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 16),
                    const Text('Color'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final hex in _kPinColors)
                          _buildColorOption(
                            hex,
                            selectedColorHex,
                            (h) => setDialogState(() => selectedColorHex = h),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Icon'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final key in IconRegistry.customPinIconKeys)
                          _buildIconOption(
                            key,
                            selectedIconKey,
                            (k) => setDialogState(() => selectedIconKey = k),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final title = titleCtrl.text.trim();
                    if (title.isEmpty) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('Title is required')),
                      );
                      return;
                    }
                    await pinNotifier.updatePin(existingPin.copyWith(
                      title: title,
                      note: noteCtrl.text.trim(),
                      iconKey: selectedIconKey,
                      colorHex: selectedColorHex,
                    ));
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _MapRegionLabelText extends StatelessWidget {
  final MapRegionLabel label;

  const _MapRegionLabelText({
    super.key,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final isRegion = label.tier == MapLabelTier.region;
    final displayText = isRegion ? label.name.toUpperCase() : label.name;
    final fontSize = isRegion ? 12.0 : 11.5;
    final letterSpacing = isRegion ? 1.3 : 0.4;
    final fontWeight = isRegion ? FontWeight.w800 : FontWeight.w700;
    final strokeWidth = isRegion ? 3.2 : 2.8;

    final strokeStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: 1.1,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xD90A141E),
    );

    final fillStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: 1.1,
      color: isRegion ? Colors.white : const Color(0xFFF4F8FB),
      shadows: const [
        Shadow(
          color: Color(0x99000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
    );

    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            displayText,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.visible,
            style: strokeStyle,
          ),
          Text(
            displayText,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.visible,
            style: fillStyle,
          ),
        ],
      ),
    );
  }
}

class _ShakingMarkerIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final Animation<double> animation;

  const _ShakingMarkerIcon({
    super.key,
    required this.icon,
    required this.color,
    required this.size,
    required this.animation,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final progress = animation.value;
        // ~5 full oscillation cycles over ~1000ms duration
        final double wobble = math.sin(progress * 10 * math.pi);
        // Slightly damp over time so it rests cleanly at completion
        final double damping = (1.0 - progress * 0.4);
        final double dx = wobble * 6.0 * damping;
        final double rotation = wobble * 0.18 * damping;

        return Transform(
          transform: Matrix4.translationValues(dx, 0.0, 0.0)..rotateZ(rotation),
          alignment: Alignment.center,
          child: child,
        );
      },
      child: Icon(
        icon,
        color: color,
        size: size,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Personal Note editing widget for POI detail bottom sheet
// ---------------------------------------------------------------------------

/// Stateless wrapper that embeds a small stateful text controller so the note
/// text survives rebuilds triggered by the Riverpod provider updating.
class _PoiNoteWidget extends StatelessWidget {
  final String poiId;
  final WidgetRef ref;

  const _PoiNoteWidget({required this.poiId, required this.ref});

  @override
  Widget build(BuildContext context) {
    return _PoiNoteStateful(poiId: poiId, ref: ref);
  }
}

class _PoiNoteStateful extends ConsumerStatefulWidget {
  final String poiId;
  final WidgetRef ref;

  const _PoiNoteStateful({required this.poiId, required this.ref});

  @override
  ConsumerState<_PoiNoteStateful> createState() => _PoiNoteStatefulState();
}

class _PoiNoteStatefulState extends ConsumerState<_PoiNoteStateful> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.ref.read(personalNoteProvider(widget.poiId)) ?? '',
    );
  }

  @override
  void didUpdateWidget(covariant _PoiNoteStateful oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only update if the POI changed — don't overwrite user typing.
    if (oldWidget.poiId != widget.poiId) {
      _controller.text = widget.ref.read(personalNoteProvider(widget.poiId)) ?? '';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final savedNote = ref.watch(personalNoteProvider(widget.poiId));
    final hasNote = savedNote != null && savedNote.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.note_alt_outlined, size: 20),
            const SizedBox(width: 8),
            Text(
              'Personal Note',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('poi_note_text_field'),
          controller: _controller,
          maxLines: null,
          minLines: 1,
          style: Theme.of(context).textTheme.bodyMedium,
          decoration: InputDecoration(
            hintText: 'Add a note for this location...',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const Key('poi_note_save_button'),
                icon: const Icon(Icons.save, size: 18),
                label: const Text('Save'),
                onPressed: () {
                  final text = _controller.text;
                  if (text.trim().isEmpty) {
                    widget.ref.read(personalNoteProvider(widget.poiId).notifier).delete();
                  } else {
                    widget.ref.read(personalNoteProvider(widget.poiId).notifier).save(text);
                  }
                },
              ),
            ),
            if (hasNote) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('poi_note_delete_button'),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Delete'),
                onPressed: () {
                  _controller.clear();
                  widget.ref.read(personalNoteProvider(widget.poiId).notifier).delete();
                },
              ),
            ],
          ],
        ),
      ],
    );
  }
}

