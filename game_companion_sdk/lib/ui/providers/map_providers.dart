import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../sdk/map/poi_provider.dart';
import '../../sdk/models/game_manifest.dart';
import '../../sdk/models/map_poi.dart';
import '../../sdk/registry/game_registry.dart';
import '../../sdk/storage/collection_tracker.dart';

/// Available map raster layers for GTA V with matching ocean background colors.
enum MapLayerType {
  road(
    displayName: 'Road',
    urlTemplate: 'https://gta5-map.github.io/tiles/road/{z}-{x}_{y}.png',
    backgroundColor: Color(0xFF1862AD),
    icon: Icons.map,
  ),
  satellite(
    displayName: 'Satellite',
    urlTemplate: 'https://gta5-map.github.io/tiles/satellite/{z}-{x}_{y}.png',
    backgroundColor: Color(0xFF143D6B),
    icon: Icons.satellite_alt,
  ),
  atlas(
    displayName: 'Atlas',
    urlTemplate: 'https://gta5-map.github.io/tiles/atlas/{z}-{x}_{y}.png',
    backgroundColor: Color(0xFF0FA8D2),
    icon: Icons.terrain,
  );

  final String displayName;
  final String urlTemplate;
  final Color backgroundColor;
  final IconData icon;

  const MapLayerType({
    required this.displayName,
    required this.urlTemplate,
    required this.backgroundColor,
    required this.icon,
  });
}

/// Active map layer type (defaults to Road)
final activeMapLayerProvider = StateProvider<MapLayerType>((ref) => MapLayerType.road);

/// Legacy provider for backwards compatibility
final isRoadLayerProvider = StateProvider<bool>((ref) {
  return ref.watch(activeMapLayerProvider) == MapLayerType.road;
});

/// Active map layer ID scoped to the active [GameManifest.mapConfig].
final activeMapLayerIdProvider = StateProvider<String>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  final manifest = ref.watch(gameRegistryProvider).getGame(gameId);
  return manifest?.mapConfig?.defaultLayerId ?? 'road';
});

/// Resolved [MapLayerConfig] for the active game and [activeMapLayerIdProvider].
final activeMapLayerConfigProvider = Provider<MapLayerConfig?>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  final manifest = ref.watch(gameRegistryProvider).getGame(gameId);
  final mapConfig = manifest?.mapConfig;
  if (mapConfig == null) return null;
  final layerId = ref.watch(activeMapLayerIdProvider);
  return mapConfig.layerById(layerId) ?? mapConfig.defaultLayer;
});

/// Controls whether collected/completed POIs are completely hidden from the map
final hideCollectedPinsProvider = StateProvider<bool>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  SharedPreferences? prefs;
  try {
    prefs = ref.watch(sharedPreferencesProvider);
  } catch (_) {
    prefs = null;
  }
  final scopedKey = MapFilterNotifier.hideCollectedPinsPrefKeyForGame(gameId);
  if (prefs != null &&
      gameId == 'gtav' &&
      !prefs.containsKey(scopedKey) &&
      prefs.containsKey(MapFilterNotifier.kHideCollectedPinsPrefKey)) {
    final legacyValue =
        prefs.getBool(MapFilterNotifier.kHideCollectedPinsPrefKey) ?? false;
    prefs.setBool(scopedKey, legacyValue);
  }
  final initial = prefs?.getBool(scopedKey) ?? false;
  ref.listenSelf((previous, next) {
    if (previous != null && previous != next) {
      prefs?.setBool(scopedKey, next);
    }
  });
  return initial;
});

/// Holds the currently selected POI on the map (e.g. tapped by the user or targeted via Search / Find Next Closest)
final selectedPoiProvider = StateProvider<MapPointOfInterest?>((ref) {
  ref.watch(currentGameIdProvider);
  return null;
});

/// Holds a currently targeted or highlighted POI (e.g. found via Nearest Neighbor routing)
final highlightedPoiProvider = StateProvider<MapPointOfInterest?>((ref) {
  ref.watch(currentGameIdProvider);
  return null;
});

/// FutureProvider delegating to [poiProvider] for the active game's POIs
final mapPoiProvider = FutureProvider<List<MapPointOfInterest>>((ref) {
  return ref.watch(poiProvider.future);
});

