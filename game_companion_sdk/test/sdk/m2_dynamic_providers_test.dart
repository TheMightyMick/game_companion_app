import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/poi_provider.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';
import 'package:game_companion_sdk/sdk/models/guide_article.dart';
import 'package:game_companion_sdk/sdk/models/map_poi.dart';
import 'package:game_companion_sdk/sdk/models/search_result_item.dart';
import 'package:game_companion_sdk/sdk/models/wiki_item.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';
import 'package:game_companion_sdk/ui/providers/custom_pin_provider.dart';
import 'package:game_companion_sdk/ui/providers/guides_provider.dart';
import 'package:game_companion_sdk/ui/providers/map_providers.dart';
import 'package:game_companion_sdk/ui/providers/search_providers.dart';
import 'package:game_companion_sdk/ui/providers/wiki_providers.dart';
import 'package:game_companion_sdk/ui/utils/guide_style_helper.dart';
import 'package:game_companion_sdk/ui/utils/poi_style_helper.dart';
import 'package:game_companion_sdk/ui/utils/wiki_icon_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Manifest-first Style Helpers', () {
    final registry = GameRegistry();
    final gta6Manifest = registry.getGame('gta6')!;

    test('poi_style_helper resolves GTA VI subcategories consistently with and without manifest', () {
      const gta6Subs = [
        'vehicle_workshops',
        'clothing_stores',
        'salons_barbers',
        'weapon_shops',
        'tattoo_parlors',
        'world_activities',
        'races',
        'challenges',
        'collectibles',
        'secrets_easter_eggs',
        'wildlife_scans',
        'vehicle_spawns',
        'weapon_pickups',
      ];

      for (final sub in gta6Subs) {
        final withManifest = getPoiStyleForSubcategory(sub, manifest: gta6Manifest);
        final withoutManifest = getPoiStyleForSubcategory(sub);
        expect(withManifest.label, isNotEmpty);
        expect(withoutManifest.label, isNotEmpty);
        expect(withoutManifest.icon, isNot(Icons.location_on));
      }

      // Manifest overrides icon/color when custom manifest differs from fallback
      const customManifest = GameManifest(
        id: 'custom',
        title: 'Custom',
        releaseYear: 2026,
        status: GameStatus.active,
        poiCategories: [
          PoiCategoryConfig(
            id: 'custom_cat',
            label: 'Custom Shops',
            iconKey: 'diamond',
            colorHex: '#123456',
            subcategories: [
              PoiSubcategoryConfig(
                id: 'spaceship_parts',
                label: 'Custom Part',
                iconKey: 'star',
                colorHex: '#ABCDEF',
              ),
            ],
          ),
        ],
      );
      final overridden = getPoiStyleForSubcategory(
        'spaceship_parts',
        manifest: customManifest,
      );
      expect(overridden.icon, Icons.star);
      expect(overridden.color, const Color(0xFFABCDEF));
      expect(overridden.label, 'Custom Part');

      final catStyle = getPoiStyleForCategory('custom_cat', manifest: customManifest);
      expect(catStyle.icon, Icons.diamond);
      expect(catStyle.color, const Color(0xFF123456));
      expect(catStyle.label, 'Custom Shops');
    });

    test('guide_style_helper resolves manifest categories first and falls back cleanly', () {
      expect(
        getGuideCategoriesForManifest(gta6Manifest),
        equals([
          'Money & Economy',
          '100% Completion',
          'Activities & Races',
          'Customization & Style',
          'Secrets, Weapons & Rare Vehicles',
        ]),
      );
      expect(getGuideCategoriesForManifest(null), equals(canonicalGuideCategories));

      expect(
        getGuideCategoryIcon('Customization & Style', manifest: gta6Manifest),
        Icons.checkroom,
      );
      expect(
        getGuideCategoryColor('Customization & Style', manifest: gta6Manifest),
        const Color(0xFFEC407A),
      );
      expect(getGuideCategoryIcon('Leonida Exploration'), Icons.explore);
    });

    test('wiki_icon_helper resolves GTA VI categories & aliases while preserving Collectibles fallback', () {
      expect(
        getWikiSubcategoriesForCategory('Clothing', manifest: gta6Manifest)
            .map((s) => s.subCategory),
        containsAll(['Streetwear', 'Beach & Resort', 'Accessories']),
      );
      expect(
        getWikiSubcategoriesForCategory('Styles').map((s) => s.subCategory),
        containsAll(['Hairstyles', 'Beard & Facial Hair', 'Makeup & Nails', 'Tattoos']),
      );
      expect(
        getWikiSubcategoriesForCategory('Activities').map((s) => s.subCategory),
        contains('Races'),
      );
      expect(
        getWikiSubcategoriesForCategory('Activities', manifest: gta6Manifest)
            .map((s) => s.subCategory),
        containsAll(['Races', 'Mini-Games', 'Time Trials']),
      );

      expect(getWikiSubcategoryMetadata('boat')?.subType, 'Watercraft');
      expect(getWikiSubcategoryMetadata('hair')?.subCategory, 'Hairstyles');
      expect(getWikiSubcategoryMetadata('tattoo')?.subCategory, 'Tattoos');

      const collectiblesItem = WikiItem(
        id: 'custom_99',
        title: 'Artifact',
        category: 'Collectibles',
        description: '',
        thumbnailUrl: '',
      );
      final meta = getWikiItemMetadata(collectiblesItem, manifest: gta6Manifest);
      expect(meta.icon, Icons.category);
      expect(meta.subCategory, 'General');
    });

    test('wiki_icon_helper checks manifest category before Other Vehicles/Weapons when subCategory is null', () {
      const customManifest = GameManifest(
        id: 'custom_wiki',
        title: 'Custom Wiki',
        releaseYear: 2026,
        status: GameStatus.active,
        wikiCategories: [
          WikiCategoryConfig(
            id: 'Vehicles',
            label: 'Rides',
            iconKey: 'diamond',
            accentColorHex: '#112233',
          ),
          WikiCategoryConfig(
            id: 'Weapons',
            label: 'Arsenal',
            iconKey: 'star',
            accentColorHex: '#445566',
          ),
        ],
      );

      const unknownVehicle = WikiItem(
        id: 'v_unknown_prototype',
        title: 'Prototype X',
        category: 'Vehicles',
        description: '',
        thumbnailUrl: '',
      );
      const unknownWeapon = WikiItem(
        id: 'w_unknown_blaster',
        title: 'Blaster',
        category: 'Weapons',
        description: '',
        thumbnailUrl: '',
      );

      final vehicleMeta =
          getWikiItemMetadata(unknownVehicle, manifest: customManifest);
      expect(vehicleMeta.icon, Icons.diamond);
      expect(vehicleMeta.subCategory, 'Rides');
      expect(vehicleMeta.accentColor, const Color(0xFF112233));

      final weaponMeta =
          getWikiItemMetadata(unknownWeapon, manifest: customManifest);
      expect(weaponMeta.icon, Icons.star);
      expect(weaponMeta.subCategory, 'Arsenal');
      expect(weaponMeta.accentColor, const Color(0xFF445566));

      // Without manifest, falls back to Other Vehicles / Other Weapons
      expect(getWikiItemMetadata(unknownVehicle).subCategory, 'Other Vehicles');
      expect(getWikiItemMetadata(unknownWeapon).subCategory, 'Other Weapons');
    });
  });

  group('Dynamic Game-Scoped Data Loaders', () {
    test('poiProvider and mapPoiProvider switch dynamically between gtav, gta6, and comingSoon', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Default is gta6: bundled gta6_map_pois.json contains verified CC BY 4.0 Leonida POIs
      final gta6Pois = await container.read(poiProvider.future);
      expect(gta6Pois, isNotEmpty);
      expect(await container.read(mapPoiProvider.future), equals(gta6Pois));
      expect(gta6Pois.any((p) => p.id == 'stunt_jump_01'), isFalse);

      // Switch to gtav -> loads bundled gtav_map_pois.json
      container.read(currentGameIdProvider.notifier).state = 'gtav';
      final gtavPois = await container.read(poiProvider.future);
      expect(gtavPois, isNotEmpty);
      expect(await container.read(mapPoiProvider.future), equals(gtavPois));

      // Switch to comingSoon game -> returns [] without error
      container.read(currentGameIdProvider.notifier).state = 'rdr2';
      expect(await container.read(poiProvider.future), isEmpty);
    });

    test('wikiItemsProvider loads gta6 and gtav data and gracefully handles comingSoon games', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // gta6 loads bundled gta6 wiki catalogs
      final gta6Wiki = await container.read(wikiItemsProvider.future);
      expect(gta6Wiki, isNotEmpty);
      expect(gta6Wiki.any((i) => i.title == 'Truffade Adder'), isFalse);

      // gtav loads vehicles + weapons
      container.read(currentGameIdProvider.notifier).state = 'gtav';
      final gtavWiki = await container.read(wikiItemsProvider.future);
      expect(gtavWiki.length, greaterThan(20));
      expect(gtavWiki.any((i) => i.title == 'Truffade Adder'), isTrue);

      // comingSoon
      container.read(currentGameIdProvider.notifier).state = 'witcher3';
      expect(await container.read(wikiItemsProvider.future), isEmpty);
    });

    test('guidesProvider scopes GTAVFixtures fallback strictly to gtav and selectedGuideCategoryProvider resets on switch', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // gta6 loads its own bundled guides and must NOT fall back to GTAVFixtures.guides
      final gta6Guides = await container.read(guidesProvider.future);
      expect(gta6Guides, isNotEmpty);
      expect(
        gta6Guides.any((g) => g.title.contains('Lester Assassinations')),
        isFalse,
      );

      container.read(selectedGuideCategoryProvider.notifier).state = 'Money & Economy';
      expect(container.read(selectedGuideCategoryProvider), 'Money & Economy');

      // Switch to gtav -> loads gtav_guides.json and resets category filter
      container.read(currentGameIdProvider.notifier).state = 'gtav';
      expect(container.read(selectedGuideCategoryProvider), isNull);
      final gtavGuides = await container.read(guidesProvider.future);
      expect(gtavGuides, isNotEmpty);

      // comingSoon -> empty
      container.read(currentGameIdProvider.notifier).state = 'rdr2';
      expect(await container.read(guidesProvider.future), isEmpty);
    });
  });

  group('Scoped Map Layers, Filters, Migration & Completion Summary', () {
    test('activeMapLayerIdProvider, activeMapLayerConfigProvider, and POI selections react to game switches', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // gta6 defaults to live 'day' layer ('Leonida Day')
      expect(container.read(activeMapLayerIdProvider), 'day');
      expect(container.read(activeMapLayerConfigProvider)?.displayName, 'Leonida Day');

      container.read(selectedPoiProvider.notifier).state = const MapPointOfInterest(
        id: 'p1',
        name: 'P1',
        category: 'shops_customization',
        subCategory: 'vehicle_workshops',
        gameX: 0,
        gameY: 0,
        description: '',
      );
      container.read(highlightedPoiProvider.notifier).state =
          container.read(selectedPoiProvider);

      // Switch to gtav -> defaults to 'road' and clears POI selections
      container.read(currentGameIdProvider.notifier).state = 'gtav';
      expect(container.read(activeMapLayerIdProvider), 'road');
      expect(container.read(activeMapLayerConfigProvider)?.displayName, 'Road');
      expect(container.read(selectedPoiProvider), isNull);
      expect(container.read(highlightedPoiProvider), isNull);
    });

    test('mapFilterProvider and hideCollectedPinsProvider isolate preferences per gameId', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWith((ref) => prefs)],
      );
      addTearDown(container.dispose);

      // Active game is gta6
      expect(
        container.read(mapFilterProvider).isSubcategoryEnabled('vehicle_workshops'),
        isTrue,
      );
      container.read(mapFilterProvider.notifier).toggleSubcategory('races');
      container.read(hideCollectedPinsProvider.notifier).state = true;

      expect(
        prefs.getStringList('map_enabled_subcategories_gta6'),
        contains('races'),
      );
      expect(prefs.getBool('map_hide_collected_pins_gta6'), isTrue);

      // Switch to gtav -> separate defaults and keys
      container.read(currentGameIdProvider.notifier).state = 'gtav';
      expect(container.read(hideCollectedPinsProvider), isFalse);
      expect(container.read(mapFilterProvider).isSubcategoryEnabled('ammunation'), isTrue);
      expect(container.read(mapFilterProvider).isSubcategoryEnabled('races'), isFalse);

      container.read(mapFilterProvider.notifier).toggleCategoryGroup('stunts');
      expect(
        prefs.getStringList('map_enabled_subcategories_gtav'),
        contains('stunt_jumps'),
      );
      // gta6 prefs unaffected
      expect(prefs.getBool('map_hide_collected_pins_gta6'), isTrue);
    });

    test('legacy unscoped GTAV filter and hideCollected keys migrate idempotently', () async {
      SharedPreferences.setMockInitialValues({
        MapFilterNotifier.kEnabledSubcategoriesPrefKey: [
          'properties',
          'spaceship_parts',
        ],
        MapFilterNotifier.kHideCollectedPinsPrefKey: true,
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          currentGameIdProvider.overrideWith((ref) => 'gtav'),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(mapFilterProvider).enabledSubcategories,
        equals({'properties', 'spaceship_parts'}),
      );
      expect(container.read(hideCollectedPinsProvider), isTrue);
      expect(
        prefs.getStringList('map_enabled_subcategories_gtav'),
        equals(['properties', 'spaceship_parts']),
      );
      expect(prefs.getBool('map_hide_collected_pins_gtav'), isTrue);
    });

    test('mapCompletionSummaryProvider orders categories by active manifest', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final pois = [
        const MapPointOfInterest(
          id: 'p_collect',
          name: 'Hidden Relic',
          category: 'collectibles_secrets',
          subCategory: 'collectibles',
          gameX: 100,
          gameY: 100,
          description: '',
          isCollectable: true,
        ),
        const MapPointOfInterest(
          id: 'p_shop',
          name: 'Vice Customs',
          category: 'shops_customization',
          subCategory: 'vehicle_workshops',
          gameX: 200,
          gameY: 200,
          description: '',
          isCollectable: false,
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          mapPoiProvider.overrideWith((ref) => Future.value(pois)),
        ],
      );
      addTearDown(container.dispose);

      await container.read(mapPoiProvider.future);
      final summary = container.read(mapCompletionSummaryProvider);

      expect(
        summary.categoryStats.map((c) => c.category).toList(),
        equals(['shops_customization', 'collectibles_secrets']),
      );
      expect(summary.categoryStats.first.displayName, 'Shops & Customization');
    });
  });

  group('unifiedSearchResultsProvider extended fields', () {
    test('matches POI region/tags and Wiki region/nested metadata without matching null', () async {
      final pois = [
        const MapPointOfInterest(
          id: 'poi_1',
          name: 'Ocean Drive Garage',
          category: 'shops_customization',
          subCategory: 'vehicle_workshops',
          gameX: 100,
          gameY: 100,
          description: 'Custom paint and rims.',
          region: 'Vice Beach',
          tags: ['neon', 'respray'],
        ),
        const MapPointOfInterest(
          id: 'poi_null_region',
          name: 'Port Terminal',
          category: 'activities',
          subCategory: 'world_activities',
          gameX: 200,
          gameY: 200,
          description: 'Dockside cargo challenge.',
          region: null,
        ),
      ];

      final wikiItems = [
        const WikiItem(
          id: 'w_1',
          title: 'Key Largo Linen',
          category: 'Clothing',
          description: 'Breathable shirt.',
          thumbnailUrl: '',
          region: 'Leonida Keys',
          metadata: {
            'brand': 'Didier Sachs',
            'nullableField': null,
            'variants': ['Coral', 'Teal'],
          },
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          mapPoiProvider.overrideWith((ref) => Future.value(pois)),
          wikiItemsProvider.overrideWith((ref) => Future.value(wikiItems)),
          guidesProvider.overrideWith((ref) => Future.value(const [])),
        ],
      );
      addTearDown(container.dispose);

      final regionResults =
          await container.read(unifiedSearchResultsProvider('Vice Beach').future);
      expect(regionResults.map((r) => r.type), [SearchResultType.mapPoi]);

      final tagResults =
          await container.read(unifiedSearchResultsProvider('respray').future);
      expect(tagResults.length, 1);

      final wikiRegionResults =
          await container.read(unifiedSearchResultsProvider('Leonida Keys').future);
      expect(wikiRegionResults.map((r) => r.type), [SearchResultType.wikiItem]);

      final wikiMetaResults =
          await container.read(unifiedSearchResultsProvider('Teal').future);
      expect(wikiMetaResults.length, 1);

      final nullResults =
          await container.read(unifiedSearchResultsProvider('null').future);
      expect(nullResults, isEmpty);
    });

    test('does not return stale GTAV guides when switching gtav -> gta6 while guidesProvider is loading', () async {
      final gtavCompleter = Completer<List<GuideArticle>>();
      final gta6Completer = Completer<List<GuideArticle>>();

      final container = ProviderContainer(
        overrides: [
          mapPoiProvider.overrideWith((ref) => Future.value(const [])),
          wikiItemsProvider.overrideWith((ref) => Future.value(const [])),
          guidesProvider.overrideWith((ref) {
            final gameId = ref.watch(currentGameIdProvider);
            return gameId == 'gtav' ? gtavCompleter.future : gta6Completer.future;
          }),
        ],
      );
      addTearDown(container.dispose);

      // Start on gtav and load GTAV guide
      container.read(currentGameIdProvider.notifier).state = 'gtav';
      final gtavFuture =
          container.read(unifiedSearchResultsProvider('Lester').future);
      gtavCompleter.complete(const [
        GuideArticle(
          id: 'guide_lester',
          title: 'Lester Assassinations',
          category: 'Money & Stock Market',
          tags: ['Stock'],
          difficulty: 'Intermediate',
          readTimeMinutes: 8,
          contentMarkdown: 'Invest carefully.',
        ),
      ]);
      final gtavResults = await gtavFuture;
      expect(gtavResults, hasLength(1));
      expect(gtavResults.first.title, 'Lester Assassinations');

      // Switch to gta6 while guidesProvider is still AsyncLoading (retaining previous valueOrNull)
      container.read(currentGameIdProvider.notifier).state = 'gta6';
      expect(container.read(guidesProvider).isLoading, isTrue);

      final gta6SearchFuture =
          container.read(unifiedSearchResultsProvider('Lester').future);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      gta6Completer.complete(const []);

      final gta6Results = await gta6SearchFuture;
      expect(gta6Results, isEmpty);
    });

    test('real guidesProvider switch gtav -> gta6 clears GTAV guide results', () async {
      final container = ProviderContainer(
        overrides: [
          mapPoiProvider.overrideWith((ref) => Future.value(const [])),
          wikiItemsProvider.overrideWith((ref) => Future.value(const [])),
        ],
      );
      addTearDown(container.dispose);

      container.read(currentGameIdProvider.notifier).state = 'gtav';
      final gtavResults =
          await container.read(unifiedSearchResultsProvider('Lester').future);
      expect(
        gtavResults.where((r) => r.type == SearchResultType.guideArticle),
        isNotEmpty,
      );

      container.read(currentGameIdProvider.notifier).state = 'gta6';
      final gta6Results =
          await container.read(unifiedSearchResultsProvider('Lester').future);
      expect(gta6Results, isEmpty);
    });

    test('awaits guidesProvider when loading takes longer than 50ms', () async {
      final container = ProviderContainer(
        overrides: [
          mapPoiProvider.overrideWith((ref) => Future.value(const [])),
          wikiItemsProvider.overrideWith((ref) => Future.value(const [])),
          guidesProvider.overrideWith((ref) async {
            await Future<void>.delayed(const Duration(milliseconds: 120));
            return const [
              GuideArticle(
                id: 'slow_guide',
                title: 'Vice City Heist Payout Guide',
                category: 'Money & Economy',
                tags: ['Heist'],
                difficulty: 'Advanced',
                readTimeMinutes: 12,
                contentMarkdown: 'Maximize score payouts.',
              ),
            ];
          }),
        ],
      );
      addTearDown(container.dispose);

      final results =
          await container.read(unifiedSearchResultsProvider('Payout').future);
      expect(results, hasLength(1));
      expect(results.first.type, SearchResultType.guideArticle);
      expect(results.first.title, 'Vice City Heist Payout Guide');
    });
  });
}
