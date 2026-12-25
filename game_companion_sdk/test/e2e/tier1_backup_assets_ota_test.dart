import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/e2e_harness.dart';

String? _extractGcbk1Code(WidgetTester tester) {
  for (final widget in tester.allWidgets) {
    if (widget is Text && widget.data != null && widget.data!.contains('GCBK1:')) {
      final match = RegExp(r'GCBK1:[A-Za-z0-9\-_=]+').firstMatch(widget.data!);
      if (match != null) return match.group(0);
    }
    if (widget is SelectableText &&
        widget.data != null &&
        widget.data!.contains('GCBK1:')) {
      final match = RegExp(r'GCBK1:[A-Za-z0-9\-_=]+').firstMatch(widget.data!);
      if (match != null) return match.group(0);
    }
    if (widget is TextField && widget.controller != null) {
      final text = widget.controller!.text;
      if (text.contains('GCBK1:')) {
        final match = RegExp(r'GCBK1:[A-Za-z0-9\-_=]+').firstMatch(text);
        if (match != null) return match.group(0);
      }
    }
  }
  return null;
}

Future<void> _openBackupRestoreModal(WidgetTester tester) async {
  await openGameSwitcherDrawer(tester);
  final tile = find.byKey(const Key('drawer_backup_restore_tile'));
  expect(tile, findsOneWidget);
  await scrollAndTap(tester, tile);
  await pumpFrames(tester, count: 10);
}

Finder _modalScopeOrApp() {
  final dialogs = find.byType(Dialog);
  if (dialogs.evaluate().isNotEmpty) return dialogs.last;
  final sheets = find.byType(BottomSheet);
  if (sheets.evaluate().isNotEmpty) return sheets.last;
  return find.byType(MaterialApp).first;
}

Future<Finder> _prepareRestoreInputField(WidgetTester tester) async {
  final scope = _modalScopeOrApp();
  final restoreTab = find.descendant(
    of: scope,
    matching: find.byWidgetPredicate(
      (w) =>
          w is Tab &&
          w.text != null &&
          (w.text!.toLowerCase().contains('restore') ||
              w.text!.toLowerCase().contains('import')),
    ),
  );
  if (restoreTab.evaluate().isNotEmpty) {
    await tester.tap(restoreTab.first);
    await pumpFrames(tester, count: 8);
  } else if (findModalTextFields().evaluate().isEmpty) {
    final tabBar = find.descendant(of: scope, matching: find.byType(TabBar));
    if (tabBar.evaluate().isNotEmpty) {
      final tabBarRestore = find.descendant(
        of: tabBar,
        matching: find.textContaining('Restore'),
      );
      if (tabBarRestore.evaluate().isNotEmpty) {
        await tester.tap(tabBarRestore.first);
        await pumpFrames(tester, count: 8);
      }
    }
  }
  final fields = findModalTextFields();
  expect(fields, findsWidgets);
  return fields.last;
}

Future<void> _tapBackupAction(
  WidgetTester tester,
  List<String> candidateLabels,
) async {
  final scope = _modalScopeOrApp();
  for (final label in candidateLabels) {
    final exact = find.descendant(of: scope, matching: find.text(label));
    if (exact.evaluate().isNotEmpty) {
      await scrollAndTap(
        tester,
        exact.evaluate().length > 1 ? exact.last : exact,
      );
      return;
    }
  }
  for (final label in candidateLabels) {
    final containing = find.descendant(
      of: scope,
      matching: find.textContaining(label),
    );
    if (containing.evaluate().isNotEmpty) {
      await scrollAndTap(
        tester,
        containing.evaluate().length > 1 ? containing.last : containing,
      );
      return;
    }
  }
  fail('Expected one of $candidateLabels in Backup & Restore modal');
}

