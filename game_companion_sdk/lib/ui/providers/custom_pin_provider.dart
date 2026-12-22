import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sdk/models/custom_pin.dart';

/// Provider that exposes [SharedPreferences] as optional state.
/// In production, override with an eagerly-resolved instance via
/// `sharedPreferencesProvider.overrideWith((ref) => prefs)`.
final sharedPreferencesProvider = StateProvider<SharedPreferences?>((ref) => null);

/// Provider that holds the list of user-created custom pins.
final customPinsProvider =
    StateNotifierProvider<CustomPinNotifier, List<CustomPin>>((ref) {
  return CustomPinNotifier();
});

/// Toggles whether custom pins are visible on the map.
final showCustomPinsProvider = StateProvider<bool>((ref) => true);

class CustomPinNotifier extends StateNotifier<List<CustomPin>> {
  static const _storageKey = 'companion_user_data_v1';

  CustomPinNotifier() : super([]) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    state = UserDataSerializer.getPins(raw);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    final jsonStr = UserDataSerializer.encodePins(raw, state);
    await prefs.setString(_storageKey, jsonStr);
  }

  Future<void> addPin(CustomPin pin) async {
    state = [...state, pin];
    await _save();
  }

  Future<void> updatePin(CustomPin updated) async {
    state = state.map((p) => p.id == updated.id ? updated : p).toList();
    await _save();
  }

  Future<void> deletePin(String id) async {
    state = state.where((p) => p.id != id).toList();
    await _save();
  }
}
