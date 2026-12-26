import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/map_region_label.dart';
import '../registry/game_registry.dart';

/// Loads optional zoom-dependent region/district labels for the active game.
/// Returns an empty list when the active game manifest does not declare
/// [GameMapConfig.labelsDataFile] (e.g. GTA V).
final mapRegionLabelsProvider =
    FutureProvider<List<MapRegionLabel>>((ref) async {
  final manifest = ref.watch(activeGameManifestProvider);
  final labelsAsset = manifest?.mapConfig?.labelsDataFile;
  if (labelsAsset == null || labelsAsset.trim().isEmpty) {
    return const [];
  }

  try {
    final jsonString = await rootBundle.loadString(labelsAsset);
    final decoded = json.decode(jsonString);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(MapRegionLabel.fromJson)
        .where((label) => label.id.isNotEmpty && label.name.isNotEmpty)
        .toList(growable: false);
  } catch (_) {
    return const [];
  }
});
