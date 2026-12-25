import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/main.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';
import 'package:game_companion_sdk/ui/providers/custom_pin_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Standard E2E logical viewport (800x1200) preventing 600px vertical sheet/detail clipping.
const Size kE2eViewportSize = Size(800, 1200);

/// Isolated GTA VI POI fixture set for behavioral E2E tests while bundled
/// `assets/data/gta6_map_pois.json` is intentionally empty (`[]`) pending
/// final base-map coordinate alignment.
const List<Map<String, dynamic>> kTestGta6Pois = [
  {
    'id': 'vc_workshop_ocean_beach',
    'name': 'Ocean Beach Customs',
    'category': 'shops_customization',
    'subCategory': 'vehicle_workshops',
    'gameX': -3400.0,
    'gameY': 800.0,
    'description': 'Fixture vehicle workshop near Vice City center.',
    'isCollectable': false,
    'region': 'Vice City',
  },
  {
    'id': 'vc_safehouse_sunset_palms',
    'name': 'Sunset Palms Motel',
    'category': 'safehouses_properties',
    'subCategory': 'safehouses',
    'gameX': -1800.0,
    'gameY': 2200.0,
    'description': 'Fixture safehouse in Leonida.',
    'isCollectable': false,
    'region': 'Vice City',
  },
  {
    'id': 'vc_collectible_doubloon_01',
    'name': 'Keys Sunken Doubloon #01',
    'category': 'collectibles_secrets',
    'subCategory': 'collectibles',
    'gameX': -5000.0,
    'gameY': -600.0,
    'description': 'Fixture collectible in Leonida.',
    'isCollectable': true,
    'region': 'Leonida Keys',
  },
  {
    'id': 'vc_race_midnight_causeway',
    'name': 'Midnight Causeway Sprint',
    'category': 'activities',
    'subCategory': 'races',
    'gameX': -1800.0,
    'gameY': -600.0,
    'description': 'Fixture street race activity.',
    'isCollectable': true,
    'region': 'Vice City',
  },
  {
    'id': 'vc_spawn_banshee_gts',
    'name': 'Starfish Island VIP Valet (Banshee GTS)',
    'category': 'rare_spawns',
    'subCategory': 'vehicle_spawns',
    'gameX': -5000.0,
    'gameY': 2200.0,
    'description': 'Fixture rare vehicle spawn linked from gta6_vehicles.json.',
    'isCollectable': false,
    'region': 'Vice City',
  },
];

/// Returns SharedPreferences entries injecting [pois] (defaults to [kTestGta6Pois])
/// via the OTA pack cache key so behavioral E2E tests run cleanly against an
/// empty bundled `assets/data/gta6_map_pois.json`.
Map<String, Object> gta6PoiFixturePrefs([
  List<Map<String, dynamic>> pois = kTestGta6Pois,
]) {
  return {
    'ota_pack_version_gta6': 1,
    'ota_pack_hash_gta6': 'test-fixture-pois',
    'ota_pack_file_gta6_map_pois.json': jsonEncode(pois),
  };
}

/// Configures the test viewport to [kE2eViewportSize] and registers teardown reset.
void configureE2eViewport(WidgetTester tester) {
  tester.view.physicalSize = kE2eViewportSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

/// Replaces mock SharedPreferences values and returns the active instance.
Future<SharedPreferences> setGamePrefs(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  return SharedPreferences.getInstance();
}

/// Clears all mock SharedPreferences entries for test isolation.
Future<void> clearSharedPrefs() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
}

/// Pumps a bounded number of frames without hanging on infinite tickers
/// (e.g. SplashScreen pulse animation or CachedNetworkImage placeholders).
Future<void> pumpFrames(
  WidgetTester tester, {
  int count = 8,
  Duration step = const Duration(milliseconds: 50),
}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(step);
  }
}

