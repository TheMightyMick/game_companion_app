import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/models/map_poi.dart';

void main() {
  test('MapPointOfInterest.fromJson parses legacy GTAV payload correctly', () {
    final json = {
      'id': 'test_id',
      'name': 'Test POI',
      'category': 'collectibles',
      'subCategory': 'parts',
      'gameX': 100.5,
      'gameY': 200.5,
      'description': 'desc',
      'imageUrl': null,
      'isCollectable': true,
    };

    final poi = MapPointOfInterest.fromJson(json);

    expect(poi.id, 'test_id');
    expect(poi.name, 'Test POI');
    expect(poi.category, 'collectibles');
    expect(poi.gameX, 100.5);
    expect(poi.gameY, 200.5);
    expect(poi.isCollectable, true);
    expect(poi.wikiItemId, isNull);
    expect(poi.region, isNull);
    expect(poi.tags, isEmpty);
    expect(poi.metadata, isEmpty);
  });

  test('MapPointOfInterest.fromJson parses extended GTA VI fields and snake_case aliases', () {
    final json = {
      'id': 'vice_shop_01',
      'name': 'Ocean View Customs',
      'category': 'shops_customization',
      'subCategory': 'vehicle_workshops',
      'gameX': 4120.5,
      'gameY': 3210.0,
      'description': 'Full performance and cosmetic workshop.',
      'imageUrl': 'https://example.com/shop.webp',
      'isCollectable': false,
      'wiki_item_id': 'v_cheetah_classic',
      'region': 'Vice Beach',
      'tags': ['customs', 'turbo', 'paint'],
      'metadata': {'open24Hours': true, 'discountPercent': 10},
    };

    final poi = MapPointOfInterest.fromJson(json);

    expect(poi.wikiItemId, 'v_cheetah_classic');
    expect(poi.region, 'Vice Beach');
    expect(poi.tags, equals(['customs', 'turbo', 'paint']));
    expect(poi.metadata['open24Hours'], isTrue);
    expect(poi.metadata['discountPercent'], 10);
  });

  test('MapPointOfInterest.toJson -> fromJson round-trip preserves all fields', () {
    const original = MapPointOfInterest(
      id: 'poi_rt_1',
      name: 'Keys Safehouse',
      category: 'safehouses_properties',
      subCategory: 'safehouses',
      gameX: 2500.0,
      gameY: 1100.0,
      description: 'Stilt house overlooking the Keys.',
      imageUrl: 'assets/media/gta6/pois/keys.webp',
      isCollectable: false,
      takeoffDirection: 'North',
      landingZone: 'Dock',
      vehicleRecommendation: 'Seaplane',
      wikiItemId: 'prop_keys_01',
      region: 'Leonida Keys',
      tags: ['safehouse', 'boat_dock'],
      metadata: {'garageSlots': 4, 'hasHelipad': false},
    );

    final roundTripped = MapPointOfInterest.fromJson(original.toJson());
    expect(roundTripped.id, original.id);
    expect(roundTripped.name, original.name);
    expect(roundTripped.category, original.category);
    expect(roundTripped.subCategory, original.subCategory);
    expect(roundTripped.gameX, original.gameX);
    expect(roundTripped.gameY, original.gameY);
    expect(roundTripped.description, original.description);
    expect(roundTripped.imageUrl, original.imageUrl);
    expect(roundTripped.isCollectable, original.isCollectable);
    expect(roundTripped.takeoffDirection, original.takeoffDirection);
    expect(roundTripped.landingZone, original.landingZone);
    expect(roundTripped.vehicleRecommendation, original.vehicleRecommendation);
    expect(roundTripped.wikiItemId, original.wikiItemId);
    expect(roundTripped.region, original.region);
    expect(roundTripped.tags, original.tags);
    expect(roundTripped.metadata, original.metadata);
  });

  test('All bundled assets/data/gtav_map_pois.json records parse cleanly', () {
    final file = File('assets/data/gtav_map_pois.json');
    expect(file.existsSync(), isTrue);
    final decoded = json.decode(file.readAsStringSync()) as List<dynamic>;
    expect(decoded, isNotEmpty);

    final pois = decoded
        .map((e) => MapPointOfInterest.fromJson(e as Map<String, dynamic>))
        .toList();
    expect(pois.length, decoded.length);
    expect(pois.first.wikiItemId, isNull);
    expect(pois.first.tags, isEmpty);
    expect(pois.first.metadata, isEmpty);
  });
}
