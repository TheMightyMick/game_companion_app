import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/game_coordinate_projection.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/gta6_map_style.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';
import 'package:maplibre/maplibre.dart';

Map<String, Object?> _loadGzipGeoJson(String path) {
  final file = File(path);
  expect(file.existsSync(), isTrue, reason: 'Expected asset $path to exist');
  final rawBytes = file.readAsBytesSync();
  final decodedBytes = const GZipDecoder().decodeBytes(rawBytes);
  return jsonDecode(utf8.decode(decodedBytes)) as Map<String, Object?>;
}

double _signedArea(List<Object?> ring) {
  double total = 0.0;
  for (int i = 0; i < ring.length - 1; i++) {
    final p0 = ring[i] as List<Object?>;
    final p1 = ring[i + 1] as List<Object?>;
    final x0 = (p0[0] as num).toDouble();
    final y0 = (p0[1] as num).toDouble();
    final x1 = (p1[0] as num).toDouble();
    final y1 = (p1[1] as num).toDouble();
    total += x0 * y1 - x1 * y0;
  }
  return 0.5 * total;
}

void main() {
  group('Real Leonida Split Vector Assets, Alignment & Repo Invariants', () {
    test('assets/data/gta6_map_pois.json remains strictly empty ([]) and Milestone 1 placeholders are retired', () {
      final raw =
          File('assets/data/gta6_map_pois.json').readAsStringSync().trim();
      expect(raw, '[]');

      expect(
        File('assets/data/gta6_vector_prototype.geojson').existsSync(),
        isFalse,
      );
      expect(
        File('tools/generate_gta6_vector_prototype.dart').existsSync(),
        isFalse,
      );
    });

    test('GTA V manifest remains untouched on MapEngine.flutterMap', () {
      final registry = GameRegistry();
      final gtav = registry.getGame('gtav')!;
      final gta6 = registry.getGame('gta6')!;

      expect(gtav.mapConfig!.engine, MapEngine.flutterMap);
      expect(gtav.mapConfig!.defaultLayerId, 'road');
      expect(
        gtav.mapConfig!.layers.map((l) => l.id),
        ['road', 'satellite', 'atlas'],
      );

      expect(gta6.mapConfig!.engine, MapEngine.mapLibre);
      expect(gta6.mapConfig!.defaultLayerId, 'day');
      expect(gta6.mapConfig!.layers.map((l) => l.id), ['day', 'night']);
      expect(gta6.mapConfig!.vectorBaseAsset, 'assets/data/leonida_base.geojson.gz');
      expect(
        gta6.mapConfig!.vectorBuildingsAsset,
        'assets/data/leonida_buildings.geojson.gz',
      );
      expect(
        gta6.mapConfig!.vectorLabelsAsset,
        'assets/data/leonida_labels.geojson.gz',
      );
    });

    test('leonida_base.geojson.gz has valid RFC 7946 winding, 1,354 water holes, coastal shallows, roads, and rails', () {
      final base = _loadGzipGeoJson('assets/data/leonida_base.geojson.gz');
      expect(base['type'], 'FeatureCollection');
      final features = (base['features'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(features.length, greaterThan(8000));

      int landCount = 0;
      int waterHoleCount = 0;
      int shallowCount = 0;
      int sandCount = 0;
      int parkCount = 0;
      int urbanCount = 0;
      int pavedCount = 0;
      int railCount = 0;
      int highwayCount = 0;
      int streetCount = 0;

      for (final f in features) {
        final props = f['properties'] as Map<String, Object?>;
        final geom = f['geometry'] as Map<String, Object?>;
        final cls = props['class'] as String?;

        if (geom['type'] == 'Polygon') {
          final rings = (geom['coordinates'] as List<Object?>);
          final outer = rings.first as List<Object?>;
          expect(outer.length, greaterThanOrEqualTo(4));
          expect(outer.first, equals(outer.last),
              reason: 'Outer ring of ${f['id']} must be closed');
          expect(_signedArea(outer), greaterThan(0.0),
              reason: 'RFC 7946 exterior ring of ${f['id']} must be CCW');
          for (int h = 1; h < rings.length; h++) {
            final hole = rings[h] as List<Object?>;
            expect(hole.length, greaterThanOrEqualTo(4));
            expect(hole.first, equals(hole.last),
                reason: 'Hole ring $h of ${f['id']} must be closed');
            expect(_signedArea(hole), lessThan(0.0),
                reason: 'RFC 7946 interior hole $h of ${f['id']} must be CW');
          }
        }

        switch (cls) {
          case 'land':
            landCount++;
            waterHoleCount +=
                ((geom['coordinates'] as List<Object?>).length - 1);
          case 'shallow':
            shallowCount++;
          case 'sand':
            sandCount++;
          case 'park':
            parkCount++;
          case 'urban':
            urbanCount++;
          case 'paved':
            pavedCount++;
          case 'rail':
            railCount++;
          case 'road':
            if (props['road_type'] == 'highway') highwayCount++;
            if (props['road_type'] == 'street') streetCount++;
        }
      }

      expect(landCount, greaterThanOrEqualTo(750));
      expect(waterHoleCount, greaterThanOrEqualTo(1300));
      expect(shallowCount, greaterThanOrEqualTo(180));
      expect(sandCount, greaterThanOrEqualTo(240));
      expect(parkCount, greaterThanOrEqualTo(210));
      expect(urbanCount, greaterThanOrEqualTo(210));
      expect(pavedCount, greaterThanOrEqualTo(4));
      expect(railCount, greaterThanOrEqualTo(300));
      expect(highwayCount, greaterThanOrEqualTo(850));
      expect(streetCount, greaterThanOrEqualTo(3400));
    });

    test('leonida_buildings.geojson.gz fuses all 98 real 3D landmark meshes + 2,500+ footprints + conservative enterables', () {
      final bldgs =
          _loadGzipGeoJson('assets/data/leonida_buildings.geojson.gz');
      expect(bldgs['type'], 'FeatureCollection');
      final features = (bldgs['features'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(features.length, greaterThanOrEqualTo(2800));

      final gtadbLandmarkIds = <String>{};
      int enterableCount = 0;
      int landmarkCount = 0;
      int elevatedTierCount = 0;
      double maxHeight = 0.0;
      bool foundStracathro = false;
      bool foundPiker = false;
      bool foundRadioMast = false;
      bool pikerUpperTierNotOverTagged = true;

      for (final f in features) {
        final fid = f['id'] as String;
        if (fid.startsWith('gtadb_')) {
          gtadbLandmarkIds.add(fid.split('_')[1]);
        }
        final props = f['properties'] as Map<String, Object?>;
        final h = (props['height'] as num).toDouble();
        final minH = (props['min_height'] as num).toDouble();
        expect(h, greaterThan(minH));
        expect(minH, greaterThanOrEqualTo(0.0));
        expect(props['enterable'], isA<bool>());
        if (h > maxHeight) maxHeight = h;
        if (props['enterable'] == true) enterableCount++;
        if (props['is_landmark'] == true) landmarkCount++;
        if (minH > 0.0) elevatedTierCount++;

        final name = (props['name'] as String?) ?? '';
        if (name.contains('Stracathro') && h > 250.0) foundStracathro = true;
        if (name.contains('Piker Financial') && h > 250.0) {
          foundPiker = true;
          if (minH > 0.0 && props['enterable'] == true) {
            pikerUpperTierNotOverTagged = false;
          }
        }
        if (name.contains('Radio Mast') && props['building_type'] == 'mast') {
          foundRadioMast = true;
        }
      }

      // All 98/98 gtadb 3D meshes extracted cleanly
      expect(gtadbLandmarkIds.length, 98);
      expect(maxHeight, greaterThan(400.0));
      expect(foundStracathro, isTrue);
      expect(foundPiker, isTrue);
      expect(pikerUpperTierNotOverTagged, isTrue);
      expect(foundRadioMast, isTrue);
      expect(landmarkCount, greaterThanOrEqualTo(300));
      expect(elevatedTierCount, greaterThanOrEqualTo(200));
      expect(enterableCount, greaterThanOrEqualTo(40));
    });

    test('leonida_labels.geojson.gz & real geometry pass 6-landmark full-island alignment check', () {
      const proj = GameCoordinateProjection.gta6;
      final labelsFc =
          _loadGzipGeoJson('assets/data/leonida_labels.geojson.gz');
      final labelFeatures = (labelsFc['features'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(labelFeatures.length, greaterThanOrEqualTo(150));

      final byName = <String, Map<String, Object?>>{};
      for (final f in labelFeatures) {
        final props = f['properties'] as Map<String, Object?>;
        byName[props['name'] as String] = f;
      }

      // Verify 6 far-apart canonical Leonida landmarks exist & round-trip cleanly.
      const requiredLandmarks = <String>[
        'Vice City',
        'Vice Beach',
        'Vice City International Airport',
        'Port Gellhorn',
        'Ambrosia',
        'Key Lento',
        'Lake Leonida',
        'Grassrivers',
        'Leonida Keys',
        'Mount Kalaga National Park',
      ];
      for (final name in requiredLandmarks) {
        expect(byName.containsKey(name), isTrue,
            reason: 'Missing calibrated label for $name');
        final f = byName[name]!;
        final props = f['properties'] as Map<String, Object?>;
        final coords =
            (f['geometry'] as Map<String, Object?>)['coordinates'] as List<Object?>;
        final back = proj.geographicToGame(
          Geographic(
            lon: (coords[0] as num).toDouble(),
            lat: (coords[1] as num).toDouble(),
          ),
        );
        expect(
          (back.gameX - (props['gameX'] as num).toDouble()).abs(),
          lessThan(1.0),
          reason: '$name lon->gameX drift',
        );
        expect(
          (back.gameY - (props['gameY'] as num).toDouble()).abs(),
          lessThan(1.0),
          reason: '$name lat->gameY drift',
        );
      }

      // Verify real buildings cluster tightly around 6 far-apart cities/airports
      final bldgsFc =
          _loadGzipGeoJson('assets/data/leonida_buildings.geojson.gz');
      final bldgCenters = <(double, double)>[];
      for (final f in (bldgsFc['features'] as List<Object?>)
          .cast<Map<String, Object?>>()) {
        final outer =
            ((f['geometry'] as Map<String, Object?>)['coordinates'] as List<Object?>)
                .first as List<Object?>;
        final p0 = outer.first as List<Object?>;
        final g = proj.geographicToGame(
          Geographic(
            lon: (p0[0] as num).toDouble(),
            lat: (p0[1] as num).toDouble(),
          ),
        );
        bldgCenters.add((g.gameX, g.gameY));
      }

      const cityTargets = <String>[
        'Vice City International Airport',
        'Vice City',
        'Vice Beach',
        'Port Gellhorn',
        'Ambrosia',
        'Key Lento',
      ];
      for (final name in cityTargets) {
        final props = byName[name]!['properties'] as Map<String, Object?>;
        final tx = (props['gameX'] as num).toDouble();
        final ty = (props['gameY'] as num).toDouble();
        final hasNearbyBuilding = bldgCenters.any(
          (pt) => math.sqrt(math.pow(pt.$1 - tx, 2) + math.pow(pt.$2 - ty, 2)) < 650.0,
        );
        expect(hasNearbyBuilding, isTrue,
            reason: 'Expected real building cluster aligned near $name ($tx, $ty)');
      }

      // Keep total bundled gzip payload compact (< 1.2 MB)
      final totalGzBytes =
          File('assets/data/leonida_base.geojson.gz').lengthSync() +
              File('assets/data/leonida_buildings.geojson.gz').lengthSync() +
              File('assets/data/leonida_labels.geojson.gz').lengthSync();
      expect(totalGzBytes, lessThan(1200 * 1024));
    });
  });

  group('Gta6MapStyleBuilder (Full-Island Vector Stack)', () {
    test('layers shallow water ABOVE ocean and BELOW land, styles rails, and enforces round road joins', () {
      final style = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.night,
        is3d: false,
      );

      expect(style['version'], 8);
      expect(style['glyphs'], Gta6StyleIds.glyphsUrl);

      final layers = (style['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      int indexOf(String id) => layers.indexWhere((l) => l['id'] == id);
      Map<String, Object?> layerById(String id) =>
          layers.firstWhere((l) => l['id'] == id);

      // Shallow coastal halo must draw above ocean background and below landmass
      expect(indexOf(Gta6StyleIds.background), lessThan(indexOf(Gta6StyleIds.shallowWater)));
      expect(indexOf(Gta6StyleIds.shallowWater), lessThan(indexOf(Gta6StyleIds.land)));
      expect(indexOf(Gta6StyleIds.land), lessThan(indexOf(Gta6StyleIds.paved)));
      expect(indexOf(Gta6StyleIds.railBed), greaterThan(indexOf(Gta6StyleIds.paved)));

      // Round joins/caps on highways and streets prevent spiky curve artifacts
      for (final roadLayerId in const [
        Gta6StyleIds.roadHighwayCasing,
        Gta6StyleIds.roadHighwayFill,
        Gta6StyleIds.roadMainFill,
        Gta6StyleIds.roadStreetFill,
      ]) {
        final layout = layerById(roadLayerId)['layout'] as Map;
        expect(layout['line-join'], 'round');
        expect(layout['line-cap'], 'round');
      }

      // Exact Night palette contrast tokens
      expect(
        (layerById(Gta6StyleIds.background)['paint'] as Map)['background-color'],
        '#2e356b',
      );
      expect(
        (layerById(Gta6StyleIds.land)['paint'] as Map)['fill-color'],
        '#161a2c',
      );
      expect(
        (layerById(Gta6StyleIds.roadHighwayFill)['paint'] as Map)['line-color'],
        '#7d8498',
      );
      expect(
        (layerById(Gta6StyleIds.roadStreetFill)['paint'] as Map)['line-color'],
        '#60687e',
      );
      expect(
        (layerById(Gta6StyleIds.buildings2dEnterableOutline)['paint']
            as Map)['line-color'],
        '#5a93d6',
      );

      // Single-font verified stacks prevent demotiles 404 errors.
      expect(
        (layerById(Gta6StyleIds.overviewLabels)['layout'] as Map)['text-font'],
        ['Open Sans Semibold'],
      );
      expect(
        (layerById(Gta6StyleIds.cityLabels)['layout'] as Map)['text-font'],
        ['Noto Sans Bold'],
      );
      expect(
        (layerById(Gta6StyleIds.neighborhoodLabels)['layout']
            as Map)['text-font'],
        ['Open Sans Semibold'],
      );
    });

    test('toggles flat 2D building layers vs LOD-culled extruded 3D layers cleanly', () {
      final style2d = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.day,
        is3d: false,
      );
      final style3d = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.day,
        is3d: true,
      );

      String visibilityOf(Map<String, Object?> style, String id) {
        final layers = (style['layers'] as List<Object?>)
            .cast<Map<String, Object?>>();
        final layer = layers.firstWhere((l) => l['id'] == id);
        return ((layer['layout'] as Map)['visibility']) as String;
      }

      expect(visibilityOf(style2d, Gta6StyleIds.buildings2dFill), 'visible');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings2dOutline), 'visible');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings3dLandmarks), 'none');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings3dExtrusion), 'none');

      expect(visibilityOf(style3d, Gta6StyleIds.buildings2dFill), 'none');
      expect(visibilityOf(style3d, Gta6StyleIds.buildings2dOutline), 'none');
      expect(visibilityOf(style3d, Gta6StyleIds.buildings3dLandmarks), 'visible');
      expect(visibilityOf(style3d, Gta6StyleIds.buildings3dExtrusion), 'visible');

      final layers3d = (style3d['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      final landmarkExt = layers3d
          .firstWhere((l) => l['id'] == Gta6StyleIds.buildings3dLandmarks);
      final stdExt = layers3d
          .firstWhere((l) => l['id'] == Gta6StyleIds.buildings3dExtrusion);

      // Overview zoom LOD culling + smooth fade-in opacity ramps keep GPU at 60 FPS
      expect((landmarkExt['minzoom'] as num), greaterThanOrEqualTo(11.0));
      expect((stdExt['minzoom'] as num), greaterThanOrEqualTo(12.0));
      expect((stdExt['paint'] as Map)['fill-extrusion-vertical-gradient'], isTrue);
      expect((stdExt['paint'] as Map)['fill-extrusion-roof-color'], isNotNull);
      expect((stdExt['paint'] as Map)['fill-extrusion-opacity'], isA<List>());

      // Water labels receive distinct hydrography tint via match expression
      final overviewLayer = layers3d
          .firstWhere((l) => l['id'] == Gta6StyleIds.overviewLabels);
      expect(((overviewLayer['paint'] as Map)['text-color'] as List).first, 'match');
    });

    test('supports remote CDN baseUrl and PMTiles source overrides cleanly', () {
      final cdnStyle = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.day,
        is3d: true,
        baseUrl: 'https://themightymick.github.io/gta6-map-tiles/vector',
      );
      final sources = cdnStyle['sources'] as Map<String, Object?>;
      expect(
        (sources[Gta6StyleIds.baseSourceId] as Map)['data'],
        'https://themightymick.github.io/gta6-map-tiles/vector/leonida_base.geojson',
      );
      expect(
        (sources[Gta6StyleIds.buildingsSourceId] as Map)['data'],
        'https://themightymick.github.io/gta6-map-tiles/vector/leonida_buildings.geojson',
      );

      // Night luminance contrast guard
      const night = Gta6MapPalette.night;
      expect(
        night.highwayFill.computeLuminance(),
        greaterThan(night.land.computeLuminance() * 8.0),
      );
      expect(
        night.streetFill.computeLuminance(),
        greaterThan(night.land.computeLuminance() * 5.0),
      );
      expect(
        night.buildingEnterableHighlight.computeLuminance(),
        greaterThan(night.buildingStandard.computeLuminance() * 2.5),
      );
    });
  });
}