/// Allows real async platform/asset I/O (such as `rootBundle.loadString` inside
/// Riverpod `FutureProvider`s) to settle outside FakeAsync, then pumps frames.
Future<void> flushRealAsync(
  WidgetTester tester, {
  int maxIterations = 12,
  int pumpCount = 8,
}) async {
  for (var i = 0; i < maxIterations; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await pumpFrames(tester, count: 2, step: const Duration(milliseconds: 50));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await pumpFrames(tester, count: pumpCount, step: const Duration(milliseconds: 50));
}

/// Boots [GameCompanionApp] inside a fresh [ProviderScope] with mocked [SharedPreferences],
/// dismisses the splash screen cleanly, normalizes singleton GoRouter location back to `/map`,
/// and optionally switches [currentGameIdProvider] to [initialGameId].
Future<ProviderContainer> pumpCompanionApp(
  WidgetTester tester, {
  Map<String, Object> initialPrefs = const {},
  String? initialGameId,
  bool skipOnboarding = true,
}) async {
  configureE2eViewport(tester);
  rootBundle.clear();
  addTearDown(rootBundle.clear);

  // Unmount any prior widget tree so nested branch navigators/modals and
  // ProviderContainers never leak across intra-test restarts.
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpFrames(tester, count: 2);

  final mergedPrefs = Map<String, Object>.from(initialPrefs);
  if (skipOnboarding && !mergedPrefs.containsKey('has_completed_onboarding')) {
    mergedPrefs['has_completed_onboarding'] = true;
  }

  final prefs = await setGamePrefs(mergedPrefs);
  addTearDown(clearSharedPrefs);

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPreferencesProvider.overrideWith((ref) => prefs),
      ],
      child: const GameCompanionApp(),
    ),
  );

  await pumpFrames(tester, count: 4, step: const Duration(milliseconds: 50));

  // Dismiss SplashScreen without pumpAndSettle() (SplashScreen uses an infinite pulse ticker).
  final skipSplashFinder = find.text('Tap anywhere to skip');
  if (skipSplashFinder.evaluate().isNotEmpty) {
    await tester.tap(skipSplashFinder.first, warnIfMissed: false);
    await pumpFrames(tester, count: 10, step: const Duration(milliseconds: 50));
  } else if (find.byType(NavigationBar).evaluate().isEmpty &&
      find.textContaining('Coming Soon').evaluate().isEmpty) {
    await pumpFrames(tester, count: 8, step: const Duration(milliseconds: 200));
  }

  // Normalize singleton GoRouter state from any prior test in the same isolate.
  // Pop all NavigatorStates (innermost nested branch navigators first) before
  // touching BackButtons or Drawers so modals never obscure underlying controls.
  for (var i = 0; i < 10; i++) {
    var poppedAny = false;
    final navigators = tester
        .stateList<NavigatorState>(find.byType(Navigator))
        .toList()
        .reversed;
    for (final nav in navigators) {
      if (nav.mounted && nav.canPop()) {
        nav.pop();
        await pumpFrames(tester, count: 6);
        poppedAny = true;
        break;
      }
    }
    if (poppedAny) continue;

    final backButton = find.byType(BackButton);
    if (backButton.evaluate().isNotEmpty) {
      await tester.tap(backButton.first, warnIfMissed: false);
      await pumpFrames(tester, count: 6);
      continue;
    }

    final drawerFinder = find.byType(Drawer);
    if (drawerFinder.evaluate().isNotEmpty) {
      for (final scaffold
          in tester.stateList<ScaffoldState>(find.byType(Scaffold))) {
        if (scaffold.isDrawerOpen) {
          scaffold.closeDrawer();
        }
      }
      await pumpFrames(tester, count: 6);
      continue;
    }

    break;
  }

  final container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp).first),
  );

  if (initialGameId != null) {
    container.read(currentGameIdProvider.notifier).state = initialGameId;
    await flushRealAsync(tester);
  }

  // Ensure the shell starts on the Map branch unless the selected game is Coming Soon.
  if (find.byType(NavigationBar).evaluate().isNotEmpty) {
    final mapNav = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Map'),
    );
    if (mapNav.evaluate().isNotEmpty) {
      await tester.tap(mapNav.first, warnIfMissed: false);
      await pumpFrames(tester, count: 6);
    }
  }

  await flushRealAsync(tester);
  return container;
}

/// Opens the [GameSwitcherDrawer] if it is not already open.
Future<void> openGameSwitcherDrawer(WidgetTester tester) async {
  final scaffolds = tester.stateList<ScaffoldState>(find.byType(Scaffold));
  final drawerScaffold = scaffolds.firstWhere(
    (s) => s.hasDrawer,
    orElse: () => scaffolds.first,
  );
  if (!drawerScaffold.isDrawerOpen) {
    drawerScaffold.openDrawer();
  }
  await pumpFrames(tester, count: 10);
}

