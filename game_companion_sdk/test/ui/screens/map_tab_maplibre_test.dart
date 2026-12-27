import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_companion_sdk/sdk/map/coords_helper.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/gta6_map_style.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/vector_map_providers.dart';
import 'package:game_companion_sdk/sdk/map/maplibre/vector_map_viewport.dart';
import 'package:game_companion_sdk/sdk/map/poi_provider.dart';
import 'package:game_companion_sdk/sdk/map/target_map_position_provider.dart';
import 'package:game_companion_sdk/sdk/models/map_poi.dart';
import 'package:game_companion_sdk/sdk/registry/game_registry.dart';
import 'package:game_companion_sdk/ui/providers/custom_pin_provider.dart';
import 'package:game_companion_sdk/ui/providers/map_providers.dart';
import 'package:game_companion_sdk/ui/providers/wiki_providers.dart';
import 'package:game_companion_sdk/ui/screens/map_tab.dart';
import 'package:game_companion_sdk/ui/widgets/game_switcher_drawer.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pure-Flutter headless test double for [MapLibreGameMap], allowing full
/// verification of camera, Day/Night, 2D/3D, zoom, recenter, and tap flows
/// without requiring a native WebGL/OpenGL context.
class _FakeVectorMapSurface extends StatefulWidget {
  final VectorMapSurfaceRequest request;
  final void Function(_FakeVectorMapController controller)? onCreated;

  const _FakeVectorMapSurface({
    required this.request,
    this.onCreated,
  });

  @override
  State<_FakeVectorMapSurface> createState() => _FakeVectorMapSurfaceState();
}

class _FakeVectorMapController implements VectorMapViewportController {
  _FakeVectorMapController(this._request)
      : _camera = VectorMapCameraState(
          gameX: _request.initialCenterX,
          gameY: _request.initialCenterY,
          zoom: _request.initialZoom,
          pitch: _request.is3d ? 55.0 : 0.0,
          bearing: 0.0,
          is3d: _request.is3d,
          theme: _request.theme,
        );

  VectorMapSurfaceRequest _request;
  VectorMapCameraState _camera;
  int styleMutationCount = 0;
  int fullStyleReloadCount = 0;
  int recenterCount = 0;
  int resetNorthCount = 0;

  @override
  VectorMapCameraState get currentCamera => _camera;