/// Provides all unique categories from the loaded POIs
final mapCategoriesProvider = Provider<List<String>>((ref) {
  final pois = ref.watch(mapPoiProvider).valueOrNull ?? [];
  return pois.map((poi) => poi.category).toSet().toList();
});

/// Returns a human-friendly display name for category keys.
String getCategoryDisplayName(String category, {GameManifest? manifest}) {
  final fromManifest = manifest?.findPoiCategory(category);
  if (fromManifest != null) {
    return fromManifest.label;
  }

  switch (category) {
    case 'shops_customization':
      return 'Shops & Customization';
    case 'safehouses_properties':
      return 'Safehouses & Properties';
    case 'activities':
      return 'Activities & Challenges';
    case 'collectibles_secrets':
      return 'Collectibles & Secrets';
    case 'rare_spawns':
      return 'Rare Vehicles & Pickups';
    case 'collectibles':
      return 'Collectibles';
    case 'stunts':
      return 'Stunts & Aerial';
    case 'services':
      return 'Services';
    case 'secrets_world':
      return 'Secrets & World';
    default:
      if (category.isEmpty) return '';
      return category[0].toUpperCase() +
          category.substring(1).replaceAll('_', ' ');
  }
}

/// Returns a human-friendly display name for subcategory keys.
String getSubcategoryDisplayName(
  String subCategory, {
  GameManifest? manifest,
}) {
  final fromManifest = manifest?.findPoiSubcategory(subCategory);
  if (fromManifest != null) {
    return fromManifest.filterLabel;
  }

  switch (subCategory) {
    case 'spaceship_parts':
      return 'Spaceship Parts';
    case 'letter_scraps':
      return 'Letter Scraps';
    case 'submarine_pieces':
      return 'Submarine Pieces';
    case 'nuclear_waste':
      return 'Nuclear Waste';
    case 'peyote_plants':
      return 'Peyote Plants';
    case 'stunt_jumps':
      return 'Stunt Jumps';
    case 'under_the_bridge':
      return 'Under the Bridge';
    case 'knife_flights':
      return 'Knife Flights';
    case 'properties':
      return 'Safehouses & Properties';
    case 'safehouses':
      return 'Safehouses';
    case 'ammunation':
      return 'Ammu-Nation';
    case 'secrets_easter_eggs':
    case 'easter_eggs':
      return 'Secrets & Easter Eggs';
    case 'vehicle_spawns':
      return 'Rare Vehicle Spawns';
    case 'encounters':
      return 'Encounters & Pickups';
    // GTA VI subcategories
    case 'vehicle_workshops':
      return 'Vehicle Workshops';
    case 'clothing_stores':
      return 'Clothing Stores';
    case 'salons_barbers':
      return 'Salons & Barbers';
    case 'weapon_shops':
      return 'Weapon Shops';
    case 'tattoo_parlors':
      return 'Tattoo Parlors';
    case 'world_activities':
      return 'World Activities';
    case 'races':
      return 'Races';
    case 'challenges':
      return 'Stunts & Challenges';
    case 'collectibles':
      return 'Collectibles';
    case 'wildlife_scans':
      return 'Wildlife & Photo Spots';
    case 'weapon_pickups':
      return 'Weapon Pickups';
    default:
      if (subCategory.isEmpty) return '';
      return subCategory
          .split('_')
          .map((word) =>
              word.isNotEmpty ? word[0].toUpperCase() + word.substring(1) : '')
          .join(' ');
  }
}

/// Immutable state containing the set of active, enabled subcategories.
@immutable
class MapFilterState {
  final Set<String> enabledSubcategories;

  const MapFilterState({required this.enabledSubcategories});

  /// Canonical mapping of top-level categories to their member subcategories.
  static const Map<String, List<String>> categorySubcategories = {
    'collectibles': [
      'spaceship_parts',
      'letter_scraps',
      'submarine_pieces',
      'nuclear_waste',
      'peyote_plants',
    ],
    'stunts': [
      'stunt_jumps',
      'under_the_bridge',
      'knife_flights',
    ],
    'services': [
      'properties',
      'safehouses',
      'ammunation',
    ],
    'secrets_world': [
      'secrets_easter_eggs',
      'vehicle_spawns',
      'encounters',
    ],
  };

