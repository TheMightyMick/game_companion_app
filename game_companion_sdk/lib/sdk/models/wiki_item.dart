class WikiItem {
  final String id;
  final String title;
  final String category;
  final String? subCategory;
  final Map<String, dynamic> stats;
  final String description;
  final String thumbnailUrl;
  final List<String> acquisitionTips;
  final List<String> spawnLocations;
  final String? relatedPoiId;
  final List<String> locationPoiIds;
  final int? price;
  final String? currency;
  final String? region;
  final Map<String, dynamic> metadata;

  const WikiItem({
    required this.id,
    required this.title,
    required this.category,
    this.subCategory,
    this.stats = const {},
    required this.description,
    required this.thumbnailUrl,
    this.acquisitionTips = const [],
    this.spawnLocations = const [],
    this.relatedPoiId,
    this.locationPoiIds = const [],
    this.price,
    this.currency,
    this.region,
    this.metadata = const {},
  });

  /// Returns an ordered, deduplicated list of non-empty POI IDs combining
  /// [relatedPoiId] and [locationPoiIds].
  List<String> get effectivePoiIds {
    final seen = <String>{};
    final result = <String>[];

    void addIfValid(String? raw) {
      if (raw == null) return;
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      if (seen.add(trimmed)) {
        result.add(trimmed);
      }
    }

    addIfValid(relatedPoiId);
    for (final poiId in locationPoiIds) {
      addIfValid(poiId);
    }
    return List.unmodifiable(result);
  }

  factory WikiItem.fromJson(Map<String, dynamic> json) {
    return WikiItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Unknown',
      category: json['category'] as String? ?? 'Uncategorized',
      subCategory: json['subCategory'] as String?,
      stats: (json['stats'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), v)) ??
          const {},
      description: json['description'] as String? ?? '',
      thumbnailUrl: json['thumbnailUrl'] as String? ?? '',
      acquisitionTips: (json['acquisitionTips'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
      spawnLocations: (json['spawnLocations'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
      relatedPoiId: json['relatedPoiId'] as String?,
      locationPoiIds: (json['locationPoiIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
      price: (json['price'] as num?)?.toInt(),
      currency: json['currency'] as String?,
      region: json['region'] as String?,
      metadata: (json['metadata'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), v)) ??
          const {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'category': category,
      'subCategory': subCategory,
      'stats': stats,
      'description': description,
      'thumbnailUrl': thumbnailUrl,
      'acquisitionTips': acquisitionTips,
      'spawnLocations': spawnLocations,
      'relatedPoiId': relatedPoiId,
      'locationPoiIds': locationPoiIds,
      'price': price,
      'currency': currency,
      'region': region,
      'metadata': metadata,
    };
  }
}
