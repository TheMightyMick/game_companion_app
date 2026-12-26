import 'dart:math' as math;
import 'package:latlong2/latlong.dart' as latlong2;
import 'package:maplibre/maplibre.dart';
import '../models/game_manifest.dart';
import 'coords_helper.dart';

/// Mathematically reversible projection mapping flat in-game meter coordinates
/// `(gameX, gameY)` to Web Mercator-safe WGS84 [Geographic] `(lon, lat)`
/// centered at `(0.0, 0.0)` so MapLibre renders with:
/// - **Zero aspect-ratio drift** (exact inverse Mercator Y on the equator),
/// - **1:1:1 metric fidelity** for 3D `fill-extrusion-height` buildings,
/// - **Sub-millimeter round-trip accuracy** (`< 1e-8` game units),
/// - **Consistent compass orientation**: `+gameX` is East (`+lon`), `+gameY` is North (`+lat`).
class GameCoordinateProjection {
  /// Standard WGS84 semi-major Earth radius in meters (matches EPSG:3857).
  static const double earthRadiusMeters = 6378137.0;

  /// Meters per degree of longitude along the equator (`2 * pi * R / 360`).
  static const double metersPerDegree = earthRadiusMeters * math.pi / 180.0;

  /// Canonical GTA 6 projection centered at the midpoint of the active Leonida
  /// coverage bounds (`x ∈ [-12032, 5120]`, `y ∈ [-10112, 12032]`).
  ///
  /// The entire active GTA 6 bounds span `lon ∈ [-0.07704°, +0.07704°]` and
  /// `lat ∈ [-0.09946°, +0.09946°]` (strictly within `±0.1°` of `(0.0, 0.0)`).
  static const GameCoordinateProjection gta6 = GameCoordinateProjection(
    originGameX: -3456.0,
    originGameY: 960.0,
    metersPerGameUnit: 1.0,
  );

  /// In-game X coordinate mapped to `lon = 0.0°`.
  final double originGameX;

  /// In-game Y coordinate mapped to `lat = 0.0°`.
  final double originGameY;

  /// Scale factor converting one game coordinate unit to real-world meters.
  /// For GTA 6 (`gtadb.org` meter grid), `1.0` game unit == `1.0` meter.
  final double metersPerGameUnit;

  const GameCoordinateProjection({
    required this.originGameX,
    required this.originGameY,
    this.metersPerGameUnit = 1.0,
  }) : assert(metersPerGameUnit > 0, 'metersPerGameUnit must be positive');

  /// Projects in-game `(gameX, gameY)` to MapLibre [Geographic]`(lon, lat)`.
  ///
  /// `+gameX` maps East (`+lon`) and `+gameY` maps North (`+lat`), matching
  /// [inGameToMapCoordsForGame] in `coords_helper.dart`.
  Geographic gameToGeographic(double gameX, double gameY) {
    if (!gameX.isFinite || !gameY.isFinite) {
      return const Geographic(lon: 0.0, lat: 0.0);
    }
    final dxMeters = (gameX - originGameX) * metersPerGameUnit;
    final dyMeters = (gameY - originGameY) * metersPerGameUnit;

    final lon = dxMeters / metersPerDegree;
    // Exact inverse Web Mercator Y (Gudermannian function) guarantees perfect
    // square pixels and exact metric proportions in EPSG:3857 at any zoom.
    final latRad = 2.0 * math.atan(math.exp(dyMeters / earthRadiusMeters)) -
        (math.pi / 2.0);
    final lat = latRad * (180.0 / math.pi);

    return Geographic(lon: lon, lat: lat);
  }

  /// Inverse projects MapLibre [Geographic]`(lon, lat)` back to in-game
  /// `(gameX, gameY)` coordinates.
  ({double gameX, double gameY}) geographicToGame(Geographic point) {
    if (!point.lon.isFinite || !point.lat.isFinite) {
      return (gameX: originGameX, gameY: originGameY);
    }
    final clampedLat = point.lat.clamp(-85.05112878, 85.05112878);
    final latRad = clampedLat * (math.pi / 180.0);

    final dxMeters = point.lon * metersPerDegree;
    final dyMeters =
        earthRadiusMeters * math.log(math.tan((math.pi / 4.0) + (latRad / 2.0)));

    return (
      gameX: originGameX + (dxMeters / metersPerGameUnit),
      gameY: originGameY + (dyMeters / metersPerGameUnit),
    );
  }

  /// Converts a `latlong2.LatLng(lat, lon)` in Geographic WGS84 space to
  /// [Geographic]`(lon, lat)` safely (avoiding axis swaps).
  static Geographic fromLatLng(latlong2.LatLng latLng) {
    return Geographic(lon: latLng.longitude, lat: latLng.latitude);
  }

  /// Converts a MapLibre [Geographic]`(lon, lat)` to `latlong2.LatLng(lat, lon)`.
  static latlong2.LatLng toLatLng(Geographic point) {
    return latlong2.LatLng(point.lat, point.lon);
  }

  /// Bridges a `CrsSimple` [latlong2.LatLng] produced by
  /// [inGameToMapCoordsForGame] back through game coordinates into MapLibre
  /// [Geographic]. Used for seamless compatibility with `TargetMapPosition`.
  Geographic crsSimpleToGeographic(
    latlong2.LatLng crsPoint,
    MapCalibration calibration,
  ) {
    final game = mapToInGameCoordsForGame(crsPoint, calibration);
    return gameToGeographic(game.gameX, game.gameY);
  }

  /// Projects an in-game bounding box into a MapLibre [GeoBox].
  GeoBox gameBoundsToGeoBox({
    required double minX,
    required double minY,
    required double maxX,
    required double maxY,
  }) {
    final sw = gameToGeographic(minX, minY);
    final ne = gameToGeographic(maxX, maxY);
    return GeoBox(
      west: math.min(sw.lon, ne.lon),
      south: math.min(sw.lat, ne.lat),
      east: math.max(sw.lon, ne.lon),
      north: math.max(sw.lat, ne.lat),
    );
  }

  /// Projects a ring of in-game `(gameX, gameY)` pairs into GeoJSON
  /// `[lon, lat]` coordinate arrays, ensuring polygon closure when
  /// [closeRing] is true.
  List<List<double>> projectRing(
    List<(double, double)> points, {
    bool closeRing = true,
  }) {
    final coords = <List<double>>[
      for (final (x, y) in points) _pair(gameToGeographic(x, y)),
    ];
    if (closeRing && coords.length >= 3) {
      final first = coords.first;
      final last = coords.last;
      if (first[0] != last[0] || first[1] != last[1]) {
        coords.add(<double>[first[0], first[1]]);
      }
    }
    return coords;
  }

  List<double> _pair(Geographic g) => <double>[
        double.parse(g.lon.toStringAsFixed(7)),
        double.parse(g.lat.toStringAsFixed(7)),
      ];
}
