import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sdk/registry/game_registry.dart';
import '../../sdk/utils/user_data_serializer.dart';
import 'custom_pin_provider.dart';

/// Reactive set of POI IDs that currently have a saved personal note.
///
/// Using a single set provider avoids instantiating thousands of per-POI
/// family providers when rendering 3,000+ GPU markers on [MapTab].
final notedPoiIdsProvider =
    StateNotifierProvider<NotedPoiIdsNotifier, Set<String>>((ref) {
  ref.watch(currentGameIdProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return NotedPoiIdsNotifier(prefs);
});

class NotedPoiIdsNotifier extends StateNotifier<Set<String>> {
  NotedPoiIdsNotifier(SharedPreferences? prefs)
      : super(
          prefs != null
              ? UserDataSerializer.getNotedPoiIds(
                  prefs.getString(UserDataSerializer.storageKey),
                )
              : const <String>{},
        ) {
    if (prefs == null) {
      _loadAsync();
    }
  }

  Future<void> _loadAsync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ids = UserDataSerializer.getNotedPoiIds(
        prefs.getString(UserDataSerializer.storageKey),
      );
      if (mounted) state = ids;
    } catch (_) {
      // Ignore persistence errors in test environments.
    }
  }

  void markNoted(String poiId, {required bool hasNote}) {
    if (hasNote) {
      if (state.contains(poiId)) return;
      state = <String>{...state, poiId};
    } else {
      if (!state.contains(poiId)) return;
      final next = <String>{...state}..remove(poiId);
      state = next;
    }
  }
}

/// Family provider that manages personal notes for a single POI.
/// Notes are stored under `personalNotes.<poiId>` inside companion_user_data_v1.
final personalNoteProvider = StateNotifierProviderFamily<
    PersonalNoteNotifier, String?, String>((ref, poiId) {
  // Reload when game changes so notes are game-scoped if needed.
  ref.watch(currentGameIdProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  final initial = prefs != null
      ? UserDataSerializer.getNote(
          prefs.getString(UserDataSerializer.storageKey),
          poiId,
        )
      : null;
  return PersonalNoteNotifier(
    poiId,
    initialNote: initial,
    onNotePresenceChanged: (hasNote) {
      ref.read(notedPoiIdsProvider.notifier).markNoted(poiId, hasNote: hasNote);
    },
  );
});

class PersonalNoteNotifier extends StateNotifier<String?> {
  final String _poiId;
  final void Function(bool hasNote)? _onNotePresenceChanged;

  PersonalNoteNotifier(
    this._poiId, {
    String? initialNote,
    void Function(bool hasNote)? onNotePresenceChanged,
  })  : _onNotePresenceChanged = onNotePresenceChanged,
        super(initialNote);

  /// Load the note for this POI from shared prefs.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(UserDataSerializer.storageKey);
      final loaded = UserDataSerializer.getNote(raw, _poiId);
      state = loaded;
      _onNotePresenceChanged?.call(loaded != null && loaded.isNotEmpty);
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
      _onNotePresenceChanged?.call(note.isNotEmpty);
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
      _onNotePresenceChanged?.call(false);
    } catch (_) {
      // Ignore persistence errors in test environments.
    }
  }

  /// Check if this POI has a non-empty note.
  bool hasNote() => state?.isNotEmpty ?? false;
}