void main() {
  group(
    '[F10] Zero-Login Backup & Restore (GCBK1:)',
    skip: 'Pending F10 Backup & Restore feature branch',
    () {
    testWidgets(
      '[F10] GameSwitcherDrawer exposes drawer_backup_restore_tile and opens Backup & Restore modal',
      (WidgetTester tester) async {
        await pumpCompanionApp(tester);
        await _openBackupRestoreModal(tester);

        expect(find.textContaining('Backup'), findsWidgets);
        expect(find.textContaining('Restore'), findsWidgets);
      },
    );

    testWidgets(
      '[F10] Generating a backup code produces a valid GCBK1: Base64URL JSON payload',
      (WidgetTester tester) async {
        final seedUserData = jsonEncode({
          'schemaVersion': 1,
          'migratedLegacyGtav': true,
          'progress': {
            'gta6': ['test_collectible_1'],
          },
          'customPins': <dynamic>[],
        });

        await pumpCompanionApp(
          tester,
          initialPrefs: {'companion_user_data_v1': seedUserData},
        );
        await _openBackupRestoreModal(tester);

        if (_extractGcbk1Code(tester) == null) {
          await _tapBackupAction(
            tester,
            ['Generate Backup Code', 'Generate Code', 'Export Backup', 'Generate'],
          );
        }

        final code = _extractGcbk1Code(tester);
        expect(code, isNotNull);
        expect(code!, startsWith('GCBK1:'));

        final payloadB64 = code.substring('GCBK1:'.length);
        final decodedJson = utf8.decode(
          base64Url.decode(base64Url.normalize(payloadB64)),
        );
        final parsed = jsonDecode(decodedJson) as Map<String, dynamic>;
        expect(parsed.toString(), contains('test_collectible_1'));
      },
    );

    testWidgets(
      '[F10] Restoring a valid GCBK1: code in Overwrite mode replaces local user data',
      (WidgetTester tester) async {
        final sourceData = jsonEncode({
          'schemaVersion': 1,
          'migratedLegacyGtav': true,
          'progress': {
            'gta6': ['restored_poi_alpha'],
          },
          'customPins': <dynamic>[],
        });

        // Session 1: generate valid backup code via UI.
        await pumpCompanionApp(
          tester,
          initialPrefs: {'companion_user_data_v1': sourceData},
        );
        await _openBackupRestoreModal(tester);
        if (_extractGcbk1Code(tester) == null) {
          await _tapBackupAction(
            tester,
            ['Generate Backup Code', 'Generate Code', 'Export Backup', 'Generate'],
          );
        }
        final backupCode = _extractGcbk1Code(tester);
        expect(backupCode, isNotNull);

        // Session 2: boot with different existing data and overwrite via restore.
        final targetData = jsonEncode({
          'schemaVersion': 1,
          'migratedLegacyGtav': true,
          'progress': {
            'gta6': ['old_poi_to_replace'],
          },
          'customPins': <dynamic>[],
        });
        await pumpCompanionApp(
          tester,
          initialPrefs: {'companion_user_data_v1': targetData},
        );
        await _openBackupRestoreModal(tester);

        final inputField = await _prepareRestoreInputField(tester);
        await tester.enterText(inputField, backupCode!);
        await pumpFrames(tester, count: 4);

        final overwriteOption = find.descendant(
          of: _modalScopeOrApp(),
          matching: find.textContaining('Overwrite'),
        );
        if (overwriteOption.evaluate().isNotEmpty) {
          await scrollAndTap(tester, overwriteOption);
        }
        await _tapBackupAction(
          tester,
          ['Restore Backup', 'Restore', 'Import Backup', 'Import'],
        );
        final confirm = find.descendant(
          of: _modalScopeOrApp(),
          matching: find.textContaining('Confirm'),
        );
        if (confirm.evaluate().isNotEmpty) {
          await scrollAndTap(tester, confirm);
        }
        await pumpFrames(tester, count: 8);

        final prefs = await SharedPreferences.getInstance();
        final restoredRaw = prefs.getString('companion_user_data_v1') ?? '';
        expect(restoredRaw, contains('restored_poi_alpha'));
        expect(restoredRaw, isNot(contains('old_poi_to_replace')));
      },
    );

    testWidgets(
      '[F10] Restoring a valid GCBK1: code in Merge mode preserves existing items and adds incoming ones',
      (WidgetTester tester) async {
        final incomingData = jsonEncode({
          'schemaVersion': 1,
          'migratedLegacyGtav': true,
          'progress': {
            'gta6': ['merge_poi_incoming'],
          },
          'customPins': <dynamic>[],
        });

        await pumpCompanionApp(
          tester,
          initialPrefs: {'companion_user_data_v1': incomingData},
        );
        await _openBackupRestoreModal(tester);
        if (_extractGcbk1Code(tester) == null) {
          await _tapBackupAction(
            tester,
            ['Generate Backup Code', 'Generate Code', 'Export Backup', 'Generate'],
          );
        }
        final backupCode = _extractGcbk1Code(tester);
        expect(backupCode, isNotNull);

        final existingData = jsonEncode({
          'schemaVersion': 1,
          'migratedLegacyGtav': true,
          'progress': {
            'gta6': ['merge_poi_existing'],
          },
          'customPins': <dynamic>[],
        });
        await pumpCompanionApp(
          tester,
          initialPrefs: {'companion_user_data_v1': existingData},
        );
        await _openBackupRestoreModal(tester);

        final inputField = await _prepareRestoreInputField(tester);
        await tester.enterText(inputField, backupCode!);
        await pumpFrames(tester, count: 4);

        final mergeOption = find.descendant(
          of: _modalScopeOrApp(),
          matching: find.textContaining('Merge'),
        );
        if (mergeOption.evaluate().isNotEmpty) {
          await scrollAndTap(tester, mergeOption);
        }
        await _tapBackupAction(
          tester,
          ['Restore Backup', 'Restore', 'Import Backup', 'Import'],
        );
        final confirm = find.descendant(
          of: _modalScopeOrApp(),
          matching: find.textContaining('Confirm'),
        );
        if (confirm.evaluate().isNotEmpty) {
          await scrollAndTap(tester, confirm);
        }
        await pumpFrames(tester, count: 8);

        final prefs = await SharedPreferences.getInstance();
        final mergedRaw = prefs.getString('companion_user_data_v1') ?? '';
        expect(mergedRaw, contains('merge_poi_existing'));
        expect(mergedRaw, contains('merge_poi_incoming'));
      },
    );

    testWidgets(
      '[F10] Submitting a malformed backup code displays validation error and keeps existing state intact',
      (WidgetTester tester) async {
        final existingData = jsonEncode({
          'schemaVersion': 1,
          'migratedLegacyGtav': true,
          'progress': {
            'gta6': ['keep_safe_poi'],
          },
          'customPins': <dynamic>[],
        });

        await pumpCompanionApp(
          tester,
          initialPrefs: {'companion_user_data_v1': existingData},
        );
        await _openBackupRestoreModal(tester);

        final inputField = await _prepareRestoreInputField(tester);
        await tester.enterText(inputField, 'NOT_A_VALID_GCBK1_CODE');
        await pumpFrames(tester, count: 4);

        await _tapBackupAction(
          tester,
          ['Restore Backup', 'Restore', 'Import Backup', 'Import'],
        );
        await pumpFrames(tester, count: 8);

        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Text &&
                w.data != null &&
                (w.data!.toLowerCase().contains('invalid') ||
                    w.data!.toLowerCase().contains('error') ||
                    w.data!.toLowerCase().contains('corrupt') ||
                    w.data!.toLowerCase().contains('format')),
          ),
          findsWidgets,
        );

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('companion_user_data_v1'),
          contains('keep_safe_poi'),
        );
      },
    );
  });

  group('[F11] Offline Fallback Map Assets & 7 GTA VI Seed JSON Catalogs', () {
    test('[F11] assets/maps/fallback_tile.png exists and is a valid PNG binary', () {
      const path = 'assets/maps/fallback_tile.png';
      expect(seedAssetExists(path), isTrue);
      final bytes = readAssetBytes(path);
      expect(bytes.length, greaterThan(8));
      // PNG magic bytes: 89 50 4E 47
      expect(bytes.sublist(0, 4), equals([137, 80, 78, 71]));
    });

    test('[F11] All 7 GTA VI seed JSON catalogs exist and decode cleanly (allowing empty map POIs)', () async {
      const gta6NonEmptyFiles = [
        'assets/data/gta6_vehicles.json',
        'assets/data/gta6_weapons.json',
        'assets/data/gta6_clothing.json',
        'assets/data/gta6_styles.json',
        'assets/data/gta6_activities.json',
        'assets/data/gta6_guides.json',
      ];

      expect(seedAssetExists('assets/data/gta6_map_pois.json'), isTrue);
      final decodedPois = await readSeedJson('assets/data/gta6_map_pois.json');
      expect(
        decodedPois,
        isA<List<dynamic>>(),
        reason: 'assets/data/gta6_map_pois.json must be JSON array',
      );

      for (final file in gta6NonEmptyFiles) {
        expect(seedAssetExists(file), isTrue, reason: 'Missing $file');
        final decoded = await readSeedJson(file);
        expect(decoded, isA<List<dynamic>>(), reason: '$file must be JSON array');
        expect(
          (decoded as List<dynamic>).isNotEmpty,
          isTrue,
          reason: '$file must not be empty',
        );
      }
    });

    test('[F11] gta6_map_pois.json is valid JSON array and any entries have valid schema & coordinates', () async {
      final pois = (await readSeedJson('assets/data/gta6_map_pois.json')
              as List<dynamic>)
          .cast<Map<String, dynamic>>();

      if (pois.isNotEmpty) {
        final categories = pois.map((p) => p['category'] as String).toSet();
        expect(
          categories,
          containsAll([
            'shops_customization',
            'safehouses_properties',
            'activities',
            'collectibles_secrets',
            'rare_spawns',
          ]),
        );
      }

      for (final poi in pois) {
        expect(poi['id'], isA<String>());
        expect((poi['id'] as String).isNotEmpty, isTrue);
        expect(poi['name'], isA<String>());
        expect(poi['subCategory'], isA<String>());
        expect(poi['gameX'], isA<num>());
        expect(poi['gameY'], isA<num>());
        expect(poi['isCollectable'], isA<bool>());
      }
    });

    test('[F11] GTA VI Wiki JSON catalogs have valid schema fields and valid POI cross-references', () async {
      final pois = (await readSeedJson('assets/data/gta6_map_pois.json')
              as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final validPoiIds = pois.map((p) => p['id'] as String).toSet();

      const wikiFiles = [
        'assets/data/gta6_vehicles.json',
        'assets/data/gta6_weapons.json',
        'assets/data/gta6_clothing.json',
        'assets/data/gta6_styles.json',
        'assets/data/gta6_activities.json',
      ];

      for (final file in wikiFiles) {
        final items = (await readSeedJson(file) as List<dynamic>)
            .cast<Map<String, dynamic>>();
        for (final item in items) {
          expect(item['id'], isA<String>());
          expect(item['title'], isA<String>());
          expect(item['category'], isA<String>());
          expect(
            item['subCategory'] == null || item['subCategory'] is String,
            isTrue,
            reason: 'subCategory in $file must be String or null',
          );
          expect(item['description'], isA<String>());

          final relatedPoiId = item['relatedPoiId'] as String?;
          if (relatedPoiId != null && relatedPoiId.isNotEmpty) {
            expect(relatedPoiId.trim(), isNotEmpty);
            if (validPoiIds.isNotEmpty) {
              expect(validPoiIds, contains(relatedPoiId));
            }
          }
          final locationPoiIds = item['locationPoiIds'] as List<dynamic>?;
          if (locationPoiIds != null) {
            for (final locId in locationPoiIds) {
              expect(locId, isA<String>());
              expect((locId as String).trim(), isNotEmpty);
              if (validPoiIds.isNotEmpty) {
                expect(validPoiIds, contains(locId));
              }
            }
          }
        }
      }
    });

    test('[F11] All 4 legacy gtav_*.json files remain intact and parse cleanly', () async {
      const gtavFiles = [
        'assets/data/gtav_map_pois.json',
        'assets/data/gtav_vehicles.json',
        'assets/data/gtav_weapons.json',
        'assets/data/gtav_guides.json',
      ];

      for (final file in gtavFiles) {
        expect(seedAssetExists(file), isTrue, reason: 'Missing $file');
        final decoded = await readSeedJson(file) as List<dynamic>;
        expect(decoded, isNotEmpty);
      }
    });
  });

  group('[F12] OTA CDN Pack Readiness & Offline Fallback', () {
    testWidgets(
      '[F12] Cached OTA map POIs in SharedPreferences override bundled gta6_map_pois.json offline',
      (WidgetTester tester) async {
        final otaPois = jsonEncode([
          {
            'id': 'ota_poi_neon_lounge',
            'name': 'OTA Cached Neon Lounge',
            'category': 'shops_customization',
            'subCategory': 'clothing_stores',
            'gameX': 5000.0,
            'gameY': 5000.0,
            'description': 'Injected via OTA pack cache.',
            'isCollectable': true,
          },
        ]);

        await pumpCompanionApp(
          tester,
          initialPrefs: {
            'ota_pack_version_gta6': 99,
            'ota_pack_hash_gta6': 'sha256-test-99',
            'ota_pack_file_gta6_map_pois.json': otaPois,
          },
        );

        expect(find.text('0/1 Found (0%)'), findsOneWidget);
      },
    );

    testWidgets(
      '[F12] Cached OTA wiki file in SharedPreferences renders in WikiTab offline',
      (WidgetTester tester) async {
        final otaVehicles = jsonEncode([
          {
            'id': 'ota_v_banshee_gts',
            'title': 'OTA Custom Banshee GTS',
            'category': 'Vehicles',
            'subCategory': 'Sports',
            'stats': {'Speed': 0.92},
            'description': 'Updated via OTA wiki pack.',
            'thumbnailUrl': '',
            'spawnLocations': ['Vice Beach'],
            'acquisitionTips': ['Available via OTA cache'],
          },
        ]);

        await pumpCompanionApp(
          tester,
          initialPrefs: {
            'ota_pack_version_gta6': 99,
            'ota_pack_hash_gta6': 'sha256-wiki-99',
            'ota_pack_file_gta6_vehicles.json': otaVehicles,
          },
        );
        await navigateToTab(tester, 'Wiki');

        expect(find.text('OTA Custom Banshee GTS'), findsOneWidget);
      },
    );

    testWidgets(
      '[F12] Cached OTA guides file in SharedPreferences renders in GuidesTab offline',
      (WidgetTester tester) async {
        final otaGuides = jsonEncode([
          {
            'id': 'ota_guide_fast_cash',
            'title': 'OTA Leonida Fast Cash Guide',
            'category': 'Money & Economy',
            'tags': ['OTA', 'Cash'],
            'difficulty': 'Beginner',
            'readTimeMinutes': 3,
            'contentMarkdown': '# OTA Guide\nCached offline.',
            'videoUrl': '',
          },
        ]);

        await pumpCompanionApp(
          tester,
          initialPrefs: {
            'ota_pack_version_gta6': 99,
            'ota_pack_hash_gta6': 'sha256-guides-99',
            'ota_pack_file_gta6_guides.json': otaGuides,
          },
        );
        await navigateToTab(tester, 'Guides');

        expect(find.text('OTA Leonida Fast Cash Guide'), findsOneWidget);
      },
    );

    testWidgets(
      '[F12] Corrupted OTA cache JSON falls back seamlessly to bundled gta6_map_pois.json',
      (WidgetTester tester) async {
        final seedPois =
            await readSeedJson('assets/data/gta6_map_pois.json') as List<dynamic>;
        final expectedCollectable = seedPois
            .where((p) => (p as Map<String, dynamic>)['isCollectable'] == true)
            .length;

        await pumpCompanionApp(
          tester,
          initialPrefs: {
            'ota_pack_version_gta6': 100,
            'ota_pack_hash_gta6': 'corrupt-hash',
            'ota_pack_file_gta6_map_pois.json': '{not valid json!!!',
          },
        );

        expect(find.text('0/$expectedCollectable Found (0%)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '[F12] Cold offline boot without OTA cache loads Map, Wiki, and Guides from bundled assets',
      (WidgetTester tester) async {
        final seedPois =
            await readSeedJson('assets/data/gta6_map_pois.json') as List<dynamic>;
        final expectedCollectable = seedPois
            .where((p) => (p as Map<String, dynamic>)['isCollectable'] == true)
            .length;
        expect(expectedCollectable, greaterThanOrEqualTo(0));

        final seedVehicles = (await readSeedJson('assets/data/gta6_vehicles.json')
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
        expect(seedVehicles, isNotEmpty);
        final firstVehicleTitle = seedVehicles.first['title'] as String;

        final seedGuides = (await readSeedJson('assets/data/gta6_guides.json')
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
        expect(seedGuides, isNotEmpty);
        final firstGuideTitle = seedGuides.first['title'] as String;

        await pumpCompanionApp(tester);

        // MapTab renders bundled POI telemetry cleanly (including 0/0 when POI list is empty).
        expect(find.byKey(const Key('map_category_filter')), findsOneWidget);
        expect(find.text('0/$expectedCollectable Found (0%)'), findsOneWidget);

        // WikiTab renders non-zero bundled entries.
        await navigateToTab(tester, 'Wiki');
        expect(find.byKey(const Key('wiki_category_chip_All')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('wiki_category_chip_All')),
            matching: find.text('0'),
          ),
          findsNothing,
        );
        final vehiclesChip = find.byKey(const Key('wiki_category_chip_Vehicles'));
        await tester.ensureVisible(vehiclesChip);
        await tester.tap(vehiclesChip);
        await pumpFrames(tester, count: 8);
        final vehicleFinder = find.text(firstVehicleTitle);
        if (vehicleFinder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            vehicleFinder,
            120,
            scrollable: find
                .descendant(
                  of: find.byType(ListView).last,
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
        expect(vehicleFinder, findsWidgets);

        // GuidesTab renders bundled seed guides.
        await navigateToTab(tester, 'Guides');
        expect(find.widgetWithText(FilterChip, 'All'), findsOneWidget);
        expect(find.text(firstGuideTitle), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