  /// Default initial subcategories enabled on fresh launch (Services only to avoid map clutter).
  static const Set<String> defaultInitialSubcategories = {
    'properties',
    'safehouses',
    'ammunation',
  };

  /// Set of all canonical subcategories (used by `enableAll()` / "Select All").
  static const Set<String> allDefaultSubcategories = {
    'spaceship_parts',
    'letter_scraps',
    'submarine_pieces',
    'nuclear_waste',
    'peyote_plants',
    'stunt_jumps',
    'under_the_bridge',
    'knife_flights',
    'properties',
    'safehouses',
    'ammunation',
    'secrets_easter_eggs',
    'vehicle_spawns',
    'encounters',
    'parts', // Compatibility fixture
  };

  /// Returns the subcategories belonging to a category.
  static List<String> getSubcategoriesForCategory(String category) {
    return categorySubcategories[category] ?? [category];
  }

  /// Whether a specific subcategory is currently enabled.
  bool isSubcategoryEnabled(String subCategory) {
    return enabledSubcategories.contains(subCategory);
  }

  /// Whether all subcategories in a category group are enabled.
  bool isCategoryFullyEnabled(dynamic categoryOrSubcategories) {
    final Iterable<String> subcats = categoryOrSubcategories is String
        ? getSubcategoriesForCategory(categoryOrSubcategories)
        : (categoryOrSubcategories as Iterable<String>);
    if (subcats.isEmpty) return false;
    return subcats.every(enabledSubcategories.contains);
  }

  /// Whether some, but not all, subcategories in a category group are enabled.
  bool isCategoryPartiallyEnabled(dynamic categoryOrSubcategories) {
    final Iterable<String> subcats = categoryOrSubcategories is String
        ? getSubcategoriesForCategory(categoryOrSubcategories)
        : (categoryOrSubcategories as Iterable<String>);
    if (subcats.isEmpty) return false;
    final enabledCount = subcats.where(enabledSubcategories.contains).length;
    return enabledCount > 0 && enabledCount < subcats.length;
  }

  /// Helper to toggle subcategory and return a new state.
  MapFilterState toggleSubcategory(String subCategory) {
    final current = Set<String>.from(enabledSubcategories);
    if (current.contains(subCategory)) {
      current.remove(subCategory);
    } else {
      current.add(subCategory);
    }
    return MapFilterState(enabledSubcategories: current);
  }

  /// Helper to ensure a specific subcategory is enabled.
  MapFilterState enableSubcategory(String subCategory) {
    if (enabledSubcategories.contains(subCategory)) return this;
    final current = Set<String>.from(enabledSubcategories)..add(subCategory);
    return MapFilterState(enabledSubcategories: current);
  }

  /// Helper to toggle category group and return a new state.
  MapFilterState toggleCategoryGroup(dynamic categoryOrSubcategories) {
    final Iterable<String> subcats = categoryOrSubcategories is String
        ? getSubcategoriesForCategory(categoryOrSubcategories)
        : (categoryOrSubcategories as Iterable<String>);
    final current = Set<String>.from(enabledSubcategories);
    final allEnabled = subcats.isNotEmpty && subcats.every(current.contains);

    if (allEnabled) {
      current.removeAll(subcats);
    } else {
      current.addAll(subcats);
    }
    return MapFilterState(enabledSubcategories: current);
  }

  /// Helper to enable all subcategories.
  MapFilterState enableAll([Iterable<String>? subcategories]) {
    final target = subcategories != null
        ? subcategories.toSet()
        : allDefaultSubcategories;
    return MapFilterState(enabledSubcategories: target);
  }

  /// Helper to disable all subcategories.
  MapFilterState disableAll() {
    return const MapFilterState(enabledSubcategories: {});
  }

  /// Helper to reset filters back to the clean initial defaults (`services` only).
  MapFilterState resetToDefaults() {
    return const MapFilterState(enabledSubcategories: defaultInitialSubcategories);
  }

  /// Backwards-compatibility helper for legacy callers expecting `filterState.contains(key)`.
  bool contains(String categoryOrSubcategory) {
    if (enabledSubcategories.contains(categoryOrSubcategory)) return true;
    if (categorySubcategories.containsKey(categoryOrSubcategory)) {
      return isCategoryFullyEnabled(categoryOrSubcategory);
    }
    return false;
  }