/// Switches the active game via [GameSwitcherDrawer] using either a game title
/// (e.g. `'Grand Theft Auto V'`) or game ID (e.g. `'gtav'`, `'gta6'`, `'rdr2'`).
Future<void> switchGameInDrawer(
  WidgetTester tester,
  String gameTitleOrId,
) async {
  await openGameSwitcherDrawer(tester);

  var targetLabel = gameTitleOrId;
  final drawer = find.byType(Drawer);
  if (find.descendant(of: drawer, matching: find.text(targetLabel)).evaluate().isEmpty) {
    final materialApp = find.byType(MaterialApp);
    if (materialApp.evaluate().isNotEmpty) {
      final container = ProviderScope.containerOf(
        tester.element(materialApp.first),
      );
      final manifest = container.read(gameRegistryProvider).getGame(gameTitleOrId);
      if (manifest != null) {
        targetLabel = manifest.title;
      }
    }
  }

  final itemFinder = find.descendant(
    of: drawer,
    matching: find.text(targetLabel),
  );

  final drawerScrollable = find.descendant(
    of: drawer,
    matching: find.byType(Scrollable),
  );
  if (drawerScrollable.evaluate().isNotEmpty && itemFinder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      itemFinder,
      100,
      scrollable: drawerScrollable.first,
    );
  } else if (itemFinder.evaluate().isNotEmpty) {
    await tester.ensureVisible(itemFinder.first);
  }

  await tester.tap(itemFinder.first);
  await flushRealAsync(tester);
}

/// Navigates to a top-level shell tab (`'Map'`, `'Wiki'`, or `'Guides'`).
Future<void> navigateToTab(WidgetTester tester, String tabLabel) async {
  final navItem = find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(tabLabel),
  );
  expect(navItem, findsOneWidget);
  await tester.tap(navItem);
  await flushRealAsync(tester);
}

/// Opens the Map Filter & Progress bottom sheet from MapTab.
Future<void> openMapFilterSheet(WidgetTester tester) async {
  final filterFab = find.byKey(const Key('map_category_filter'));
  expect(filterFab, findsOneWidget);
  await tester.tap(filterFab);
  await pumpFrames(tester, count: 10);
}

/// Submits a search query through the GlobalSearchBar in the AppBar.
Future<void> submitGlobalSearch(WidgetTester tester, String query) async {
  // Let any in-flight route pop transition finish so the AppBar TextField is
  // never obscured by an exiting route overlay during hit-testing.
  await pumpFrames(tester, count: 6, step: const Duration(milliseconds: 50));

  final appBarTextField = find.descendant(
    of: find.byType(AppBar),
    matching: find.byType(TextField),
  );
  final searchField = appBarTextField.evaluate().isNotEmpty
      ? appBarTextField.first
      : find.byType(TextField).first;
  await tester.tap(searchField);
  await pumpFrames(tester, count: 2);
  await tester.enterText(searchField, query);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await flushRealAsync(tester);
}

/// Finds a search result [Text] widget matching [label], excluding any
/// [EditableText] (such as [GlobalSearchBar] in the [AppBar]).
Finder findSearchResult(String label) {
  return find.descendant(
    of: find.byType(ListTile),
    matching: find.byWidgetPredicate(
      (w) => w is Text && w.data == label,
    ),
  );
}

/// Waits >= 1300ms after a Search or "View on Map" jump so MapTab's 1000ms
/// shake animation finishes and the POI detail bottom sheet opens.
Future<void> waitForPoiSheetAfterJump(WidgetTester tester) async {
  await pumpFrames(tester, count: 30, step: const Duration(milliseconds: 50));
}

/// Closes the topmost modal bottom sheet or dialog, preferring [anchor]'s
/// enclosing [Navigator] (for nested StatefulShellBranch modals) when supplied.
Future<void> closeTopModal(WidgetTester tester, {Finder? anchor}) async {
  if (anchor != null && anchor.evaluate().isNotEmpty) {
    final nav = Navigator.of(tester.element(anchor.first));
    if (nav.canPop()) {
      nav.pop();
      await pumpFrames(tester, count: 8);
      return;
    }
  }
  final navigators = tester
      .stateList<NavigatorState>(find.byType(Navigator))
      .toList()
      .reversed;
  for (final nav in navigators) {
    if (nav.mounted && nav.canPop()) {
      nav.pop();
      await pumpFrames(tester, count: 8);
      return;
    }
  }
}

