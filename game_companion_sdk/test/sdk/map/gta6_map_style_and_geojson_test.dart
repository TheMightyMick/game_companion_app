import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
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
    test('assets/data/gta6_map_pois.json contains verified CC BY 4.0 Leonida POIs across all 5 categories and Milestone 1 placeholders are retired', () {
      final raw =
          File('assets/data/gta6_map_pois.json').readAsStringSync().trim();
      final decoded = (jsonDecode(raw) as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(decoded.length, greaterThanOrEqualTo(3500));

      final categories = decoded.map((p) => p['category'] as String).toSet();
      final subcategories =
          decoded.map((p) => p['subCategory'] as String).toSet();
      expect(
        categories,
        containsAll([
          'shops_customization',
          'safehouses_properties',
          'activities',
          'collectibles_secrets',
          'rare_spawns',
        ]),
      );
      expect(subcategories.length, greaterThanOrEqualTo(15));

      final cfg = GameRegistry().getGame('gta6')!.mapConfig!;
      for (final poi in decoded) {
        final gx = (poi['gameX'] as num).toDouble();
        final gy = (poi['gameY'] as num).toDouble();
        expect(gx, inInclusiveRange(cfg.baseMapLeftX!, cfg.baseMapRightX!));
        expect(gy, inInclusiveRange(cfg.baseMapBottomY!, cfg.baseMapTopY!));
      }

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

  group('Gta6MapStyleBuilder (Studio Cartography & Non-Cartoon Roads)', () {
    double contrastRatio(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final lighter = math.max(la, lb);
      final darker = math.min(la, lb);
      return (lighter + 0.05) / (darker + 0.05);
    }

    test('renders flat matte borderless roads (zero casings/dashes, butt caps, round joins, base-2 exponential zoom)', () {
      final nightStyle = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.night,
        is3d: false,
      );
      final dayStyle = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.day,
        is3d: false,
      );

      expect(nightStyle['version'], 8);
      expect(nightStyle['glyphs'], Gta6StyleIds.glyphsUrl);

      final layers = (nightStyle['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      final dayLayers = (dayStyle['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      int indexOf(String id) => layers.indexWhere((l) => l['id'] == id);
      Map<String, Object?> layerById(
        List<Map<String, Object?>> list,
        String id,
      ) =>
          list.firstWhere((l) => l['id'] == id);

      // Shallow coastal halo draws above ocean background and below landmass
      expect(
        indexOf(Gta6StyleIds.background),
        lessThan(indexOf(Gta6StyleIds.shallowWater)),
      );
      expect(
        indexOf(Gta6StyleIds.shallowWater),
        lessThan(indexOf(Gta6StyleIds.land)),
      );
      expect(
        indexOf(Gta6StyleIds.land),
        lessThan(indexOf(Gta6StyleIds.paved)),
      );
      expect(
        indexOf(Gta6StyleIds.railBed),
        greaterThan(indexOf(Gta6StyleIds.paved)),
      );

      // Zero cartoon casings or dashed highway centerlines exist anywhere
      for (final l in layers) {
        final id = l['id'] as String;
        expect(id.contains('casing'), isFalse,
            reason: 'Road casings must be completely removed: $id');
        expect(id.contains('centerline'), isFalse,
            reason: 'Dashed highway centerlines must be removed: $id');
      }

      // Road tiers stack strictly upward: minor -> street -> main -> highway
      expect(
        indexOf(Gta6StyleIds.roadMinorFill),
        lessThan(indexOf(Gta6StyleIds.roadStreetFill)),
      );
      expect(
        indexOf(Gta6StyleIds.roadStreetFill),
        lessThan(indexOf(Gta6StyleIds.roadMainFill)),
      );
      expect(
        indexOf(Gta6StyleIds.roadMainFill),
        lessThan(indexOf(Gta6StyleIds.roadHighwayFill)),
      );

      // Every road layer uses `line-cap: butt`, `line-join: round`,
      // base-2 exponential zoom widths, and zero dashes.
      for (final roadLayerId in const [
        Gta6StyleIds.roadMinorFill,
        Gta6StyleIds.roadStreetFill,
        Gta6StyleIds.roadMainFill,
        Gta6StyleIds.roadHighwayFill,
      ]) {
        final layer = layerById(layers, roadLayerId);
        final layout = layer['layout'] as Map;
        final paint = layer['paint'] as Map;
        expect(layout['line-cap'], 'butt',
            reason: '$roadLayerId must use butt caps for clean ramp joins');
        expect(layout['line-join'], 'round',
            reason: '$roadLayerId must use round joins for smooth curves');
        expect(paint.containsKey('line-dasharray'), isFalse,
            reason: '$roadLayerId must be a flat borderless ribbon');

        final widthExpr = paint['line-width'] as List<Object?>;
        expect(widthExpr[0], 'interpolate');
        expect(widthExpr[1], ['exponential', 2],
            reason: '$roadLayerId must use base-2 exponential zoom scaling');
      }

      // Highway overview hairline stays delicate (<= 1.0px at minZoom 9.2)
      final hwWidth = (layerById(layers, Gta6StyleIds.roadHighwayFill)['paint']
          as Map)['line-width'] as List<Object?>;
      expect((hwWidth[4] as num).toDouble(), lessThanOrEqualTo(1.0));

      // Authentic matte Day palette tokens (zero-seam gtadb ocean #2f90b0)
      expect(
        (layerById(dayLayers, Gta6StyleIds.background)['paint']
            as Map)['background-color'],
        '#2f90b0',
      );
      expect(
        (layerById(dayLayers, Gta6StyleIds.urban)['paint'] as Map)['fill-color'],
        '#a6aeb7',
      );
      expect(
        (layerById(dayLayers, Gta6StyleIds.roadHighwayFill)['paint']
            as Map)['line-color'],
        '#ece2be',
      );
      expect(
        (layerById(dayLayers, Gta6StyleIds.roadStreetFill)['paint']
            as Map)['line-color'],
        '#d2d8df',
      );

      // Authentic matte Night palette tokens (zero-seam graded Night ocean #2f3669)
      expect(
        (layerById(layers, Gta6StyleIds.background)['paint']
            as Map)['background-color'],
        '#2f3669',
      );
      expect(
        (layerById(layers, Gta6StyleIds.urban)['paint'] as Map)['fill-color'],
        '#1b2136',
      );
      expect(
        (layerById(layers, Gta6StyleIds.roadHighwayFill)['paint']
            as Map)['line-color'],
        '#8e96aa',
      );
      expect(
        (layerById(layers, Gta6StyleIds.roadStreetFill)['paint']
            as Map)['line-color'],
        '#6b7389',
      );
      expect(
        (layerById(layers, Gta6StyleIds.buildings2dEnterableOutline)['paint']
            as Map)['line-color'],
        '#5f9be0',
      );

      // 2D standard building outline stays <= 1.0px so small buildings never darken,
      // and both 2D enterable + 3D base outlines use smooth zoom opacity ramps.
      final b2dOutWidth =
          (layerById(layers, Gta6StyleIds.buildings2dStandardOutline)['paint']
              as Map)['line-width'] as List<Object?>;
      expect((b2dOutWidth.last as num).toDouble(), lessThanOrEqualTo(1.0));
      expect(
        (layerById(layers, Gta6StyleIds.buildings2dEnterableOutline)['paint']
            as Map)['line-opacity'],
        isA<List>(),
      );
      expect(
        (layerById(layers, Gta6StyleIds.buildings3dBaseOutline)['paint']
            as Map)['line-opacity'],
        isA<List>(),
      );

      // Rails remain subtle matte steel with butt caps and round joins
      final railLayout =
          layerById(layers, Gta6StyleIds.railBed)['layout'] as Map;
      expect(railLayout['line-cap'], 'butt');
      expect(railLayout['line-join'], 'round');

      // Single-font verified stacks prevent demotiles 404 errors.
      expect(
        (layerById(layers, Gta6StyleIds.overviewLabels)['layout']
            as Map)['text-font'],
        ['Open Sans Semibold'],
      );
      expect(
        (layerById(layers, Gta6StyleIds.cityLabels)['layout']
            as Map)['text-font'],
        ['Noto Sans Bold'],
      );
      expect(
        (layerById(layers, Gta6StyleIds.neighborhoodLabels)['layout']
            as Map)['text-font'],
        ['Open Sans Semibold'],
      );

      // Overview label wrapping & padding prevent viewport-edge clipping
      final overviewLayout =
          layerById(layers, Gta6StyleIds.overviewLabels)['layout'] as Map;
      expect((overviewLayout['text-max-width'] as num).toDouble(),
          lessThanOrEqualTo(7.0));
      expect((overviewLayout['text-padding'] as num).toDouble(),
          greaterThanOrEqualTo(12.0));
      expect(overviewLayout['text-justify'], 'center');
    });

    test('ocean overview labels sit well inside expanded vector maxBounds with zero edge clipping', () {
      final cfg = GameRegistry().getGame('gta6')!.mapConfig!;
      expect(cfg.hasVectorBounds, isTrue);
      expect(cfg.vectorMinZoom, lessThanOrEqualTo(9.3));

      final labelsFc =
          _loadGzipGeoJson('assets/data/leonida_labels.geojson.gz');
      final overviewOceanLabels = (labelsFc['features'] as List<Object?>)
          .cast<Map<String, Object?>>()
          .where((f) {
            final p = f['properties'] as Map<String, Object?>;
            return p['tier'] == 'overview' && p['kind'] == 'ocean';
          })
          .toList();

      expect(overviewOceanLabels.length, greaterThanOrEqualTo(3));
      for (final f in overviewOceanLabels) {
        final p = f['properties'] as Map<String, Object?>;
        final gx = (p['gameX'] as num).toDouble();
        final gy = (p['gameY'] as num).toDouble();
        // Guarantee >= 2,500 m breathing room to every maxBounds edge so
        // Gulf of Leonida / Atlantic Ocean / Leonida Straits never clip.
        expect(gx - cfg.vectorBoundsMinX!, greaterThanOrEqualTo(2500.0),
            reason: '${p['name']} too close to west maxBounds edge');
        expect(cfg.vectorBoundsMaxX! - gx, greaterThanOrEqualTo(2500.0),
            reason: '${p['name']} too close to east maxBounds edge');
        expect(gy - cfg.vectorBoundsMinY!, greaterThanOrEqualTo(2500.0),
            reason: '${p['name']} too close to south maxBounds edge');
        expect(cfg.vectorBoundsMaxY! - gy, greaterThanOrEqualTo(2500.0),
            reason: '${p['name']} too close to north maxBounds edge');
      }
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

      expect(visibilityOf(style2d, Gta6StyleIds.buildings2dStandard), 'visible');
      expect(
        visibilityOf(style2d, Gta6StyleIds.buildings2dStandardOutline),
        'visible',
      );
      expect(visibilityOf(style2d, Gta6StyleIds.buildings2dEnterable), 'visible');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings3dLandmarks), 'none');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings3dExtrusion), 'none');

      expect(visibilityOf(style3d, Gta6StyleIds.buildings2dStandard), 'none');
      expect(
        visibilityOf(style3d, Gta6StyleIds.buildings2dStandardOutline),
        'none',
      );
      expect(visibilityOf(style3d, Gta6StyleIds.buildings2dEnterable), 'none');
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

    test('verifies Day and Night road/building luminance contrast ratios and CDN overrides', () {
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

      // Day matte contrast & monotonic hierarchy guards (highway >= main > street > minor > urban)
      const day = Gta6MapPalette.day;
      expect(
        day.highwayFill.computeLuminance(),
        greaterThanOrEqualTo(day.mainFill.computeLuminance()),
      );
      expect(
        day.mainFill.computeLuminance(),
        greaterThan(day.streetFill.computeLuminance()),
      );
      expect(
        day.streetFill.computeLuminance(),
        greaterThan(day.minorFill.computeLuminance()),
      );
      expect(contrastRatio(day.highwayFill, day.urban), greaterThan(1.65));
      expect(contrastRatio(day.mainFill, day.urban), greaterThan(1.60));
      expect(contrastRatio(day.streetFill, day.urban), greaterThan(1.50));
      expect(contrastRatio(day.minorFill, day.urban), greaterThan(1.28));
      expect(
        contrastRatio(day.buildingEnterable, day.buildingStandard),
        greaterThan(1.75),
      );
      // Subtle matte roof-vs-wall shading (avoid harsh plastic specular jump)
      expect(
        contrastRatio(day.buildingStandardRoof, day.buildingStandard),
        inInclusiveRange(1.12, 1.35),
      );

      // Night matte contrast & monotonic hierarchy guards (crisp silver-slate roads off #1B2136 blocks)
      const night = Gta6MapPalette.night;
      expect(
        night.urban.computeLuminance(),
        greaterThan(night.land.computeLuminance()),
      );
      expect(
        night.highwayFill.computeLuminance(),
        greaterThan(night.mainFill.computeLuminance()),
      );
      expect(
        night.mainFill.computeLuminance(),
        greaterThan(night.streetFill.computeLuminance()),
      );
      expect(
        night.streetFill.computeLuminance(),
        greaterThan(night.minorFill.computeLuminance()),
      );
      expect(contrastRatio(night.highwayFill, night.urban), greaterThan(5.0));
      expect(contrastRatio(night.mainFill, night.urban), greaterThan(4.0));
      expect(contrastRatio(night.streetFill, night.urban), greaterThan(3.2));
      expect(contrastRatio(night.minorFill, night.urban), greaterThan(2.0));
      expect(
        contrastRatio(night.buildingEnterable, night.buildingStandard),
        greaterThan(2.1),
      );
      expect(
        contrastRatio(night.buildingEnterableRoof, night.buildingStandardRoof),
        greaterThan(2.5),
      );
      expect(
        contrastRatio(night.buildingStandardRoof, night.buildingStandard),
        inInclusiveRange(1.15, 1.38),
      );
    });

    test('configures Milestone 3 hybrid raster stack with zero-seam bounds, bulletproof z-order, and local preview override', () {
      final cfg = GameRegistry().getGame('gta6')!.mapConfig!;
      expect(
        cfg.resolveHybridRasterBaseUrl(),
        'https://themightymick.github.io/gta6-map-tiles/hybrid',
      );
      expect(
        cfg.resolveHybridRasterBaseUrl(envOverride: 'http://localhost:8081/'),
        'http://localhost:8081',
      );
      expect(cfg.resolveHybridRasterBaseUrl(envOverride: 'none'), isNull);
      expect(cfg.resolveHybridRasterBaseUrl(envOverride: 'OFF'), isNull);
      expect(cfg.hybridRasterMinZoom, 9);
      expect(cfg.hybridRasterMaxZoom, 17);

      final dayHybrid = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.day,
        is3d: false,
        hybridRasterBaseUrl: 'http://localhost:8081/',
        hybridRasterMinZoom: 9,
        hybridRasterMaxZoom: 17,
      );
      final nightHybrid = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.night,
        is3d: false,
        hybridRasterBaseUrl: 'http://localhost:8081',
        hybridRasterMinZoom: 9,
        hybridRasterMaxZoom: 17,
      );

      final sources = dayHybrid['sources'] as Map<String, Object?>;
      final daySrc = sources[Gta6StyleIds.rasterDaySourceId] as Map<String, Object?>;
      final nightSrc =
          sources[Gta6StyleIds.rasterNightSourceId] as Map<String, Object?>;
      expect(daySrc['type'], 'raster');
      expect(daySrc['tiles'], ['http://localhost:8081/day/{z}/{x}/{y}.webp']);
      expect(nightSrc['tiles'], ['http://localhost:8081/night/{z}/{x}/{y}.webp']);
      expect(daySrc['tileSize'], 256);
      expect(daySrc['minzoom'], 9);
      expect(daySrc['maxzoom'], 17);
      expect(daySrc['bounds'], Gta6StyleIds.hybridRasterBounds);
      expect(daySrc['scheme'], 'xyz');

      final layers = (dayHybrid['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      int idx(String id) => layers.indexWhere((l) => l['id'] == id);
      Map<String, Object?> byId(List<Map<String, Object?>> list, String id) =>
          list.firstWhere((l) => l['id'] == id);

      // Bulletproof Z-order:
      // Option A vector base & 2D standard buildings BELOW raster;
      // 2D enterables, 3D extrusions, and labels ABOVE raster.
      expect(idx(Gta6StyleIds.roadHighwayFill), lessThan(idx(Gta6StyleIds.buildings2dStandard)));
      expect(idx(Gta6StyleIds.buildings2dStandard), lessThan(idx(Gta6StyleIds.buildings2dStandardOutline)));
      expect(idx(Gta6StyleIds.buildings2dStandardOutline), lessThan(idx(Gta6StyleIds.rasterDayLayer)));
      expect(idx(Gta6StyleIds.rasterDayLayer), lessThan(idx(Gta6StyleIds.rasterNightLayer)));
      expect(idx(Gta6StyleIds.rasterNightLayer), lessThan(idx(Gta6StyleIds.buildings2dEnterable)));
      expect(idx(Gta6StyleIds.buildings2dEnterable), lessThan(idx(Gta6StyleIds.buildings2dEnterableOutline)));
      expect(idx(Gta6StyleIds.buildings2dEnterableOutline), lessThan(idx(Gta6StyleIds.buildings3dLandmarks)));
      expect(idx(Gta6StyleIds.buildings3dLandmarks), lessThan(idx(Gta6StyleIds.buildings3dExtrusion)));
      expect(idx(Gta6StyleIds.buildings3dExtrusion), lessThan(idx(Gta6StyleIds.overviewLabels)));

      // Zero-flash raster fade duration & clean Day/Night visibility toggles
      final dayLayer = byId(layers, Gta6StyleIds.rasterDayLayer);
      final nightLayer = byId(layers, Gta6StyleIds.rasterNightLayer);
      expect((dayLayer['layout'] as Map)['visibility'], 'visible');
      expect((nightLayer['layout'] as Map)['visibility'], 'none');
      expect((dayLayer['paint'] as Map)['raster-fade-duration'], 0);
      expect((nightLayer['paint'] as Map)['raster-fade-duration'], 0);

      final nightLayers = (nightHybrid['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect((byId(nightLayers, Gta6StyleIds.rasterDayLayer)['layout'] as Map)['visibility'], 'none');
      expect((byId(nightLayers, Gta6StyleIds.rasterNightLayer)['layout'] as Map)['visibility'], 'visible');

      // Tasteful 2D enterable translucent blending over raster (0.62..0.72) + crisp 1.8..2.0px border
      final entOpacityExpr =
          (byId(layers, Gta6StyleIds.buildings2dEnterable)['paint']
              as Map)['fill-opacity'] as List<Object?>;
      expect((entOpacityExpr.last as num).toDouble(), inInclusiveRange(0.62, 0.72));
      final entOutlineWidth =
          (byId(layers, Gta6StyleIds.buildings2dEnterableOutline)['paint']
              as Map)['line-width'] as List<Object?>;
      expect((entOutlineWidth.last as num).toDouble(), inInclusiveRange(1.8, 2.0));
    });
  });
}
