import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/gta6_map_style.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';

void main() {
  group('GTA 6 Vector Prototype GeoJSON & Repo Invariants', () {
    test('assets/data/gta6_map_pois.json remains strictly empty ([])', () {
      final raw = File('assets/data/gta6_map_pois.json').readAsStringSync().trim();
      expect(raw, '[]');
    });

    test('GTA V manifest remains untouched on MapEngine.flutterMap', () {
      final registry = GameRegistry();
      final gtav = registry.getGame('gtav')!;
      final gta6 = registry.getGame('gta6')!;

      expect(gtav.mapConfig!.engine, MapEngine.flutterMap);
      expect(gtav.mapConfig!.defaultLayerId, 'road');
      expect(gtav.mapConfig!.layers.map((l) => l.id), ['road', 'satellite', 'atlas']);

      expect(gta6.mapConfig!.engine, MapEngine.mapLibre);
      expect(gta6.mapConfig!.defaultLayerId, 'day');
      expect(gta6.mapConfig!.layers.map((l) => l.id), ['day', 'night']);
    });

    test('gta6_vector_prototype.geojson has valid schema, Leonida silhouette, Vice City roads, 3D buildings, and labels', () {
      final file = File('assets/data/gta6_vector_prototype.geojson');
      expect(file.existsSync(), isTrue);

      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      expect(decoded['type'], 'FeatureCollection');
      final features = (decoded['features'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(features.length, greaterThan(80));

      int landCount = 0;
      int waterwayCount = 0;
      int pierCount = 0;
      int poolCount = 0;
      int runwayCount = 0;
      int roadCount = 0;
      int bridgeCount = 0;
      int buildingCount = 0;
      int enterableCount = 0;
      int elevatedTierCount = 0;
      int helipadCount = 0;
      int regionLabelCount = 0;
      int districtLabelCount = 0;

      for (final f in features) {
        final props = f['properties'] as Map<String, Object?>;
        final geom = f['geometry'] as Map<String, Object?>;
        final geomType = geom['type'] as String;
        final cls = props['class'] as String?;

        if (geomType == 'Polygon') {
          final rings = geom['coordinates'] as List<Object?>;
          final outer = rings.first as List<Object?>;
          expect(outer.length, greaterThanOrEqualTo(4));
          expect(outer.first, equals(outer.last),
              reason: 'Polygon ${f['id']} outer ring must be closed');
        }

        switch (cls) {
          case 'land':
            landCount++;
          case 'waterway':
            waterwayCount++;
          case 'pier':
            pierCount++;
          case 'pool':
            poolCount++;
          case 'runway':
            runwayCount++;
          case 'road':
            roadCount++;
            if (props['bridge'] == true) bridgeCount++;
          case 'building':
            buildingCount++;
            expect(props['height'], isA<num>());
            expect((props['height'] as num), greaterThan(0));
            expect(props['min_height'], isA<num>());
            expect(props['enterable'], isA<bool>());
            if (props['enterable'] == true) enterableCount++;
            if ((props['min_height'] as num) > 0) elevatedTierCount++;
            if (props['building_type'] == 'helipad') helipadCount++;
          case 'label':
            if (props['tier'] == 'region') regionLabelCount++;
            if (props['tier'] == 'district') districtLabelCount++;
        }
      }

      // Macro Leonida landmass + Vice Beach + Starfish + Marina + 6 Leonida Keys
      expect(landCount, greaterThanOrEqualTo(10));
      expect(waterwayCount, greaterThanOrEqualTo(4));
      expect(pierCount, greaterThanOrEqualTo(4));
      expect(poolCount, greaterThanOrEqualTo(3));
      expect(runwayCount, greaterThanOrEqualTo(2));
      expect(roadCount, greaterThanOrEqualTo(25));
      expect(bridgeCount, greaterThanOrEqualTo(4));
      expect(buildingCount, greaterThanOrEqualTo(40));
      expect(enterableCount, greaterThanOrEqualTo(10));
      expect(elevatedTierCount, greaterThanOrEqualTo(10));
      expect(helipadCount, greaterThanOrEqualTo(2));
      expect(regionLabelCount, greaterThanOrEqualTo(9));
      expect(districtLabelCount, greaterThanOrEqualTo(6));
    });
  });

  group('Gta6MapStyleBuilder', () {
    test('encodes exact Night palette high-contrast colors and verified fontstacks', () {
      final style = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.night,
        is3d: false,
      );

      expect(style['version'], 8);
      expect(style['glyphs'], Gta6StyleIds.glyphsUrl);

      final layers = (style['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      Map<String, Object?> layerById(String id) =>
          layers.firstWhere((l) => l['id'] == id);

      expect(
        (layerById(Gta6StyleIds.background)['paint'] as Map)['background-color'],
        '#2e356b',
      );
      expect(
        (layerById(Gta6StyleIds.land)['paint'] as Map)['fill-color'],
        '#161a2c',
      );
      expect(
        (layerById(Gta6StyleIds.waterway)['paint'] as Map)['fill-color'],
        '#394078',
      );
      expect(
        (layerById(Gta6StyleIds.roadHighwayFill)['paint'] as Map)['line-color'],
        '#7d8498',
      );
      expect(
        (layerById(Gta6StyleIds.roadLocalFill)['paint'] as Map)['line-color'],
        '#60687e',
      );
      expect(
        (layerById(Gta6StyleIds.buildings2dEnterableOutline)['paint']
            as Map)['line-color'],
        '#5a93d6',
      );

      // Single-font verified stacks prevent demotiles 404 errors.
      expect(
        (layerById(Gta6StyleIds.regionLabels)['layout'] as Map)['text-font'],
        ['Open Sans Semibold'],
      );
      expect(
        (layerById(Gta6StyleIds.districtLabels)['layout'] as Map)['text-font'],
        ['Noto Sans Bold'],
      );
    });

    test('toggles flat 2D building layers vs extruded 3D layers cleanly', () {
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

      // 2D mode: flat footprints visible, 3D extrusion hidden (zero edge lean)
      expect(visibilityOf(style2d, Gta6StyleIds.buildings2dFill), 'visible');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings2dOutline), 'visible');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings3dExtrusion), 'none');
      expect(visibilityOf(style2d, Gta6StyleIds.buildings3dBaseOutline), 'none');

      // 3D mode: flat footprints hidden, 3D extrusion + base outline visible
      expect(visibilityOf(style3d, Gta6StyleIds.buildings2dFill), 'none');
      expect(visibilityOf(style3d, Gta6StyleIds.buildings2dOutline), 'none');
      expect(visibilityOf(style3d, Gta6StyleIds.buildings3dExtrusion), 'visible');
      expect(
        visibilityOf(style3d, Gta6StyleIds.buildings3dBaseOutline),
        'visible',
      );

      final extLayer = (style3d['layers'] as List<Object?>)
          .cast<Map<String, Object?>>()
          .firstWhere((l) => l['id'] == Gta6StyleIds.buildings3dExtrusion);
      final extPaint = extLayer['paint'] as Map;
      expect(extPaint['fill-extrusion-vertical-gradient'], isTrue);
      expect(extPaint['fill-extrusion-roof-color'], isNotNull);

      // 2D buildings sort by min_height so stepped skyscraper tiers & helipads stack cleanly
      final b2dLayer = (style2d['layers'] as List<Object?>)
          .cast<Map<String, Object?>>()
          .firstWhere((l) => l['id'] == Gta6StyleIds.buildings2dFill);
      expect((b2dLayer['layout'] as Map)['fill-sort-key'], isNotNull);

      // Elevated bridges carry dedicated dashed centerline markings above the deck
      final bridgeCenter = (style3d['layers'] as List<Object?>)
          .cast<Map<String, Object?>>()
          .where((l) => l['id'] == Gta6StyleIds.roadBridgeCenterline);
      expect(bridgeCenter.length, 1);
    });

    test('supports Milestone 2 PMTiles vector source & source-layer wiring', () {
      final style = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.day,
        is3d: true,
        pmTilesUrl: 'pmtiles://https://cdn.example.com/leonida.pmtiles',
        sourceLayer: 'leonida',
      );

      final sources = style['sources'] as Map<String, Object?>;
      final vecSource = sources[Gta6StyleIds.sourceId] as Map<String, Object?>;
      expect(vecSource['type'], 'vector');
      expect(vecSource['url'], 'pmtiles://https://cdn.example.com/leonida.pmtiles');

      final layers = (style['layers'] as List<Object?>)
          .cast<Map<String, Object?>>();
      final landLayer = layers.firstWhere((l) => l['id'] == Gta6StyleIds.land);
      expect(landLayer['source-layer'], 'leonida');
    });

    test('typed wall and roof expressions differentiate enterables, crowns, and helipads cleanly', () {
      for (final theme in Gta6MapTheme.values) {
        final palette = Gta6MapPalette.forTheme(theme);
        final wallJson =
            Gta6MapStyleBuilder.buildingColorExpression(palette).toJson();
        final roofJson =
            Gta6MapStyleBuilder.buildingRoofColorExpression(palette).toJson();

        expect(wallJson, isA<List<Object?>>());
        expect(roofJson, isA<List<Object?>>());
        expect((wallJson as List).first, 'case');
        expect((roofJson as List).first, 'case');
        // Distinct roof vs. wall colors improve 3D architectural readability
        expect(palette.buildingStandardRoof, isNot(equals(palette.buildingStandard)));
        expect(palette.buildingEnterableRoof, isNot(equals(palette.buildingEnterable)));
      }

      // Verify Night road contrast against deep navy land (#161A2C)
      const night = Gta6MapPalette.night;
      expect(
        night.highwayFill.computeLuminance(),
        greaterThan(night.land.computeLuminance() * 8.0),
      );
      expect(
        night.localFill.computeLuminance(),
        greaterThan(night.land.computeLuminance() * 5.0),
      );
      expect(
        night.buildingEnterableHighlight.computeLuminance(),
        greaterThan(night.buildingStandard.computeLuminance() * 2.5),
      );
    });
  });
}
