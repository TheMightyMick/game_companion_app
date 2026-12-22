import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/user_data_serializer.dart';
import '../registry/game_registry.dart';

/// Game-scoped collection tracker that stores collected POI IDs under
/// `progress.<gameId>[]` inside `companion_user_data_v1`.
/// Supports automatic migration of legacy `collected_<id>` keys.
/// Watches [currentGameIdProvider] so it reloads when the game changes.
final collectionTrackerProvider =
    StateNotifierProvider<CollectionTrackerNotifier, Set<String>>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  return CollectionTrackerNotifier(gameId: gameId);
});

class CollectionTrackerNotifier extends StateNotifier<Set<String>> {
  String gameId;

  CollectionTrackerNotifier({required this.gameId}) : super({});

  /// Load collected IDs for the current game, running legacy migration if needed.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(UserDataSerializer.storageKey);

    // Run legacy migration if needed.
    if (!UserDataSerializer.isLegacyMigrated(raw)) {
      final legacyKeys = prefs.getKeys().where((k) => k.startsWith('collected_'));
      if (legacyKeys.isNotEmpty) {
        String? migrated;
        for (final key in legacyKeys) {
          final poiId = key.substring('collected_'.length);
          migrated = UserDataSerializer.addCollected(migrated, 'gtav', poiId);
        }
        final data = UserDataSerializer.parseRaw(migrated);
        data['migratedLegacyGtav'] = true;
        final finalRaw = UserDataSerializer.encodeRaw(data);
        await prefs.setString(UserDataSerializer.storageKey, finalRaw);
        // Clean up legacy keys.
        for (final key in legacyKeys) {
          await prefs.remove(key);
        }
      }
    }

    final collected = UserDataSerializer.getCollected(raw, gameId);
    state = collected.toSet();
  }

  /// Toggle collected state for a POI in the current game.
  void toggleCollection(String id) {
    _persistToggle(id);
  }

  /// Toggle collected state asynchronously (for persistence).
  Future<void> toggleCollectionAsync(String id) async {
    _persistToggle(id);
  }

  void _persistToggle(String id) {
    final isCollected = state.contains(id);
    if (isCollected) {
      state = {...state}..remove(id);
    } else {
      state = {...state, id};
    }
    // Persist in background.
    _saveAsync(id, isCollected);
  }

  Future<void> _saveAsync(String id, bool wasCollected) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(UserDataSerializer.storageKey);
      String updated;
      if (wasCollected) {
        updated = UserDataSerializer.removeCollected(raw, gameId, id);
      } else {
        updated = UserDataSerializer.addCollected(raw, gameId, id);
      }
      await prefs.setString(UserDataSerializer.storageKey, updated);
    } catch (_) {
      // Ignore persistence errors in test environments.
    }
  }

  bool isCollected(String id) {
    return state.contains(id);
  }
}
