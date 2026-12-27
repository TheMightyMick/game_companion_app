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

/// Lightweight, immutable GPU POI descriptor passed to MapLibre's native
/// GeoJSON source & symbol layers (zero Flutter widget overhead per POI).
@immutable
class VectorMapPoiData {
  final String id;
  final String name;
  final String category;
  final String subCategory;
  final double gameX;
  final double gameY;
  final Color color;
  final IconData icon;
  final bool isCollected;
  final bool isSelected;
  final bool isHighlighted;
  final bool isShaking;
  final bool hasPersonalNote;

  const VectorMapPoiData({
    required this.id,
    required this.name,
    required this.category,
    required this.subCategory,
    required this.gameX,
    required this.gameY,
    required this.color,
    required this.icon,
    this.isCollected = false,
    this.isSelected = false,
    this.isHighlighted = false,
    this.isShaking = false,
    this.hasPersonalNote = false,
  });

  bool get isFeatured => isSelected || isHighlighted || isShaking;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VectorMapPoiData &&
          id == other.id &&
          subCategory == other.subCategory &&
          gameX == other.gameX &&
          gameY == other.gameY &&
          color == other.color &&
          icon == other.icon &&
          isCollected == other.isCollected &&
          isSelected == other.isSelected &&
          isHighlighted == other.isHighlighted &&
          isShaking == other.isShaking &&
          hasPersonalNote == other.hasPersonalNote;

  @override
  int get hashCode => Object.hash(
        id,
        subCategory,
        gameX,
        gameY,
        color,
        icon,
        isCollected,
        isSelected,
        isHighlighted,
        isShaking,
        hasPersonalNote,
      );
}

/// Lightweight, immutable GPU custom user pin descriptor passed to MapLibre's
/// dedicated unclustered custom-pin layer.
@immutable
class VectorMapCustomPinData {
  final String id;
  final String title;
  final double gameX;
  final double gameY;
  final String iconKey;
  final String colorHex;
  final IconData icon;
  final Color color;

  const VectorMapCustomPinData({
    required this.id,
    required this.title,
    required this.gameX,
    required this.gameY,
    required this.iconKey,
    required this.colorHex,
    required this.icon,
    required this.color,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VectorMapCustomPinData &&
          id == other.id &&
          title == other.title &&
          gameX == other.gameX &&
          gameY == other.gameY &&
          iconKey == other.iconKey &&
          colorHex == other.colorHex;

  @override
  int get hashCode => Object.hash(id, title, gameX, gameY, iconKey, colorHex);
}

/// Legacy widget-backed marker descriptor retained strictly for headless test
/// surfaces or custom callers that inspect Flutter widget overlays.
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

  /// GPU-native POI descriptors rendered inside MapLibre (zero WidgetLayer).
  final List<VectorMapPoiData> pois;

  /// GPU-native custom user pins rendered on the unclustered top pin layer.
  final List<VectorMapCustomPinData> customPins;

  /// Optional legacy widget overlays (unused by production [MapLibreGameMap]).
  final List<VectorMapMarkerItem> markers;

  /// Active manifest for pre-registering all game subcategory sprites at boot.
  final GameManifest? manifest;

  final ValueChanged<VectorMapViewportController>? onControllerReady;
  final ValueChanged<VectorMapCameraState>? onCameraChanged;

  /// Invoked when the user taps empty map space (clears active POI selection).
  final void Function(double gameX, double gameY)? onTapGameCoords;

  /// Invoked when the user long-presses on the map to create a custom pin.
  final void Function(double gameX, double gameY)? onLongPressGameCoords;

  /// Invoked when a single GPU POI marker (or selected POI) is tapped.
  final ValueChanged<String>? onPoiTap;

  /// Invoked when a GPU custom user pin is tapped.
  final ValueChanged<String>? onCustomPinTap;

  /// Invoked when tapping a cluster at max zoom that contains 2+ stacked POIs
  /// at identical/unbreakable coordinates so the UI can show a compact picker.
  final ValueChanged<List<String>>? onStackedPoisTap;

  const VectorMapSurfaceRequest({
    required this.gameId,
    required this.mapConfig,
    required this.projection,
    required this.theme,
    required this.is3d,
    this.pois = const [],
    this.customPins = const [],
    this.markers = const [],
    this.manifest,
    this.onControllerReady,
    this.onCameraChanged,
    this.onTapGameCoords,
    this.onLongPressGameCoords,
    this.onPoiTap,
    this.onCustomPinTap,
    this.onStackedPoisTap,
  });

  double get initialCenterX =>
      mapConfig.vectorInitialCenterX ?? mapConfig.initialCenterX ?? -250.0;

  double get initialCenterY =>
      mapConfig.vectorInitialCenterY ?? mapConfig.initialCenterY ?? -200.0;

  double get initialZoom => mapConfig.vectorInitialZoom ?? 13.8;

  double get minZoom => mapConfig.vectorMinZoom ?? 9.2;

  double get maxZoom => mapConfig.vectorMaxZoom ?? 18.5;

  double clampZoom(double zoom) => zoom.clamp(minZoom, maxZoom).toDouble();
}
