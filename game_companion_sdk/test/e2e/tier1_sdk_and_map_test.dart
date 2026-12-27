import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/vector_map_providers.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';

import 'helpers/e2e_harness.dart';

void main() {
  group('[F1] Default gta6 Launch, Game Registry & Game Switching', () {
    testWidgets(
      '[F1] Fresh launch defaults currentGameIdProvider to gta6 and renders full active shell',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);

        expect(container.read(currentGameIdProvider), equals('gta6'));
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Map'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Wiki'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Guides'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Coming Soon!'), findsNothing);
      },
    );

    testWidgets(
      '[F1] GameRegistry exposes gta6 (2026, active) and gtav (2013, active) plus comingSoon titles',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        final registry = container.read(gameRegistryProvider);

        final gta6 = registry.getGame('gta6');
        final gtav = registry.getGame('gtav');
        final rdr2 = registry.getGame('rdr2');
        final witcher3 = registry.getGame('witcher3');

        expect(gta6, isNotNull);
        expect(gta6?.title, equals('Grand Theft Auto VI'));
        expect(gta6?.releaseYear, equals(2026));
        expect(gta6?.status.name, equals('active'));

        expect(gtav, isNotNull);
        expect(gtav?.title, equals('Grand Theft Auto V'));
        expect(gtav?.releaseYear, equals(2013));
        expect(gtav?.status.name, equals('active'));

        expect(rdr2?.status.name, equals('comingSoon'));
        expect(witcher3?.status.name, equals('comingSoon'));
        expect(registry.allGames.length, greaterThanOrEqualTo(4));
      },
    );

    testWidgets(
      '[F1] GameSwitcherDrawer lists all registered games and opens from shell',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await openGameSwitcherDrawer(tester);

        final drawer = find.byType(Drawer);
        expect(drawer, findsOneWidget);
        expect(
          find.descendant(of: drawer, matching: find.text('Grand Theft Auto VI')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: drawer, matching: find.text('Grand Theft Auto V')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: drawer, matching: find.text('Red Dead Redemption 2')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: drawer,
            matching: find.text('The Witcher 3: Wild Hunt'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '[F1] Switching from gta6 to gtav via GameSwitcherDrawer updates active game and shell state',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        expect(container.read(currentGameIdProvider), equals('gta6'));

        await switchGameInDrawer(tester, 'Grand Theft Auto V');

        expect(container.read(currentGameIdProvider), equals('gtav'));
        expect(find.byType(Drawer), findsNothing);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.textContaining('Found ('), findsOneWidget);
      },
    );

    testWidgets(
      '[F1] Switching to a comingSoon game displays Coming Soon view and hides NavigationBar',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);

        await switchGameInDrawer(tester, 'Red Dead Redemption 2');

        expect(container.read(currentGameIdProvider), equals('rdr2'));
        expect(
          find.text('Red Dead Redemption 2 is Coming Soon!'),
          findsOneWidget,
        );
        expect(find.byType(NavigationBar), findsNothing);

        // Switching back to active gta6 restores full shell.
        await switchGameInDrawer(tester, 'Grand Theft Auto VI');
        expect(container.read(currentGameIdProvider), equals('gta6'));
        expect(find.byType(NavigationBar), findsOneWidget);
      },
    );

    testWidgets(
      '[F1] First launch without has_completed_onboarding renders OnboardingTutorialOverlay and Skip dismisses it',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester, skipOnboarding: false);

        expect(find.byKey(const Key('onboarding_tutorial_overlay')), findsOneWidget);
        expect(find.text('Step 1 of 4'), findsOneWidget);

        await tester.tap(find.byKey(const Key('onboarding_skip_button')));
        await pumpFrames(tester, count: 8);

        expect(find.byKey(const Key('onboarding_tutorial_overlay')), findsNothing);
      },
    );
  });

  group('[F2] Manifest-Driven Map Display, Bounds, Layers & Calibration', () {
    testWidgets(
      '[F2] MapTab renders FlutterMap with offline fallback when MapEngine.flutterMap is selected for gta6',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        container.read(mapEngineOverrideProvider.notifier).state =
            MapEngine.flutterMap;
        await pumpFrames(tester, count: 6);

        expect(
          find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == 'FlutterMap',
            skipOffstage: false,
          ),
          findsOneWidget,
        );
        expect(find.byTooltip('Switch Map Layer'), findsOneWidget);
        expect(find.byKey(const Key('map_category_filter')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[F2] Map layer switcher opens Map Style sheet, lists Leonida Day as active layer for gta6 fallback',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        container.read(mapEngineOverrideProvider.notifier).state =
            MapEngine.flutterMap;
        await pumpFrames(tester, count: 6);

        await tester.tap(find.byTooltip('Switch Map Layer'));
        await pumpFrames(tester, count: 8);

        expect(find.text('Map Style'), findsOneWidget);
        expect(find.text('Leonida Day'), findsOneWidget);

        final dayTile = tester.widget<ListTile>(
          find.ancestor(
            of: find.text('Leonida Day'),
            matching: find.byType(ListTile),
          ),
        );
        expect(dayTile.selected, isTrue);

        await tester.tap(find.text('Leonida Day'));
        await pumpFrames(tester, count: 8);
        expect(find.text('Map Style'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[F2] MapTab supports pan gestures within manifest bounds without rendering errors',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        container.read(mapEngineOverrideProvider.notifier).state =
            MapEngine.flutterMap;
        await pumpFrames(tester, count: 6);

        final mapFinder = find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == 'FlutterMap',
        );
        expect(mapFinder, findsOneWidget);

        await tester.drag(mapFinder, const Offset(120, -140));
        await pumpFrames(tester, count: 6);
        await tester.drag(mapFinder, const Offset(-120, 140));
        await pumpFrames(tester, count: 6);

        expect(find.byKey(const Key('map_category_filter')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[F2] Switching from gta6 to gtav updates MapTab engine, layer switcher and projection cleanly',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        // GTA VI defaults to MapLibre vector mode with Day/Night & 3D HUD.
        expect(find.byKey(const Key('map_day_night_toggle_button')), findsOneWidget);
        expect(find.byKey(const Key('map_3d_toggle_button')), findsOneWidget);

        // Switch to GTAV and verify FlutterMap, layer list & coordinate projection update.
        await switchGameInDrawer(tester, 'gtav');
        await pumpFrames(tester, count: 10);

        expect(find.byTooltip('Switch Map Layer'), findsOneWidget);
        await tester.tap(find.byTooltip('Switch Map Layer'));
        await pumpFrames(tester, count: 8);

        expect(find.text('Map Style'), findsOneWidget);
        expect(find.text('Leonida Day'), findsNothing);
        expect(find.text('Atlas'), findsOneWidget);
        expect(find.text('Road'), findsOneWidget);
        expect(find.text('Satellite'), findsOneWidget);
        await tester.tap(find.text('Satellite'));
        await pumpFrames(tester, count: 8);

        // Verify GTAV markers render under GTAV calibration and show GTAV coords.
        expect(findVisibleMapMarkerKeys(tester), isNotEmpty);
        await submitGlobalSearch(tester, 'Stunt Jump #01 - Del Perro Pier');
        await tester.tap(findSearchResult('Stunt Jump #01 - Del Perro Pier').first);
        await waitForPoiSheetAfterJump(tester);

        expect(find.text('Coordinates: -1650.0, -1020.0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[F2] Tapping a visible GTA VI map marker opens POI detail sheet showing Coordinates',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(
          tester,
          initialPrefs: gta6PoiFixturePrefs(),
        );
        expect(container.read(currentGameIdProvider), equals('gta6'));

        // Ensure all categories are enabled so markers are visible on initial viewport.
        await openMapFilterSheet(tester);
        await tester.tap(find.text('Select All'));
        await pumpFrames(tester, count: 6);
        await scrollAndTap(tester, find.text('Done'));

        final visibleMarkers = findVisibleMapMarkerKeys(tester);
        expect(visibleMarkers, isNotEmpty);

        await tester.tap(find.byKey(visibleMarkers.first));
        await pumpFrames(tester, count: 10);

        expect(find.textContaining('Coordinates:'), findsOneWidget);
      },
    );
  });

  group('[F3] Dynamic Game-Scoped POI Loading & Hierarchical Filtering', () {
    testWidgets(
      '[F3] MapTab loads bundled CC BY 4.0 gta6_map_pois.json cleanly and handles empty OTA override without crash',
      (WidgetTester tester) async {
        // 1. Bundled CC BY 4.0 gta6_map_pois.json renders real collectable telemetry cleanly.
        final seedPois = (await readSeedJson('assets/data/gta6_map_pois.json')
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final bundledCollectables =
            seedPois.where((item) => item['isCollectable'] == true).length;
        expect(bundledCollectables, greaterThan(1000));

        final bundledContainer = await pumpCompanionApp(tester);
        expect(bundledContainer.read(currentGameIdProvider), equals('gta6'));
        expect(find.text('0/$bundledCollectables Found (0%)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 2. Empty OTA POI override must still render 0/0 telemetry without NaN/crash.
        final emptyContainer = await pumpCompanionApp(
          tester,
          initialPrefs: gta6PoiFixturePrefs(const []),
        );
        expect(emptyContainer.read(currentGameIdProvider), equals('gta6'));
        expect(find.text('0/0 Found (0%)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Opening progress & filter sheets with 0 POIs must work cleanly.
        await tester.tap(find.text('0/0 Found (0%)'));
        await pumpFrames(tester, count: 8);
        expect(find.text('Progress & Checklist'), findsOneWidget);
        expect(find.text('0 of 0 items collected'), findsOneWidget);
        await closeTopModal(tester);

        // 3. With isolated GTA VI POI fixtures, telemetry reflects collectable count.
        final container = await pumpCompanionApp(
          tester,
          initialPrefs: gta6PoiFixturePrefs(),
        );
        expect(container.read(currentGameIdProvider), equals('gta6'));

        final collectableCount = kTestGta6Pois
            .where((item) => item['isCollectable'] == true)
            .length;
        expect(collectableCount, greaterThan(0));

        expect(
          find.text('0/$collectableCount Found (0%)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '[F3] Map filter sheet renders hierarchical GTA VI category groups and subcategory switches',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        expect(container.read(currentGameIdProvider), equals('gta6'));

        await openMapFilterSheet(tester);

        expect(find.text('Map Filters & Progress'), findsOneWidget);
        expect(find.text('Select All'), findsOneWidget);
        expect(find.text('Clear All'), findsOneWidget);
        expect(find.text('Hide Collected Pins'), findsOneWidget);
        expect(find.byType(ExpansionTile), findsWidgets);

        final filterListScrollable = findVerticalScrollables().last;
        for (final groupLabel in const [
          'Shops & Customization',
          'Safehouses & Properties',
          'Activities & Challenges',
          'Collectibles & Secrets',
          'Rare Vehicles & Pickups',
        ]) {
          final labelFinder = find.text(groupLabel);
          if (labelFinder.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              labelFinder,
              150,
              scrollable: filterListScrollable,
            );
          }
          expect(labelFinder, findsOneWidget);
        }

        await scrollAndTap(tester, find.text('Done'));
        expect(find.text('Map Filters & Progress'), findsNothing);
      },
    );

    testWidgets(
      '[F3] Clear All hides markers and shows empty_filter_helper_card with Reset Defaults',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await openMapFilterSheet(tester);

        await tester.tap(find.text('Clear All'));
        await pumpFrames(tester, count: 6);
        await scrollAndTap(tester, find.text('Done'));

        expect(find.byKey(const Key('empty_filter_helper_card')), findsOneWidget);
        expect(
          find.byKey(const Key('reset_default_filters_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('reset_default_filters_button')));
        await pumpFrames(tester, count: 8);

        expect(find.byKey(const Key('empty_filter_helper_card')), findsNothing);
      },
    );

    testWidgets(
      '[F3] Hide Found chip omits collected markers from MapTab when enabled',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(
          tester,
          initialPrefs: gta6PoiFixturePrefs(),
        );
        expect(container.read(currentGameIdProvider), equals('gta6'));

        final firstCollectable =
            kTestGta6Pois.firstWhere((p) => p['isCollectable'] == true);
        final poiName = firstCollectable['name'] as String;
        final poiId = firstCollectable['id'] as String;

        // Jump straight to the collectable via GlobalSearchBar so it is centered and its sheet opens.
        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);

        await scrollAndTap(tester, find.text('Mark as Collected'));
        expect(find.byKey(Key('map_marker_$poiId')), findsOneWidget);

        await tester.tap(find.text('Hide Found'));
        await pumpFrames(tester, count: 8);
        expect(find.byKey(Key('map_marker_$poiId')), findsNothing);

        await tester.tap(find.text('Hide Found'));
        await pumpFrames(tester, count: 8);
        expect(find.byKey(Key('map_marker_$poiId')), findsOneWidget);
      },
    );

    testWidgets(
      '[F3] Switching between gta6 and gtav scopes map filters and reloads GTAV POI catalog',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        // Clear all filters while in gta6.
        await openMapFilterSheet(tester);
        await tester.tap(find.text('Clear All'));
        await pumpFrames(tester, count: 6);
        await scrollAndTap(tester, find.text('Done'));
        expect(find.byKey(const Key('empty_filter_helper_card')), findsOneWidget);

        // Switch to gtav — GTAV has its own default filter state & 237 collectables.
        await switchGameInDrawer(tester, 'gtav');
        expect(find.byKey(const Key('empty_filter_helper_card')), findsNothing);
        expect(find.text('0/237 Found (0%)'), findsOneWidget);
      },
    );
  });
}
