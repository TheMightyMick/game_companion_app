import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../game_coordinate_projection.dart';
import 'gta6_map_style.dart';
import 'vector_map_viewport.dart';

/// Deterministic sprite key generator shared between MapLibre GeoJSON feature
/// properties and [Gta6PoiSpriteGenerator].
abstract final class Gta6PoiSpriteKeys {
  static String normalizeToken(String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return cleaned.isEmpty ? 'default' : cleaned;
  }

  static String normalizeColorHex(String hex) {
    final cleaned = hex.trim().toUpperCase().replaceAll('#', '').replaceAll('0X', '');
    if (cleaned.length == 6) return 'FF$cleaned';
    if (cleaned.length == 8) return cleaned;
    return 'FF448AFF';
  }

  /// Canonical sprite ID for a game POI covering all 4 visual states +
  /// personal-note indicator parity on both unselected and selected markers.
  static String poiSpriteId(
    String subCategory, {
    required bool isCollected,
    required bool isSelected,
    required bool hasNote,
  }) {
    final sub = normalizeToken(subCategory);
    final state = isSelected
        ? (isCollected ? 'selected_found' : 'selected')
        : (isCollected ? 'found' : 'default');
    final noteSuffix = hasNote ? '_noted' : '';
    return 'poi_${sub}_$state$noteSuffix';
  }

  /// Canonical sprite ID for a user-created custom pin (`iconKey` + `colorHex`).
  static String customPinSpriteId(String iconKey, String colorHex) {
    return 'pin_${normalizeToken(iconKey)}_${normalizeColorHex(colorHex)}';
  }
}

/// Pure-Dart RFC 7946 GeoJSON serializer for MapLibre's three interactive
/// overlay sources (clustered POIs, selected highlight POI, and unclustered
/// custom user pins).
abstract final class Gta6PoiGeoJsonBuilder {
  /// Builds the clustered POI GeoJSON source payload.
  ///
  /// Any featured (selected/highlighted/shaking) POI is excluded from this
  /// source and placed into [buildSelectedPoiGeoJson] instead so it can never
  /// be swallowed into a cluster or hidden behind neighboring symbols.
  static String buildClusteredPoisGeoJson({
    required List<VectorMapPoiData> pois,
    required GameCoordinateProjection projection,
    String? excludedFeaturedId,
  }) {
    final features = <Map<String, Object?>>[];
    for (final poi in pois) {
      if (excludedFeaturedId != null && poi.id == excludedFeaturedId) {
        continue;
      }
      final geo = projection.gameToGeographic(poi.gameX, poi.gameY);
      final iconId = Gta6PoiSpriteKeys.poiSpriteId(
        poi.subCategory,
        isCollected: poi.isCollected,
        isSelected: false,
        hasNote: poi.hasPersonalNote,
      );
      features.add(<String, Object?>{
        'type': 'Feature',
        'id': poi.id,
        'geometry': <String, Object?>{
          'type': 'Point',
          'coordinates': <double>[
            _roundCoord(geo.lon),
            _roundCoord(geo.lat),
          ],
        },
        'properties': <String, Object?>{
          'id': poi.id,
          'name': poi.name,
          'category': poi.category,
          'subCategory': poi.subCategory,
          'iconId': iconId,
          'collected': poi.isCollected,
          'hasNote': poi.hasPersonalNote,
          // Uncollected POIs sort slightly above collected ones when dense.
          'sortKey': poi.isCollected ? 1 : 2,
        },
      });
    }
    return jsonEncode(<String, Object?>{
      'type': 'FeatureCollection',
      'features': features,
    });
  }

  /// Builds the dedicated 0-or-1-feature GeoJSON payload for the active
  /// selected / highlighted / targeted POI rendered strictly topmost.
  static String buildSelectedPoiGeoJson({
    required VectorMapPoiData? featuredPoi,
    required GameCoordinateProjection projection,
  }) {
    if (featuredPoi == null) {
      return '{"type":"FeatureCollection","features":[]}';
    }
    final geo = projection.gameToGeographic(
      featuredPoi.gameX,
      featuredPoi.gameY,
    );
    final iconId = Gta6PoiSpriteKeys.poiSpriteId(
      featuredPoi.subCategory,
      isCollected: featuredPoi.isCollected,
      isSelected: true,
      hasNote: featuredPoi.hasPersonalNote,
    );
    return jsonEncode(<String, Object?>{
      'type': 'FeatureCollection',
      'features': <Map<String, Object?>>[
        <String, Object?>{
          'type': 'Feature',
          'id': featuredPoi.id,
          'geometry': <String, Object?>{
            'type': 'Point',
            'coordinates': <double>[
              _roundCoord(geo.lon),
              _roundCoord(geo.lat),
            ],
          },
          'properties': <String, Object?>{
            'id': featuredPoi.id,
            'name': featuredPoi.name,
            'category': featuredPoi.category,
            'subCategory': featuredPoi.subCategory,
            'iconId': iconId,
            'accentColor': Gta6MapPalette.hex(featuredPoi.color),
            'collected': featuredPoi.isCollected,
            'hasNote': featuredPoi.hasPersonalNote,
          },
        },
      ],
    });
  }

