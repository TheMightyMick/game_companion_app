import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/models/wiki_item.dart';

void main() {
  group('WikiItem', () {
    test('fromJson deserializes correctly', () {
      final json = {
        'id': 'v_adder',
        'title': 'Adder',
        'category': 'Vehicles',
        'stats': {
          'Speed': 0.85,
          'Acceleration': 0.80,
        },
        'description': 'A very fast supercar.',
        'thumbnailUrl': 'https://example.com/adder.png'
      };

      final item = WikiItem.fromJson(json);

      expect(item.id, 'v_adder');
      expect(item.title, 'Adder');
      expect(item.category, 'Vehicles');
      expect(item.description, 'A very fast supercar.');
      expect(item.thumbnailUrl, 'https://example.com/adder.png');
      expect(item.stats, isA<Map<String, dynamic>>());
      expect(item.stats['Speed'], 0.85);
      expect(item.stats['Acceleration'], 0.80);
      expect(item.locationPoiIds, isEmpty);
      expect(item.price, isNull);
      expect(item.currency, isNull);
      expect(item.region, isNull);
      expect(item.metadata, isEmpty);
    });

    test('fromJson handles missing values safely', () {
      final json = <String, dynamic>{};

      final item = WikiItem.fromJson(json);

      expect(item.id, '');
      expect(item.title, 'Unknown');
      expect(item.category, 'Uncategorized');
      expect(item.description, '');
      expect(item.thumbnailUrl, '');
      expect(item.stats, isEmpty);
      expect(item.effectivePoiIds, isEmpty);
    });

    test('fromJson parses GTA VI clothing/style/activity fields cleanly', () {
      final item = WikiItem.fromJson({
        'id': 'cloth_vice_linen',
        'title': 'Ocean Drive Linen Shirt',
        'category': 'Clothing',
        'subCategory': 'Beach & Resort',
        'stats': {'Style': 'Resort', 'UnlockRank': 1},
        'description': 'Light pastel button-down.',
        'thumbnailUrl': 'assets/media/gta6/clothing/linen.webp',
        'locationPoiIds': ['poi_store_1', 'poi_store_2'],
        'price': 1250.0,
        'currency': 'USD',
        'region': 'Vice Beach',
        'metadata': {'brand': 'Didier Sachs', 'colors': ['Coral', 'Mint']},
      });

      expect(item.price, 1250);
      expect(item.currency, 'USD');
      expect(item.region, 'Vice Beach');
      expect(item.locationPoiIds, equals(['poi_store_1', 'poi_store_2']));
      expect(item.metadata['brand'], 'Didier Sachs');
      expect(item.effectivePoiIds, equals(['poi_store_1', 'poi_store_2']));
    });

    test('effectivePoiIds merges relatedPoiId and locationPoiIds, trims, and deduplicates', () {
      const item = WikiItem(
        id: 'act_race_1',
        title: 'Causeway Sprint',
        category: 'Activities',
        description: 'Street race across Vice Causeway.',
        thumbnailUrl: '',
        relatedPoiId: '  poi_a  ',
        locationPoiIds: ['', '   ', 'poi_b', 'poi_a', ' poi_c ', 'poi_b'],
      );

      expect(item.effectivePoiIds, equals(['poi_a', 'poi_b', 'poi_c']));
    });

    test('toJson -> fromJson round-trip preserves all 15 fields', () {
      const original = WikiItem(
        id: 'style_fade_01',
        title: 'Leonida Taper Fade',
        category: 'Styles',
        subCategory: 'Hairstyles',
        stats: {'Length': 'Short', 'Appeal': 4},
        description: 'Crisp fade available at Vice Beach salons.',
        thumbnailUrl: 'assets/media/gta6/styles/fade.webp',
        acquisitionTips: ['Visit any Salon & Barber'],
        spawnLocations: ['Vice Beach', 'Downtown Vice City'],
        relatedPoiId: 'poi_salon_1',
        locationPoiIds: ['poi_salon_1', 'poi_salon_2'],
        price: 350,
        currency: 'USD',
        region: 'Vice City',
        metadata: {'unisex': true, 'shopType': 'salons_barbers'},
      );

      final decoded = WikiItem.fromJson(original.toJson());
      expect(decoded.id, original.id);
      expect(decoded.title, original.title);
      expect(decoded.category, original.category);
      expect(decoded.subCategory, original.subCategory);
      expect(decoded.stats, original.stats);
      expect(decoded.description, original.description);
      expect(decoded.thumbnailUrl, original.thumbnailUrl);
      expect(decoded.acquisitionTips, original.acquisitionTips);
      expect(decoded.spawnLocations, original.spawnLocations);
      expect(decoded.relatedPoiId, original.relatedPoiId);
      expect(decoded.locationPoiIds, original.locationPoiIds);
      expect(decoded.price, original.price);
      expect(decoded.currency, original.currency);
      expect(decoded.region, original.region);
      expect(decoded.metadata, original.metadata);
    });

    test('All bundled gtav_vehicles.json and gtav_weapons.json parse cleanly', () {
      for (final path in [
        'assets/data/gtav_vehicles.json',
        'assets/data/gtav_weapons.json',
      ]) {
        final decoded =
            json.decode(File(path).readAsStringSync()) as List<dynamic>;
        expect(decoded, isNotEmpty);
        for (final entry in decoded) {
          final item = WikiItem.fromJson(entry as Map<String, dynamic>);
          expect(item.id, isNotEmpty);
          expect(item.title, isNotEmpty);
        }
      }
    });
  });
}
