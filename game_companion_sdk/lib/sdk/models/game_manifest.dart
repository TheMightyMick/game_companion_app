enum GameStatus { active, comingSoon }

/// Rendering engine used by [GameMapConfig].
enum MapEngine {
  /// Classic raster tile engine backed by `flutter_map` (default, used by GTA V).
  flutterMap,

  /// GPU-accelerated vector & 3D extrusion engine backed by `maplibre`.
  mapLibre,
}

class MapCalibration {
  final double mapSize;
  final double? mapHeight;
  final double leftX;
  final double topY;
  final double worldWidth;
  final double worldHeight;
  final double initialZoom;
  final double minZoom;
  final double maxZoom;
  final int minNativeZoom;
  final int maxNativeZoom;
  final double panMarginFactor;

  const MapCalibration({
    required this.mapSize,
    this.mapHeight,
    required this.leftX,
    required this.topY,
    required this.worldWidth,
    required this.worldHeight,
    this.initialZoom = 2.5,
    this.minZoom = 1.0,
    this.maxZoom = 6.0,
    this.minNativeZoom = 0,
    this.maxNativeZoom = 5,
    this.panMarginFactor = 0.4,
  });

  double get effectiveMapWidth => mapSize;
  double get effectiveMapHeight => mapHeight ?? mapSize;

  double get gameUnitsPerMapUnitX => worldWidth / effectiveMapWidth;
  double get gameUnitsPerMapUnitY => worldHeight / effectiveMapHeight;

  double clampZoom(double zoom) => zoom.clamp(minZoom, maxZoom).toDouble();
}

class MapLayerConfig {
  final String id;
  final String displayName;
  final String urlTemplate;
  final String backgroundColorHex;
  final String iconKey;

  const MapLayerConfig({
    required this.id,
    required this.displayName,
    required this.urlTemplate,
    required this.backgroundColorHex,
    required this.iconKey,
  });
}

class GameMapConfig {
  final MapEngine engine;
  final MapCalibration calibration;
  final String fallbackAsset;
  final String? baseMapAsset;
  final double? baseMapLeftX;
  final double? baseMapTopY;
  final double? baseMapRightX;
  final double? baseMapBottomY;
  final double? initialCenterX;
  final double? initialCenterY;
  final String? attribution;
  final String? vectorAttribution;
  final List<String> additionalAttributions;
  final String? labelsDataFile;
  final String? vectorBaseAsset;
  final String? vectorBuildingsAsset;
  final String? vectorLabelsAsset;
  final String? vectorPackBaseUrl;
  final String? hybridRasterBaseUrl;
  final int hybridRasterMinZoom;
  final int hybridRasterMaxZoom;
  final double? vectorBoundsMinX;
  final double? vectorBoundsMaxX;
  final double? vectorBoundsMinY;
  final double? vectorBoundsMaxY;
  final double? vectorInitialCenterX;
  final double? vectorInitialCenterY;
  final double? vectorInitialZoom;
  final double? vectorMinZoom;
  final double? vectorMaxZoom;
  final List<MapLayerConfig> layers;
  final String defaultLayerId;

  const GameMapConfig({
    this.engine = MapEngine.flutterMap,
    required this.calibration,
    this.fallbackAsset = 'assets/maps/fallback_tile.png',
    this.baseMapAsset,
    this.baseMapLeftX,
    this.baseMapTopY,
    this.baseMapRightX,
    this.baseMapBottomY,
    this.initialCenterX,
    this.initialCenterY,
    this.attribution,
    this.vectorAttribution,
    this.additionalAttributions = const [],
    this.labelsDataFile,
    this.vectorBaseAsset,
    this.vectorBuildingsAsset,
    this.vectorLabelsAsset,
    this.vectorPackBaseUrl,
    this.hybridRasterBaseUrl,
    this.hybridRasterMinZoom = 9,
    this.hybridRasterMaxZoom = 17,
    this.vectorBoundsMinX,
    this.vectorBoundsMaxX,
    this.vectorBoundsMinY,
    this.vectorBoundsMaxY,
    this.vectorInitialCenterX,
    this.vectorInitialCenterY,
    this.vectorInitialZoom,
    this.vectorMinZoom,
    this.vectorMaxZoom,
    this.layers = const [],
    this.defaultLayerId = 'road',
  });

  bool get hasBaseMapBounds =>
      baseMapLeftX != null &&
      baseMapTopY != null &&
      baseMapRightX != null &&
      baseMapBottomY != null;

  bool get hasVectorBounds =>
      vectorBoundsMinX != null &&
      vectorBoundsMaxX != null &&
      vectorBoundsMinY != null &&
      vectorBoundsMaxY != null;

  bool get hasInitialCenter =>
      initialCenterX != null && initialCenterY != null;

  bool get hasVectorInitialCenter =>
      vectorInitialCenterX != null && vectorInitialCenterY != null;

  /// Resolves the active hybrid raster tile base URL, honoring an optional
  /// `--dart-define=GTA6_TILES_BASE_URL=...` runtime override.
  ///
  /// Passing `none` or `off` disables remote raster tiles cleanly and falls
  /// back to the bundled Option A offline vector map.
  String? resolveHybridRasterBaseUrl({String envOverride = ''}) {
    final trimmedEnv = envOverride.trim();
    if (trimmedEnv.isNotEmpty) {
      final lower = trimmedEnv.toLowerCase();
      if (lower == 'none' || lower == 'off') return null;
      return trimmedEnv.endsWith('/')
          ? trimmedEnv.substring(0, trimmedEnv.length - 1)
          : trimmedEnv;
    }
    final configured = hybridRasterBaseUrl?.trim();
    if (configured == null || configured.isEmpty) return null;
    return configured.endsWith('/')
        ? configured.substring(0, configured.length - 1)
        : configured;
  }

