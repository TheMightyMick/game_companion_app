import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/e2e_harness.dart';

Future<void> _openFirstGta6CollectableSheet(WidgetTester tester) async {
  final seedPois =
      await readSeedJson('assets/data/gta6_map_pois.json') as List<dynamic>;
  final collectable = seedPois
      .cast<Map<String, dynamic>>()
      .firstWhere((p) => p['isCollectable'] == true);
  final poiName = collectable['name'] as String;

  await submitGlobalSearch(tester, poiName);
  await tester.tap(findSearchResult(poiName).first);
  await waitForPoiSheetAfterJump(tester);
}

Future<Map<String, dynamic>> _firstGta6Poi() async {
  final seedPois =
      await readSeedJson('assets/data/gta6_map_pois.json') as List<dynamic>;
  return seedPois.cast<Map<String, dynamic>>().first;
}

Finder _customPinMarkerFinder() {
  return find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('custom_pin_marker_'),
  );
}

Finder _modalScopeOrApp() {
  final dialogs = find.byType(Dialog);
  if (dialogs.evaluate().isNotEmpty) return dialogs.last;
  final sheets = find.byType(BottomSheet);
  if (sheets.evaluate().isNotEmpty) return sheets.last;
  return find.byType(MaterialApp).first;
}

Future<void> _tapModalAction(
  WidgetTester tester,
  List<String> candidateLabels,
) async {
  final scope = _modalScopeOrApp();
  for (final label in candidateLabels) {
    final exact = find.descendant(of: scope, matching: find.text(label));
    if (exact.evaluate().isNotEmpty) {
      await scrollAndTap(tester, exact);
      return;
    }
  }
  for (final label in candidateLabels) {
    final containing = find.descendant(
      of: scope,
      matching: find.textContaining(label),
    );
    if (containing.evaluate().isNotEmpty) {
      await scrollAndTap(tester, containing);
      return;
    }
  }
  fail('Expected one of $candidateLabels button labels in modal');
}

