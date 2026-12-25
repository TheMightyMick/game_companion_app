import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';

import 'helpers/e2e_harness.dart';

String _formatWithCommas(int value) {
  final s = value.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) {
      buf.write(',');
    }
    buf.write(s[i]);
  }
  return buf.toString();
}

String _extractMarkdownSnippet(String markdown) {
  for (final rawLine in markdown.split('\n')) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;
    line = line.replaceAll(RegExp(r'^[\s#>*\-+`]+'), '');
    line = line.replaceAll(RegExp(r'^\d+\.\s+'), '');
    line = line.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]+\)'),
      (m) => m.group(1) ?? '',
    );
    line = line.replaceAll(RegExp(r'[*_`]+'), '').trim();
    if (line.length >= 4) {
      return line.length > 24 ? line.substring(0, 24).trim() : line;
    }
  }
  return markdown.trim();
}

Finder _wikiVerticalScrollable() {
  return find.descendant(
    of: find.byType(ListView).last,
    matching: find.byType(Scrollable),
  );
}

Future<void> _selectWikiCategory(WidgetTester tester, String category) async {
  final chip = find.byKey(Key('wiki_category_chip_$category'));
  await tester.ensureVisible(chip);
  await tester.tap(chip);
  await pumpFrames(tester, count: 8);
}

