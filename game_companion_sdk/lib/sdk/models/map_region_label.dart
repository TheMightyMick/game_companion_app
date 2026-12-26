enum MapLabelTier {
  region,
  district,
}

class MapRegionLabel {
  final String id;
  final String name;
  final MapLabelTier tier;
  final double gameX;
  final double gameY;
  final double minZoom;
  final double maxZoom;

  const MapRegionLabel({
    required this.id,
    required this.name,
    required this.tier,
    required this.gameX,
    required this.gameY,
    required this.minZoom,
    required this.maxZoom,
  });

  factory MapRegionLabel.fromJson(Map<String, dynamic> json) {
    final rawTier = (json['tier'] as String?)?.trim().toLowerCase() ?? 'region';
    final tier = rawTier == 'district'
        ? MapLabelTier.district
        : MapLabelTier.region;
    final defaultMin = tier == MapLabelTier.district ? 4.5 : 0.0;
    final defaultMax = tier == MapLabelTier.district ? 7.0 : 3.5;

    return MapRegionLabel(
      id: (json['id'] as String?)?.trim() ?? '',
      name: (json['name'] as String?)?.trim() ?? '',
      tier: tier,
      gameX: (json['gameX'] as num?)?.toDouble() ?? 0.0,
      gameY: (json['gameY'] as num?)?.toDouble() ?? 0.0,
      minZoom: (json['minZoom'] as num?)?.toDouble() ?? defaultMin,
      maxZoom: (json['maxZoom'] as num?)?.toDouble() ?? defaultMax,
    );
  }

  /// Returns true when this label should be rendered at [zoom].
  bool isVisibleAtZoom(double zoom) {
    const epsilon = 1e-6;
    return zoom >= minZoom - epsilon && zoom <= maxZoom + epsilon;
  }
}

/// Filters [labels] to only those visible at [zoom].
List<MapRegionLabel> visibleLabelsForZoom(
  Iterable<MapRegionLabel> labels,
  double zoom,
) {
  return labels.where((label) => label.isVisibleAtZoom(zoom)).toList();
}
