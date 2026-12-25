import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/providers/custom_pin_provider.dart';
import '../utils/user_data_serializer.dart';
import '../registry/game_registry.dart';

/// Game-scoped collection tracker that stores collected POI IDs under
/// `progress.<gameId>[]` inside `companion_user_data_v1`.
/// Supports automatic migration of legacy `collected_<id>` keys.
/// Watches [currentGameIdProvider] so it reloads when the game changes.
final collectionTrackerProvider =
    StateNotifierProvider<CollectionTrackerNotifier, Set<String>>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return CollectionTrackerNotifier(gameId: gameId, prefs: prefs);
});

class CollectionTrackerNotifier extends StateNotifier<Set<String>> {
  String gameId;
  final SharedPreferences? _prefs;

  CollectionTrackerNotifier({
    required this.gameId,
    SharedPreferences? prefs,
  })  : _prefs = prefs,
        super(_loadInitialState(prefs, gameId));

  static Set<String> _loadInitialState(SharedPreferences? prefs, String gameId) {
    if (prefs == null) return <String>{};
    final effectiveRaw = _migrateLegacyKeysIfNeeded(prefs);
    return UserDataSerializer.getCollected(effectiveRaw, gameId).toSet();
  }

  /// Runs one-time migration of legacy `collected_<id>` boolean keys into
  /// `progress.gtav[]` while preserving any existing `companion_user_data_v1`
  /// payload. Returns the up-to-date raw JSON string.
  static String? _migrateLegacyKeysIfNeeded(SharedPreferences prefs) {
    String? raw = prefs.getString(UserDataSerializer.storageKey);

    if (!UserDataSerializer.isLegacyMigrated(raw)) {
      final legacyKeys = prefs
          .getKeys()
          .where((k) => k.startsWith('collected_') && k != 'collected_')
          .toList();
      if (legacyKeys.isNotEmpty) {
        String? migrated = raw;
        for (final key in legacyKeys) {
          if (prefs.getBool(key) == true) {
            final poiId = key.substring('collected_'.length);
            migrated = UserDataSerializer.addCollected(migrated, 'gtav', poiId);
          }
        }
        final data = UserDataSerializer.parseRaw(migrated);
        data['migratedLegacyGtav'] = true;
        final finalRaw = UserDataSerializer.encodeRaw(data);
        prefs.setString(UserDataSerializer.storageKey, finalRaw);
        for (final key in legacyKeys) {
          prefs.remove(key);
        }
        raw = finalRaw;
      }
    }

    return raw;
  }

  /// Load collected IDs for the current game, running legacy migration if needed.
  Future<void> load() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final effectiveRaw = _migrateLegacyKeysIfNeeded(prefs);
    final collected = UserDataSerializer.getCollected(effectiveRaw, gameId);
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
      final prefs = _prefs ?? await SharedPreferences.getInstance();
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
