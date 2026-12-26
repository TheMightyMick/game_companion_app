import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/coords_helper.dart';
import 'package:game_companion_sdk/sdk/map/game_coordinate_projection.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';
import 'package:latlong2/latlong.dart' as latlong2;
import 'package:maplibre/maplibre.dart';

void main() {
  group('GameCoordinateProjection (GTA 6)', () {
    const proj = GameCoordinateProjection.gta6;

    test('maps active GTA 6 bounds within ±0.1° of (0.0, 0.0)', () {
      final box = proj.gameBoundsToGeoBox(
        minX: -12032.0,
        minY: -10112.0,
        maxX: 5120.0,
        maxY: 12032.0,
      );

      expect(box.west, greaterThan(-0.1));
      expect(box.east, lessThan(0.1));
      expect(box.south, greaterThan(-0.1));
      expect(box.north, lessThan(0.1));
      expect(box.west, lessThan(box.east));
      expect(box.south, lessThan(box.north));

      // Midpoint maps cleanly to (0, 0).
      final origin = proj.gameToGeographic(-3456.0, 960.0);
      expect(origin.lon, closeTo(0.0, 1e-12));
      expect(origin.lat, closeTo(0.0, 1e-12));
    });

    test('preserves compass orientation matching coords_helper (+X East, +Y North)', () {
      final gta6Cal = GameRegistry().getGame('gta6')!.mapConfig!.calibration;

      final centerGeo = proj.gameToGeographic(2500.0, -1700.0);
      final eastGeo = proj.gameToGeographic(3000.0, -1700.0);
      final northGeo = proj.gameToGeographic(2500.0, -1200.0);

      // +gameX increases longitude (East) and leaves latitude unchanged
      expect(eastGeo.lon, greaterThan(centerGeo.lon));
      expect(eastGeo.lat, closeTo(centerGeo.lat, 1e-12));

      // +gameY increases latitude (North) and leaves longitude unchanged
      expect(northGeo.lat, greaterThan(centerGeo.lat));
      expect(northGeo.lon, closeTo(centerGeo.lon, 1e-12));

      // Cross-check against CrsSimple coords_helper directionality
      final centerCrs = inGameToMapCoordsForGame(2500.0, -1700.0, gta6Cal);
      final eastCrs = inGameToMapCoordsForGame(3000.0, -1700.0, gta6Cal);
      final northCrs = inGameToMapCoordsForGame(2500.0, -1200.0, gta6Cal);
      expect(eastCrs.longitude, greaterThan(centerCrs.longitude));
      expect(northCrs.latitude, greaterThan(centerCrs.latitude));
    });

    test('round-trips GameCoords <-> Geographic with < 0.01 game-unit error across full map', () {
      const samplePoints = <(double, double)>[
        (-12032.0, -10112.0),
        (-12032.0, 12032.0),
        (5120.0, -10112.0),
        (5120.0, 12032.0),
        (-3456.0, 960.0),
        (0.0, 0.0),
        (2560.0, -1720.0),
        (2180.0, -1285.0),
        (3250.0, -1720.0),
        (-6600.0, 1200.0),
        (-3600.0, -7600.0),
      ];

      for (final (gx, gy) in samplePoints) {
        final geo = proj.gameToGeographic(gx, gy);
        final back = proj.geographicToGame(geo);
        expect((back.gameX - gx).abs(), lessThan(1e-6),
            reason: 'X round-trip drift for ($gx, $gy)');
        expect((back.gameY - gy).abs(), lessThan(1e-6),
            reason: 'Y round-trip drift for ($gx, $gy)');
      }
    });

    test('preserves Geographic(lon, lat) vs latlong2.LatLng(lat, lon) ordering', () {
      final geo = proj.gameToGeographic(2600.0, -1800.0);
      final latLng = GameCoordinateProjection.toLatLng(geo);

      expect(latLng.latitude, equals(geo.lat));
      expect(latLng.longitude, equals(geo.lon));
      expect(latLng.latitude, isNot(equals(latLng.longitude)));

      final backGeo = GameCoordinateProjection.fromLatLng(
        latlong2.LatLng(latLng.latitude, latLng.longitude),
      );
      expect(backGeo.lon, equals(geo.lon));
      expect(backGeo.lat, equals(geo.lat));
    });

    test('bridges CrsSimple TargetMapPosition coordinates cleanly into Geographic', () {
      final gta6Cal = GameRegistry().getGame('gta6')!.mapConfig!.calibration;
      final crsPos = inGameToMapCoordsForGame(2180.0, -1415.0, gta6Cal);
      final geo = proj.crsSimpleToGeographic(crsPos, gta6Cal);
      final back = proj.geographicToGame(geo);

      expect(back.gameX, closeTo(2180.0, 1e-4));
      expect(back.gameY, closeTo(-1415.0, 1e-4));
    });

    test('guards non-finite coordinates without throwing', () {
      final g = proj.gameToGeographic(double.nan, double.infinity);
      expect(g.lon, 0.0);
      expect(g.lat, 0.0);

      final back = proj.geographicToGame(
        const Geographic(lon: double.nan, lat: double.negativeInfinity),
      );
      expect(back.gameX, proj.originGameX);
      expect(back.gameY, proj.originGameY);
    });
  });
}