  MapFilterState copyWith({Set<String>? enabledSubcategories}) {
    return MapFilterState(
      enabledSubcategories: enabledSubcategories ?? this.enabledSubcategories,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapFilterState &&
          other.enabledSubcategories.length == enabledSubcategories.length &&
          other.enabledSubcategories.containsAll(enabledSubcategories);

  @override
  int get hashCode => enabledSubcategories.fold(0, (prev, elem) => prev ^ elem.hashCode);
}

/// Notifier to manage the set of actively selected/filtered subcategories and categories
class MapFilterNotifier extends StateNotifier<MapFilterState> {
  static const String kEnabledSubcategoriesPrefKey = 'map_enabled_subcategories';
  static const String kHideCollectedPinsPrefKey = 'map_hide_collected_pins';

  static String enabledSubcategoriesPrefKeyForGame(String gameId) =>
      '${kEnabledSubcategoriesPrefKey}_$gameId';

  static String hideCollectedPinsPrefKeyForGame(String gameId) =>
      '${kHideCollectedPinsPrefKey}_$gameId';

  final String _gameId;
  final SharedPreferences? _prefs;
  final Set<String> _defaultSubcategories;
  final Set<String> _allSubcategories;
  final Map<String, List<String>> _categorySubcategories;
  bool _isInitialized = false;

  MapFilterNotifier([
    Set<String>? initialSubcategories,
    SharedPreferences? prefs,
  ])  : _gameId = 'gtav',
        _prefs = prefs,
        _defaultSubcategories = MapFilterState.defaultInitialSubcategories,
        _allSubcategories = MapFilterState.allDefaultSubcategories,
        _categorySubcategories = MapFilterState.categorySubcategories,
        super(MapFilterState(
          enabledSubcategories: initialSubcategories ??
              _loadSavedSubcategories(prefs, 'gtav') ??
              MapFilterState.defaultInitialSubcategories,
        ));

  MapFilterNotifier.forGame({
    required String gameId,
    GameManifest? manifest,
    SharedPreferences? prefs,
    Set<String>? initialSubcategories,
  })  : _gameId = gameId,
        _prefs = prefs,
        _defaultSubcategories = _resolveDefaultSubcategories(manifest),
        _allSubcategories = _resolveAllSubcategories(manifest),
        _categorySubcategories = _resolveCategorySubcategories(manifest),
        super(MapFilterState(
          enabledSubcategories: initialSubcategories ??
              _loadSavedSubcategories(prefs, gameId) ??
              _resolveDefaultSubcategories(manifest),
        ));

  static Set<String> _resolveDefaultSubcategories(GameManifest? manifest) {
    if (manifest != null && manifest.poiCategories.isNotEmpty) {
      return manifest.defaultEnabledPoiSubcategories;
    }
    return MapFilterState.defaultInitialSubcategories;
  }

  static Set<String> _resolveAllSubcategories(GameManifest? manifest) {
    if (manifest != null && manifest.poiCategories.isNotEmpty) {
      return manifest.allPoiSubcategories;
    }
    return MapFilterState.allDefaultSubcategories;
  }

  static Map<String, List<String>> _resolveCategorySubcategories(
    GameManifest? manifest,
  ) {
    if (manifest != null && manifest.poiCategories.isNotEmpty) {
      return {
        for (final cat in manifest.poiCategories)
          cat.id: cat.subcategories.map((s) => s.id).toList(growable: false),
      };
    }
    return MapFilterState.categorySubcategories;
  }

  static Set<String>? _loadSavedSubcategories(
    SharedPreferences? prefs,
    String gameId,
  ) {
    if (prefs == null) return null;
    final scopedKey = enabledSubcategoriesPrefKeyForGame(gameId);
    if (prefs.containsKey(scopedKey)) {
      return prefs.getStringList(scopedKey)?.toSet();
    }
    if (gameId == 'gtav' && prefs.containsKey(kEnabledSubcategoriesPrefKey)) {
      final legacy = prefs.getStringList(kEnabledSubcategoriesPrefKey);
      if (legacy != null) {
        prefs.setStringList(scopedKey, legacy);
        return legacy.toSet();
      }
    }
    return null;
  }

  void _persist() {
    _prefs?.setStringList(
      enabledSubcategoriesPrefKeyForGame(_gameId),
      state.enabledSubcategories.toList(),
    );
  }

  Iterable<String> _resolveSubcategoriesForGroup(
    dynamic categoryOrSubcategories,
  ) {
    if (categoryOrSubcategories is String) {
      return _categorySubcategories[categoryOrSubcategories] ??
          [categoryOrSubcategories];
    }
    return categoryOrSubcategories as Iterable<String>;
  }

  /// Checks if a subcategory is enabled.
  bool isSubcategoryEnabled(String subCategory) =>
      state.isSubcategoryEnabled(subCategory);

  /// Checks if all subcategories in a category are enabled.
  bool isCategoryFullyEnabled(dynamic category) =>
      state.isCategoryFullyEnabled(_resolveSubcategoriesForGroup(category));

  /// Checks if a category is partially enabled.
  bool isCategoryPartiallyEnabled(dynamic category) =>
      state.isCategoryPartiallyEnabled(_resolveSubcategoriesForGroup(category));

  /// Toggles an individual subcategory on or off.
  void toggleSubcategory(String subCategory) {
    state = state.toggleSubcategory(subCategory);
    _persist();
  }

  /// Ensures an individual subcategory is enabled.
  void enableSubcategory(String subCategory) {
    state = state.enableSubcategory(subCategory);
    _persist();
  }

  /// Toggles an entire category group on or off.
  void toggleCategoryGroup(dynamic categoryOrSubcategories) {
    state = state.toggleCategoryGroup(
      _resolveSubcategoriesForGroup(categoryOrSubcategories),
    );
    _persist();
  }

  /// Enables all subcategories.
  void enableAll([Iterable<String>? subcategories]) {
    state = state.enableAll(subcategories ?? _allSubcategories);
    _persist();
  }

  /// Disables all subcategories.
  void disableAll() {
    state = state.disableAll();
    _persist();
  }

  /// Resets filters to the default initial subcategories for the active game.
  void resetToDefaults() {
    state = MapFilterState(enabledSubcategories: _defaultSubcategories);
    _persist();
  }

  /// Legacy helper for backwards compatibility.
  void toggleCategory(String category) {
    toggleCategoryGroup(category);
  }

  /// Legacy helper to initialize categories when loaded.
  void initializeCategories(List<String> categories) {
    if (!_isInitialized && categories.isNotEmpty) {
      final current = Set<String>.from(state.enabledSubcategories);
      for (final cat in categories) {
        if (_categorySubcategories.containsKey(cat)) {
          current.addAll(_categorySubcategories[cat]!);
        } else {
          current.add(cat);
        }
      }
      state = MapFilterState(enabledSubcategories: current);
      _isInitialized = true;
      _persist();
    }
  }
}

/// Central filter state provider scoped to [currentGameIdProvider].
final mapFilterProvider =
    StateNotifierProvider<MapFilterNotifier, MapFilterState>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  final manifest = ref.watch(gameRegistryProvider).getGame(gameId);
  SharedPreferences? prefs;
  try {
    prefs = ref.watch(sharedPreferencesProvider);
  } catch (_) {
    prefs = null;
  }
  return MapFilterNotifier.forGame(
    gameId: gameId,
    manifest: manifest,
    prefs: prefs,
  );
});