  MapLayerConfig? layerById(String id) {
    for (final layer in layers) {
      if (layer.id == id) return layer;
    }
    return null;
  }

  MapLayerConfig? get defaultLayer =>
      layerById(defaultLayerId) ?? (layers.isNotEmpty ? layers.first : null);
}

class PoiSubcategoryConfig {
  final String id;
  final String label;
  final String filterLabel;
  final String iconKey;
  final String colorHex;
  final bool isCollectable;
  final bool enabledByDefault;

  const PoiSubcategoryConfig({
    required this.id,
    required this.label,
    String? filterLabel,
    required this.iconKey,
    required this.colorHex,
    this.isCollectable = false,
    this.enabledByDefault = false,
  }) : filterLabel = filterLabel ?? label;
}

class PoiCategoryConfig {
  final String id;
  final String label;
  final String iconKey;
  final String colorHex;
  final List<PoiSubcategoryConfig> subcategories;

  const PoiCategoryConfig({
    required this.id,
    required this.label,
    required this.iconKey,
    required this.colorHex,
    this.subcategories = const [],
  });
}

class WikiSubcategoryConfig {
  final String id;
  final String label;
  final String subType;
  final String iconKey;
  final String accentColorHex;

  const WikiSubcategoryConfig({
    required this.id,
    String? label,
    String? subType,
    required this.iconKey,
    required this.accentColorHex,
  })  : label = label ?? id,
        subType = subType ?? label ?? id;
}

class WikiCategoryConfig {
  final String id;
  final String label;
  final String iconKey;
  final String accentColorHex;
  final List<WikiSubcategoryConfig> subcategories;

  const WikiCategoryConfig({
    required this.id,
    String? label,
    required this.iconKey,
    required this.accentColorHex,
    this.subcategories = const [],
  }) : label = label ?? id;
}

class GuideCategoryConfig {
  final String id;
  final String label;
  final String iconKey;
  final String colorHex;

  const GuideCategoryConfig({
    required this.id,
    String? label,
    required this.iconKey,
    required this.colorHex,
  }) : label = label ?? id;
}

class GameManifest {
  final String id;
  final String title;
  final int releaseYear;
  final GameStatus status;
  final String regionName;
  final GameMapConfig? mapConfig;
  final List<PoiCategoryConfig> poiCategories;
  final List<WikiCategoryConfig> wikiCategories;
  final List<GuideCategoryConfig> guideCategories;
  final List<String> wikiDataFiles;
  final String? poisDataFile;
  final String? guidesDataFile;

  const GameManifest({
    required this.id,
    required this.title,
    required this.releaseYear,
    required this.status,
    this.regionName = '',
    this.mapConfig,
    this.poiCategories = const [],
    this.wikiCategories = const [],
    this.guideCategories = const [],
    this.wikiDataFiles = const ['vehicles', 'weapons'],
    this.poisDataFile,
    this.guidesDataFile,
  });

  String _resolveAssetPath(String? raw, String defaultSuffix) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'assets/data/${id}_$defaultSuffix.json';
    }
    if (trimmed.startsWith('assets/')) {
      return trimmed;
    }
    if (trimmed.endsWith('.json')) {
      return 'assets/data/$trimmed';
    }
    return 'assets/data/${id}_$trimmed.json';
  }

  String get resolvedPoisDataFile => _resolveAssetPath(poisDataFile, 'map_pois');

  String get resolvedGuidesDataFile =>
      _resolveAssetPath(guidesDataFile, 'guides');

  List<String> get resolvedWikiDataPaths => wikiDataFiles
      .map((f) => _resolveAssetPath(f, f))
      .toList(growable: false);

  PoiCategoryConfig? findPoiCategory(String categoryId) {
    for (final category in poiCategories) {
      if (category.id == categoryId) return category;
    }
    return null;
  }

  PoiSubcategoryConfig? findPoiSubcategory(String subCategoryId) {
    for (final category in poiCategories) {
      for (final sub in category.subcategories) {
        if (sub.id == subCategoryId) return sub;
      }
    }
    return null;
  }

  WikiCategoryConfig? findWikiCategory(String category) {
    final lower = category.trim().toLowerCase();
    for (final cat in wikiCategories) {
      if (cat.id.toLowerCase() == lower || cat.label.toLowerCase() == lower) {
        return cat;
      }
    }
    return null;
  }

  WikiSubcategoryConfig? findWikiSubcategory(String subCategoryOrType) {
    final lower = subCategoryOrType.trim().toLowerCase();
    for (final cat in wikiCategories) {
      for (final sub in cat.subcategories) {
        if (sub.id.toLowerCase() == lower ||
            sub.label.toLowerCase() == lower ||
            sub.subType.toLowerCase() == lower) {
          return sub;
        }
      }
    }
    return null;
  }

  GuideCategoryConfig? findGuideCategory(String category) {
    final lower = category.trim().toLowerCase();
    for (final cat in guideCategories) {
      if (cat.id.toLowerCase() == lower || cat.label.toLowerCase() == lower) {
        return cat;
      }
    }
    return null;
  }

  Set<String> get defaultEnabledPoiSubcategories => {
        for (final cat in poiCategories)
          for (final sub in cat.subcategories)
            if (sub.enabledByDefault) sub.id,
      };

  Set<String> get allPoiSubcategories => {
        for (final cat in poiCategories)
          for (final sub in cat.subcategories) sub.id,
      };
}
