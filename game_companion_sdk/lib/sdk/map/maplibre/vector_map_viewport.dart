import 'package:flutter/widgets.dart';
import '../../models/game_manifest.dart';
import '../game_coordinate_projection.dart';
import 'gta6_map_style.dart';

/// Immutable camera snapshot in native game-coordinate space.
@immutable
class VectorMapCameraState {
  final double gameX;
  final double gameY;
  final double zoom;
  final double pitch;
  final double bearing;
  final bool is3d;
  final Gta6MapTheme theme;

  const VectorMapCameraState({
    required this.gameX,
    required this.gameY,
    required this.zoom,
    this.pitch = 0.0,
    this.bearing = 0.0,
    this.is3d = false,
    this.theme = Gta6MapTheme.day,
  });

  VectorMapCameraState copyWith({
    double? gameX,
    double? gameY,
    double? zoom,
    double? pitch,
    double? bearing,
    bool? is3d,
    Gta6MapTheme? theme,
  }) {
    return VectorMapCameraState(
      gameX: gameX ?? this.gameX,
      gameY: gameY ?? this.gameY,
      zoom: zoom ?? this.zoom,
      pitch: pitch ?? this.pitch,
      bearing: bearing ?? this.bearing,
      is3d: is3d ?? this.is3d,
      theme: theme ?? this.theme,
    );
  }
}

/// Engine-agnostic marker descriptor placed at native `(gameX, gameY)` coords.
@immutable
class VectorMapMarkerItem {
  final String id;
  final double gameX;
  final double gameY;
  final double size;
  final Widget child;

  const VectorMapMarkerItem({
    required this.id,
    required this.gameX,
    required this.gameY,
    required this.size,
    required this.child,
  });
}

/// Imperative viewport contract isolating MapLibre GPU calls from [MapTab]
/// so widget tests can exercise camera, Day/Night, 2D/3D, zoom, recenter, and
/// tap flows headlessly without a native WebGL/OpenGL context.
abstract interface class VectorMapViewportController {
  VectorMapCameraState get currentCamera;

  Future<void> animateToGameCoords({
    required double gameX,
    required double gameY,
    double? zoom,
    double? pitch,
    double? bearing,
    Duration duration = const Duration(milliseconds: 420),
  });

  Future<void> zoomBy(double delta);

  Future<void> set3dMode(bool enabled);

  Future<void> setTheme(Gta6MapTheme theme);

  Future<void> recenter({required bool is3d});

  /// Smoothly rotates bearing back to 0° (true north-up) while preserving the
  /// user's current center, zoom, and 3D pitch.
  Future<void> resetNorth();
}

/// Immutable render request passed to [vectorMapSurfaceBuilderProvider].
@immutable
class VectorMapSurfaceRequest {
  final String gameId;
  final GameMapConfig mapConfig;
  final GameCoordinateProjection projection;
  final Gta6MapTheme theme;
  final bool is3d;
  final List<VectorMapMarkerItem> markers;
  final ValueChanged<VectorMapViewportController>? onControllerReady;
  final ValueChanged<VectorMapCameraState>? onCameraChanged;
  final void Function(double gameX, double gameY)? onTapGameCoords;

  const VectorMapSurfaceRequest({
    required this.gameId,
    required this.mapConfig,
    required this.projection,
    required this.theme,
    required this.is3d,
    required this.markers,
    this.onControllerReady,
    this.onCameraChanged,
    this.onTapGameCoords,
  });

  double get initialCenterX =>
      mapConfig.vectorInitialCenterX ?? mapConfig.initialCenterX ?? 2560.0;

  double get initialCenterY =>
      mapConfig.vectorInitialCenterY ?? mapConfig.initialCenterY ?? -1720.0;

  double get initialZoom => mapConfig.vectorInitialZoom ?? 14.0;

  double get minZoom => mapConfig.vectorMinZoom ?? 9.5;

  double get maxZoom => mapConfig.vectorMaxZoom ?? 18.0;

  double clampZoom(double zoom) => zoom.clamp(minZoom, maxZoom).toDouble();
}