  void updateRequest(VectorMapSurfaceRequest next) {
    final prevTheme = _camera.theme;
    final prev3d = _camera.is3d;
    _request = next;
    if (next.theme != prevTheme) {
      setTheme(next.theme);
    }
    if (next.is3d != prev3d) {
      set3dMode(next.is3d);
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
      zoom: zoom != null ? _request.clampZoom(zoom) : _camera.zoom,
      pitch: pitch ?? _camera.pitch,
      bearing: bearing ?? _camera.bearing,
    );
    _request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> zoomBy(double delta) async {
    final nextZoom = _request.clampZoom(_camera.zoom + delta);
    _camera = _camera.copyWith(zoom: nextZoom);
    _request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> set3dMode(bool enabled) async {
    styleMutationCount++;
    _camera = _camera.copyWith(
      is3d: enabled,
      pitch: enabled ? 55.0 : 0.0,
      bearing: enabled ? -18.0 : 0.0,
    );
    _request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> setTheme(Gta6MapTheme theme) async {
    styleMutationCount++;
    _camera = _camera.copyWith(theme: theme);
    _request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> recenter({required bool is3d}) async {
    recenterCount++;
    _camera = _camera.copyWith(
      gameX: _request.initialCenterX,
      gameY: _request.initialCenterY,
      zoom: _request.initialZoom,
      pitch: is3d ? 55.0 : 0.0,
      bearing: is3d ? -18.0 : 0.0,
      is3d: is3d,
    );
    _request.onCameraChanged?.call(_camera);
  }

  @override
  Future<void> resetNorth() async {
    resetNorthCount++;
    _camera = _camera.copyWith(bearing: 0.0);
    _request.onCameraChanged?.call(_camera);
  }
}

class _FakeVectorMapSurfaceState extends State<_FakeVectorMapSurface> {
  late final _FakeVectorMapController _controller;

  @override
  void initState() {
    super.initState();
    _controller = _FakeVectorMapController(widget.request);
    widget.onCreated?.call(_controller);
    widget.request.onControllerReady?.call(_controller);
  }

  @override
  void didUpdateWidget(covariant _FakeVectorMapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.updateRequest(widget.request);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('fake_maplibre_canvas'),
      onTap: () => widget.request.onTapGameCoords?.call(2180.5, -1415.2),
      onLongPress: () =>
          widget.request.onLongPressGameCoords?.call(1234.5, -567.8),
      child: ColoredBox(
        color: Gta6MapPalette.forTheme(widget.request.theme).ocean,
        child: Stack(
          children: [
            for (final poi in widget.request.pois)
              Positioned(
                left: 16,
                top: 16,
                width: 40,
                height: 40,
                child: GestureDetector(
                  key: Key('map_marker_${poi.id}'),
                  onTap: () => widget.request.onPoiTap?.call(poi.id),
                  child: const SizedBox.expand(),
                ),
              ),
            for (final pin in widget.request.customPins)
              Positioned(
                left: 64,
                top: 16,
                width: 40,
                height: 40,
                child: GestureDetector(
                  key: ValueKey<String>('custom_pin_marker_${pin.id}'),
                  onTap: () => widget.request.onCustomPinTap?.call(pin.id),
                  child: const SizedBox.expand(),
                ),
              ),
            for (final marker in widget.request.markers)
              Positioned(
                left: 16,
                top: 16,
                width: marker.size,
                height: marker.size,
                child: marker.child,
              ),
          ],
        ),
      ),
    );
  }
}

void main() {
  testWidgets(
    'GTA 6 defaults to MapLibre engine with Day/Night, 2D/3D, zoom, recenter HUD and preserves camera on Day<->Night swap',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      _FakeVectorMapController? fakeController;

      final container = ProviderContainer(
        overrides: [
          currentGameIdProvider.overrideWith((ref) => 'gta6'),
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          poiProvider.overrideWith((ref) => Future.value([])),
          mapPoiProvider.overrideWith((ref) => Future.value([])),
          wikiItemsProvider.overrideWith((ref) => Future.value([])),
          vectorMapSurfaceBuilderProvider.overrideWithValue(
            (context, request) => _FakeVectorMapSurface(
              request: request,
              onCreated: (c) => fakeController = c,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: MapTab())),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(fakeController, isNotNull);
      expect(find.byKey(const Key('fake_maplibre_canvas')), findsOneWidget);
      expect(find.byKey(const Key('map_recenter_button')), findsOneWidget);
      expect(find.byKey(const Key('map_3d_toggle_button')), findsOneWidget);
      expect(find.byKey(const Key('map_zoom_in_button')), findsOneWidget);
      expect(find.byKey(const Key('map_zoom_out_button')), findsOneWidget);
      expect(find.byKey(const Key('map_day_night_toggle_button')), findsOneWidget);
      // No noisy attribution badge on map canvas
      expect(find.byKey(const Key('map_attribution_badge')), findsNothing);

      // Initial camera framed over Downtown Vice City / Catalan Bay / Vice Beach
      expect(fakeController!.currentCamera.gameX, -250.0);
      expect(fakeController!.currentCamera.gameY, -200.0);
      expect(fakeController!.currentCamera.zoom, 13.8);
      expect(fakeController!.currentCamera.pitch, 0.0);
      expect(fakeController!.currentCamera.is3d, isFalse);
      expect(fakeController!.currentCamera.theme, Gta6MapTheme.day);

      // Enter 3D mode -> pitch animates to 55° and rotated bearing reveals Reset North compass
      await tester.tap(find.byKey(const Key('map_3d_toggle_button')));
      await tester.pump();
      await tester.pump();
      expect(container.read(map3dModeProvider), isTrue);
      expect(fakeController!.currentCamera.is3d, isTrue);
      expect(fakeController!.currentCamera.pitch, 55.0);
      expect(find.text('2D'), findsOneWidget);
      expect(find.byKey(const Key('map_compass_reset_button')), findsOneWidget);

      // Tap 3D Compass -> resets bearing to 0° north-up while preserving 3D pitch
      await tester.tap(find.byKey(const Key('map_compass_reset_button')));
      await tester.pump();
      expect(fakeController!.resetNorthCount, 1);
      expect(fakeController!.currentCamera.bearing, 0.0);
      expect(fakeController!.currentCamera.pitch, 55.0);
      expect(find.byKey(const Key('map_compass_reset_button')), findsNothing);

      // Toggle Day -> Night while pitched in 3D: exact camera preserved, zero reload
      final camBeforeNight = fakeController!.currentCamera;
      await tester.tap(find.byKey(const Key('map_day_night_toggle_button')));
      await tester.pump();
      expect(container.read(activeMapLayerIdProvider), 'night');
      expect(fakeController!.currentCamera.theme, Gta6MapTheme.night);
      expect(fakeController!.fullStyleReloadCount, 0);
      expect(fakeController!.currentCamera.gameX, camBeforeNight.gameX);
      expect(fakeController!.currentCamera.gameY, camBeforeNight.gameY);
      expect(fakeController!.currentCamera.zoom, camBeforeNight.zoom);
      expect(fakeController!.currentCamera.pitch, camBeforeNight.pitch);
      expect(fakeController!.currentCamera.bearing, camBeforeNight.bearing);

      // Return to 2D -> pitch & bearing reset to 0° (north-up)
      await tester.tap(find.byKey(const Key('map_3d_toggle_button')));
      await tester.pump();
      expect(container.read(map3dModeProvider), isFalse);
      expect(fakeController!.currentCamera.pitch, 0.0);
      expect(fakeController!.currentCamera.bearing, 0.0);
      expect(find.text('3D'), findsOneWidget);

      // Zoom in to max (18.5) disables '+' button
      for (int i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const Key('map_zoom_in_button')));
        await tester.pump();
      }
      expect(fakeController!.currentCamera.zoom, 18.5);
      final zoomInFab = tester.widget<FloatingActionButton>(
        find.byKey(const Key('map_zoom_in_button')),
      );
      expect(zoomInFab.onPressed, isNull);

      // Recenter restores Downtown Vice City frame cleanly
      await tester.tap(find.byKey(const Key('map_recenter_button')));
      await tester.pump();
      expect(fakeController!.recenterCount, 1);
      expect(fakeController!.currentCamera.zoom, 13.8);
      expect(fakeController!.currentCamera.gameX, -250.0);
      expect(fakeController!.currentCamera.gameY, -200.0);
    },
  );

  testWidgets(
    'GTA 6 MapLibre handles TargetMapPosition jumps, map taps, and Custom Pin creation in native game coordinates',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      _FakeVectorMapController? fakeController;
      final gta6Cal = GameRegistry().getGame('gta6')!.mapConfig!.calibration;
      final testPoi = MapPointOfInterest(
        id: 'vc_club_1',
        name: 'Club Neon Vice',
        category: 'shops_customization',
        subCategory: 'clothing_stores',
        gameX: 2180.0,
        gameY: -1415.0,
        description: 'Enterable Vice City club',
        isCollectable: false,
      );

      final container = ProviderContainer(
        overrides: [
          currentGameIdProvider.overrideWith((ref) => 'gta6'),
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          poiProvider.overrideWith((ref) => Future.value([testPoi])),
          mapPoiProvider.overrideWith((ref) => Future.value([testPoi])),
          wikiItemsProvider.overrideWith((ref) => Future.value([])),
          vectorMapSurfaceBuilderProvider.overrideWithValue(
            (context, request) => _FakeVectorMapSurface(
              request: request,
              onCreated: (c) => fakeController = c,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: MapTab())),
        ),
      );
      await tester.pump();
      await tester.pump();

      // POI marker renders inside the vector surface
      expect(find.byKey(const Key('map_marker_vc_club_1')), findsOneWidget);

      // Select POI, then tap the vector map canvas -> selection clears
      container.read(selectedPoiProvider.notifier).state = testPoi;
      await tester.pump();
      expect(container.read(selectedPoiProvider), isNotNull);

      await tester.tap(find.byKey(const Key('fake_maplibre_canvas')));
      await tester.pump();
      expect(container.read(selectedPoiProvider), isNull);

      // TargetMapPosition jump maps CrsSimple LatLng -> exact game coords
      container.read(targetMapPositionProvider.notifier).state =
          TargetMapPosition(
        position: inGameToMapCoordsForGame(2180.0, -1415.0, gta6Cal),
        zoom: 5.0,
      );
      await tester.pump();
      await tester.pump();

      expect(fakeController!.currentCamera.gameX, closeTo(2180.0, 1e-2));
      expect(fakeController!.currentCamera.gameY, closeTo(-1415.0, 1e-2));
      expect(container.read(targetMapPositionProvider), isNull);

      // Adding a Custom Pin drops it at the current MapLibre camera center
      await tester.tap(find.byKey(const Key('map_add_custom_pin_fab')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'Vice Rooftop Helipad',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final pins = container.read(customPinsProvider);
      expect(pins.length, 1);
      expect(pins.first.title, 'Vice Rooftop Helipad');
      expect(pins.first.gameX, closeTo(2180.0, 1e-2));
      expect(pins.first.gameY, closeTo(-1415.0, 1e-2));
    },
  );

  testWidgets(
    'GameSwitcherDrawer displays complete CC BY 4.0 and MapLibre credits cleanly',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: GameSwitcherDrawer())),
        ),
      );
      await tester.pump();

