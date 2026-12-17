import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';
import 'package:game_companion_sdk/sdk/utils/icon_registry.dart';

void main() {
  group('IconRegistry', () {
    test('resolves known GTAV and GTA VI icon keys to compile-time IconData', () {
      expect(IconRegistry.resolve('rocket_launch'), Icons.rocket_launch);
      expect(IconRegistry.resolve('storefront'), Icons.storefront);
      expect(IconRegistry.resolve('build'), Icons.build);
      expect(IconRegistry.resolve('checkroom'), Icons.checkroom);
      expect(IconRegistry.resolve('content_cut'), Icons.content_cut);
      expect(IconRegistry.resolve('brush'), Icons.brush);
      expect(IconRegistry.resolve('local_activity'), Icons.local_activity);
      expect(IconRegistry.resolve('explore'), Icons.explore);
      expect(IconRegistry.resolve('camera_alt'), Icons.camera_alt);
      expect(IconRegistry.resolve('gps_fixed'), Icons.gps_fixed);
      expect(
        IconRegistry.resolve('face_retouching_natural'),
        Icons.face_retouching_natural,
      );
    });

    test('resolve is case-insensitive and trims whitespace', () {
      expect(IconRegistry.resolve('  ROCKET_LAUNCH  '), Icons.rocket_launch);
      expect(IconRegistry.resolve('StoreFront'), Icons.storefront);
      expect(IconRegistry.contains('  checkroom '), isTrue);
    });

    test('resolve returns fallback for null, empty, or unknown keys', () {
      expect(IconRegistry.resolve(null), Icons.location_on);
      expect(IconRegistry.resolve(''), Icons.location_on);
      expect(IconRegistry.resolve('   '), Icons.location_on);
      expect(IconRegistry.resolve('non_existent_icon_xyz'), Icons.location_on);
      expect(
        IconRegistry.resolve('unknown', fallback: Icons.category),
        Icons.category,
      );
      expect(IconRegistry.contains(null), isFalse);
      expect(IconRegistry.contains(''), isFalse);
      expect(IconRegistry.contains('unknown_key'), isFalse);
    });

    test('customPinIconKeys are all registered and exposed via customPinIcons', () {
      expect(IconRegistry.customPinIconKeys, isNotEmpty);
      for (final key in IconRegistry.customPinIconKeys) {
        expect(
          IconRegistry.contains(key),
          isTrue,
          reason: 'customPinIconKeys entry "$key" must be in IconRegistry',
        );
      }
      final map = IconRegistry.customPinIcons;
      expect(map.length, IconRegistry.customPinIconKeys.length);
      expect(map['push_pin'], Icons.push_pin);
    });

    test('every iconKey in gta6 and gtav manifests resolves in IconRegistry', () {
      final registry = GameRegistry();
      for (final gameId in ['gta6', 'gtav']) {
        final manifest = registry.getGame(gameId)!;
        for (final layer in manifest.mapConfig!.layers) {
          expect(
            IconRegistry.contains(layer.iconKey),
            isTrue,
            reason: '$gameId layer ${layer.id} iconKey "${layer.iconKey}" missing',
          );
        }
        for (final cat in manifest.poiCategories) {
          expect(
            IconRegistry.contains(cat.iconKey),
            isTrue,
            reason: '$gameId POI category ${cat.id} iconKey "${cat.iconKey}" missing',
          );
          for (final sub in cat.subcategories) {
            expect(
              IconRegistry.contains(sub.iconKey),
              isTrue,
              reason: '$gameId POI sub ${sub.id} iconKey "${sub.iconKey}" missing',
            );
          }
        }
        for (final cat in manifest.wikiCategories) {
          expect(
            IconRegistry.contains(cat.iconKey),
            isTrue,
            reason: '$gameId wiki category ${cat.id} iconKey "${cat.iconKey}" missing',
          );
          for (final sub in cat.subcategories) {
            expect(
              IconRegistry.contains(sub.iconKey),
              isTrue,
              reason: '$gameId wiki sub ${sub.id} iconKey "${sub.iconKey}" missing',
            );
          }
        }
        for (final cat in manifest.guideCategories) {
          expect(
            IconRegistry.contains(cat.iconKey),
            isTrue,
            reason: '$gameId guide category ${cat.id} iconKey "${cat.iconKey}" missing',
          );
        }
      }
    });

    test('parseHexColor handles #RRGGBB, #AARRGGBB, 0xAARRGGBB, RRGGBB, and invalid inputs', () {
      expect(IconRegistry.parseHexColor('#FF6D00'), const Color(0xFFFF6D00));
      expect(IconRegistry.parseHexColor('#80FF6D00'), const Color(0x80FF6D00));
      expect(IconRegistry.parseHexColor('0xFFFF6D00'), const Color(0xFFFF6D00));
      expect(IconRegistry.parseHexColor('00E676'), const Color(0xFF00E676));
      expect(
        IconRegistry.parseHexColor(null, fallback: Colors.teal),
        Colors.teal,
      );
      expect(
        IconRegistry.parseHexColor('not_a_color', fallback: Colors.amber),
        Colors.amber,
      );
      expect(
        IconRegistry.parseHexColor('#123', fallback: Colors.red),
        Colors.red,
      );
    });

    test('parseHexColor rejects signed and non-hex strings', () {
      const fallback = Color(0xFF112233);
      for (final invalid in [
        '-1234567',
        '+1234567',
        '#-1234567',
        '#+1234567',
        '0x-1234567',
        '0x+1234567',
        '-12345',
        '+12345',
        '# 12345',
        'FF+12345',
        '0xZZ123456',
      ]) {
        expect(
          IconRegistry.parseHexColor(invalid, fallback: fallback),
          fallback,
          reason: '"$invalid" must be rejected and return fallback',
        );
      }
    });
  });
}
