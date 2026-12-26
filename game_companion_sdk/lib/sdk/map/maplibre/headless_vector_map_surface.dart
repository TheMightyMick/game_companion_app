import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'gta6_map_style.dart';
import 'vector_map_viewport.dart';

/// Pure-Flutter headless surface implementing [VectorMapViewportController]
/// used automatically when running under `flutter_test` (where no native
/// WebGL/OpenGL MapLibre platform view is registered).
///
/// Spatially projects interactive POI and custom-pin markers relative to the
/// current camera center & zoom, preventing overlap in multi-marker widget
/// tests, and faithfully tracks zoom clamping, Day/Night theme, 2D/3D pitch
/// and bearing transitions, recenter, resetNorth, and tap events.
class HeadlessVectorMapSurface extends StatefulWidget {
  final VectorMapSurfaceRequest request;

  const HeadlessVectorMapSurface({
    super.key,
    required this.request,
  });

  @override
  State<HeadlessVectorMapSurface> createState() =>
      _HeadlessVectorMapSurfaceState();
}

class _HeadlessVectorMapSurfaceState extends State<HeadlessVectorMapSurface>
    implements VectorMapViewportController {
  static const double _k3dPitchDegrees = 55.0;
  static const double _k3dDefaultBearing = -18.0;

  late VectorMapCameraState _camera;

  @override
  VectorMapCameraState get currentCamera => _camera;

  @override
  void initState() {
    super.initState();
    _camera = VectorMapCameraState(
      gameX: widget.request.initialCenterX,
      gameY: widget.request.initialCenterY,
      zoom: widget.request.initialZoom,
      pitch: widget.request.is3d ? _k3dPitchDegrees : 0.0,
      bearing: 0.0,
      is3d: widget.request.is3d,
      theme: widget.request.theme,
    );
    widget.request.onControllerReady?.call(this);
  }

  @override
  void didUpdateWidget(covariant HeadlessVectorMapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.request.theme != _camera.theme) {
      setTheme(widget.request.theme);
    }
    if (widget.request.is3d != _camera.is3d) {
      set3dMode(widget.request.is3d);
    }
  }

  @override
  Future<void> animateToGameCoords({
    required double gameX,
    required double gameY,
    double? zoom,
    double? pitch,
    double? bearing,
    Duration duration = const Duration(milliseconds: 420),
  }) async {
    _camera = _camera.copyWith(
      gameX: gameX,
      gameY: gameY,
      zoom: zoom != null ? widget.request.clampZoom(zoom) : _camera.zoom,
      pitch: pitch ?? _camera.pitch,
      bearing: bearing ?? _camera.bearing,
    );
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> zoomBy(double delta) async {
    final targetZoom = widget.request.clampZoom(_camera.zoom + delta);
    if ((targetZoom - _camera.zoom).abs() < 1e-6) return;
    _camera = _camera.copyWith(zoom: targetZoom);
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> set3dMode(bool enabled) async {
    _camera = _camera.copyWith(
      is3d: enabled,
      pitch: enabled ? _k3dPitchDegrees : 0.0,
      bearing: enabled ? _k3dDefaultBearing : 0.0,
    );
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> setTheme(Gta6MapTheme theme) async {
    _camera = _camera.copyWith(theme: theme);
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> recenter({required bool is3d}) async {
    _camera = _camera.copyWith(
      gameX: widget.request.initialCenterX,
      gameY: widget.request.initialCenterY,
      zoom: widget.request.initialZoom,
      pitch: is3d ? _k3dPitchDegrees : 0.0,
      bearing: is3d ? _k3dDefaultBearing : 0.0,
      is3d: is3d,
    );
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> resetNorth() async {
    _camera = _camera.copyWith(bearing: 0.0);
    if (mounted) setState(() {});
    widget.request.onCameraChanged?.call(_camera);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Gta6MapPalette.forTheme(widget.request.theme);
    return GestureDetector(
      key: ValueKey<String>('headless_vector_map_${widget.request.gameId}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.request.onTapGameCoords?.call(
        _camera.gameX,
        _camera.gameY,
      ),
      child: ColoredBox(
        color: palette.ocean,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width =
                constraints.maxWidth.isFinite ? constraints.maxWidth : 400.0;
            final height =
                constraints.maxHeight.isFinite ? constraints.maxHeight : 400.0;
            final cx = width / 2.0;
            final cy = height / 2.0;
            // Mild scale factor keeping Leonida markers separated and hit-testable
            // within test viewports without pushing nearby POIs off-screen.
            final pixelsPerMeter = 0.03 * math.pow(1.15, _camera.zoom - 14.0);
            return Stack(
              children: [
                for (final marker in widget.request.markers)
                  Positioned(
                    left: (cx +
                            (marker.gameX - _camera.gameX) * pixelsPerMeter -
                            marker.size / 2)
                        .clamp(
                          12.0,
                          math.max(12.0, width - marker.size - 12.0),
                        ),
                    top: (cy -
                            (marker.gameY - _camera.gameY) * pixelsPerMeter -
                            marker.size / 2)
                        .clamp(
                          72.0,
                          math.max(72.0, height - marker.size - 72.0),
                        ),
                    width: marker.size,
                    height: marker.size,
                    child: marker.child,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
