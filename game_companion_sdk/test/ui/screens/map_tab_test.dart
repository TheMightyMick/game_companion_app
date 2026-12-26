import 'package:game_companion_sdk/sdk/models/custom_pin.dart';
import 'package:game_companion_sdk/sdk/models/game_manifest.dart';
import 'package:game_companion_sdk/sdk/models/map_poi.dart';
import 'package:game_companion_sdk/sdk/models/map_region_label.dart';
import 'package:game_companion_sdk/sdk/map/map_label_provider.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/vector_map_providers.dart';
import 'package:game_companion_sdk/ui/providers/wiki_providers.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:game_companion_sdk/ui/providers/map_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:game_companion_sdk/ui/screens/map_tab.dart';
import 'package:game_companion_sdk/sdk/storage/collection_tracker.dart';
import 'package:game_companion_sdk/ui/providers/custom_pin_provider.dart';
import 'package:game_companion_sdk/sdk/map/poi_provider.dart';
import 'package:game_companion_sdk/sdk/map/target_map_position_provider.dart';
import 'package:game_companion_sdk/sdk/map/coords_helper.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';

void main() {
  testWidgets('MapTab builds and shows filters, layer switcher, and telemetry pill', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: '1',
        name: 'Spaceship Part 1',
        category: 'collectibles',
        subCategory: 'parts',
        gameX: 0,
        gameY: 0,
        description: 'desc',
        isCollectable: true,
      )
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentGameIdProvider.overrideWith((ref) => 'gtav'),
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          poiProvider.overrideWith((ref) => Future.value(testPois)),
          mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(MapTab), findsOneWidget);
    expect(find.byType(FlutterMap, skipOffstage: false), findsOneWidget);
    expect(find.byType(FilterChip), findsWidgets);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Hide Found'), findsOneWidget);
    expect(find.text('0/1 Found (0%)'), findsOneWidget);
    expect(find.byTooltip('Switch Map Layer'), findsOneWidget);
  });

  testWidgets('MapTab reacts to targetMapPositionProvider', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value([])),
        mapPoiProvider.overrideWith((ref) => Future.value([])),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Verify initial state
    expect(find.byType(FlutterMap, skipOffstage: false), findsOneWidget);

    // Set a new target position
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(-500.0, 1200.0),
      zoom: 4.5,
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // After animation/build finishes, the target position should have been reset to null
    final targetPos = container.read(targetMapPositionProvider);
    expect(targetPos, isNull);
  });

  testWidgets('MapTab layer switcher toggles activeMapLayerProvider', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        mapPoiProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();

    expect(container.read(activeMapLayerProvider), MapLayerType.road);

    // Tap layer switcher button
    await tester.tap(find.byTooltip('Switch Map Layer'));
    await tester.pumpAndSettle();

    // Tap Satellite option
    await tester.tap(find.text('Satellite'));
    await tester.pumpAndSettle();

    expect(container.read(activeMapLayerProvider), MapLayerType.satellite);
  });

  testWidgets('MapTab hideCollectedPins removes collected markers from view', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'collected_1': true});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: '1',
        name: 'Part 1',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 0,
        gameY: 0,
        description: 'desc',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: '2',
        name: 'Part 2',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 100,
        gameY: 100,
        description: 'desc',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
      ],
    );
    container.read(mapFilterProvider.notifier).enableAll();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();

    // Telemetry reflects 1 of 2 collected
    expect(find.text('1/2 Found (50%)'), findsOneWidget);

    // Initial state: both markers rendered (one collected with checkmark)
    expect(find.byIcon(Icons.check), findsOneWidget);

    // Toggle 'Hide Found'
    await tester.tap(find.text('Hide Found'));
    await tester.pump(const Duration(milliseconds: 50));

    // Now the collected marker is omitted
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('MapTab filter sheet displays accordion groups and subcategories', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'sp_1',
        name: 'Spaceship Part 1',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 0,
        gameY: 0,
        description: 'desc',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: 'sj_1',
        name: 'Stunt Jump 1',
        category: 'stunts',
        subCategory: 'stunt_jumps',
        gameX: 100,
        gameY: 100,
        description: 'desc',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();

    // Open the Filter Sheet
    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pumpAndSettle();

    // Check Sheet Header and Main Accordion Groups
    expect(find.text('Map Filters & Progress'), findsOneWidget);
    expect(find.text('Select All'), findsOneWidget);
    expect(find.text('Clear All'), findsOneWidget);
    expect(find.text('Collectibles'), findsWidgets);

    final sheetScrollable = find
        .descendant(
          of: find.byType(DraggableScrollableSheet),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final groupLabel in const [
      'Stunts & Aerial',
      'Services',
      'Secrets & World',
    ]) {
      await tester.scrollUntilVisible(
        find.text(groupLabel),
        200,
        scrollable: sheetScrollable,
      );
      expect(find.text(groupLabel), findsWidgets);
    }

    // Tap Done to close
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  });

  testWidgets('MapTab displays Stunt Jump specifications in detail sheet', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final stuntJump = MapPointOfInterest(
      id: 'stunt_jump_01',
      name: 'Del Perro Freeway Jump',
      category: 'stunts',
      subCategory: 'stunt_jumps',
      gameX: -1200.0,
      gameY: -800.0,
      description: 'Jump over the barrier onto the freeway',
      isCollectable: true,
      takeoffDirection: 'East-Southeast',
      landingZone: 'Freeway median between lanes',
      vehicleRecommendation: 'Pegassi Bati 801',
    );

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        mapPoiProvider.overrideWith((ref) => Future.value([stuntJump])),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );
    container.read(mapFilterProvider.notifier).enableAll();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();

    // Tap on the Stunt Jump marker
    await tester.tap(find.byIcon(Icons.sports_motorsports));
    await tester.pumpAndSettle();

    // Verify detail sheet shows stunt jump specifications prominently
    expect(find.text('Del Perro Freeway Jump'), findsOneWidget);
    expect(find.text('Stunt Jump Specifications'), findsOneWidget);
    expect(find.textContaining('East-Southeast'), findsOneWidget);
    expect(find.textContaining('Freeway median between lanes'), findsOneWidget);
    expect(find.textContaining('Pegassi Bati 801'), findsOneWidget);

    // Tap Mark as Collected
    await tester.tap(find.text('Mark as Collected'));
    await tester.pumpAndSettle();

    // Verify state updated
    expect(container.read(collectionTrackerProvider).contains('stunt_jump_01'), isTrue);
  });

  testWidgets('MapTab triggers marker shake animation for targeted POI and automatically opens info card upon completion', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'target_poi_1',
        name: 'Target Spaceship Part',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 200,
        gameY: 300,
        description: 'Specific part found in alley',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: 'other_poi_2',
        name: 'Other Letter Scrap',
        category: 'collectibles',
        subCategory: 'letter_scraps',
        gameX: 500,
        gameY: 600,
        description: 'Other item desc',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Verify baseline: markers are rendered and no shake animation is running
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsNothing);
    expect(find.byKey(const Key('shaking_marker_icon_other_poi_2')), findsNothing);
    expect(find.text('Target Spaceship Part'), findsNothing);

    // Simulate search result selection targeting 'target_poi_1'
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(200, 300),
      zoom: 4.5,
      poiId: 'target_poi_1',
      shakeAndOpenCard: true,
    );

    // Pump to process targetMapPositionProvider listener
    await tester.pump();

    // Provider should have been reset to null
    expect(container.read(targetMapPositionProvider), isNull);

    // Targeted marker icon must now be actively shaking
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsOneWidget);
    // Non-targeted marker must NOT be shaking
    expect(find.byKey(const Key('shaking_marker_icon_other_poi_2')), findsNothing);

    // Midway through shake (500ms): target marker is still shaking
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsOneWidget);
    expect(find.byKey(const Key('shaking_marker_icon_other_poi_2')), findsNothing);

    // Finish remaining shake duration (600ms, total 1100ms)
    await tester.pump(const Duration(milliseconds: 600));

    // Shake animation is now finished
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsNothing);

    // Pump and settle to let bottom sheet info card complete entrance transition
    await tester.pumpAndSettle();

    // Info card for the targeted POI should now be open automatically
    expect(find.text('Target Spaceship Part'), findsOneWidget);
    expect(find.text('Specific part found in alley'), findsOneWidget);
  });

  testWidgets('MapTab manual marker tap opens info card directly without shake animation', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'manual_poi',
        name: 'Manual Tap POI',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 100,
        gameY: 100,
        description: 'Tapped manually on map',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );
    container.read(mapFilterProvider.notifier).enableAll();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Tap marker directly on map
    await tester.tap(find.byKey(const Key('map_marker_manual_poi')));
    await tester.pumpAndSettle();

    // Info card opens directly
    expect(find.text('Manual Tap POI'), findsOneWidget);
    // No shake animation was triggered
    expect(find.byKey(const Key('shaking_marker_icon_manual_poi')), findsNothing);
  });

  testWidgets('MapTab navigation without POI selection moves map without shake or card', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'poi_nopoi',
        name: 'Unselected POI',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 100,
        gameY: 100,
        description: 'desc',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Navigate to coordinate without POI
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(100, 100),
      zoom: 4.5,
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();

    // No modal info card opened
    expect(find.text('Unselected POI'), findsNothing);
    expect(find.byKey(const Key('shaking_marker_icon_poi_nopoi')), findsNothing);
  });

  testWidgets('MapTab manual tap on another marker during shake animation cancels shake and opens tapped marker without opening target POI card', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'target_poi_1',
        name: 'Target Spaceship Part',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 200,
        gameY: 300,
        description: 'Specific part found in alley',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: 'other_poi_2',
        name: 'Other Letter Scrap',
        category: 'collectibles',
        subCategory: 'letter_scraps',
        gameX: 500,
        gameY: 600,
        description: 'Other item desc',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );
    container.read(mapFilterProvider.notifier).enableAll();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Trigger target shake on target_poi_1
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(200, 300),
      zoom: 4.5,
      poiId: 'target_poi_1',
      shakeAndOpenCard: true,
    );
    await tester.pump();

    // Target marker is shaking
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsOneWidget);

    // Advance 400ms into shake
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsOneWidget);

    // While shaking, user manually taps other_poi_2
    await tester.tap(find.byKey(const Key('map_marker_other_poi_2')));
    await tester.pump();

    // Shake must be immediately cancelled
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsNothing);

    await tester.pumpAndSettle();

    // Tapped marker info card is open
    expect(find.text('Other Letter Scrap'), findsOneWidget);
    // Original target card must NOT be open
    expect(find.text('Target Spaceship Part'), findsNothing);

    // Advance further past the original 1000ms animation duration
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    // Target card STILL must not open
    expect(find.text('Target Spaceship Part'), findsNothing);
    expect(find.text('Other Letter Scrap'), findsOneWidget);
  });

  testWidgets('MapTab manual tap on shaking target marker opens info card cleanly once', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'target_poi_1',
        name: 'Target Spaceship Part',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 200,
        gameY: 300,
        description: 'Specific part found in alley',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Trigger target shake
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(200, 300),
      zoom: 4.5,
      poiId: 'target_poi_1',
      shakeAndOpenCard: true,
    );
    await tester.pump();

    // Marker is shaking
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsOneWidget);

    // Tap the target marker directly while shaking
    await tester.tap(find.byKey(const Key('map_marker_target_poi_1')));
    await tester.pump();

    // Shake cancelled
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_1')), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Target Spaceship Part'), findsOneWidget);

    // Dismiss bottom sheet
    Navigator.of(tester.element(find.text('Target Spaceship Part'))).pop();
    await tester.pumpAndSettle();

    // Card should be dismissed completely (not duplicated underneath)
    expect(find.text('Target Spaceship Part'), findsNothing);

    // Advance past original shake time to ensure no secondary trigger fires
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();
    expect(find.text('Target Spaceship Part'), findsNothing);
  });

  testWidgets('MapTab rapid successive targetMapPosition updates cancel prior shake and target latest POI', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'poi_first',
        name: 'First Target',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 200,
        gameY: 300,
        description: 'First desc',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: 'poi_second',
        name: 'Second Target',
        category: 'collectibles',
        subCategory: 'letter_scraps',
        gameX: 400,
        gameY: 500,
        description: 'Second desc',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Trigger target 1
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(200, 300),
      zoom: 4.5,
      poiId: 'poi_first',
      shakeAndOpenCard: true,
    );
    await tester.pump();
    expect(find.byKey(const Key('shaking_marker_icon_poi_first')), findsOneWidget);

    // Advance 200ms
    await tester.pump(const Duration(milliseconds: 200));

    // Rapidly trigger target 2
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(400, 500),
      zoom: 4.5,
      poiId: 'poi_second',
      shakeAndOpenCard: true,
    );
    await tester.pump();

    // First shake cancelled, second shake active
    expect(find.byKey(const Key('shaking_marker_icon_poi_first')), findsNothing);
    expect(find.byKey(const Key('shaking_marker_icon_poi_second')), findsOneWidget);

    // Finish remaining second shake duration (1100ms)
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();

    // Second target card opened
    expect(find.text('Second Target'), findsOneWidget);
    // First target card NEVER opened
    expect(find.text('First Target'), findsNothing);
  });

  testWidgets('MapTab shake animation cancels and does not open info card when tab becomes inactive (TickerMode false)', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'target_poi_inactive',
        name: 'Inactive Tab Target',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 200,
        gameY: 300,
        description: 'Should not open over other tab',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    bool tabActive = true;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return TickerMode(
                  enabled: tabActive,
                  child: const MapTab(),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Trigger target shake
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(200, 300),
      zoom: 4.5,
      poiId: 'target_poi_inactive',
      shakeAndOpenCard: true,
    );
    await tester.pump();
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_inactive')), findsOneWidget);

    // Advance 300ms
    await tester.pump(const Duration(milliseconds: 300));

    // Simulate user switching away from map tab (TickerMode becomes false in IndexedStack)
    tabActive = false;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: false,
              child: const MapTab(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Advance past remaining shake duration
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    // Info card must NEVER open because map tab was inactive
    expect(find.text('Inactive Tab Target'), findsNothing);
  });

  testWidgets('MapTab opening category filter sheet cancels active shake without ghost modal', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'target_poi_filter',
        name: 'Target Before Filter',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 200,
        gameY: 300,
        description: 'Interrupted by filter FAB',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Trigger target shake
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(200, 300),
      zoom: 4.5,
      poiId: 'target_poi_filter',
      shakeAndOpenCard: true,
    );
    await tester.pump();
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_filter')), findsOneWidget);

    // Tap category filter FAB during active shake
    await tester.tap(find.byKey(const Key('map_category_filter')));
    await tester.pump();

    // Shake must be immediately cancelled
    expect(find.byKey(const Key('shaking_marker_icon_target_poi_filter')), findsNothing);

    await tester.pumpAndSettle();

    // Filter sheet is open
    expect(find.textContaining('Map Filters'), findsOneWidget);

    // Advance past shake duration
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pumpAndSettle();

    // Target POI card must NOT open over the filter sheet
    expect(find.text('Target Before Filter'), findsNothing);
    expect(find.textContaining('Map Filters'), findsOneWidget);
  });

  testWidgets('MapTab targeted marker displays original map item icon instead of target symbol', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'property_cinema_doppler',
        name: 'Cinema Doppler',
        category: 'services',
        subCategory: 'properties',
        gameX: 312.4,
        gameY: 184.2,
        description: 'Historic cinema venue located on Vinewood Boulevard',
        isCollectable: false,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Trigger target navigation from search
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoords(312.4, 184.2),
      zoom: 4.5,
      poiId: 'property_cinema_doppler',
      shakeAndOpenCard: true,
    );
    await tester.pump();

    // Must show original property/cinema icon (Icons.apartment), NOT target symbol (Icons.my_location)
    expect(find.byIcon(Icons.apartment), findsOneWidget);
    expect(find.byIcon(Icons.my_location), findsNothing);

    // After animation completes
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pumpAndSettle();

    // Info card opened and original icon remains, never replaced by target symbol
    expect(find.text('Cinema Doppler'), findsOneWidget);
    expect(find.byIcon(Icons.my_location), findsNothing);
  });

  testWidgets('Find Next Closest displays floating SnackBar and tapping View successfully opens nearest POI details', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'sub_piece_1',
        name: 'Submarine Piece #01',
        category: 'collectibles',
        subCategory: 'submarine_pieces',
        gameX: -100.0,
        gameY: 200.0,
        description: 'First piece in Paleto Bay',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: 'sub_piece_2',
        name: 'Submarine Piece #02 - Paleto Cove',
        category: 'collectibles',
        subCategory: 'submarine_pieces',
        gameX: 1200.0,
        gameY: 1500.0,
        description: 'Paleto Cove Propeller Assembly',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );
    container.read(mapFilterProvider.notifier).enableAll();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Tap first marker to open its info card
    await tester.tap(find.byKey(const Key('map_marker_sub_piece_1')));
    await tester.pumpAndSettle();

    // First POI details sheet is open
    expect(find.text('Submarine Piece #01'), findsOneWidget);
    expect(find.text('Find Next Closest'), findsOneWidget);

    // Tap 'Find Next Closest'
    await tester.tap(find.text('Find Next Closest'));
    await tester.pump();

    // Nearest POI is set as both selected and highlighted, and begins shaking immediately
    expect(container.read(selectedPoiProvider)?.id, 'sub_piece_2');
    expect(container.read(highlightedPoiProvider)?.id, 'sub_piece_2');
    expect(find.byKey(const Key('shaking_marker_icon_sub_piece_2')), findsOneWidget);
    // Original subcategory icon (Icons.sailing) and color (0xFF00B0FF) are preserved; Icons.my_location & Colors.amber are never used
    expect(find.byIcon(Icons.my_location), findsNothing);
    expect(find.byIcon(Icons.sailing), findsWidgets);
    final highlightedContainer = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const Key('map_marker_sub_piece_2')),
        matching: find.byType(Container),
      ).first,
    );
    final highlightedDeco = highlightedContainer.decoration as BoxDecoration;
    expect(highlightedDeco.color, const Color(0xFF00B0FF));
    expect(highlightedDeco.color, isNot(equals(Colors.amber)));
    expect((highlightedDeco.border as Border).top.color, Colors.white);
    expect((highlightedDeco.border as Border).top.width, 3.0);
    expect(highlightedDeco.boxShadow, isNotNull);
    expect(highlightedDeco.boxShadow!.length, greaterThanOrEqualTo(2));

    await tester.pumpAndSettle();

    // The first bottom sheet should now be closed
    expect(find.text('First piece in Paleto Bay'), findsNothing);

    // Floating SnackBar must be displayed with 'View' action
    expect(find.text('Submarine Piece #02 - Paleto Cove'), findsOneWidget);
    expect(find.textContaining('Targeted closest (~'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    final snackBarFinder = find.byType(SnackBar);
    expect(snackBarFinder, findsOneWidget);
    final snackBar = tester.widget<SnackBar>(snackBarFinder);
    expect(snackBar.behavior, SnackBarBehavior.floating);

    // Tap 'View' on the SnackBar
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();

    // The nearest POI details sheet must now be open!
    expect(find.text('Submarine Piece #02 - Paleto Cove'), findsOneWidget);
    expect(find.text('Paleto Cove Propeller Assembly'), findsOneWidget);
  });

  testWidgets('Selected marker enlarges, shows white border & halo, renders on top in MarkerLayer, and clears on empty map tap', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'cluster_poi_1',
        name: 'Cluster Spaceship Part',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 100.0,
        gameY: 100.0,
        description: 'First overlapping POI',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: 'cluster_poi_2',
        name: 'Cluster Letter Scrap',
        category: 'collectibles',
        subCategory: 'letter_scraps',
        gameX: 102.0,
        gameY: 102.0,
        description: 'Second overlapping POI',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );
    container.read(mapFilterProvider.notifier).enableAll();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Initially no POI is selected and both markers are 40x40 in original order
    expect(container.read(selectedPoiProvider), isNull);
    var markerLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(markerLayer.markers.length, 2);
    expect(markerLayer.markers[0].width, 40.0);
    expect(markerLayer.markers[1].width, 40.0);
    expect((markerLayer.markers[0].child as GestureDetector).key, const Key('map_marker_cluster_poi_1'));
    expect((markerLayer.markers[1].child as GestureDetector).key, const Key('map_marker_cluster_poi_2'));

    // Because cluster_poi_2 (40x40) overlaps cluster_poi_1 (100,100 vs 102,102) before selection,
    // invoke cluster_poi_1's onTap to select it, then verify it moves to the top (last in MarkerLayer)
    // and can now be directly hit-tested via tester.tap!
    tester.widget<GestureDetector>(find.byKey(const Key('map_marker_cluster_poi_1'))).onTap!();
    await tester.pumpAndSettle();

    // Dismiss the detail bottom sheet so we can inspect the map state
    Navigator.of(tester.element(find.text('Cluster Spaceship Part'))).pop();
    await tester.pumpAndSettle();

    // cluster_poi_1 remains selected on the map
    expect(container.read(selectedPoiProvider)?.id, 'cluster_poi_1');

    // Verify cluster_poi_1 is sorted LAST in MarkerLayer (renders on top of overlapping markers) and enlarged to 50x50
    markerLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect((markerLayer.markers.first.child as GestureDetector).key, const Key('map_marker_cluster_poi_2'));
    expect(markerLayer.markers.first.width, 40.0);
    expect((markerLayer.markers.last.child as GestureDetector).key, const Key('map_marker_cluster_poi_1'));
    expect(markerLayer.markers.last.width, 50.0);
    expect(markerLayer.markers.last.height, 50.0);

    // Because cluster_poi_1 is now rendered on top of cluster_poi_2, a direct screen tap hits cluster_poi_1 cleanly!
    await tester.tap(find.byKey(const Key('map_marker_cluster_poi_1')));
    await tester.pumpAndSettle();
    expect(find.text('Cluster Spaceship Part'), findsOneWidget);
    Navigator.of(tester.element(find.text('Cluster Spaceship Part'))).pop();
    await tester.pumpAndSettle();

    // Verify white border (width 3) and halo BoxShadow while keeping original subcategory color (not Colors.amber)
    final markerContainer = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const Key('map_marker_cluster_poi_1')),
        matching: find.byType(Container),
      ).first,
    );
    final decoration = markerContainer.decoration as BoxDecoration;
    expect(decoration.color, isNot(equals(Colors.amber)));
    expect(decoration.border, isNotNull);
    expect((decoration.border as Border).top.color, Colors.white);
    expect((decoration.border as Border).top.width, 3.0);
    expect(decoration.boxShadow, isNotNull);
    expect(decoration.boxShadow!.isNotEmpty, isTrue);

    // Simulate tapping empty map space via FlutterMap.options.onTap
    final flutterMap = tester.widget<FlutterMap>(find.byType(FlutterMap));
    flutterMap.options.onTap?.call(
      const TapPosition(Offset.zero, Offset.zero),
      inGameToMapCoords(0, 0),
    );
    await tester.pump();

    // Selection is cleared and marker returns to 40x40
    expect(container.read(selectedPoiProvider), isNull);
    markerLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(markerLayer.markers.every((m) => m.width == 40.0), isTrue);
  });

  testWidgets('MapTab starts with only Services enabled by default and shows empty-filter helper card with Reset Defaults when all filters are cleared', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'safehouse_1',
        name: 'Franklin Safehouse',
        category: 'services',
        subCategory: 'safehouses',
        gameX: -50.0,
        gameY: -100.0,
        description: 'Starting safehouse',
        isCollectable: false,
      ),
      MapPointOfInterest(
        id: 'collectible_1',
        name: 'Spaceship Part 1',
        category: 'collectibles',
        subCategory: 'spaceship_parts',
        gameX: 500.0,
        gameY: 600.0,
        description: 'Hidden part',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // By default, only 'services' (safehouse_1) is rendered; collectible_1 is hidden
    expect(find.byKey(const Key('map_marker_safehouse_1')), findsOneWidget);
    expect(find.byKey(const Key('map_marker_collectible_1')), findsNothing);
    expect(find.byKey(const Key('empty_filter_helper_card')), findsNothing);

    // Clear all filters
    container.read(mapFilterProvider.notifier).disableAll();
    await tester.pump();

    // All markers are hidden and the empty-filter helper card is visible
    expect(find.byKey(const Key('map_marker_safehouse_1')), findsNothing);
    expect(find.byKey(const Key('empty_filter_helper_card')), findsOneWidget);
    expect(find.text('All pins hidden — select a category above or tap Filters'), findsOneWidget);
    expect(find.text('Reset Defaults'), findsOneWidget);

    // Tap 'Reset Defaults'
    await tester.tap(find.byKey(const Key('reset_default_filters_button')));
    await tester.pump(const Duration(milliseconds: 50));

    // Services markers are restored and the empty-filter helper card is hidden
    expect(find.byKey(const Key('empty_filter_helper_card')), findsNothing);
    expect(find.byKey(const Key('map_marker_safehouse_1')), findsOneWidget);
    expect(find.byKey(const Key('map_marker_collectible_1')), findsNothing);
  });

  testWidgets('Find Next Closest SnackBar is immediately dismissed when user taps a map marker to open its info card', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final testPois = [
      MapPointOfInterest(
        id: 'sub_piece_1',
        name: 'Submarine Piece #01',
        category: 'collectibles',
        subCategory: 'submarine_pieces',
        gameX: -100.0,
        gameY: 200.0,
        description: 'First piece in Paleto Bay',
        isCollectable: true,
      ),
      MapPointOfInterest(
        id: 'sub_piece_2',
        name: 'Submarine Piece #02 - Paleto Cove',
        category: 'collectibles',
        subCategory: 'submarine_pieces',
        gameX: 1200.0,
        gameY: 1500.0,
        description: 'Paleto Cove Propeller Assembly',
        isCollectable: true,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gtav'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value(testPois)),
        mapPoiProvider.overrideWith((ref) => Future.value(testPois)),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );
    container.read(mapFilterProvider.notifier).enableAll();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // 1. Tap first marker and trigger 'Find Next Closest'
    await tester.tap(find.byKey(const Key('map_marker_sub_piece_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find Next Closest'));
    await tester.pumpAndSettle();

    // Confirm the floating SnackBar is currently visible
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('Targeted closest (~'), findsOneWidget);

    // 2. Instead of tapping 'View' on the SnackBar, tap the marker directly on the map
    await tester.tap(find.byKey(const Key('map_marker_sub_piece_2')));
    await tester.pumpAndSettle();

    // The floating SnackBar must be immediately dismissed while the info sheet is open
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('Targeted closest (~'), findsNothing);
    expect(find.text('Paleto Cove Propeller Assembly'), findsOneWidget);
  });

  testWidgets('GTA 6 MapTab decouples maxNativeZoom (4) from maxZoom (7.0) and retains ancestors on tile error', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentGameIdProvider.overrideWith((ref) => 'gta6'),
          mapEngineOverrideProvider.overrideWith((ref) => MapEngine.flutterMap),
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          poiProvider.overrideWith((ref) => Future.value([])),
          mapPoiProvider.overrideWith((ref) => Future.value([])),
          wikiItemsProvider.overrideWith((ref) => Future.value([])),
        ],
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final flutterMap = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(flutterMap.options.minZoom, 0.0);
    expect(flutterMap.options.maxZoom, 7.0);
    expect(flutterMap.options.initialZoom, 1.5);

    final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(tileLayer.minNativeZoom, 2);
    expect(tileLayer.maxNativeZoom, 4);
    expect(tileLayer.maxZoom, double.infinity);
    expect(tileLayer.keepBuffer, 1);
    expect(tileLayer.tileBuilder, isNotNull);
    expect(tileLayer.errorImage, isNull);
    expect(tileLayer.tileBounds, isNotNull);

    expect(find.byKey(const Key('map_zoom_in_button')), findsOneWidget);
    expect(find.byKey(const Key('map_zoom_out_button')), findsOneWidget);
    expect(find.byKey(const Key('map_attribution_badge')), findsNothing);
    expect(find.textContaining('map.gtadb.org'), findsNothing);
  });

  testWidgets('GTA 6 zoom controls respect [0.0, 7.0], clamp target jumps, and compact markers at z >= 5.5', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final gta6Cal = GameRegistry().getGame('gta6')!.mapConfig!.calibration;
    final testPoi = MapPointOfInterest(
      id: 'gta6_shop_1',
      name: 'Vice City Outfitters',
      category: 'shops_customization',
      subCategory: 'clothing_stores',
      gameX: -3400.0,
      gameY: 800.0,
      description: 'Enterable clothing store',
      isCollectable: false,
    );
    final testPin = CustomPin(
      id: 'pin_1',
      title: 'Enterable Motel',
      note: 'Dark-blue footprint',
      iconKey: 'location_on',
      colorHex: '#FF448AFF',
      gameX: -3350.0,
      gameY: 820.0,
    );

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gta6'),
        mapEngineOverrideProvider.overrideWith((ref) => MapEngine.flutterMap),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value([testPoi])),
        mapPoiProvider.overrideWith((ref) => Future.value([testPoi])),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await container.read(customPinsProvider.notifier).addPin(testPin);
    await tester.pump();

    // At initial zoom (1.5 < 5.5), markers use standard 40.0 (POI) and 48.0 (custom pin).
    var markerLayer = tester.widget<MarkerLayer>(
      find.byKey(const Key('game_map_marker_layer')),
    );
    expect(markerLayer.markers.length, 2);
    expect(markerLayer.markers[0].width, 40.0);
    expect(markerLayer.markers[1].width, 48.0);

    // Step zoom up to 5.5 via the '+' button (1.5 -> 2.5 -> 3.5 -> 4.5 -> 5.5).
    for (int i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('map_zoom_in_button')));
      await tester.pump();
    }
    await tester.pump();

    // At z == 5.5, GTA 6 markers compact to 32.0 (unselected POI) and 36.0 (custom pin).
    markerLayer = tester.widget<MarkerLayer>(
      find.byKey(const Key('game_map_marker_layer')),
    );
    expect(markerLayer.markers[0].width, 32.0);
    expect(markerLayer.markers[1].width, 36.0);

    // Selecting the POI at z >= 5.5 enlarges it to compact-selected 42.0 (not 50.0).
    container.read(selectedPoiProvider.notifier).state = testPoi;
    await tester.pump();
    markerLayer = tester.widget<MarkerLayer>(
      find.byKey(const Key('game_map_marker_layer')),
    );
    expect(markerLayer.markers[0].width, 42.0);
    container.read(selectedPoiProvider.notifier).state = null;
    await tester.pump();

    // Tap '+' twice more (5.5 -> 6.5 -> 7.0) and verify Zoom In button disables at maxZoom (7.0).
    await tester.tap(find.byKey(const Key('map_zoom_in_button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('map_zoom_in_button')));
    await tester.pump();

    final zoomInFab = tester.widget<FloatingActionButton>(
      find.byKey(const Key('map_zoom_in_button')),
    );
    expect(zoomInFab.onPressed, isNull);

    // Programmatic TargetMapPosition jump with zoom below minZoom clamps cleanly to 0.0.
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoordsForGame(-3400.0, 800.0, gta6Cal),
      zoom: -5.0,
    );
    await tester.pump();
    await tester.pump();

    final zoomOutFab = tester.widget<FloatingActionButton>(
      find.byKey(const Key('map_zoom_out_button')),
    );
    expect(zoomOutFab.onPressed, isNull);

    // Markers restore to standard 40.0 / 48.0 below 5.5.
    markerLayer = tester.widget<MarkerLayer>(
      find.byKey(const Key('game_map_marker_layer')),
    );
    expect(markerLayer.markers[0].width, 40.0);
    expect(markerLayer.markers[1].width, 48.0);

    // Drain any pending flutter_map/Material timers before teardown.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('GTA 6 renders overview region labels at z <= 3.5 and switches to district labels at z >= 4.5', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final gta6Cal = GameRegistry().getGame('gta6')!.mapConfig!.calibration;
    const testLabels = [
      MapRegionLabel(
        id: 'vice_city',
        name: 'Vice City',
        tier: MapLabelTier.region,
        gameX: -3400.0,
        gameY: 800.0,
        minZoom: 0.0,
        maxZoom: 3.5,
      ),
      MapRegionLabel(
        id: 'vc_international_airport',
        name: 'VC International Airport',
        tier: MapLabelTier.district,
        gameX: -3400.0,
        gameY: 800.0,
        minZoom: 4.5,
        maxZoom: 7.0,
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        currentGameIdProvider.overrideWith((ref) => 'gta6'),
        mapEngineOverrideProvider.overrideWith((ref) => MapEngine.flutterMap),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        poiProvider.overrideWith((ref) => Future.value([])),
        mapPoiProvider.overrideWith((ref) => Future.value([])),
        wikiItemsProvider.overrideWith((ref) => Future.value([])),
        mapRegionLabelsProvider.overrideWith((ref) => Future.value(testLabels)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // At initial zoom (1.5 <= 3.5): region label visible, district label hidden.
    expect(find.byKey(const Key('game_map_label_layer')), findsOneWidget);
    expect(find.byKey(const Key('map_label_vice_city')), findsOneWidget);
    expect(find.byKey(const Key('map_label_vc_international_airport')), findsNothing);

    // Move to mid-transition zoom (4.0): neither tier renders.
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoordsForGame(-3400.0, 800.0, gta6Cal),
      zoom: 4.0,
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('game_map_label_layer')), findsNothing);
    expect(find.byKey(const Key('map_label_vice_city')), findsNothing);
    expect(find.byKey(const Key('map_label_vc_international_airport')), findsNothing);

    // Move to street/building zoom (4.5): district label renders, region label hidden.
    container.read(targetMapPositionProvider.notifier).state = TargetMapPosition(
      position: inGameToMapCoordsForGame(-3400.0, 800.0, gta6Cal),
      zoom: 4.5,
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('game_map_label_layer')), findsOneWidget);
    expect(find.byKey(const Key('map_label_vice_city')), findsNothing);
    expect(find.byKey(const Key('map_label_vc_international_airport')), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('GTA V TileLayer keeps default tileBuilder, keepBuffer, errorImage, and no region label overlay', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentGameIdProvider.overrideWith((ref) => 'gtav'),
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          poiProvider.overrideWith((ref) => Future.value([])),
          mapPoiProvider.overrideWith((ref) => Future.value([])),
          wikiItemsProvider.overrideWith((ref) => Future.value([])),
        ],
        child: const MaterialApp(
          home: Scaffold(body: MapTab()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(tileLayer.tileBuilder, isNull);
    expect(tileLayer.keepBuffer, 3);
    expect(tileLayer.errorImage, isNotNull);
    expect(tileLayer.minNativeZoom, 0);
    expect(tileLayer.maxNativeZoom, 7);
    expect(find.byKey(const Key('game_map_label_layer')), findsNothing);
  });
}
