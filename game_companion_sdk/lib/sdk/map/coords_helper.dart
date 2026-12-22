import 'dart:math' as math;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/game_manifest.dart';
import '../models/map_poi.dart';

/// Default GTA V map calibration matching the https://gta5-map.github.io/tiles/
/// CrsSimple grid (43 tiles at zoom 7, 12,250 in-game units per side).
const MapCalibration kGtavMapCalibration = MapCalibration(
  mapSize: 43.0 / 128.0,
  leftX: -5900.0,
  topY: 8300.0,
  worldWidth: 12250.0,
  worldHeight: 12250.0,
  initialZoom: 2.8,
  minZoom: 1.5,
  maxZoom: 7.0,
  maxNativeZoom: 7,
  panMarginFactor: 0.4,
);

/// Size (in CrsSimple map units) of the GTA V map image served by
/// https://gta5-map.github.io/tiles/.
const double kGtaMapSize = 43.0 / 128.0;

bool _hasValidCalibration(MapCalibration cal) {
  return cal.effectiveMapWidth.isFinite &&
      cal.effectiveMapHeight.isFinite &&
      cal.worldWidth.isFinite &&
      cal.worldHeight.isFinite &&
      cal.leftX.isFinite &&
      cal.topY.isFinite &&
      cal.effectiveMapWidth > 0 &&
      cal.effectiveMapHeight > 0 &&
      cal.worldWidth > 0 &&
      cal.worldHeight > 0;
}

/// Projects in-game coordinates `(gameX, gameY)` into CrsSimple [LatLng] map
/// coordinates using the provided [calibration].
LatLng inGameToMapCoordsForGame(
  double gameX,
  double gameY,
  MapCalibration calibration,
) {
  if (!gameX.isFinite || !gameY.isFinite || !_hasValidCalibration(calibration)) {
    return const LatLng(0, 0);
  }
  final double mapX = (gameX - calibration.leftX) *
      calibration.effectiveMapWidth /
      calibration.worldWidth;
  // Higher in-game Y is further north, i.e. closer to the top of the image.
  final double mapY = -(calibration.topY - gameY) *
      calibration.effectiveMapHeight /
      calibration.worldHeight;
  return LatLng(mapY, mapX);
}

/// Inverse projection from CrsSimple [LatLng] map coordinates back to in-game
/// `(gameX, gameY)` using the provided [calibration].
({double gameX, double gameY}) mapToInGameCoordsForGame(
  LatLng mapPoint,
  MapCalibration calibration, {
  bool clampToWorld = false,
}) {
  if (!mapPoint.latitude.isFinite ||
      !mapPoint.longitude.isFinite ||
      !_hasValidCalibration(calibration)) {
    return (gameX: calibration.leftX, gameY: calibration.topY);
  }
  double gameX = calibration.leftX +
      (mapPoint.longitude / calibration.effectiveMapWidth) *
          calibration.worldWidth;
  double gameY = calibration.topY +
      (mapPoint.latitude / calibration.effectiveMapHeight) *
          calibration.worldHeight;
  if (clampToWorld) {
    gameX = gameX.clamp(
      calibration.leftX,
      calibration.leftX + calibration.worldWidth,
    );
    gameY = gameY.clamp(
      calibration.topY - calibration.worldHeight,
      calibration.topY,
    );
  }
  return (gameX: gameX, gameY: gameY);
}

/// Bounds of the map image in CrsSimple coordinates for [calibration].
LatLngBounds mapBoundsForCalibration(MapCalibration calibration) {
  final width = calibration.effectiveMapWidth.isFinite &&
          calibration.effectiveMapWidth > 0
      ? calibration.effectiveMapWidth
      : 1.0;
  final height = calibration.effectiveMapHeight.isFinite &&
          calibration.effectiveMapHeight > 0
      ? calibration.effectiveMapHeight
      : width;
  return LatLngBounds(
    const LatLng(0, 0),
    LatLng(-height, width),
  );
}

/// Panning bounds with margin around the map image for [calibration].
LatLngBounds mapPanBoundsForCalibration(MapCalibration calibration) {
  final width = calibration.effectiveMapWidth.isFinite &&
          calibration.effectiveMapWidth > 0
      ? calibration.effectiveMapWidth
      : 1.0;
  final height = calibration.effectiveMapHeight.isFinite &&
          calibration.effectiveMapHeight > 0
      ? calibration.effectiveMapHeight
      : width;
  final margin =
      calibration.panMarginFactor.isFinite && calibration.panMarginFactor >= 0
          ? calibration.panMarginFactor
          : 0.0;
  return LatLngBounds(
    LatLng(height * margin, -width * margin),
    LatLng(-height * (1.0 + margin), width * (1.0 + margin)),
  );
}

/// Centre of the map image in CrsSimple coordinates for [calibration].
LatLng mapCenterForCalibration(MapCalibration calibration) {
  final width = calibration.effectiveMapWidth.isFinite &&
          calibration.effectiveMapWidth > 0
      ? calibration.effectiveMapWidth
      : 1.0;
  final height = calibration.effectiveMapHeight.isFinite &&
          calibration.effectiveMapHeight > 0
      ? calibration.effectiveMapHeight
      : width;
  return LatLng(-height / 2, width / 2);
}

/// Bounds of the GTA V map image in CrsSimple coordinates.
final LatLngBounds kGtaMapBounds =
    mapBoundsForCalibration(kGtavMapCalibration);

/// Panning bounds with generous margin around the GTA V island.
final LatLngBounds kGtaMapPanBounds =
    mapPanBoundsForCalibration(kGtavMapCalibration);

/// Centre of the GTA V map image in CrsSimple coordinates.
const LatLng kGtaMapCenter = LatLng(-kGtaMapSize / 2, kGtaMapSize / 2);

/// Legacy GTA V forward projection delegating to [kGtavMapCalibration].
LatLng inGameToMapCoords(double gameX, double gameY) {
  return inGameToMapCoordsForGame(gameX, gameY, kGtavMapCalibration);
}

/// Calculate standard Euclidean distance between two points in in-game coordinate space.
double distanceBetweenInGameCoords(double x1, double y1, double x2, double y2) {
  final dx = x2 - x1;
  final dy = y2 - y1;
  return math.sqrt(dx * dx + dy * dy);
}

/// Finds the closest [MapPointOfInterest] to [fromPoi] from [candidates].
/// Excludes [fromPoi] itself if present in [candidates].
///
/// When a valid [calibration] is supplied, distances are compared in calibrated
/// map-unit space so anisotropic worlds are handled accurately.
MapPointOfInterest? findNearestPoi(
  MapPointOfInterest fromPoi,
  Iterable<MapPointOfInterest> candidates, {
  MapCalibration? calibration,
}) {
  MapPointOfInterest? nearest;
  double minDistance = double.infinity;
  final useCalibration =
      calibration != null && _hasValidCalibration(calibration);

  for (final candidate in candidates) {
    if (candidate.id == fromPoi.id) continue;
    final double dist;
    if (useCalibration) {
      final dx = (candidate.gameX - fromPoi.gameX) *
          calibration.effectiveMapWidth /
          calibration.worldWidth;
      final dy = (candidate.gameY - fromPoi.gameY) *
          calibration.effectiveMapHeight /
          calibration.worldHeight;
      dist = math.sqrt(dx * dx + dy * dy);
    } else {
      dist = distanceBetweenInGameCoords(
        fromPoi.gameX,
        fromPoi.gameY,
        candidate.gameX,
        candidate.gameY,
      );
    }
    if (dist < minDistance) {
      minDistance = dist;
      nearest = candidate;
    }
  }

  return nearest;
}