void main() {
  group('[F4] Scoped Collection Progress & Legacy gtav Migration', () {
    testWidgets(
      '[F4] Marking a GTA VI POI collected increments telemetry and persists under companion_user_data_v1',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(tester);
        expect(container.read(currentGameIdProvider), equals('gta6'));

        await _openFirstGta6CollectableSheet(tester);
        await scrollAndTap(tester, find.text('Mark as Collected'));

        expect(find.textContaining('1/'), findsOneWidget);

        final prefs = await SharedPreferences.getInstance();
        final rawUserData = prefs.getString('companion_user_data_v1');
        expect(rawUserData, isNotNull);
        final decoded = jsonDecode(rawUserData!) as Map<String, dynamic>;
        final progress = decoded['progress'] as Map<String, dynamic>?;
        expect(progress?['gta6'], isA<List<dynamic>>());
        expect((progress!['gta6'] as List<dynamic>).length, equals(1));
      },
    );

    testWidgets(
      '[F4] GTA VI and GTA V collection progress remain strictly isolated across game switches',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        // Collect 1 POI in gta6.
        await _openFirstGta6CollectableSheet(tester);
        await scrollAndTap(tester, find.text('Mark as Collected'));
        expect(find.textContaining('1/'), findsOneWidget);

        // Switch to gtav — should start at 0/237.
        await switchGameInDrawer(tester, 'gtav');
        expect(find.text('0/237 Found (0%)'), findsOneWidget);

        // Collect 1 GTAV POI.
        await submitGlobalSearch(tester, 'Stunt Jump #01 - Del Perro Pier');
        await tester.tap(findSearchResult('Stunt Jump #01 - Del Perro Pier').first);
        await waitForPoiSheetAfterJump(tester);
        await scrollAndTap(tester, find.text('Mark as Collected'));
        expect(find.textContaining('1/237 Found'), findsOneWidget);

        // Switch back to gta6 — still has its single collected item.
        await switchGameInDrawer(tester, 'gta6');
        expect(find.textContaining('1/'), findsOneWidget);
      },
    );

    testWidgets(
      '[F4] Legacy collected_<id> keys migrate automatically to gtav:<id> without polluting gta6',
      (WidgetTester tester) async {
        final container = await pumpCompanionApp(
          tester,
          initialPrefs: {
            'collected_stunt_jump_01': true,
            'collected_stunt_jump_02': true,
          },
        );
        expect(container.read(currentGameIdProvider), equals('gta6'));

        // GTA VI remains untouched at 0 collected.
        expect(find.textContaining('0/'), findsOneWidget);

        // Switching to GTAV reflects both migrated items.
        await switchGameInDrawer(tester, 'gtav');
        expect(find.text('2/237 Found (0%)'), findsOneWidget);

        final prefs = await SharedPreferences.getInstance();
        final rawUserData = prefs.getString('companion_user_data_v1');
        expect(rawUserData, isNotNull);
        final decoded = jsonDecode(rawUserData!) as Map<String, dynamic>;
        expect(decoded['migratedLegacyGtav'], isTrue);
        final gtavList =
            (decoded['progress'] as Map<String, dynamic>)['gtav'] as List<dynamic>;
        expect(gtavList, containsAll(['stunt_jump_01', 'stunt_jump_02']));
      },
    );

    testWidgets(
      '[F4] Uncollecting a previously collected POI decrements telemetry back to 0',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        final seedPois =
            await readSeedJson('assets/data/gta6_map_pois.json') as List<dynamic>;
        final collectable = seedPois
            .cast<Map<String, dynamic>>()
            .firstWhere((p) => p['isCollectable'] == true);
        final poiName = collectable['name'] as String;

        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);
        await scrollAndTap(tester, find.text('Mark as Collected'));
        expect(find.textContaining('1/'), findsOneWidget);

        // Re-open same POI and uncollect.
        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);
        await scrollAndTap(tester, find.text('Mark as Uncollected'));

        expect(find.textContaining('0/'), findsOneWidget);
      },
    );

    testWidgets(
      '[F4] Tapping telemetry chip opens Progress & Checklist summary sheet',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        await tester.tap(find.textContaining('Found (').first);
        await pumpFrames(tester, count: 10);

        expect(find.text('Progress & Checklist'), findsOneWidget);
        expect(find.textContaining('items collected'), findsOneWidget);
        expect(find.text('Hide Collected Pins from Map'), findsOneWidget);
      },
    );
  });

  group('[F5] Custom Pins CRUD, Persistence & Filter Toggle', () {
    testWidgets(
      '[F5] Tapping map_add_custom_pin_fab creates a custom pin marker on MapTab',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        final fab = find.byKey(const Key('map_add_custom_pin_fab'));
        expect(fab, findsOneWidget);
        await tester.tap(fab);
        await pumpFrames(tester, count: 10);

        final textFields = findModalTextFields();
        expect(textFields, findsWidgets);
        await tester.enterText(textFields.first, 'Vice Beach Stash');
        await pumpFrames(tester, count: 4);

        await _tapModalAction(tester, ['Save Pin', 'Save', 'Add Pin', 'Create']);
        await pumpFrames(tester, count: 10);

        expect(_customPinMarkerFinder(), findsOneWidget);
      },
    );

    testWidgets(
      '[F5] Created custom pin persists in companion_user_data_v1 across app restarts',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        await tester.tap(find.byKey(const Key('map_add_custom_pin_fab')));
        await pumpFrames(tester, count: 10);

        final textFields = findModalTextFields();
        expect(textFields, findsWidgets);
        await tester.enterText(textFields.first, 'Port Vice Drop');
        await pumpFrames(tester, count: 4);
        await _tapModalAction(tester, ['Save Pin', 'Save', 'Add Pin', 'Create']);
        await pumpFrames(tester, count: 10);

        final prefs = await SharedPreferences.getInstance();
        final savedUserData = prefs.getString('companion_user_data_v1');
        expect(savedUserData, isNotNull);
        expect(savedUserData, contains('Port Vice Drop'));

        // Re-launch app with persisted prefs.
        await pumpCompanionApp(
          tester,
          initialPrefs: {
            'companion_user_data_v1': savedUserData!,
            'has_completed_onboarding': true,
          },
        );

        expect(_customPinMarkerFinder(), findsOneWidget);
      },
    );

    testWidgets(
      '[F5] Editing an existing custom pin updates its title and note',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        await tester.tap(find.byKey(const Key('map_add_custom_pin_fab')));
        await pumpFrames(tester, count: 10);
        final createFields = findModalTextFields();
        expect(createFields, findsWidgets);
        await tester.enterText(createFields.first, 'Old Pin Title');
        await _tapModalAction(tester, ['Save Pin', 'Save', 'Add Pin', 'Create']);
        await pumpFrames(tester, count: 10);

        // Tap custom pin marker to open edit/detail sheet.
        await tester.tap(_customPinMarkerFinder().first);
        await pumpFrames(tester, count: 10);

        final fields = findModalTextFields();
        if (fields.evaluate().isEmpty) {
          // If detail view requires tapping Edit first.
          await _tapModalAction(tester, ['Edit', 'Edit Pin']);
        }

        final editFields = findModalTextFields();
        expect(editFields, findsWidgets);
        await tester.enterText(editFields.first, 'Ocean Drive Cache');
        if (editFields.evaluate().length > 1) {
          await tester.enterText(editFields.at(1), 'Behind palm trees');
        }
        await _tapModalAction(tester, ['Save Pin', 'Save', 'Update']);
        await pumpFrames(tester, count: 10);

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('companion_user_data_v1'),
          contains('Ocean Drive Cache'),
        );
      },
    );

    testWidgets(
      '[F5] Deleting a custom pin removes its marker from MapTab and persistence',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        await tester.tap(find.byKey(const Key('map_add_custom_pin_fab')));
        await pumpFrames(tester, count: 10);
        final createFields = findModalTextFields();
        expect(createFields, findsWidgets);
        await tester.enterText(createFields.first, 'Temp Pin');
        await _tapModalAction(tester, ['Save Pin', 'Save', 'Add Pin', 'Create']);
        await pumpFrames(tester, count: 10);
        expect(_customPinMarkerFinder(), findsOneWidget);

        await tester.tap(_customPinMarkerFinder().first);
        await pumpFrames(tester, count: 10);
        await _tapModalAction(tester, ['Delete Pin', 'Delete', 'Remove']);
        await pumpFrames(tester, count: 8);

        // Handle confirmation dialog if presented.
        final confirmDialogs = find.byType(Dialog);
        if (confirmDialogs.evaluate().isNotEmpty) {
          final confirmDelete = find.descendant(
            of: confirmDialogs.last,
            matching: find.text('Delete'),
          );
          if (confirmDelete.evaluate().isNotEmpty) {
            await tester.tap(confirmDelete.last);
            await pumpFrames(tester, count: 8);
          }
        }

        expect(_customPinMarkerFinder(), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('companion_user_data_v1') ?? '';
        expect(raw, isNot(contains('Temp Pin')));
      },
    );

    testWidgets(
      '[F5] Toggling filter_custom_pins_switch hides and restores custom pins on MapTab',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);

        await tester.tap(find.byKey(const Key('map_add_custom_pin_fab')));
        await pumpFrames(tester, count: 10);
        final createFields = findModalTextFields();
        expect(createFields, findsWidgets);
        await tester.enterText(createFields.first, 'Filterable Pin');
        await _tapModalAction(tester, ['Save Pin', 'Save', 'Add Pin', 'Create']);
        await pumpFrames(tester, count: 10);
        expect(_customPinMarkerFinder(), findsOneWidget);

        // Toggle custom pins off.
        await openMapFilterSheet(tester);
        final customPinsSwitch = find.byKey(const Key('filter_custom_pins_switch'));
        await scrollAndTap(tester, customPinsSwitch);
        await scrollAndTap(tester, find.text('Done'));

        expect(_customPinMarkerFinder(), findsNothing);

        // Toggle custom pins back on.
        await openMapFilterSheet(tester);
        await scrollAndTap(tester, find.byKey(const Key('filter_custom_pins_switch')));
        await scrollAndTap(tester, find.text('Done'));

        expect(_customPinMarkerFinder(), findsOneWidget);
      },
    );
  });

  group('[F6] POI Personal Notes & Note Indicators', () {
    testWidgets(
      '[F6] POI detail bottom sheet renders poi_personal_note_section with field and save button',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        final poi = await _firstGta6Poi();

        await submitGlobalSearch(tester, poi['name'] as String);
        await tester.tap(findSearchResult(poi['name'] as String).first);
        await waitForPoiSheetAfterJump(tester);

        expect(find.byKey(const Key('poi_personal_note_section')), findsOneWidget);
        expect(find.byKey(const Key('poi_note_text_field')), findsOneWidget);
        expect(find.byKey(const Key('poi_note_save_button')), findsOneWidget);
      },
    );

    testWidgets(
      '[F6] Saving a personal note persists to SharedPreferences and shows poi_note_indicator on marker',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        final poi = await _firstGta6Poi();
        final poiId = poi['id'] as String;
        final poiName = poi['name'] as String;

        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);

        await tester.ensureVisible(find.byKey(const Key('poi_note_text_field')));
        await tester.enterText(
          find.byKey(const Key('poi_note_text_field')),
          'Check roof entrance at night',
        );
        await scrollAndTap(tester, find.byKey(const Key('poi_note_save_button')));
        await pumpFrames(tester, count: 8);

        // Close bottom sheet if still open to inspect map marker indicator.
        if (find.byKey(const Key('poi_personal_note_section')).evaluate().isNotEmpty) {
          await closeTopModal(
            tester,
            anchor: find.byKey(const Key('poi_personal_note_section')),
          );
        }

        expect(find.byKey(Key('poi_note_indicator_$poiId')), findsOneWidget);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('companion_user_data_v1'),
          contains('Check roof entrance at night'),
        );
      },
    );

    testWidgets(
      '[F6] Editing an existing personal note updates stored text and pre-fills on reopen',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        final poi = await _firstGta6Poi();
        final poiName = poi['name'] as String;

        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);

        await tester.ensureVisible(find.byKey(const Key('poi_note_text_field')));
        await tester.enterText(
          find.byKey(const Key('poi_note_text_field')),
          'Initial note text',
        );
        await scrollAndTap(tester, find.byKey(const Key('poi_note_save_button')));
        await pumpFrames(tester, count: 8);

        if (find.byKey(const Key('poi_personal_note_section')).evaluate().isNotEmpty) {
          await closeTopModal(
            tester,
            anchor: find.byKey(const Key('poi_personal_note_section')),
          );
        }

        // Reopen and edit.
        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);

        expect(find.text('Initial note text'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('poi_note_text_field')));
        await tester.enterText(
          find.byKey(const Key('poi_note_text_field')),
          'Use alley ladder instead',
        );
        await scrollAndTap(tester, find.byKey(const Key('poi_note_save_button')));
        await pumpFrames(tester, count: 8);

        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('companion_user_data_v1') ?? '';
        expect(raw, contains('Use alley ladder instead'));
        expect(raw, isNot(contains('Initial note text')));
      },
    );

    testWidgets(
      '[F6] Deleting a personal note via poi_note_delete_button removes indicator and persisted note',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        final poi = await _firstGta6Poi();
        final poiId = poi['id'] as String;
        final poiName = poi['name'] as String;

        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);

        await tester.ensureVisible(find.byKey(const Key('poi_note_text_field')));
        await tester.enterText(
          find.byKey(const Key('poi_note_text_field')),
          'Temporary note to delete',
        );
        await scrollAndTap(tester, find.byKey(const Key('poi_note_save_button')));
        await pumpFrames(tester, count: 8);

        // Delete the saved note.
        if (find.byKey(const Key('poi_personal_note_section')).evaluate().isEmpty) {
          await submitGlobalSearch(tester, poiName);
          await tester.tap(findSearchResult(poiName).first);
          await waitForPoiSheetAfterJump(tester);
        }

        await scrollAndTap(tester, find.byKey(const Key('poi_note_delete_button')));
        await pumpFrames(tester, count: 8);

        if (find.byKey(const Key('poi_personal_note_section')).evaluate().isNotEmpty) {
          await closeTopModal(
            tester,
            anchor: find.byKey(const Key('poi_personal_note_section')),
          );
        }

        expect(find.byKey(Key('poi_note_indicator_$poiId')), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('companion_user_data_v1') ?? '';
        expect(raw, isNot(contains('Temporary note to delete')));
      },
    );

    testWidgets(
      '[F6] SearchScreen shows personal note indicator badge for POIs with an attached note',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        final poi = await _firstGta6Poi();
        final poiId = poi['id'] as String;
        final poiName = poi['name'] as String;

        await submitGlobalSearch(tester, poiName);
        await tester.tap(findSearchResult(poiName).first);
        await waitForPoiSheetAfterJump(tester);

        await tester.ensureVisible(find.byKey(const Key('poi_note_text_field')));
        await tester.enterText(
          find.byKey(const Key('poi_note_text_field')),
          'Marked for search badge',
        );
        await scrollAndTap(tester, find.byKey(const Key('poi_note_save_button')));
        await pumpFrames(tester, count: 8);

        if (find.byKey(const Key('poi_personal_note_section')).evaluate().isNotEmpty) {
          await closeTopModal(
            tester,
            anchor: find.byKey(const Key('poi_personal_note_section')),
          );
        }

        await submitGlobalSearch(tester, poiName);

        final noteIndicatorKey = find.byKey(Key('poi_note_indicator_$poiId'));
        final noteIcon = find.byIcon(Icons.note_alt_outlined);
        final stickyNoteIcon = find.byIcon(Icons.sticky_note_2_outlined);
        expect(
          noteIndicatorKey.evaluate().isNotEmpty ||
              noteIcon.evaluate().isNotEmpty ||
              stickyNoteIcon.evaluate().isNotEmpty,
          isTrue,
        );
      },
    );
  });
}
