import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/game_coordinate_projection.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/gta6_map_style.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/gta6_poi_geojson_builder.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/vector_map_viewport.dart';
import 'package:maplibre/maplibre.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Gta6PoiSpriteKeys', () {
    test('generates deterministic sprite IDs for all 4 states and personal-note variants', () {
      expect(
        Gta6PoiSpriteKeys.poiSpriteId(
          'clothing_stores',
          isCollected: false,
          isSelected: false,
          hasNote: false,
        ),
        'poi_clothing_stores_default',
      );
      expect(
        Gta6PoiSpriteKeys.poiSpriteId(
          'clothing_stores',
          isCollected: true,
          isSelected: false,
          hasNote: false,
        ),
        'poi_clothing_stores_found',
      );
      expect(
        Gta6PoiSpriteKeys.poiSpriteId(
          'clothing_stores',
          isCollected: false,
          isSelected: false,
          hasNote: true,
        ),
        'poi_clothing_stores_default_noted',
      );
      expect(
        Gta6PoiSpriteKeys.poiSpriteId(
          'clothing_stores',
          isCollected: true,
          isSelected: false,
          hasNote: true,
        ),
        'poi_clothing_stores_found_noted',
      );
      expect(
        Gta6PoiSpriteKeys.poiSpriteId(
          'clothing_stores',
          isCollected: false,
          isSelected: true,
          hasNote: false,
        ),
        'poi_clothing_stores_selected',
      );
      expect(
        Gta6PoiSpriteKeys.poiSpriteId(
          'clothing_stores',
          isCollected: true,
          isSelected: true,
          hasNote: true,
        ),
        'poi_clothing_stores_selected_found_noted',
      );
      expect(
        Gta6PoiSpriteKeys.customPinSpriteId('star', '#FF448AFF'),
        'pin_star_FF448AFF',
      );
      expect(
        Gta6PoiSpriteKeys.customPinSpriteId('push_pin', '448aff'),
        'pin_push_pin_FF448AFF',
      );
    });
  });

  group('Gta6PoiGeoJsonBuilder', () {
    const proj = GameCoordinateProjection.gta6;

    final samplePois = <VectorMapPoiData>[
      const VectorMapPoiData(
        id: 'poi_a',
        name: 'Ocean Beach Customs',
        category: 'shops_customization',
        subCategory: 'vehicle_workshops',
        gameX: 800.0,
        gameY: -400.0,
        color: Color(0xFFFF9100),
        icon: Icons.build,
        isCollected: false,
        hasPersonalNote: true,
      ),
      const VectorMapPoiData(
        id: 'poi_b',
        name: 'Hidden Package #001',
        category: 'collectibles_secrets',
        subCategory: 'collectibles',
        gameX: -2500.0,
        gameY: 1200.0,
        color: Color(0xFF00E676),
        icon: Icons.auto_awesome,
        isCollected: true,
        hasPersonalNote: false,
      ),
      const VectorMapPoiData(
        id: 'poi_c',
        name: 'Selected Stunt Jump',
        category: 'activities',
        subCategory: 'challenges',
        gameX: -6800.0,
        gameY: 1800.0,
        color: Color(0xFF7C4DFF),
        icon: Icons.flight,
        isCollected: false,
        isSelected: true,
        hasPersonalNote: false,
      ),
    ];

    test('isolates featured/selected POI from clustered source and round-trips coordinates accurately', () {
      final featured = Gta6PoiGeoJsonBuilder.resolveFeaturedPoi(samplePois);
      expect(featured?.id, 'poi_c');

      final clustered = jsonDecode(
        Gta6PoiGeoJsonBuilder.buildClusteredPoisGeoJson(
          pois: samplePois,
          projection: proj,
          excludedFeaturedId: featured?.id,
        ),
      ) as Map<String, dynamic>;

      final features =
          (clustered['features'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(features.length, 2);
      expect(features.map((f) => f['id']), ['poi_a', 'poi_b']);

      // Unselected POI with note carries `_noted` sprite ID
      final propsA = features[0]['properties'] as Map<String, dynamic>;
      expect(propsA['iconId'], 'poi_vehicle_workshops_default_noted');
      expect(propsA['hasNote'], isTrue);
      expect(propsA['sortKey'], 2);

      // Collected POI carries `_found` sprite ID and lower sort priority
      final propsB = features[1]['properties'] as Map<String, dynamic>;
      expect(propsB['iconId'], 'poi_collectibles_found');
      expect(propsB['collected'], isTrue);
      expect(propsB['sortKey'], 1);

      // Coordinates round-trip cleanly back to exact in-game meters
      final coordsA = ((features[0]['geometry'] as Map)['coordinates'] as List)
          .cast<num>();
      final backA = proj.geographicToGame(
        Geographic(lon: coordsA[0].toDouble(), lat: coordsA[1].toDouble()),
      );
      expect(backA.gameX, closeTo(800.0, 0.05));
      expect(backA.gameY, closeTo(-400.0, 0.05));

      // Selected source contains strictly the featured POI with selected sprite
      final selected = jsonDecode(
        Gta6PoiGeoJsonBuilder.buildSelectedPoiGeoJson(
          featuredPoi: featured,
          projection: proj,
        ),
      ) as Map<String, dynamic>;
      final selFeatures =
          (selected['features'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(selFeatures.length, 1);
      expect(selFeatures.first['id'], 'poi_c');
      expect(
        (selFeatures.first['properties'] as Map)['iconId'],
        'poi_challenges_selected',
      );
      expect(
        (selFeatures.first['properties'] as Map)['accentColor'],
        '#7c4dff',
      );
    });

    test('serializes unclustered custom pins accurately', () {
      const pins = <VectorMapCustomPinData>[
        VectorMapCustomPinData(
          id: 'custom_1',
          title: 'Rooftop Helipad',
          gameX: 120.5,
          gameY: -340.2,
          iconKey: 'star',
          colorHex: '#FFFF8A44',
          icon: Icons.star,
          color: Color(0xFFFF8A44),
        ),
      ];
      final decoded = jsonDecode(
        Gta6PoiGeoJsonBuilder.buildCustomPinsGeoJson(
          pins: pins,
          projection: proj,
        ),
      ) as Map<String, dynamic>;
      final features =
          (decoded['features'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(features.length, 1);
      expect(features.first['id'], 'custom_1');
      expect(
        (features.first['properties'] as Map)['iconId'],
        'pin_star_FFFF8A44',
      );
    });
  });

  group('Gta6PoiHitResolver & Gta6ClusterZoomMath', () {
    test('enforces strict tap priority (Selected > Custom Pin > POI > Cluster > Empty) and breaks ties by distance', () {
      expect(Gta6PoiHitResolver.kMobileTouchTargetDp, greaterThanOrEqualTo(44.0));

      // Selected wins over closer custom pin, POI, and cluster
      final resSelected = Gta6PoiHitResolver.resolve([
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiClustersCircle,
          properties: {'cluster_id': 7, 'point_count': 12},
          screenDistancePx: 1.0,
        ),
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiUnclusteredSymbol,
          properties: {'id': 'poi_near'},
          screenDistancePx: 2.0,
        ),
        const PoiHitCandidate(
          layerId: Gta6StyleIds.customPinsSymbol,
          properties: {'id': 'pin_near'},
          screenDistancePx: 3.0,
        ),
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiSelectedSymbol,
          properties: {'id': 'poi_selected'},
          screenDistancePx: 18.0,
        ),
      ]);
      expect(resSelected, isA<PoiTapSelected>());
      expect((resSelected as PoiTapSelected).poiId, 'poi_selected');

      // Custom pin wins over individual POI
      final resPin = Gta6PoiHitResolver.resolve([
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiUnclusteredSymbol,
          properties: {'id': 'poi_near'},
          screenDistancePx: 1.0,
        ),
        const PoiHitCandidate(
          layerId: Gta6StyleIds.customPinsSymbol,
          properties: {'id': 'pin_1'},
          screenDistancePx: 14.0,
        ),
      ]);
      expect(resPin, isA<PoiTapCustomPin>());
      expect((resPin as PoiTapCustomPin).pinId, 'pin_1');

      // Nearest individual POI wins tie within same tier when not physically stacked
      final resPoi = Gta6PoiHitResolver.resolve([
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiUnclusteredSymbol,
          properties: {'id': 'poi_far'},
          screenDistancePx: 19.5,
          screenX: 119.5,
          screenY: 100.0,
        ),
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiUnclusteredSymbol,
          properties: {'id': 'poi_closest'},
          screenDistancePx: 4.2,
          screenX: 104.2,
          screenY: 100.0,
        ),
      ]);
      expect(resPoi, isA<PoiTapIndividual>());
      expect((resPoi as PoiTapIndividual).poiId, 'poi_closest');

      // Co-located unclustered POIs within 10dp return PoiTapStacked so no leaf is trapped
      final resStacked = Gta6PoiHitResolver.resolve([
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiUnclusteredSymbol,
          properties: {'id': 'poi_top'},
          screenDistancePx: 2.0,
          screenX: 102.0,
          screenY: 100.0,
        ),
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiUnclusteredSymbol,
          properties: {'id': 'poi_under'},
          screenDistancePx: 3.0,
          screenX: 103.0,
          screenY: 100.5,
        ),
      ]);
      expect(resStacked, isA<PoiTapStacked>());
      expect((resStacked as PoiTapStacked).poiIds, ['poi_top', 'poi_under']);

      // Cluster hit returns cluster metadata
      final resCluster = Gta6PoiHitResolver.resolve([
        const PoiHitCandidate(
          layerId: Gta6StyleIds.poiClustersCount,
          properties: {'cluster_id': 42, 'point_count': 28},
          screenDistancePx: 5.0,
          lon: 0.01,
          lat: -0.02,
        ),
      ]);
      expect(resCluster, isA<PoiTapCluster>());
      expect((resCluster as PoiTapCluster).clusterId, 42);
      expect(resCluster.pointCount, 28);

      // Empty hit resolves cleanly
      expect(Gta6PoiHitResolver.resolve(const []), isA<PoiTapEmpty>());
    });

    test('single-tap cluster break always steps above boundary rounding and detects stacked leaves at maxZoom', () {
      // Expansion zoom +0.5 prevents boundary rounding from keeping cluster intact
      expect(
        Gta6ClusterZoomMath.computeExpansionZoom(
          currentZoom: 12.0,
          reportedExpansionZoom: 13.0,
          minZoom: 9.2,
          maxZoom: 18.5,
        ),
        13.5,
      );
      // Guarantees at least +1.0 step even if reportedExpansionZoom <= currentZoom
      expect(
        Gta6ClusterZoomMath.computeExpansionZoom(
          currentZoom: 13.2,
          reportedExpansionZoom: 13.0,
          minZoom: 9.2,
          maxZoom: 18.5,
        ),
        14.2,
      );
      // Clamps safely to maxZoom
      expect(
        Gta6ClusterZoomMath.computeExpansionZoom(
          currentZoom: 17.8,
          reportedExpansionZoom: 21.0,
          minZoom: 9.2,
          maxZoom: 18.5,
        ),
        18.5,
      );
      // Detects stacked leaves at/near maxZoom so stacked picker opens cleanly
      expect(
        Gta6ClusterZoomMath.shouldInspectStackedLeaves(
          currentZoom: 18.4,
          reportedExpansionZoom: 20.0,
          maxZoom: 18.5,
        ),
        isTrue,
      );
      expect(
        Gta6ClusterZoomMath.shouldInspectStackedLeaves(
          currentZoom: 12.0,
          reportedExpansionZoom: 14.0,
          maxZoom: 18.5,
        ),
        isFalse,
      );
    });
  });

  group('Milestone 4 MapLibre GPU POI Layer Stack & WCAG Cluster Contrast', () {
    test('places GPU POI, cluster, custom-pin, and selected layers strictly above 3D buildings and labels with viewport alignment', () {
      final style = Gta6MapStyleBuilder.buildStyleMap(
        theme: Gta6MapTheme.day,
        is3d: true,
      );
      final sources = style['sources'] as Map<String, Object?>;

      final poiSrc = sources[Gta6StyleIds.poisSourceId] as Map<String, Object?>;
      expect(poiSrc['type'], 'geojson');
      expect(poiSrc['cluster'], isTrue);
      expect(poiSrc['clusterRadius'], Gta6StyleIds.poiClusterRadius);
      expect(poiSrc['clusterMaxZoom'], Gta6StyleIds.poiClusterMaxZoom);
      expect(poiSrc['clusterMinPoints'], Gta6StyleIds.poiClusterMinPoints);

      final customSrc =
          sources[Gta6StyleIds.customPinsSourceId] as Map<String, Object?>;
      expect(customSrc['cluster'], isFalse);

      final selectedSrc =
          sources[Gta6StyleIds.poiSelectedSourceId] as Map<String, Object?>;
      expect(selectedSrc['cluster'], isFalse);

      final layers =
          (style['layers'] as List<Object?>).cast<Map<String, Object?>>();
      int idx(String id) => layers.indexWhere((l) => l['id'] == id);
      Map<String, Object?> byId(String id) =>
          layers.firstWhere((l) => l['id'] == id);

      // Strict z-order: 3D extrusions < labels < clusters < unclustered POIs < custom pins < selected
      expect(
        idx(Gta6StyleIds.buildings3dExtrusion),
        lessThan(idx(Gta6StyleIds.neighborhoodLabels)),
      );
      expect(
        idx(Gta6StyleIds.neighborhoodLabels),
        lessThan(idx(Gta6StyleIds.poiClustersHalo)),
      );
      expect(
        idx(Gta6StyleIds.poiClustersHalo),
        lessThan(idx(Gta6StyleIds.poiClustersCircle)),
      );
      expect(
        idx(Gta6StyleIds.poiClustersCircle),
        lessThan(idx(Gta6StyleIds.poiClustersCount)),
      );
      expect(
        idx(Gta6StyleIds.poiClustersCount),
        lessThan(idx(Gta6StyleIds.poiUnclusteredSymbol)),
      );
      expect(
        idx(Gta6StyleIds.poiUnclusteredSymbol),
        lessThan(idx(Gta6StyleIds.customPinsSymbol)),
      );
      expect(
        idx(Gta6StyleIds.customPinsSymbol),
        lessThan(idx(Gta6StyleIds.poiSelectedHalo)),
      );
      expect(
        idx(Gta6StyleIds.poiSelectedHalo),
        lessThan(idx(Gta6StyleIds.poiSelectedSymbol)),
      );

      // Viewport-aligned billboards across all 3 symbol layers
      for (final symId in const [
        Gta6StyleIds.poiUnclusteredSymbol,
        Gta6StyleIds.customPinsSymbol,
        Gta6StyleIds.poiSelectedSymbol,
      ]) {
        final layout = byId(symId)['layout'] as Map<String, Object?>;
        expect(layout['icon-pitch-alignment'], 'viewport');
        expect(layout['icon-rotation-alignment'], 'viewport');
        expect(layout['icon-allow-overlap'], isTrue);
        expect(layout['icon-ignore-placement'], isTrue);
      }

      // Viewport-aligned cluster circles
      for (final circleId in const [
        Gta6StyleIds.poiClustersHalo,
        Gta6StyleIds.poiClustersCircle,
        Gta6StyleIds.poiSelectedHalo,
      ]) {
        final paint = byId(circleId)['paint'] as Map<String, Object?>;
        expect(paint['circle-pitch-alignment'], 'viewport');
        expect(paint['circle-pitch-scale'], 'viewport');
      }
    });

    test('locks WCAG AA >= 4.5:1 text contrast on every Day and Night cluster step', () {
      for (final theme in Gta6MapTheme.values) {
        final p = Gta6MapPalette.forTheme(theme);
        for (final (tierName, fill) in [
          ('tier1 (<10)', p.clusterTier1Fill),
          ('tier2 (10..49)', p.clusterTier2Fill),
          ('tier3 (50..199)', p.clusterTier3Fill),
          ('tier4 (200+)', p.clusterTier4Fill),
        ]) {
          final ratio = _contrastRatio(p.clusterText, fill);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '$theme cluster $tierName must meet WCAG AA >= 4.5:1 (got ${ratio.toStringAsFixed(2)}:1)',
          );
        }
      }
    });
  });
}