/// Telemetry statistics for an individual subcategory
class SubcategoryCompletionStats {
  final String subCategory;
  final String displayName;
  final int totalCount;
  final int collectedCount;
  final bool isCollectable;

  const SubcategoryCompletionStats({
    required this.subCategory,
    required this.displayName,
    required this.totalCount,
    required this.collectedCount,
    required this.isCollectable,
  });

  int get remainingCount => totalCount - collectedCount;
  double get percentage => totalCount == 0 ? 0.0 : collectedCount / totalCount;
}

/// Statistics for a single category's completion status
class CategoryCompletionStats {
  final String category;
  final String displayName;
  final int totalCount;
  final int collectedCount;
  final List<SubcategoryCompletionStats> subcategoryStats;

  const CategoryCompletionStats({
    required this.category,
    required this.displayName,
    required this.totalCount,
    required this.collectedCount,
    this.subcategoryStats = const [],
  });

  int get remainingCount => totalCount - collectedCount;
  double get percentage => totalCount == 0 ? 0.0 : collectedCount / totalCount;
}

/// Overall completion telemetry for collectable map items
class MapCompletionSummary {
  final int totalCount;
  final int collectedCount;
  final List<CategoryCompletionStats> categoryStats;

  const MapCompletionSummary({
    required this.totalCount,
    required this.collectedCount,
    required this.categoryStats,
  });

