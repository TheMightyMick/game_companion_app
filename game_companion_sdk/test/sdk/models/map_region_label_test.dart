import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/models/map_region_label.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';

void main() {
  group('MapRegionLabel', () {
    test('parses JSON and evaluates zoom visibility thresholds accurately', () {
      final region = MapRegionLabel.fromJson({
        'id': 'vice_city',
        'name': 'Vice City',
        'tier': 'region',
        'gameX': 2600.0,
        'gameY': -1800.0,
        'minZoom': 0.0,
        'maxZoom': 3.5,
      });

      final district = MapRegionLabel.fromJson({
        'id': 'vc_international_airport',
        'name': 'VC International Airport',
        'tier': 'district',
        'gameX': 600.0,
        'gameY': -2800.0,
        'minZoom': 4.5,
        'maxZoom': 7.0,
      });

      expect(region.tier, MapLabelTier.region);
      expect(district.tier, MapLabelTier.district);

      // Overview zoom (0.0, 1.5, 3.5): only region visible
      for (final z in [0.0, 1.5, 3.5]) {
        expect(region.isVisibleAtZoom(z), isTrue, reason: 'region at z=$z');
        expect(district.isVisibleAtZoom(z), isFalse, reason: 'district at z=$z');
      }

      // Transition gap (4.0): neither visible to prevent overlap clutter
      expect(region.isVisibleAtZoom(4.0), isFalse);
      expect(district.isVisibleAtZoom(4.0), isFalse);

      // Street/building zoom (4.5, 5.5, 7.0): only district visible
      for (final z in [4.5, 5.5, 7.0]) {
        expect(region.isVisibleAtZoom(z), isFalse, reason: 'region at z=$z');
        expect(district.isVisibleAtZoom(z), isTrue, reason: 'district at z=$z');
      }

      final all = [region, district];
      expect(visibleLabelsForZoom(all, 1.5).map((l) => l.id), ['vice_city']);
      expect(visibleLabelsForZoom(all, 4.0), isEmpty);
      expect(
        visibleLabelsForZoom(all, 5.5).map((l) => l.id),
        ['vc_international_airport'],
      );
    });

    test('bundled assets/data/gta6_map_labels.json contains valid overview and district labels within GTA 6 bounds', () {
      final raw = File('assets/data/gta6_map_labels.json').readAsStringSync();
      final decoded = json.decode(raw) as List<dynamic>;
      final labels = decoded
          .cast<Map<String, dynamic>>()
          .map(MapRegionLabel.fromJson)
          .toList();

      final gta6Map = GameRegistry().getGame('gta6')!.mapConfig!;
      expect(gta6Map.labelsDataFile, 'assets/data/gta6_map_labels.json');
      expect(GameRegistry().getGame('gtav')!.mapConfig!.labelsDataFile, isNull);

      final names = labels.map((l) => l.name).toSet();
      expect(
        names,
        containsAll([
          'Port Gellhorn',
          'Kelly County',
          'Leonard County',
          'Vice-Dale County',
          'Vice City',
          'Ambrosia',
          'Mariana County',
          'Grassrivers',
          'Leonida Keys',
          'VC International Airport',
          'Salton',
          'Tequesta',
        ]),
      );

      for (final label in labels) {
        expect(label.id, isNotEmpty);
        expect(label.name, isNotEmpty);
        expect(label.gameX, inInclusiveRange(gta6Map.baseMapLeftX!, gta6Map.baseMapRightX!));
        expect(label.gameY, inInclusiveRange(gta6Map.baseMapBottomY!, gta6Map.baseMapTopY!));
        if (label.tier == MapLabelTier.region) {
          expect(label.maxZoom, 3.5);
        } else {
          expect(label.minZoom, 4.5);
        }
      }

      // Ensure gta6_map_pois.json remains decoupled from region labels (no region label IDs).
      final poisRaw = File('assets/data/gta6_map_pois.json').readAsStringSync().trim();
      final poisDecoded = (json.decode(poisRaw) as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(poisDecoded, isNotEmpty);
      final labelIds = labels.map((l) => l.id).toSet();
      for (final poi in poisDecoded) {
        expect(labelIds.contains(poi['id']), isFalse);
      }
    });
  });
}
