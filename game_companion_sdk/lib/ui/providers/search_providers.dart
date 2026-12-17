import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../sdk/models/search_result_item.dart';
import 'guides_provider.dart';
import 'map_providers.dart';
import 'wiki_providers.dart';

bool _metadataMatches(dynamic value, String lowerQuery) {
  if (value == null) return false;
  if (value is Iterable) {
    return value.any((element) => _metadataMatches(element, lowerQuery));
  }
  if (value is Map) {
    return value.values.any((element) => _metadataMatches(element, lowerQuery));
  }
  return value.toString().toLowerCase().contains(lowerQuery);
}

final unifiedSearchResultsProvider = FutureProvider.family<List<SearchResultItem>, String>((ref, query) async {
  final lowerQuery = query.toLowerCase().trim();
  final results = <SearchResultItem>[];

  if (lowerQuery.isEmpty) {
    return results;
  }

  // Fetch map POIs
  final pois = await ref.watch(mapPoiProvider.future);
  for (final poi in pois) {
    final matchesName = poi.name.toLowerCase().contains(lowerQuery);
    final matchesDesc = poi.description.toLowerCase().contains(lowerQuery);
    final matchesRegion =
        poi.region?.toLowerCase().contains(lowerQuery) ?? false;
    final matchesTags =
        poi.tags.any((t) => t.toLowerCase().contains(lowerQuery));

    if (matchesName || matchesDesc || matchesRegion || matchesTags) {
      results.add(SearchResultItem(
        title: poi.name,
        subtitle: poi.category,
        type: SearchResultType.mapPoi,
        payload: poi,
      ));
    }
  }

  // Fetch wiki items
  final wikiItems = await ref.watch(wikiItemsProvider.future);
  for (final item in wikiItems) {
    final matchesTitle = item.title.toLowerCase().contains(lowerQuery);
    final matchesDesc = item.description.toLowerCase().contains(lowerQuery);
    final matchesSubCat = item.subCategory?.toLowerCase().contains(lowerQuery) ?? false;
    final matchesLocations = item.spawnLocations.any((loc) => loc.toLowerCase().contains(lowerQuery));
    final matchesTips = item.acquisitionTips.any((tip) => tip.toLowerCase().contains(lowerQuery));
    final matchesRegion =
        item.region?.toLowerCase().contains(lowerQuery) ?? false;
    final matchesMetadata =
        item.metadata.values.any((v) => _metadataMatches(v, lowerQuery));

    if (matchesTitle ||
        matchesDesc ||
        matchesSubCat ||
        matchesLocations ||
        matchesTips ||
        matchesRegion ||
        matchesMetadata) {
      results.add(SearchResultItem(
        title: item.title,
        subtitle: item.category,
        type: SearchResultType.wikiItem,
        payload: item,
      ));
    }
  }

  // Fetch guides
  final guides = await ref.watch(guidesProvider.future);
  for (final guide in guides) {
    final matchesTitle = guide.title.toLowerCase().contains(lowerQuery);
    final matchesCategory = guide.category.toLowerCase().contains(lowerQuery);
    final matchesTags = guide.tags.any((t) => t.toLowerCase().contains(lowerQuery));
    final matchesContent = guide.contentMarkdown.toLowerCase().contains(lowerQuery);

    if (matchesTitle || matchesCategory || matchesTags || matchesContent) {
      results.add(SearchResultItem(
        title: guide.title,
        subtitle: '${guide.category} • ${guide.difficulty} • ${guide.readTimeMinutes} min',
        type: SearchResultType.guideArticle,
        payload: guide,
      ));
    }
  }

  return results;
});