void main() {
  group('[F7] Expanded Wiki Categories, Non-Percentage Stats & View on Map', () {
    testWidgets(
      '[F7] WikiTab displays expanded GTA VI category chips (Vehicles, Weapons, Clothing, Styles, Activities)',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        expect(container.read(currentGameIdProvider), equals('gta6'));

        await navigateToTab(tester, 'Wiki');

        expect(find.byKey(const Key('wiki_category_chip_All')), findsOneWidget);
        for (final category in [
          'Vehicles',
          'Weapons',
          'Clothing',
          'Styles',
          'Activities',
        ]) {
          final chip = find.byKey(Key('wiki_category_chip_$category'));
          expect(chip, findsOneWidget);
        }
      },
    );

    testWidgets(
      '[F7] Selecting a Wiki category chip displays subcategory filter bar and filters grouped list',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await navigateToTab(tester, 'Wiki');

        final clothingChip = find.byKey(const Key('wiki_category_chip_Clothing'));
        await tester.ensureVisible(clothingChip);
        await tester.tap(clothingChip);
        await pumpFrames(tester, count: 10);

        expect(
          find.byKey(const Key('wiki_subcategory_filter_bar')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('wiki_subcat_chip_All')), findsOneWidget);

        final clothingSeed =
            await readSeedJson('assets/data/gta6_clothing.json') as List<dynamic>;
        final firstClothing = clothingSeed.first as Map<String, dynamic>;
        final firstTitleFinder = find.text(firstClothing['title'] as String);
        if (firstTitleFinder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            firstTitleFinder,
            120,
            scrollable: _wikiVerticalScrollable().first,
          );
        }
        expect(firstTitleFinder, findsWidgets);
      },
    );

    testWidgets(
      '[F7] WikiDetailScreen renders price/non-percentage stats and acquisition details for GTA VI items',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await navigateToTab(tester, 'Wiki');

        const wikiSeedPaths = [
          'assets/data/gta6_clothing.json',
          'assets/data/gta6_styles.json',
          'assets/data/gta6_vehicles.json',
          'assets/data/gta6_weapons.json',
          'assets/data/gta6_activities.json',
        ];

        Map<String, dynamic>? pricedItem;
        Map<String, dynamic>? nonPctStatItem;

        for (final path in wikiSeedPaths) {
          final items = (await readSeedJson(path) as List<dynamic>)
              .cast<Map<String, dynamic>>();
          for (final item in items) {
            if (pricedItem == null && item['price'] is num) {
              pricedItem = item;
            }
            if (nonPctStatItem == null && item['stats'] is Map) {
              final stats = item['stats'] as Map;
              final hasNonPct = stats.values.any(
                (v) => v is String || (v is num && (v > 1 || v < 0)),
              );
              if (hasNonPct) {
                nonPctStatItem = item;
              }
            }
          }
        }

        // Price must be present & rendered without silent fallback to an unpriced item.
        expect(pricedItem, isNotNull);
        final pricedTitle = pricedItem!['title'] as String;
        final priceInt = (pricedItem['price'] as num).toInt();
        final plainPrice = '$priceInt';
        final commaPrice = _formatWithCommas(priceInt);

        await _selectWikiCategory(tester, pricedItem['category'] as String);
        await scrollAndTap(
          tester,
          find.text(pricedTitle).first,
          scrollable: _wikiVerticalScrollable(),
        );
        await pumpFrames(tester, count: 10);

        expect(find.text(pricedTitle), findsWidgets);
        expect(find.byKey(const Key('wiki_where_to_find_section')), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Text &&
                w.data != null &&
                (w.data!.contains(plainPrice) || w.data!.contains(commaPrice)),
          ),
          findsWidgets,
        );

        // Non-0..1 stat must render raw/unit text without a bogus '%' multiplier.
        expect(nonPctStatItem, isNotNull);
        if (nonPctStatItem!['id'] != pricedItem['id']) {
          await tester.tap(find.byType(BackButton));
          await pumpFrames(tester, count: 8);
          await _selectWikiCategory(tester, nonPctStatItem['category'] as String);
          await scrollAndTap(
            tester,
            find.text(nonPctStatItem['title'] as String).first,
            scrollable: _wikiVerticalScrollable(),
          );
          await pumpFrames(tester, count: 10);
        }

        final statsMap = (nonPctStatItem['stats'] as Map).cast<String, dynamic>();
        final nonPctEntry = statsMap.entries.firstWhere(
          (e) =>
              e.value is String ||
              (e.value is num && ((e.value as num) > 1 || (e.value as num) < 0)),
        );
        final statValStr = '${nonPctEntry.value}';
        final matchingStatWidgets = find.byWidgetPredicate(
          (w) => w is Text && w.data != null && w.data!.contains(statValStr),
        );
        expect(matchingStatWidgets, findsWidgets);
        for (final element in matchingStatWidgets.evaluate()) {
          final textWidget = element.widget as Text;
          expect(textWidget.data, isNot(contains('%')));
        }
        if (nonPctEntry.value is num) {
          final bogusPct =
              '${((nonPctEntry.value as num).toDouble() * 100).toStringAsFixed(0)}%';
          expect(find.text(bogusPct), findsNothing);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[F7] Tapping View on Map in WikiDetailScreen jumps to MapTab and targets linked POI',
      (WidgetTester tester) async {
        await pumpCompanionApp(
          tester,
          initialPrefs: gta6PoiFixturePrefs(),
        );
        await navigateToTab(tester, 'Wiki');

        final seedSources = [
          'assets/data/gta6_vehicles.json',
          'assets/data/gta6_weapons.json',
          'assets/data/gta6_clothing.json',
          'assets/data/gta6_styles.json',
          'assets/data/gta6_activities.json',
        ];
        Map<String, dynamic>? linkedItem;
        for (final path in seedSources) {
          final list = (await readSeedJson(path) as List<dynamic>)
              .cast<Map<String, dynamic>>();
          for (final item in list) {
            final locIds = item['locationPoiIds'] as List<dynamic>?;
            if (item['relatedPoiId'] != null ||
                (locIds != null && locIds.isNotEmpty)) {
              linkedItem = item;
              break;
            }
          }
          if (linkedItem != null) break;
        }
        expect(linkedItem, isNotNull);
        final title = linkedItem!['title'] as String;

        await _selectWikiCategory(tester, linkedItem['category'] as String);
        await scrollAndTap(
          tester,
          find.text(title).first,
          scrollable: _wikiVerticalScrollable(),
        );
        await pumpFrames(tester, count: 10);

        final viewOnMapBtn = find.byKey(const Key('wiki_view_on_map_button'));
        await scrollAndTap(tester, viewOnMapBtn);
        await waitForPoiSheetAfterJump(tester);

        expect(find.byKey(const Key('map_category_filter')), findsOneWidget);
        expect(find.textContaining('Coordinates:'), findsOneWidget);
      },
    );

    testWidgets(
      '[F7] Switching to gtav loads legacy GTAV Vehicles and Weapons cleanly',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await switchGameInDrawer(tester, 'gtav');
        await navigateToTab(tester, 'Wiki');

        expect(find.byKey(const Key('wiki_category_chip_Vehicles')), findsOneWidget);
        expect(find.byKey(const Key('wiki_category_chip_Weapons')), findsOneWidget);
        expect(find.text('Truffade Adder'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('[F8] Game-Scoped Guides Tab & Dynamic Guide Categories', () {
    testWidgets(
      '[F8] GuidesTab loads GTA VI guides on launch and displays All chip plus guide cards',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        expect(container.read(currentGameIdProvider), equals('gta6'));

        await navigateToTab(tester, 'Guides');

        final gta6Guides =
            await readSeedJson('assets/data/gta6_guides.json') as List<dynamic>;
        expect(gta6Guides, isNotEmpty);
        final firstGuide = gta6Guides.first as Map<String, dynamic>;

        expect(find.widgetWithText(FilterChip, 'All'), findsOneWidget);
        expect(find.text(firstGuide['title'] as String), findsOneWidget);
      },
    );

    testWidgets(
      '[F8] Selecting a Guides category chip filters guide cards and All restores full list',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await navigateToTab(tester, 'Guides');

        final gta6Guides = (await readSeedJson('assets/data/gta6_guides.json')
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final categories = gta6Guides
            .map((g) => g['category'] as String)
            .toSet()
            .toList();
        expect(categories.length, greaterThanOrEqualTo(2));

        final selectedCategory = categories.first;
        final otherCategoryGuide = gta6Guides.firstWhere(
          (g) => g['category'] != selectedCategory,
        );

        final chipScrollable = find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first;
        final chipFinder = find.widgetWithText(FilterChip, selectedCategory);
        if (chipFinder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            chipFinder,
            120,
            scrollable: chipScrollable,
          );
        }
        await tester.tap(chipFinder.first);
        await pumpFrames(tester, count: 8);

        expect(
          find.text(otherCategoryGuide['title'] as String),
          findsNothing,
        );

        final allChip = find.widgetWithText(FilterChip, 'All');
        if (allChip.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            allChip,
            -120,
            scrollable: chipScrollable,
          );
        }
        await tester.tap(allChip.first);
        await pumpFrames(tester, count: 8);
        expect(
          find.text(otherCategoryGuide['title'] as String),
          findsWidgets,
        );
      },
    );

    testWidgets(
      '[F8] Expanding a guide card renders Markdown walkthrough and metadata badges offline',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await navigateToTab(tester, 'Guides');

        final gta6Guides = (await readSeedJson('assets/data/gta6_guides.json')
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final firstGuide = gta6Guides.first;
        final contentMarkdown = firstGuide['contentMarkdown'] as String? ?? '';
        expect(contentMarkdown.trim(), isNotEmpty);
        final mdSnippet = _extractMarkdownSnippet(contentMarkdown);

        await tester.tap(find.text(firstGuide['title'] as String));
        // Bounded pumpFrames only (no pumpAndSettle due to CachedNetworkImage).
        await pumpFrames(tester, count: 10);

        expect(
          find.text('${firstGuide['readTimeMinutes']} min'),
          findsWidgets,
        );
        expect(find.text(firstGuide['difficulty'] as String), findsWidgets);
        expect(
          find.textContaining(mdSnippet, findRichText: true),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[F8] Switching from gta6 to gtav updates GuidesTab to GTAV guides and categories',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await switchGameInDrawer(tester, 'gtav');
        await navigateToTab(tester, 'Guides');

        expect(
          find.text(
            'Lester Assassinations & Stock Market Investment Strategy (\$2.1B Payout)',
          ),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(FilterChip, 'Money & Stock Market'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '[F8] Re-tapping active Guides navigation destination handles scroll reset cleanly',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await navigateToTab(tester, 'Guides');

        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await pumpFrames(tester, count: 6);

        await navigateToTab(tester, 'Guides');
        expect(tester.takeException(), isNull);
        expect(find.byType(NavigationBar), findsOneWidget);
      },
    );
  });

  group('[F9] Global Search Across Game-Scoped POIs, Wiki & Guides', () {
    testWidgets(
      '[F9] Submitting a query in GlobalSearchBar navigates to SearchScreen with query header',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester, initialPrefs: gta6PoiFixturePrefs());

        final query = (kTestGta6Pois.first['name'] as String).split(' ').first;

        await submitGlobalSearch(tester, query);

        expect(find.text('Search Results for "$query"'), findsOneWidget);
      },
    );

    testWidgets(
      '[F9] SearchScreen surfaces matching Map Locations, Wiki Entries, and Guides & Tutorials',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester, initialPrefs: gta6PoiFixturePrefs());

        final seedVehicles =
            (await readSeedJson('assets/data/gta6_vehicles.json') as List<dynamic>)
                .cast<Map<String, dynamic>>();
        final seedGuides =
            (await readSeedJson('assets/data/gta6_guides.json') as List<dynamic>)
                .cast<Map<String, dynamic>>();

        // Search POI name.
        await submitGlobalSearch(tester, kTestGta6Pois.first['name'] as String);
        expect(find.text('Map Locations'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await pumpFrames(tester, count: 10);

        // Search Wiki item title.
        await submitGlobalSearch(tester, seedVehicles.first['title'] as String);
        expect(find.text('Wiki Entries'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await pumpFrames(tester, count: 10);

        // Search Guide title.
        await submitGlobalSearch(tester, seedGuides.first['title'] as String);
        expect(find.text('Guides & Tutorials'), findsOneWidget);
      },
    );

    testWidgets(
      '[F9] Tapping a Map Locations result navigates back to MapTab and targets the POI',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester, initialPrefs: gta6PoiFixturePrefs());

        final poiName = kTestGta6Pois.first['name'] as String;

        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);

        expect(find.byKey(const Key('map_category_filter')), findsOneWidget);
        expect(find.textContaining('Coordinates:'), findsOneWidget);
        expect(find.text(poiName), findsWidgets);
      },
    );

    testWidgets(
      '[F9] Tapping a Wiki Entries result opens WikiDetailScreen for that item',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        final seedVehicles =
            (await readSeedJson('assets/data/gta6_vehicles.json') as List<dynamic>)
                .cast<Map<String, dynamic>>();
        final vehicleTitle = seedVehicles.first['title'] as String;

        await submitGlobalSearch(tester, vehicleTitle);
        await tester.tap(findSearchResult(vehicleTitle).first);
        await pumpFrames(tester, count: 10);

        expect(
          find.byKey(const Key('wiki_where_to_find_section')),
          findsOneWidget,
        );
        expect(find.text(vehicleTitle), findsWidgets);
      },
    );

    testWidgets(
      '[F9] Search results are strictly scoped to the active game (GTAV items excluded in GTA VI)',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        expect(container.read(currentGameIdProvider), equals('gta6'));

        await submitGlobalSearch(tester, 'Truffade Adder');
        expect(find.text('No results found.'), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await pumpFrames(tester, count: 8);

        await switchGameInDrawer(tester, 'gtav');
        await submitGlobalSearch(tester, 'Truffade Adder');
        expect(find.text('Wiki Entries'), findsOneWidget);
        expect(find.text('Truffade Adder'), findsWidgets);
      },
    );
  });
}