  /// Builds the unclustered custom user pins GeoJSON source payload.
  static String buildCustomPinsGeoJson({
    required List<VectorMapCustomPinData> pins,
    required GameCoordinateProjection projection,
  }) {
    if (pins.isEmpty) {
      return '{"type":"FeatureCollection","features":[]}';
    }
    final features = <Map<String, Object?>>[];
    for (final pin in pins) {
      final geo = projection.gameToGeographic(pin.gameX, pin.gameY);
      final iconId = Gta6PoiSpriteKeys.customPinSpriteId(
        pin.iconKey,
        pin.colorHex,
      );
      features.add(<String, Object?>{
        'type': 'Feature',
        'id': pin.id,
        'geometry': <String, Object?>{
          'type': 'Point',
          'coordinates': <double>[
            _roundCoord(geo.lon),
            _roundCoord(geo.lat),
          ],
        },
        'properties': <String, Object?>{
          'id': pin.id,
          'title': pin.title,
          'iconId': iconId,
        },
      });
    }
    return jsonEncode(<String, Object?>{
      'type': 'FeatureCollection',
      'features': features,
    });
  }

  /// Picks the single featured POI (selected > highlighted > shaking) to
  /// elevate onto the unclustered topmost highlight layer.
  static VectorMapPoiData? resolveFeaturedPoi(List<VectorMapPoiData> pois) {
    VectorMapPoiData? highlighted;
    VectorMapPoiData? shaking;
    for (final poi in pois) {
      if (poi.isSelected) return poi;
      if (poi.isHighlighted) highlighted ??= poi;
      if (poi.isShaking) shaking ??= poi;
    }
    return highlighted ?? shaking;
  }

  static double _roundCoord(double value) =>
      (value * 1e7).roundToDouble() / 1e7;
}

/// Interactive hit-test candidate returned by MapLibre's 44dp query box.
@immutable
class PoiHitCandidate {
  final String layerId;
  final Map<String, Object?> properties;

  /// Euclidean distance in logical pixels from the tap center to the feature.
  final double screenDistancePx;

  /// Optional screen position in logical pixels for pairwise overlap detection.
  final double? screenX;
  final double? screenY;

  /// Optional projected coordinates of the feature (for cluster fly-to).
  final double? lon;
  final double? lat;

  const PoiHitCandidate({
    required this.layerId,
    required this.properties,
    required this.screenDistancePx,
    this.screenX,
    this.screenY,
    this.lon,
    this.lat,
  });
}

/// Resolved tap intent produced by [Gta6PoiHitResolver].
sealed class PoiTapResolution {
  const PoiTapResolution();
}

final class PoiTapSelected extends PoiTapResolution {
  final String poiId;
  const PoiTapSelected(this.poiId);
}

final class PoiTapCustomPin extends PoiTapResolution {
  final String pinId;
  const PoiTapCustomPin(this.pinId);
}

final class PoiTapIndividual extends PoiTapResolution {
  final String poiId;
  const PoiTapIndividual(this.poiId);
}

/// Returned when 2+ unclustered POIs are physically stacked on top of each
/// other on screen (e.g. co-located POIs above `clusterMaxZoom`) so the UI can
/// present a compact picker sheet instead of trapping leaves #2+ underneath.
final class PoiTapStacked extends PoiTapResolution {
  final List<String> poiIds;
  const PoiTapStacked(this.poiIds);
}

final class PoiTapCluster extends PoiTapResolution {
  final int clusterId;
  final int pointCount;
  final double? lon;
  final double? lat;

  const PoiTapCluster({
    required this.clusterId,
    required this.pointCount,
    this.lon,
    this.lat,
  });
}

final class PoiTapEmpty extends PoiTapResolution {
  const PoiTapEmpty();
}

/// Deterministic priority resolver for mobile 44dp bounding-box tap queries:
///   1. Selected POI (`gta6_poi_selected_symbol`)
///   2. Custom User Pin (`gta6_custom_pins_symbol`)
///   3. Individual Unclustered POI(s) (`gta6_poi_unclustered_symbol`)
///      - If 2+ distinct POIs are physically stacked within [kStackedOverlapDp]
///        of the nearest hit, returns [PoiTapStacked] so no leaf is trapped.
///   4. Cluster Bubble (`gta6_poi_clusters_circle` / `gta6_poi_clusters_count`)
///   5. Empty Map Tap
///
/// Ties within the same tier break strictly by minimum screen-pixel distance.
abstract final class Gta6PoiHitResolver {
  /// Standard Material/iOS minimum touch target size in logical pixels (dp).
  static const double kMobileTouchTargetDp = 44.0;

  /// Pairwise logical-pixel center distance under which two unclustered POIs
  /// are considered physically stacked/overlapping on screen.
  static const double kStackedOverlapDp = 10.0;