/// Finds vertical [Scrollable] widgets, excluding horizontal chip bars and
/// [EditableText] fields (such as [GlobalSearchBar]).
Finder findVerticalScrollables() {
  return find.byWidgetPredicate(
    (w) =>
        w is Scrollable &&
        w.axisDirection != AxisDirection.left &&
        w.axisDirection != AxisDirection.right,
  );
}

/// Finds [TextField] widgets inside the topmost open [Dialog] or [BottomSheet],
/// preventing accidental hits on [GlobalSearchBar] behind non-opaque modals.
Finder findModalTextFields() {
  final dialogs = find.byType(Dialog);
  if (dialogs.evaluate().isNotEmpty) {
    final inDialog = find.descendant(
      of: dialogs.last,
      matching: find.byType(TextField),
    );
    if (inDialog.evaluate().isNotEmpty) {
      return inDialog;
    }
  }
  final sheets = find.byType(BottomSheet);
  if (sheets.evaluate().isNotEmpty) {
    final inSheet = find.descendant(
      of: sheets.last,
      matching: find.byType(TextField),
    );
    if (inSheet.evaluate().isNotEmpty) {
      return inSheet;
    }
  }
  return find.descendant(
    of: find.byType(BottomSheet),
    matching: find.byType(TextField),
  );
}

/// Scrolls a target widget into view (if a scrollable exists) and taps it.
Future<void> scrollAndTap(
  WidgetTester tester,
  Finder target, {
  Finder? scrollable,
  double delta = 120,
}) async {
  final effectiveScrollable = scrollable ?? findVerticalScrollables();
  if (target.evaluate().isEmpty && effectiveScrollable.evaluate().isNotEmpty) {
    final chosenScrollable =
        scrollable != null ? effectiveScrollable.first : effectiveScrollable.last;
    await tester.scrollUntilVisible(
      target,
      delta,
      scrollable: chosenScrollable,
    );
  } else if (target.evaluate().isNotEmpty) {
    await tester.ensureVisible(target.first);
  }
  await tester.tap(target.first);
  await pumpFrames(tester, count: 8);
}

/// Finds rendered `map_marker_*` widgets whose centers lie safely within the
/// visible map viewport so taps hit without off-screen warnings.
List<ValueKey<String>> findVisibleMapMarkerKeys(WidgetTester tester) {
  final markerFinder = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('map_marker_'),
  );
  final visible = <ValueKey<String>>[];
  for (final element in markerFinder.evaluate()) {
    final key = element.widget.key! as ValueKey<String>;
    final singleFinder = find.byKey(key);
    if (singleFinder.evaluate().isEmpty) continue;
    final center = tester.getCenter(singleFinder.first);
    if (center.dx >= 30 &&
        center.dx <= 770 &&
        center.dy >= 160 &&
        center.dy <= 1040) {
      visible.add(key);
    }
  }
  return visible;
}

/// Resolves a project-relative asset file path on disk (supporting runs from
/// `game_companion_sdk/` or repo root).
File resolveProjectAssetFile(String relativePath) {
  final direct = File(relativePath);
  if (direct.existsSync()) {
    return direct;
  }
  final nested = File('game_companion_sdk/$relativePath');
  if (nested.existsSync()) {
    return nested;
  }
  return direct;
}

/// Returns `true` if a bundled asset exists on disk at [relativePath].
bool seedAssetExists(String relativePath) {
  return resolveProjectAssetFile(relativePath).existsSync();
}

/// Reads raw bytes from a bundled asset on disk.
List<int> readAssetBytes(String relativePath) {
  return resolveProjectAssetFile(relativePath).readAsBytesSync();
}

/// Reads and JSON-decodes a bundled seed file synchronously so FakeAsync tests never hang.
Future<dynamic> readSeedJson(String relativePath) async {
  final file = resolveProjectAssetFile(relativePath);
  if (!file.existsSync()) {
    throw FileSystemException('Seed asset not found on disk', relativePath);
  }
  return jsonDecode(file.readAsStringSync());
}
