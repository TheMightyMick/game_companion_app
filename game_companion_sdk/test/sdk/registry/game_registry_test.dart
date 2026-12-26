import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';

void main() {
  group('GameRegistry', () {
    late GameRegistry registry;

    setUp(() {
      registry = GameRegistry();
    });

    test('Loads predefined games', () {
      final games = registry.allGames;
      expect(games.length, 4);
      expect(games.any((g) => g.id == 'gtav'), isTrue);
      expect(games.any((g) => g.id == 'gta6'), isTrue);
      expect(games.any((g) => g.id == 'rdr2'), isTrue);
      expect(games.any((g) => g.id == 'witcher3'), isTrue);
    });

    test('currentGameIdProvider defaults to gta6 and activeGameManifestProvider resolves it', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(currentGameIdProvider), 'gta6');
      final active = container.read(activeGameManifestProvider);
      expect(active, isNotNull);
      expect(active!.id, 'gta6');
      expect(active.status, GameStatus.active);
      expect(active.releaseYear, 2026);
      expect(active.regionName, 'Leonida & Vice City');
    });

    test('gta6 manifest defines complete map, POI, Wiki, and Guide configuration', () {
      final gta6 = registry.getGame('gta6');
      expect(gta6, isNotNull);
      expect(gta6!.title, 'Grand Theft Auto VI');
      expect(gta6.status, GameStatus.active);
      expect(gta6.releaseYear, 2026);
      expect(
        gta6.wikiDataFiles,
        equals(['vehicles', 'weapons', 'clothing', 'styles', 'activities']),
      );
      expect(gta6.mapConfig, isNotNull);
      expect(gta6.mapConfig!.engine, MapEngine.mapLibre);
      expect(gta6.mapConfig!.calibration.initialZoom, 1.5);
      expect(gta6.mapConfig!.calibration.minZoom, 0.0);
      expect(gta6.mapConfig!.calibration.maxZoom, 7.0);
      expect(gta6.mapConfig!.calibration.minNativeZoom, 2);
      expect(gta6.mapConfig!.calibration.maxNativeZoom, 4);
      expect(gta6.mapConfig!.calibration.panMarginFactor, 0.0);
      expect(gta6.mapConfig!.layers.length, 2);
      expect(gta6.mapConfig!.defaultLayerId, 'day');
      expect(gta6.mapConfig!.layers.first.displayName, 'Leonida Day');
      expect(gta6.mapConfig!.layers.last.displayName, 'Leonida Night');
      expect(gta6.mapConfig!.fallbackAsset, 'assets/maps/fallback_tile.png');
      expect(gta6.poiCategories.length, 5);
      expect(gta6.allPoiSubcategories.length, 15);
      expect(gta6.wikiCategories.length, 5);
      expect(gta6.guideCategories.length, 5);
    });

    test('gtav manifest remains active with complete GTAV configuration', () {
      final game = registry.getGame('gtav');
      expect(game, isNotNull);
      expect(game!.title, 'Grand Theft Auto V');
      expect(game.releaseYear, 2013);
      expect(game.status, GameStatus.active);
      expect(game.regionName, 'Los Santos & Blaine County');
      expect(game.mapConfig, isNotNull);
      // Regression guard: GTA V zoom, bounds, and calibration must remain untouched.
      expect(game.mapConfig!.calibration.mapSize, 43.0 / 128.0);
      expect(game.mapConfig!.calibration.leftX, -5900.0);
      expect(game.mapConfig!.calibration.topY, 8300.0);
      expect(game.mapConfig!.calibration.worldWidth, 12250.0);
      expect(game.mapConfig!.calibration.worldHeight, 12250.0);
      expect(game.mapConfig!.calibration.initialZoom, 2.8);
      expect(game.mapConfig!.calibration.minZoom, 1.5);
      expect(game.mapConfig!.calibration.maxZoom, 7.0);
      expect(game.mapConfig!.calibration.minNativeZoom, 0);
      expect(game.mapConfig!.calibration.maxNativeZoom, 7);
      expect(game.mapConfig!.calibration.panMarginFactor, 0.4);
      expect(game.mapConfig!.layers.length, 3);
      expect(game.mapConfig!.defaultLayerId, 'road');
      expect(game.poiCategories.length, 4);
      expect(game.allPoiSubcategories.length, 14);
      expect(game.wikiCategories.length, 2);
      expect(game.guideCategories.length, 5);
    });

    test('rdr2 and witcher3 remain comingSoon', () {
      expect(registry.getGame('rdr2')?.status, GameStatus.comingSoon);
      expect(registry.getGame('witcher3')?.status, GameStatus.comingSoon);
    });

    test('Returns null for unknown game id', () {
      final game = registry.getGame('unknown_game');
      expect(game, isNull);
    });
  });
}