  static const List<String> interactiveLayerIds = <String>[
    Gta6StyleIds.poiSelectedSymbol,
    Gta6StyleIds.customPinsSymbol,
    Gta6StyleIds.poiUnclusteredSymbol,
    Gta6StyleIds.poiClustersCount,
    Gta6StyleIds.poiClustersCircle,
  ];

  static int _tierForLayer(String layerId) {
    switch (layerId) {
      case Gta6StyleIds.poiSelectedSymbol:
        return 0;
      case Gta6StyleIds.customPinsSymbol:
        return 1;
      case Gta6StyleIds.poiUnclusteredSymbol:
        return 2;
      case Gta6StyleIds.poiClustersCount:
      case Gta6StyleIds.poiClustersCircle:
        return 3;
      default:
        return 99;
    }
  }

  static PoiTapResolution resolve(List<PoiHitCandidate> candidates) {
    if (candidates.isEmpty) return const PoiTapEmpty();

    final sorted = List<PoiHitCandidate>.from(candidates)
      ..sort((a, b) {
        final tierCmp = _tierForLayer(a.layerId).compareTo(_tierForLayer(b.layerId));
        if (tierCmp != 0) return tierCmp;
        return a.screenDistancePx.compareTo(b.screenDistancePx);
      });

    for (final hit in sorted) {
      final tier = _tierForLayer(hit.layerId);
      if (tier == 0) {
        final id = hit.properties['id']?.toString();
        if (id != null && id.isNotEmpty) return PoiTapSelected(id);
      } else if (tier == 1) {
        final id = hit.properties['id']?.toString();
        if (id != null && id.isNotEmpty) return PoiTapCustomPin(id);
      } else if (tier == 2) {
        final id = hit.properties['id']?.toString();
        if (id == null || id.isEmpty) continue;
        // Detect co-located / physically stacked unclustered POIs within
        // kStackedOverlapDp of the winning hit so leaves #2+ are never trapped.
        final stackedIds = <String>[id];
        final seen = <String>{id};
        for (final other in sorted) {
          if (_tierForLayer(other.layerId) != 2) continue;
          final otherId = other.properties['id']?.toString();
          if (otherId == null || otherId.isEmpty || !seen.add(otherId)) {
            continue;
          }
          final bool isStacked;
          if (hit.screenX != null &&
              hit.screenY != null &&
              other.screenX != null &&
              other.screenY != null) {
            final dx = hit.screenX! - other.screenX!;
            final dy = hit.screenY! - other.screenY!;
            isStacked = math.sqrt(dx * dx + dy * dy) <= kStackedOverlapDp;
          } else {
            isStacked = (other.screenDistancePx - hit.screenDistancePx).abs() <=
                    1.0 &&
                hit.screenDistancePx <= kStackedOverlapDp;
          }
          if (isStacked) {
            stackedIds.add(otherId);
          }
        }
        if (stackedIds.length >= 2) {
          return PoiTapStacked(stackedIds);
        }
        return PoiTapIndividual(id);
      } else if (tier == 3) {
        final rawClusterId = hit.properties['cluster_id'];
        final clusterId = rawClusterId is num
            ? rawClusterId.toInt()
            : int.tryParse(rawClusterId?.toString() ?? '');
        if (clusterId != null) {
          final rawCount = hit.properties['point_count'];
          final count = rawCount is num
              ? rawCount.toInt()
              : int.tryParse(rawCount?.toString() ?? '') ?? 2;
          return PoiTapCluster(
            clusterId: clusterId,
            pointCount: count,
            lon: hit.lon,
            lat: hit.lat,
          );
        }
      }
    }
    return const PoiTapEmpty();
  }
}

/// Deterministic cluster-expansion zoom math guaranteeing single-tap break
/// without dead-ending on stacked coordinates at `maxZoom`.
abstract final class Gta6ClusterZoomMath {
  /// Returns the target zoom when expanding a tapped cluster:
  /// `clamp(max(currentZoom + 1.0, (reportedExpansionZoom ?? currentZoom + 2.0) + 0.5), minZoom, maxZoom)`.
  static double computeExpansionZoom({
    required double currentZoom,
    required double? reportedExpansionZoom,
    required double minZoom,
    required double maxZoom,
  }) {
    final baseExpansion = (reportedExpansionZoom != null &&
            reportedExpansionZoom.isFinite)
        ? reportedExpansionZoom + 0.5
        : currentZoom + 2.0;
    final desired = math.max(currentZoom + 1.0, baseExpansion);
    return desired.clamp(minZoom, maxZoom).toDouble();
  }

  /// Returns `true` when zooming further cannot break the cluster apart
  /// (either already at `maxZoom` or stacked coordinates whose expansion zoom
  /// exceeds `maxZoom` while we're near `maxZoom`).
  static bool shouldInspectStackedLeaves({
    required double currentZoom,
    required double? reportedExpansionZoom,
    required double maxZoom,
  }) {
    if (currentZoom >= maxZoom - 0.15) return true;
    if (reportedExpansionZoom != null &&
        reportedExpansionZoom.isFinite &&
        reportedExpansionZoom > maxZoom &&
        currentZoom >= maxZoom - 1.0) {
      return true;
    }
    return false;
  }
}
