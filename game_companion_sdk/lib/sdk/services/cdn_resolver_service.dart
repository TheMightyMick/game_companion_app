import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final cdnResolverProvider = Provider<CdnResolverService>((ref) {
  return CdnResolverService();
});

class CdnResolverService {
  static const String otaPackFilePrefix = 'ota_pack_file_';

  final String primaryBaseUrl;
  final String fallbackBaseUrl;
  final bool useFallback;

  CdnResolverService({
    this.primaryBaseUrl = 'https://mickymc95.github.io/game_companion_app/media/',
    this.fallbackBaseUrl = 'https://cdn.jsdelivr.net/gh/Mickymc95/game_companion_app@main/web/media/',
    this.useFallback = false,
  });

  /// Returns a decoded JSON list from the local OTA pack cache in [prefs] for
  /// [assetPath] (keyed by `ota_pack_file_<fileName>`), or `null` if absent
  /// or malformed so callers can fall back to bundled `assets/data/`.
  static List<dynamic>? readCachedPackJsonList(
    SharedPreferences? prefs,
    String assetPath,
  ) {
    if (prefs == null) return null;
    final fileName = assetPath.split('/').last;
    final cached = prefs.getString('$otaPackFilePrefix$fileName');
    if (cached == null || cached.trim().isEmpty) return null;
    try {
      final decoded = json.decode(cached);
      if (decoded is List<dynamic>) {
        return decoded;
      }
    } catch (_) {
      // Corrupted OTA cache; caller falls back to bundled asset
    }
    return null;
  }

  String get _baseUrl => useFallback ? fallbackBaseUrl : primaryBaseUrl;

  String resolveVehicleImage(String gameId, String vehicleId) {
    return '$_baseUrl$gameId/vehicles/$vehicleId.webp';
  }

  String resolveWeaponImage(String gameId, String weaponId) {
    return '$_baseUrl$gameId/weapons/$weaponId.webp';
  }

  String resolvePoiImage(String gameId, String poiId) {
    return '$_baseUrl$gameId/pois/$poiId.webp';
  }
}
