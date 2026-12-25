import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';

void main() {
  group('GameManifest', () {
    test('minimal construction preserves defaults and resolves asset paths', () {
      const manifest = GameManifest(
        id: 'testgame',
        title: 'Test Game',
        releaseYear: 2027,
        status: GameStatus.comingSoon,
      );

      expect(manifest.regionName, '');
      expect(manifest.mapConfig, isNull);
      expect(manifest.poiCategories, isEmpty);
      expect(manifest.wikiCategories, isEmpty);
      expect(manifest.guideCategories, isEmpty);
      expect(manifest.wikiDataFiles, const ['vehicles', 'weapons']);
      expect(manifest.resolvedPoisDataFile, 'assets/data/testgame_map_pois.json');
      expect(manifest.resolvedGuidesDataFile, 'assets/data/testgame_guides.json');
      expect(
        manifest.resolvedWikiDataPaths,
        const [
          'assets/data/testgame_vehicles.json',
          'assets/data/testgame_weapons.json',
        ],
      );
      expect(manifest.defaultEnabledPoiSubcategories, isEmpty);
      expect(manifest.allPoiSubcategories, isEmpty);
    });

    test('config sub-models apply defaults and compute MapCalibration units', () {
      const calibration = MapCalibration(
        mapSize: 2.0,
        leftX: -100.0,
        topY: 500.0,
        worldWidth: 1000.0,
        worldHeight: 500.0,
      );
      expect(calibration.gameUnitsPerMapUnitX, 500.0);
      expect(calibration.gameUnitsPerMapUnitY, 250.0);
      expect(calibration.clampZoom(-2.0), 1.0);
      expect(calibration.clampZoom(3.5), 3.5);
      expect(calibration.clampZoom(12.0), 6.0);

      const mapConfig = GameMapConfig(
        calibration: calibration,
        defaultLayerId: 'atlas',
        layers: [
          MapLayerConfig(
            id: 'road',
            displayName: 'Road',
            urlTemplate: 'https://example.com/road/{z}/{x}/{y}.png',
            backgroundColorHex: '#1862AD',
            iconKey: 'map',
          ),
          MapLayerConfig(
            id: 'atlas',
            displayName: 'Atlas',
            urlTemplate: 'https://example.com/atlas/{z}/{x}/{y}.png',
            backgroundColorHex: '#0B4F6C',
            iconKey: 'terrain',
          ),
        ],
      );
      expect(mapConfig.fallbackAsset, 'assets/maps/fallback_tile.png');
      expect(mapConfig.layerById('road')?.displayName, 'Road');
      expect(mapConfig.layerById('missing'), isNull);
      expect(mapConfig.defaultLayer?.id, 'atlas');

      const subDefaultLabel = PoiSubcategoryConfig(
        id: 'safehouses',
        label: 'Safehouse',
        iconKey: 'home',
        colorHex: '#00897B',
        enabledByDefault: true,
      );
      expect(subDefaultLabel.filterLabel, 'Safehouse');

      const wikiSub = WikiSubcategoryConfig(
        id: 'Supercars',
        iconKey: 'speed',
        accentColorHex: '#FFB300',
      );
      expect(wikiSub.label, 'Supercars');
      expect(wikiSub.subType, 'Supercars');
    });

    test('lookup helpers resolve POI, Wiki, and Guide configs accurately', () {
      const manifest = GameManifest(
        id: 'custom',
        title: 'Custom',
        releaseYear: 2026,
        status: GameStatus.active,
        poisDataFile: 'assets/data/custom_pois_override.json',
        guidesDataFile: 'guides_custom.json',
        wikiDataFiles: ['vehicles', 'assets/data/extra_wiki.json'],
        poiCategories: [
          PoiCategoryConfig(
            id: 'shops',
            label: 'Shops',
            iconKey: 'storefront',
            colorHex: '#FF9100',
            subcategories: [
              PoiSubcategoryConfig(
                id: 'clothing_stores',
                label: 'Clothing Store',
                filterLabel: 'Clothing Stores',
                iconKey: 'checkroom',
                colorHex: '#EC407A',
                enabledByDefault: true,
              ),
              PoiSubcategoryConfig(
                id: 'tattoo_parlors',
                label: 'Tattoo Parlor',
                iconKey: 'brush',
                colorHex: '#7E57C2',
                enabledByDefault: false,
              ),
            ],
          ),
        ],
        wikiCategories: [
          WikiCategoryConfig(
            id: 'Vehicles',
            iconKey: 'directions_car',
            accentColorHex: '#FFB300',
            subcategories: [
              WikiSubcategoryConfig(
                id: 'Supercars',
                label: 'Supercars',
                subType: 'Supercar',
                iconKey: 'speed',
                accentColorHex: '#FFB300',
              ),
            ],
          ),
        ],
        guideCategories: [
          GuideCategoryConfig(
            id: 'Money & Economy',
            iconKey: 'monetization_on',
            colorHex: '#00E676',
          ),
        ],
      );

      expect(
        manifest.resolvedPoisDataFile,
        'assets/data/custom_pois_override.json',
      );
      expect(manifest.resolvedGuidesDataFile, 'assets/data/guides_custom.json');
      expect(
        manifest.resolvedWikiDataPaths,
        const [
          'assets/data/custom_vehicles.json',
          'assets/data/extra_wiki.json',
        ],
      );

      expect(manifest.findPoiCategory('shops')?.label, 'Shops');
      expect(manifest.findPoiCategory('missing'), isNull);
      expect(
        manifest.findPoiSubcategory('clothing_stores')?.filterLabel,
        'Clothing Stores',
      );
      expect(manifest.findPoiSubcategory('missing'), isNull);

      expect(manifest.findWikiCategory('vehicles')?.id, 'Vehicles');
      expect(manifest.findWikiSubcategory('supercar')?.id, 'Supercars');
      expect(manifest.findGuideCategory('money & economy')?.iconKey, 'monetization_on');

      expect(
        manifest.defaultEnabledPoiSubcategories,
        equals({'clothing_stores'}),
      );
      expect(
        manifest.allPoiSubcategories,
        equals({'clothing_stores', 'tattoo_parlors'}),
      );
    });
  });
}