  int get remainingCount => totalCount - collectedCount;
  double get percentage => totalCount == 0 ? 0.0 : collectedCount / totalCount;
}

/// Real-time summary provider computing completion percentages across all collectables and subcategories
final mapCompletionSummaryProvider = Provider<MapCompletionSummary>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  final manifest = ref.watch(gameRegistryProvider).getGame(gameId);
  final pois = ref.watch(mapPoiProvider).valueOrNull ?? [];
  final collectedIds = ref.watch(collectionTrackerProvider);

  final allCollectables = pois.where((p) => p.isCollectable).toList();
  final totalCollectable = allCollectables.length;
  final collectedTotal =
      allCollectables.where((p) => collectedIds.contains(p.id)).length;

  // Group POIs by category
  final Map<String, List<MapPointOfInterest>> poisByCategory = {};
  for (final poi in pois) {
    poisByCategory.putIfAbsent(poi.category, () => []).add(poi);
  }

  // Canonical category ordering from active manifest (or legacy GTAV order)
  final manifestOrder = (manifest != null && manifest.poiCategories.isNotEmpty)
      ? manifest.poiCategories.map((c) => c.id).toList(growable: false)
      : const ['collectibles', 'stunts', 'services', 'secrets_world'];

  final orderedCategories = <String>[
    ...manifestOrder,
    ...poisByCategory.keys.where((c) => !manifestOrder.contains(c)),
  ];

  final List<CategoryCompletionStats> categoryStatsList = [];

  for (final category in orderedCategories) {
    final catPois = poisByCategory[category] ?? [];
    if (catPois.isEmpty && pois.isNotEmpty) {
      continue;
    }

    final catConfig = manifest?.findPoiCategory(category);
    final definedOrder = catConfig != null
        ? catConfig.subcategories.map((s) => s.id).toList(growable: false)
        : (MapFilterState.categorySubcategories[category] ?? const <String>[]);
    final subCatKeys = catPois.map((p) => p.subCategory).toSet().toList();
    subCatKeys.sort((a, b) {
      final idxA = definedOrder.indexOf(a);
      final idxB = definedOrder.indexOf(b);
      if (idxA != -1 && idxB != -1) return idxA.compareTo(idxB);
      if (idxA != -1) return -1;
      if (idxB != -1) return 1;
      return a.compareTo(b);
    });

    final List<SubcategoryCompletionStats> subStatsList = [];
    for (final subCat in subCatKeys) {
      final subPois = catPois.where((p) => p.subCategory == subCat).toList();
      final subTotal = subPois.length;
      final subCollected =
          subPois.where((p) => collectedIds.contains(p.id)).length;
      final isSubCollectable = subPois.any((p) => p.isCollectable);

      subStatsList.add(
        SubcategoryCompletionStats(
          subCategory: subCat,
          displayName: getSubcategoryDisplayName(subCat, manifest: manifest),
          totalCount: subTotal,
          collectedCount: subCollected,
          isCollectable: isSubCollectable,
        ),
      );
    }

    // Category-level aggregate counts
    final catCollectables = catPois.where((p) => p.isCollectable).toList();
    final int catTotal;
    final int catCollected;

    if (catCollectables.isNotEmpty) {
      catTotal = catCollectables.length;
      catCollected =
          catCollectables.where((p) => collectedIds.contains(p.id)).length;
    } else {
      catTotal = catPois.length;
      catCollected = catPois.where((p) => collectedIds.contains(p.id)).length;
    }

    categoryStatsList.add(
      CategoryCompletionStats(
        category: category,
        displayName: getCategoryDisplayName(category, manifest: manifest),
        totalCount: catTotal,
        collectedCount: catCollected,
        subcategoryStats: subStatsList,
      ),
    );
  }

  return MapCompletionSummary(
    totalCount: totalCollectable,
    collectedCount: collectedTotal,
    categoryStats: categoryStatsList,
  );
});
