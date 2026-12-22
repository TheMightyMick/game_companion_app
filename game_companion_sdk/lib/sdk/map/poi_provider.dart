import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../ui/providers/custom_pin_provider.dart';
import '../models/game_manifest.dart';
import '../models/map_poi.dart';
import '../registry/game_registry.dart';
import '../services/cdn_resolver_service.dart';

final poiProvider = FutureProvider<List<MapPointOfInterest>>((ref) async {
  final gameId = ref.watch(currentGameIdProvider);
  final registry = ref.watch(gameRegistryProvider);
  final manifest = registry.getGame(gameId);
  final prefs = ref.watch(sharedPreferencesProvider);

  if (manifest?.status == GameStatus.comingSoon) {
    return const <MapPointOfInterest>[];
  }

  final assetPath =
      manifest?.resolvedPoisDataFile ?? 'assets/data/${gameId}_map_pois.json';

  final cachedList = CdnResolverService.readCachedPackJsonList(prefs, assetPath);
  if (cachedList != null) {
    try {
      return cachedList
          .map((e) => MapPointOfInterest.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
    } catch (_) {
      // Fall back to bundled asset if cached entries are malformed
    }
  }

  try {
    final jsonString = await rootBundle.loadString(assetPath);
    final jsonList = json.decode(jsonString) as List<dynamic>;
    return jsonList
        .map((e) => MapPointOfInterest.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  } catch (_) {
    return const <MapPointOfInterest>[];
  }
});
