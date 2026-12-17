import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../sdk/models/game_manifest.dart';
import '../../sdk/models/wiki_item.dart';
import '../../sdk/registry/game_registry.dart';

final wikiItemsProvider = FutureProvider<List<WikiItem>>((ref) async {
  final gameId = ref.watch(currentGameIdProvider);
  final registry = ref.watch(gameRegistryProvider);
  final manifest = registry.getGame(gameId);

  if (manifest?.status == GameStatus.comingSoon) {
    return const <WikiItem>[];
  }

  final assetPaths = (manifest != null && manifest.wikiDataFiles.isNotEmpty)
      ? manifest.resolvedWikiDataPaths
      : <String>[
          'assets/data/${gameId}_vehicles.json',
          'assets/data/${gameId}_weapons.json',
        ];

  final List<WikiItem> allItems = [];
  for (final assetPath in assetPaths) {
    try {
      final rawJson = await rootBundle.loadString(assetPath);
      final parsed = json.decode(rawJson) as List<dynamic>;
      allItems.addAll(
        parsed.map((e) => WikiItem.fromJson(e as Map<String, dynamic>)),
      );
    } catch (_) {
      // Gracefully skip missing or invalid optional wiki data files
    }
  }

  return allItems;
});
