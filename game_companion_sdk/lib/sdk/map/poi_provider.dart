import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/game_manifest.dart';
import '../models/map_poi.dart';
import '../registry/game_registry.dart';

final poiProvider = FutureProvider<List<MapPointOfInterest>>((ref) async {
  final gameId = ref.watch(currentGameIdProvider);
  final registry = ref.watch(gameRegistryProvider);
  final manifest = registry.getGame(gameId);

  if (manifest?.status == GameStatus.comingSoon) {
    return const <MapPointOfInterest>[];
  }

  final assetPath =
      manifest?.resolvedPoisDataFile ?? 'assets/data/${gameId}_map_pois.json';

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
