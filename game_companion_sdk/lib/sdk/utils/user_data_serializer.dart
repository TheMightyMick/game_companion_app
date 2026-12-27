import 'dart:convert';

import 'package:game_companion_sdk/sdk/models/custom_pin.dart';

/// Central serializer for all user data stored under a single SharedPreferences key.
///
/// The blob is a JSON object with nested keys:
/// - `progress.<gameId>[]` — list of collected POI IDs for each game
/// - `customPins[]` — list of [CustomPin] JSON objects
/// - `personalNotes.<poiId>` — string notes keyed by POI ID
/// - `migratedLegacyGtav` — boolean flag set after legacy migration
class UserDataSerializer {
  UserDataSerializer._();

  static const storageKey = 'companion_user_data_v1';

  /// Deserialize the raw JSON string into a maps structure, or return empty.
  static Map<String, dynamic> parseRaw(String? raw) {
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  /// Encode the maps structure back to a JSON string.
  static String encodeRaw(Map<String, dynamic> data) {
    return jsonEncode(data);
  }

  // -----------------------------------------------------------------------
  // Custom Pins
  // -----------------------------------------------------------------------

  static List<CustomPin> getPins(String? raw) {
    final data = parseRaw(raw);
    final pinsRaw = data['customPins'] as List<dynamic>? ?? [];
    return pinsRaw
        .whereType<Map<String, dynamic>>()
        .map((p) => CustomPin.fromJson(p))
        .toList();
  }

  static String encodePins(String? raw, List<CustomPin> pins) {
    final data = parseRaw(raw);
    data['customPins'] = pins.map((p) => p.toJson()).toList();
    return encodeRaw(data);
  }

  // -----------------------------------------------------------------------
  // Collection Progress
  // -----------------------------------------------------------------------

  /// Return the list of collected POI IDs for the given game.
  static List<String> getCollected(String? raw, String gameId) {
    final data = parseRaw(raw);
    final progress = (data['progress'] as Map<String, dynamic>?) ?? {};
    final gameProgress = (progress[gameId] as List<dynamic>?) ?? [];
    return gameProgress.cast<String>();
  }

  /// Add a POI ID to the collected list for the given game.
  static String addCollected(String? raw, String gameId, String poiId) {
    final data = parseRaw(raw);
    final progress = (data['progress'] as Map<String, dynamic>?) ?? {};
    final gameProgress = (progress[gameId] as List<dynamic>?) ?? <String>[];
    if (!gameProgress.contains(poiId)) {
      gameProgress.add(poiId);
    }
    progress[gameId] = gameProgress;
    data['progress'] = progress;
    return encodeRaw(data);
  }

  /// Remove a POI ID from the collected list for the given game.
  static String removeCollected(String? raw, String gameId, String poiId) {
    final data = parseRaw(raw);
    final progress = (data['progress'] as Map<String, dynamic>?) ?? {};
    final gameProgress = (progress[gameId] as List<dynamic>?) ?? <String>[];
    gameProgress.remove(poiId);
    progress[gameId] = gameProgress;
    data['progress'] = progress;
    return encodeRaw(data);
  }

  // -----------------------------------------------------------------------
  // Personal Notes
  // -----------------------------------------------------------------------

  /// Get the personal note for a POI, or null if none.
  static String? getNote(String? raw, String poiId) {
    final data = parseRaw(raw);
    final notes = (data['personalNotes'] as Map<String, dynamic>?) ?? {};
    return notes[poiId] as String?;
  }

  /// Save a note for a POI. Pass null to delete.
  static String saveNote(String? raw, String poiId, String? note) {
    final data = parseRaw(raw);
    final notes = (data['personalNotes'] as Map<String, dynamic>?) ?? {};
    if (note == null || note.isEmpty) {
      notes.remove(poiId);
    } else {
      notes[poiId] = note;
    }
    if (notes.isEmpty) {
      data.remove('personalNotes');
    } else {
      data['personalNotes'] = notes;
    }
    return encodeRaw(data);
  }

  /// Check if any note exists for the given POI.
  static bool hasNote(String? raw, String poiId) {
    return getNote(raw, poiId)?.isNotEmpty ?? false;
  }

  /// Return the set of all POI IDs that currently have a non-empty personal note.
  static Set<String> getNotedPoiIds(String? raw) {
    final data = parseRaw(raw);
    final notes = (data['personalNotes'] as Map<String, dynamic>?) ?? {};
    return {
      for (final entry in notes.entries)
        if (entry.value is String && (entry.value as String).isNotEmpty)
          entry.key,
    };
  }

  // -----------------------------------------------------------------------
  // Legacy Migration
  // -----------------------------------------------------------------------

  /// Migrate legacy `collected_<id>` keys into progress.gtav[].
  /// Returns the updated raw JSON string.
  static String? migrateLegacyGtav(Map<String, String> legacyPrefs) {
    final collectedKeys = legacyPrefs.keys
        .where((k) => k.startsWith('collected_') && k != 'collected_')
        .toList();
    if (collectedKeys.isEmpty) return null;

    String? raw;
    for (final key in collectedKeys) {
      final poiId = key.substring('collected_'.length);
      raw = addCollected(raw, 'gtav', poiId);
    }
    // Mark migration as complete.
    final data = parseRaw(raw);
    data['migratedLegacyGtav'] = true;
    return encodeRaw(data);
  }

  /// Check if legacy migration has been performed.
  static bool isLegacyMigrated(String? raw) {
    final data = parseRaw(raw);
    return data['migratedLegacyGtav'] == true;
  }
}
