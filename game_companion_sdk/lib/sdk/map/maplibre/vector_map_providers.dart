import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/game_manifest.dart';
import '../../registry/game_registry.dart';
import 'headless_vector_map_surface.dart';
import 'maplibre_game_map.dart';
import 'vector_map_viewport.dart';

typedef VectorMapSurfaceBuilder = Widget Function(
  BuildContext context,
  VectorMapSurfaceRequest request,
);

/// Returns true when running inside a headless `flutter_test` binding where
/// native WebGL/OpenGL MapLibre platform views are unavailable.
bool _isHeadlessTestEnvironment() {
  if (kIsWeb) return false;
  return WidgetsBinding.instance.runtimeType.toString().contains('Test');
}

/// Optional override for the active game's [MapEngine].
///
/// Defaults to `null`, meaning [GameMapConfig.engine] is used (`flutterMap`
/// for `gtav`, `mapLibre` for `gta6`). Tests can override this to
/// [MapEngine.flutterMap] to verify the untouched fallback raster engine.
final mapEngineOverrideProvider = StateProvider<MapEngine?>((ref) => null);

/// Resolved [MapEngine] for the active game manifest.
final effectiveMapEngineProvider = Provider<MapEngine>((ref) {
  final override = ref.watch(mapEngineOverrideProvider);
  if (override != null) return override;
  final manifest = ref.watch(activeGameManifestProvider);
  return manifest?.mapConfig?.engine ?? MapEngine.flutterMap;
});

/// Whether 3D extruded building mode is enabled for the active MapLibre map.
/// Resets cleanly to 2D (`false`) when switching games.
final map3dModeProvider = StateProvider<bool>((ref) {
  ref.watch(currentGameIdProvider);
  return false;
});

/// Injectable builder producing the GPU vector map widget.
///
/// Production uses [MapLibreGameMap]; headless `flutter_test` environments
/// automatically fall back to [HeadlessVectorMapSurface], and individual tests
/// can also override this provider with a custom spy surface.
final vectorMapSurfaceBuilderProvider = Provider<VectorMapSurfaceBuilder>((ref) {
  return (context, request) {
    if (_isHeadlessTestEnvironment()) {
      return HeadlessVectorMapSurface(
        key: ValueKey<String>('maplibre_game_map_${request.gameId}'),
        request: request,
      );
    }
    return MapLibreGameMap(
      key: ValueKey<String>('maplibre_game_map_${request.gameId}'),
      request: request,
    );
  };
});
