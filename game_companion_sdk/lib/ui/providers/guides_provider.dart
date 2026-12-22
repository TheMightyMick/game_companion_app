import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../games/gtav/fixtures.dart';
import '../../sdk/models/game_manifest.dart';
import '../../sdk/models/guide_article.dart';
import '../../sdk/registry/game_registry.dart';
import '../../sdk/services/cdn_resolver_service.dart';
import 'custom_pin_provider.dart';

final guidesProvider = FutureProvider<List<GuideArticle>>((ref) async {
  final gameId = ref.watch(currentGameIdProvider);
  final registry = ref.watch(gameRegistryProvider);
  final manifest = registry.getGame(gameId);
  final prefs = ref.watch(sharedPreferencesProvider);

  if (manifest?.status == GameStatus.comingSoon) {
    return const <GuideArticle>[];
  }

  final assetPath =
      manifest?.resolvedGuidesDataFile ?? 'assets/data/${gameId}_guides.json';

  final cachedList = CdnResolverService.readCachedPackJsonList(prefs, assetPath);
  if (cachedList != null) {
    try {
      final guides = cachedList
          .map((e) => GuideArticle.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
      if (guides.isNotEmpty) {
        return guides;
      }
    } catch (_) {
      // Fall back to bundled asset if cached entries are malformed
    }
  }

  try {
    final guidesStr = await rootBundle.loadString(assetPath);
    final guidesJson = json.decode(guidesStr) as List<dynamic>;
    final guides = guidesJson
        .map((e) => GuideArticle.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    if (guides.isNotEmpty) {
      return guides;
    }
  } catch (_) {
    // Missing or invalid asset handled below
  }

  if (gameId == 'gtav') {
    return GTAVFixtures.guides;
  }
  return const <GuideArticle>[];
});

final selectedGuideCategoryProvider = StateProvider<String?>((ref) {
  ref.watch(currentGameIdProvider);
  return null;
});

final filteredGuidesProvider = Provider<AsyncValue<List<GuideArticle>>>((ref) {
  final guidesAsync = ref.watch(guidesProvider);
  final selectedCategory = ref.watch(selectedGuideCategoryProvider);

  return guidesAsync.whenData((guides) {
    if (selectedCategory == null || selectedCategory.isEmpty || selectedCategory.toLowerCase() == 'all') {
      return guides;
    }
    return guides
        .where((guide) => guide.category.toLowerCase() == selectedCategory.toLowerCase())
        .toList();
  });
});
