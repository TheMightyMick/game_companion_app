import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';

class GameMap extends StatefulWidget {
  final String tileUrlTemplate;
  final String fallbackAsset;
  final String? baseMapAsset;
  final List<Marker> markers;
  final LatLngBounds? bounds;
  final LatLngBounds? imageBounds;
  final LatLngBounds? tileBounds;
  final bool instantaneousTileDisplay;

  /// When true, omits [TileLayer.errorImage] so missing/404 sparse edge tiles
  /// stay unready and flutter_map retains loaded lower-zoom ancestor tiles
  /// underneath instead of punching blank holes.
  final bool retainAncestorsOnTileError;
  final MapController? mapController;
  final LatLng initialCenter;
  final double initialZoom;
  final double minZoom;
  final double maxZoom;
  final TileProvider? tileProvider;
  final TapCallback? onTap;
  final PositionCallback? onPositionChanged;

  /// Lowest zoom level the tile server provides completely; below this,
  /// tiles from this level are downscaled instead of requesting sparse levels.
  final int minNativeZoom;

  /// Highest zoom level the tile server actually provides. Beyond this the
  /// tiles from this level are upscaled instead of requesting missing tiles.
  final int maxNativeZoom;

  /// Colour shown behind/around the tiles (e.g. the ocean colour of the map).
  final Color backgroundColor;

  const GameMap({
    super.key,
    required this.tileUrlTemplate,
    required this.fallbackAsset,
    this.baseMapAsset,
    required this.markers,
    this.bounds,
    this.imageBounds,
    this.tileBounds,
    this.instantaneousTileDisplay = false,
    this.retainAncestorsOnTileError = false,
    this.mapController,
    this.initialCenter = const LatLng(0, 0),
    this.initialZoom = 2.8,
    this.minZoom = 1.5,
    this.maxZoom = 7.0,
    this.minNativeZoom = 0,
    this.maxNativeZoom = 7,
    this.backgroundColor = const Color(0xFF1E5AA0),
    this.tileProvider,
    this.onTap,
    this.onPositionChanged,
  });

  @override
  State<GameMap> createState() => _GameMapState();
}

class _GameMapState extends State<GameMap> {
  // Created once per GameMap mount; TileLayer.dispose() closes its Dio client
  // when this GameMap unmounts (e.g. when switching between gta6 and gtav).
  late final TileProvider _ownedTileProvider =
      CancellableNetworkTileProvider(silenceExceptions: true);

  @override
  Widget build(BuildContext context) {
    final overlayBounds = widget.imageBounds ?? widget.bounds;
    return FlutterMap(
      mapController: widget.mapController,
      options: MapOptions(
        initialCenter: widget.initialCenter,
        initialZoom: widget.initialZoom,
        minZoom: widget.minZoom,
        maxZoom: widget.maxZoom,
        backgroundColor: widget.backgroundColor,
        onTap: widget.onTap,
        onPositionChanged: widget.onPositionChanged,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
          enableMultiFingerGestureRace: true,
        ),
        cameraConstraint: widget.bounds != null
            ? CameraConstraint.containCenter(bounds: widget.bounds!)
            : const CameraConstraint.unconstrained(),
        crs: const CrsSimple(),
      ),
      children: [
        if (overlayBounds != null &&
            (widget.baseMapAsset != null || widget.tileBounds == null))
          OverlayImageLayer(
            overlayImages: [
              OverlayImage(
                bounds: overlayBounds,
                imageProvider:
                    AssetImage(widget.baseMapAsset ?? widget.fallbackAsset),
              )
            ],
          ),
        TileLayer(
          urlTemplate: widget.tileUrlTemplate,
          minNativeZoom: widget.minNativeZoom,
          maxNativeZoom: widget.maxNativeZoom,
          tileBounds: widget.tileBounds,
          tileProvider: widget.tileProvider ?? _ownedTileProvider,
          panBuffer: 1,
          keepBuffer: widget.instantaneousTileDisplay ? 0 : 3,
          tileDisplay: widget.instantaneousTileDisplay
              ? const TileDisplay.instantaneous()
              : const TileDisplay.fadeIn(
                  duration: Duration(milliseconds: 100),
                ),
          errorImage: widget.retainAncestorsOnTileError
              ? null
              : AssetImage(widget.fallbackAsset),
          errorTileCallback: (tile, error, stackTrace) {},
        ),
        MarkerLayer(markers: widget.markers),
      ],
    );
  }
}