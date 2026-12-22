import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sdk/utils/user_data_serializer.dart';
import '../../sdk/registry/game_registry.dart';

/// Family provider that manages personal notes for a single POI.
/// Notes are stored under `personalNotes.<poiId>` inside companion_user_data_v1.
final personalNoteProvider = StateNotifierProviderFamily<
    PersonalNoteNotifier, String?, String>((ref, poiId) {
  // Reload when game changes so notes are game-scoped if needed.
  ref.watch(currentGameIdProvider);
  return PersonalNoteNotifier(poiId);
});

class PersonalNoteNotifier extends StateNotifier<String?> {
  final String _poiId;

  PersonalNoteNotifier(this._poiId) : super(null);

  /// Load the note for this POI from shared prefs.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(UserDataSerializer.storageKey);
      state = UserDataSerializer.getNote(raw, _poiId);
    } catch (_) {
      // Ignore persistence errors in test environments.
    }
  }

  /// Save a note for this POI.
  Future<void> save(String note) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(UserDataSerializer.storageKey);
      final updated = UserDataSerializer.saveNote(raw, _poiId, note);
      await prefs.setString(UserDataSerializer.storageKey, updated);
      state = note;
    } catch (_) {
      // Ignore persistence errors in test environments.
    }
  }

  /// Delete the note for this POI.
  Future<void> delete() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(UserDataSerializer.storageKey);
      final updated = UserDataSerializer.saveNote(raw, _poiId, null);
      await prefs.setString(UserDataSerializer.storageKey, updated);
      state = null;
    } catch (_) {
      // Ignore persistence errors in test environments.
    }
  }

  /// Check if this POI has a non-empty note.
  bool hasNote() => state?.isNotEmpty ?? false;
}