      await tester.scrollUntilVisible(
        find.byKey(const Key('drawer_attribution_footer')),
        100,
        scrollable: find.byType(Scrollable),
      );
      await tester.pump();

      expect(
        find.text('Map tiles © GTA VI Landmarks (map.gtadb.org), CC BY 4.0'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Map vector data © Open GTA 6 Map (fbritoferreira/gta6), CC BY 4.0',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'GTA VI base tiles, 3D landmarks & labels © GTA VI Landmarks (map.gtadb.org), CC BY 4.0',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'GTA VI POI & collectible data © Open GTA 6 Map (fbritoferreira/gta6), CC BY 4.0',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Vector & raster renderer © MapLibre'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Milestone 4 GPU POI bridge handles completion toggle, Hide Found, deep-link visibility override, stacked picker, note parity & long-press custom pins',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      VectorMapSurfaceRequest? latestRequest;
      final gta6Cal = GameRegistry().getGame('gta6')!.mapConfig!.calibration;

      final shopPoi = MapPointOfInterest(
        id: 'vc_shop_1',
        name: 'Ocean Drive Boutique',
        category: 'shops_customization',
        subCategory: 'clothing_stores',
        gameX: 900.0,
        gameY: -500.0,
        description: 'Clothing store in Vice Beach.',
        isCollectable: false,
        region: 'Vice Beach',
      );
      final collectiblePoi = MapPointOfInterest(
        id: 'vc_pkg_1',
        name: 'Hidden Package #001',
        category: 'collectibles_secrets',
        subCategory: 'collectibles',
        gameX: 900.0,
        gameY: -500.0,
        description: 'Stacked collectible hidden behind the boutique.',
        isCollectable: true,
        region: 'Vice Beach',
      );

      final container = ProviderContainer(
        overrides: [
          currentGameIdProvider.overrideWith((ref) => 'gta6'),
          sharedPreferencesProvider.overrideWith((ref) => prefs),
          poiProvider.overrideWith((ref) => Future.value([shopPoi, collectiblePoi])),
          mapPoiProvider
              .overrideWith((ref) => Future.value([shopPoi, collectiblePoi])),
          wikiItemsProvider.overrideWith((ref) => Future.value([])),
          vectorMapSurfaceBuilderProvider.overrideWithValue(
            (context, request) {
              latestRequest = request;
              return _FakeVectorMapSurface(request: request);
            },
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: MapTab())),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Default filters: clothing_stores ON, collectibles OFF
      expect(latestRequest, isNotNull);
      expect(latestRequest!.pois.map((p) => p.id), ['vc_shop_1']);
      expect(find.text('0/1 Found (0%)'), findsOneWidget);

      // Enable collectibles -> both POIs appear in GPU source
      container.read(mapFilterProvider.notifier).enableSubcategory('collectibles');
      await tester.pump();
      expect(
        latestRequest!.pois.map((p) => p.id),
        containsAll(['vc_shop_1', 'vc_pkg_1']),
      );

      // Tap GPU POI via callback -> opens detail sheet, mark collected -> updates telemetry & GPU found state
      latestRequest!.onPoiTap?.call('vc_pkg_1');
      await tester.pumpAndSettle();
      expect(find.text('Hidden Package #001'), findsOneWidget);
      await tester.tap(find.text('Mark as Collected'));
      await tester.pumpAndSettle();

      expect(find.text('1/1 Found (100%)'), findsOneWidget);
      expect(
        latestRequest!.pois.firstWhere((p) => p.id == 'vc_pkg_1').isCollected,
        isTrue,
      );

      // Clear selection & enable Hide Found -> collected POI disappears from GPU source
      latestRequest!.onTapGameCoords?.call(0, 0);
      await tester.pump();
      container.read(hideCollectedPinsProvider.notifier).state = true;
      await tester.pump();
      expect(latestRequest!.pois.any((p) => p.id == 'vc_pkg_1'), isFalse);

      // Disable collectibles category too, then deep-link to the hidden collected POI via TargetMapPosition
      // Refinement #6: targeted POI MUST still appear in GPU selected source!
      container.read(mapFilterProvider.notifier).toggleSubcategory('collectibles');
      await tester.pump();
      container.read(targetMapPositionProvider.notifier).state =
          TargetMapPosition(
        position: inGameToMapCoordsForGame(900.0, -500.0, gta6Cal),
        zoom: 5.0,
        poiId: 'vc_pkg_1',
        shakeAndOpenCard: false,
      );
      await tester.pump();
      await tester.pump();
      expect(
        latestRequest!.pois.any((p) => p.id == 'vc_pkg_1' && p.isSelected),
        isTrue,
      );

      // Stacked cluster picker (Refinement #4): invoking onStackedPoisTap opens picker and selects chosen leaf
      latestRequest!.onStackedPoisTap?.call(['vc_shop_1', 'vc_pkg_1']);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stacked_pois_picker_sheet')), findsOneWidget);
      expect(find.text('2 Locations Here'), findsOneWidget);
      await tester.tap(find.byKey(const Key('stacked_poi_option_vc_shop_1')));
      await tester.pumpAndSettle();
      expect(container.read(selectedPoiProvider)?.id, 'vc_shop_1');
      expect(find.text('Ocean Drive Boutique'), findsOneWidget);

      // Save a personal note -> unselected POI keeps hasPersonalNote=true (Refinement #3)
      await tester.enterText(
        find.byKey(const Key('poi_note_text_field')),
        'Check VIP jackets here',
      );
      await tester.tap(find.byKey(const Key('poi_note_save_button')));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('Ocean Drive Boutique'))).pop();
      await tester.pumpAndSettle();
      latestRequest!.onTapGameCoords?.call(0, 0);
      await tester.pump();
      final notedShop =
          latestRequest!.pois.firstWhere((p) => p.id == 'vc_shop_1');
      expect(notedShop.isSelected, isFalse);
      expect(notedShop.hasPersonalNote, isTrue);

      // Long-press creates a Custom Pin at exact long-pressed (gameX, gameY), then tapping it opens details
      latestRequest!.onLongPressGameCoords?.call(1234.5, -567.8);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Secret Jetty');
      await tester.tap(find.byKey(const Key('add_pin_save_button')));
      await tester.pumpAndSettle();

      expect(latestRequest!.customPins.length, 1);
      final createdPin = latestRequest!.customPins.first;
      expect(createdPin.title, 'Secret Jetty');
      expect(createdPin.gameX, closeTo(1234.5, 1e-2));
      expect(createdPin.gameY, closeTo(-567.8, 1e-2));

      latestRequest!.onCustomPinTap?.call(createdPin.id);
      await tester.pumpAndSettle();
      expect(find.text('Edit Pin'), findsOneWidget);
      expect(find.text('Delete Pin'), findsOneWidget);
    },
  );
}
