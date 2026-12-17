import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/coords_helper.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';
import 'package:game_companion_sdk/sdk/models/map_poi.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('inGameToMapCoords maps the top-left calibration point to origin', () {
    // The in-game point at the top-left corner of the tile image -> (0, 0).
    final coords = inGameToMapCoords(-5900, 8300);
    expect(coords.longitude, closeTo(0, 1e-9)); // mapX -> lng
    expect(coords.latitude, closeTo(0, 1e-9)); // mapY -> lat
  });

  test('inGameToMapCoords keeps in-world points inside the map bounds', () {
    for (final p in [
      [-1124.5, 4812.1],
      [-500.0, 1200.0],
      [0.0, 0.0],
      [3500.0, -3000.0],
    ]) {
      final coords = inGameToMapCoords(p[0], p[1]);
      expect(kGtaMapBounds.contains(coords), isTrue, reason: '$p -> $coords');
    }
  });

  test('north (higher in-game Y) is towards the top of the map', () {
    final south = inGameToMapCoords(0, -3000);
    final north = inGameToMapCoords(0, 7000);
    expect(north.latitude, greaterThan(south.latitude));
  });

  test('distanceBetweenInGameCoords calculates accurate Euclidean distance', () {
    expect(distanceBetweenInGameCoords(0, 0, 300, 400), closeTo(500, 1e-6));
    expect(distanceBetweenInGameCoords(100, 200, 100, 200), 0.0);
  });

  test('findNearestPoi returns the closest candidate excluding self', () {
    final origin = MapPointOfInterest(
      id: 'origin',
      name: 'Origin',
      category: 'collectibles',
      subCategory: 'parts',
      gameX: 0,
      gameY: 0,
      description: '',
      isCollectable: true,
    );
    final close = MapPointOfInterest(
      id: 'close',
      name: 'Close Point',
      category: 'collectibles',
      subCategory: 'parts',
      gameX: 100,
      gameY: 100,
      description: '',
      isCollectable: true,
    );
    final far = MapPointOfInterest(
      id: 'far',
      name: 'Far Point',
      category: 'collectibles',
      subCategory: 'parts',
      gameX: 1000,
      gameY: 1000,
      description: '',
      isCollectable: true,
    );

    final nearest = findNearestPoi(origin, [origin, far, close]);
    expect(nearest?.id, 'close');
  });

  test('findNearestPoi returns null when candidates list is empty or only contains origin', () {
    final origin = MapPointOfInterest(
      id: 'origin',
      name: 'Origin',
      category: 'collectibles',
      subCategory: 'parts',
      gameX: 0,
      gameY: 0,
      description: '',
      isCollectable: true,
    );

    expect(findNearestPoi(origin, []), isNull);
    expect(findNearestPoi(origin, [origin]), isNull);
  });

  group('Multi-game MapCalibration helpers', () {
    const gta6Cal = MapCalibration(
      mapSize: 1.0,
      leftX: 0.0,
      topY: 10000.0,
      worldWidth: 10000.0,
      worldHeight: 10000.0,
      initialZoom: 2.0,
      minZoom: 1.0,
      maxZoom: 6.0,
      maxNativeZoom: 5,
      panMarginFactor: 0.35,
    );

    test('inGameToMapCoordsForGame maps GTA VI corners and center accurately', () {
      final topLeft = inGameToMapCoordsForGame(0, 10000, gta6Cal);
      expect(topLeft.latitude, closeTo(0.0, 1e-9));
      expect(topLeft.longitude, closeTo(0.0, 1e-9));

      final bottomRight = inGameToMapCoordsForGame(10000, 0, gta6Cal);
      expect(bottomRight.latitude, closeTo(-1.0, 1e-9));
      expect(bottomRight.longitude, closeTo(1.0, 1e-9));

      final center = inGameToMapCoordsForGame(5000, 5000, gta6Cal);
      expect(center, equals(mapCenterForCalibration(gta6Cal)));
    });

    test('mapToInGameCoordsForGame round-trips and clamps when requested', () {
      final mapPoint = inGameToMapCoordsForGame(4250.5, 7120.25, gta6Cal);
      final restored = mapToInGameCoordsForGame(mapPoint, gta6Cal);
      expect(restored.gameX, closeTo(4250.5, 1e-6));
      expect(restored.gameY, closeTo(7120.25, 1e-6));

      final outOfBounds = mapToInGameCoordsForGame(
        const LatLng(0.5, 1.5),
        gta6Cal,
        clampToWorld: true,
      );
      expect(outOfBounds.gameX, 10000.0);
      expect(outOfBounds.gameY, 10000.0);
    });

    test('mapBoundsForCalibration and mapPanBoundsForCalibration match calibration', () {
      final bounds = mapBoundsForCalibration(gta6Cal);
      expect(bounds.contains(const LatLng(-0.5, 0.5)), isTrue);
      expect(bounds.contains(const LatLng(-1.1, 0.5)), isFalse);

      final panBounds = mapPanBoundsForCalibration(gta6Cal);
      expect(panBounds.contains(const LatLng(0.3, -0.3)), isTrue);
      expect(panBounds.contains(const LatLng(-1.3, 1.3)), isTrue);
      expect(panBounds.contains(const LatLng(0.4, 0.0)), isFalse);
    });

    test('findNearestPoi respects anisotropic MapCalibration', () {
      const anisotropic = MapCalibration(
        mapSize: 1.0,
        leftX: 0.0,
        topY: 1000.0,
        worldWidth: 10000.0, // wide X axis
        worldHeight: 100.0, // narrow Y axis
      );
      const origin = MapPointOfInterest(
        id: 'o',
        name: 'Origin',
        category: 'c',
        subCategory: 's',
        gameX: 0,
        gameY: 0,
        description: '',
      );
      // Far in raw X (500 units), but tiny in map X (0.05)
      const wideCandidate = MapPointOfInterest(
        id: 'wide',
        name: 'Wide',
        category: 'c',
        subCategory: 's',
        gameX: 500,
        gameY: 0,
        description: '',
      );
      // Closer in raw Y (50 units), but large in map Y (0.50)
      const tallCandidate = MapPointOfInterest(
        id: 'tall',
        name: 'Tall',
        category: 'c',
        subCategory: 's',
        gameX: 0,
        gameY: 50,
        description: '',
      );

      expect(findNearestPoi(origin, [wideCandidate, tallCandidate])?.id, 'tall');
      expect(
        findNearestPoi(
          origin,
          [wideCandidate, tallCandidate],
          calibration: anisotropic,
        )?.id,
        'wide',
      );
    });

    test('invalid calibrations (zero or non-finite) do not divide by zero or produce NaN', () {
      const zeroSize = MapCalibration(
        mapSize: 0,
        leftX: -10,
        topY: 20,
        worldWidth: 100,
        worldHeight: 100,
      );
      const zeroWorld = MapCalibration(
        mapSize: 1.0,
        leftX: 0,
        topY: 100,
        worldWidth: 0,
        worldHeight: -5,
      );

      final fwd1 = inGameToMapCoordsForGame(50, 50, zeroSize);
      final fwd2 = inGameToMapCoordsForGame(50, 50, zeroWorld);
      expect(fwd1.latitude.isFinite, isTrue);
      expect(fwd1.longitude.isFinite, isTrue);
      expect(fwd2, const LatLng(0, 0));

      final inv = mapToInGameCoordsForGame(const LatLng(-0.5, 0.5), zeroSize);
      expect(inv.gameX, -10);
      expect(inv.gameY, 20);
      expect(mapBoundsForCalibration(zeroSize).southEast.latitude, -1.0);
    });

    test('inGameToMapCoordsForGame guards non-finite gameX/gameY inputs', () {
      expect(
        inGameToMapCoordsForGame(double.nan, 100.0, gta6Cal),
        const LatLng(0, 0),
      );
      expect(
        inGameToMapCoordsForGame(100.0, double.infinity, gta6Cal),
        const LatLng(0, 0),
      );
      expect(
        inGameToMapCoordsForGame(double.negativeInfinity, double.nan, gta6Cal),
        const LatLng(0, 0),
      );
    });
  });
}
