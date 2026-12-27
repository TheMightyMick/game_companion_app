import 'dart:convert';
import 'dart:ui';
import 'package:maplibre/maplibre.dart';

/// Visual lighting/time-of-day theme for the GTA 6 MapLibre vector map.
enum Gta6MapTheme {
  day,
  night,
}

/// Canonical source & layer identifiers shared between the MapLibre Style Spec
/// v8 builder and live atomic [StyleController.batch] updates.
abstract final class Gta6StyleIds {
  // Three independent zero-GC GeoJSON sources for clean LOD & update isolation.
  static const String baseSourceId = 'gta6_base_source';
  static const String buildingsSourceId = 'gta6_buildings_source';
  static const String labelsSourceId = 'gta6_labels_source';

  // Milestone 4 GPU-native POI, cluster, selection & custom-pin sources.
  static const String poisSourceId = 'gta6_pois_source';
  static const String customPinsSourceId = 'gta6_custom_pins_source';
  static const String poiSelectedSourceId = 'gta6_poi_selected_source';

  // Hybrid high-DPI Day & Night raster tile sources (reprojected from gtadb.org)
  static const String rasterDaySourceId = 'gta6_raster_day_source';
  static const String rasterNightSourceId = 'gta6_raster_night_source';
  static const String rasterDayLayer = 'gta6_raster_day';
  static const String rasterNightLayer = 'gta6_raster_night';

  /// Exact WGS84 bounding box of `gtadb.org/maps/tiles/6/day` projected onto
  /// `GameCoordinateProjection.gta6` (`[-12032..5120] x [-10112..12032]`).
  /// Enforcing strict source bounds eliminates out-of-coverage ocean 404s.
  static const List<double> hybridRasterBounds = <double>[
    -0.077040,
    -0.099461,
    0.077040,
    0.099461,
  ];

  // Water, coastline & landcover
  static const String background = 'gta6_ocean_bg';
  static const String shallowWater = 'gta6_shallow_water_fill';
  static const String land = 'gta6_land_fill';
  static const String landCoastline = 'gta6_land_coastline';
  static const String urban = 'gta6_urban_fill';
  static const String beach = 'gta6_beach_fill';
  static const String park = 'gta6_park_fill';
  static const String paved = 'gta6_airport_paved_fill';
  static const String pavedOutline = 'gta6_airport_paved_outline';

  // Railways
  static const String railBed = 'gta6_rail_bed';
  static const String railTies = 'gta6_rail_ties';

  // Road hierarchy: minor -> street -> main -> highway (flat, matte, borderless ribbons)
  static const String roadMinorFill = 'gta6_road_minor_fill';
  static const String roadStreetFill = 'gta6_road_street_fill';
  static const String roadMainFill = 'gta6_road_main_fill';
  static const String roadHighwayFill = 'gta6_road_highway_fill';

  // 2D flat building footprints (active when is3d == false: zero edge lean).
  // Non-enterable standard footprints sit BELOW the opaque hybrid raster layers
  // (complete offline/streaming Option A fallback while letting loaded raster
  // roofs & (H) helipads shine unobstructed). Enterable highlights sit ABOVE
  // the raster layers at balanced translucent opacity + crisp border.
  static const String buildings2dStandard = 'gta6_buildings_2d_standard';
  static const String buildings2dStandardOutline =
      'gta6_buildings_2d_standard_outline';
  static const String buildings2dEnterable = 'gta6_buildings_2d_enterable';
  static const String buildings2dEnterableOutline =
      'gta6_buildings_2d_enterable_outline';

  // 3D extruded buildings (active when is3d == true: LOD culled for 60 FPS)
  static const String buildings3dBaseOutline = 'gta6_buildings_3d_base_outline';
  static const String buildings3dLandmarks = 'gta6_buildings_3d_landmarks';
  static const String buildings3dExtrusion = 'gta6_buildings_3d_extrusion';

  // 3-tier calibrated, collision-free labels
  static const String overviewLabels = 'gta6_overview_labels';
  static const String cityLabels = 'gta6_city_labels';
  static const String neighborhoodLabels = 'gta6_neighborhood_labels';

  // Milestone 4 GPU-native POI clustering, individual markers, custom pins & selection
  static const String poiClustersHalo = 'gta6_poi_clusters_halo';
  static const String poiClustersCircle = 'gta6_poi_clusters_circle';
  static const String poiClustersCount = 'gta6_poi_clusters_count';
  static const String poiUnclusteredSymbol = 'gta6_poi_unclustered_symbol';
  static const String customPinsSymbol = 'gta6_custom_pins_symbol';
  static const String poiSelectedHalo = 'gta6_poi_selected_halo';
  static const String poiSelectedSymbol = 'gta6_poi_selected_symbol';

  /// Clustering configuration for `gta6_pois_source`.
  static const int poiClusterRadius = 46;
  static const int poiClusterMaxZoom = 15;
  static const int poiClusterMinPoints = 2;

  /// Verified public MapLibre PBF glyph server.
  static const String glyphsUrl =
      'https://demotiles.maplibre.org/font/{fontstack}/{range}.pbf';

  /// Verified HTTP 200 single-font stacks on `demotiles.maplibre.org`.
  static const List<String> overviewFontStack = <String>['Open Sans Semibold'];
  static const List<String> cityFontStack = <String>['Noto Sans Bold'];
  static const List<String> neighborhoodFontStack = <String>[
    'Open Sans Semibold',
  ];
}

/// Complete cartographic color & directional lighting palette for Day & Night.
class Gta6MapPalette {
  final Color ocean;
  final Color shallowWater;
  final Color land;
  final Color coastline;
  final Color urban;
  final Color beach;
  final Color park;
  final Color paved;
  final Color pavedOutline;

  final Color railBed;
  final Color railTies;

  final Color highwayFill;
  final Color mainFill;
  final Color streetFill;
  final Color minorFill;

  final Color buildingStandard;
  final Color buildingStandardRoof;
  final Color buildingStandardOutline;
  final Color buildingEnterable;
  final Color buildingEnterableRoof;
  final Color buildingEnterableOutline;
  final Color buildingEnterableHighlight;
  final Color mastFill;
  final Color mastRoof;

  final Color overviewLabelText;
  final Color overviewLabelHalo;
  final Color cityLabelText;
  final Color cityLabelHalo;
  final Color neighborhoodLabelText;
  final Color neighborhoodLabelHalo;
  final Color waterLabelText;
  final Color waterLabelHalo;

  // Milestone 4 WCAG AA (>= 4.5:1) cluster bubble & selection tokens
  final Color clusterTier1Fill;
  final Color clusterTier2Fill;
  final Color clusterTier3Fill;
  final Color clusterTier4Fill;
  final Color clusterStroke;
  final Color clusterHalo;
  final Color clusterText;

  final Color lightColor;
  final List<num> lightPosition;
  final double lightIntensity;
  final Color skyColor;
  final Color horizonColor;

  const Gta6MapPalette({
    required this.ocean,
    required this.shallowWater,
    required this.land,
    required this.coastline,
    required this.urban,
    required this.beach,
    required this.park,
    required this.paved,
    required this.pavedOutline,
    required this.railBed,
    required this.railTies,
    required this.highwayFill,
    required this.mainFill,
    required this.streetFill,
    required this.minorFill,
    required this.buildingStandard,
    required this.buildingStandardRoof,
    required this.buildingStandardOutline,
    required this.buildingEnterable,
    required this.buildingEnterableRoof,
    required this.buildingEnterableOutline,
    required this.buildingEnterableHighlight,
    required this.mastFill,
    required this.mastRoof,
    required this.overviewLabelText,
    required this.overviewLabelHalo,
    required this.cityLabelText,
    required this.cityLabelHalo,
    required this.neighborhoodLabelText,
    required this.neighborhoodLabelHalo,
    required this.waterLabelText,
    required this.waterLabelHalo,
    required this.clusterTier1Fill,
    required this.clusterTier2Fill,
    required this.clusterTier3Fill,
    required this.clusterTier4Fill,
    required this.clusterStroke,
    required this.clusterHalo,
    required this.clusterText,
    required this.lightColor,
    required this.lightPosition,
    required this.lightIntensity,
    required this.skyColor,
    required this.horizonColor,
  });

  /// Authentic matte in-game GTA 6 Day palette: exact `gtadb.org` outer deep
  /// ocean (`#2F90B0` — zero raster bounding-box seam!) + coastal shelf
  /// (`#3CA6C4`), cool mid-grey urban ground (`#A6AEB7`), calm natural parks
  /// (`#7CA37B`), warm coastal sand (`#D9CCA2`), champagne-cream highways
  /// (`#ECE2BE`), clean light-grey streets (`#D2D8DF`), muted slate-blue
  /// buildings (`#8694A8`), and distinct dark slate-blue enterable highlights
  /// (`#466796`).
  static const Gta6MapPalette day = Gta6MapPalette(
    ocean: Color(0xFF2F90B0),
    shallowWater: Color(0xFF3CA6C4),
    land: Color(0xFFB2BAC1),
    coastline: Color(0xFF247A96),
    urban: Color(0xFFA6AEB7),
    beach: Color(0xFFD9CCA2),
    park: Color(0xFF7CA37B),
    paved: Color(0xFF97A0AC),
    pavedOutline: Color(0xFF788391),
    railBed: Color(0xFF76808C),
    railTies: Color(0xFFA6AFB9),
    highwayFill: Color(0xFFECE2BE),
    mainFill: Color(0xFFD9DFE6),
    streetFill: Color(0xFFD2D8DF),
    minorFill: Color(0xFFC0C7D0),
    buildingStandard: Color(0xFF8694A8),
    buildingStandardRoof: Color(0xFF98A6BA),
    buildingStandardOutline: Color(0xFF6D7B8F),
    buildingEnterable: Color(0xFF466796),
    buildingEnterableRoof: Color(0xFF567BB0),
    buildingEnterableOutline: Color(0xFF2E4B75),
    buildingEnterableHighlight: Color(0xFF638AC2),
    mastFill: Color(0xFF758294),
    mastRoof: Color(0xFFB5C0CE),
    overviewLabelText: Color(0xFFFDFEFF),
    overviewLabelHalo: Color(0xFF142433),
    cityLabelText: Color(0xFFF7FAFC),
    cityLabelHalo: Color(0xFF162736),
    neighborhoodLabelText: Color(0xFFEDF2F7),
    neighborhoodLabelHalo: Color(0xFF1A2B3B),
    waterLabelText: Color(0xFFBBEBF9),
    waterLabelHalo: Color(0xFF1A566E),
    clusterTier1Fill: Color(0xFF1E40AF),
    clusterTier2Fill: Color(0xFF0F766E),
    clusterTier3Fill: Color(0xFFC2410C),
    clusterTier4Fill: Color(0xFFB91C1C),
    clusterStroke: Color(0xFFFFFFFF),
    clusterHalo: Color(0xFF1E3A8A),
    clusterText: Color(0xFFFFFFFF),
    lightColor: Color(0xFFFAF6EE),
    lightPosition: <num>[1.3, 210, 38],
    lightIntensity: 0.36,
    skyColor: Color(0xFF6BBBD8),
    horizonColor: Color(0xFFCDE9F4),
  );

  /// Authentic matte in-game GTA 6 Night palette: exact studio-graded Night
  /// outer ocean (`#2F3669` — zero raster bounding-box seam!) + coastal
  /// shallows (`#3D4580`), deep midnight-navy urban blocks (`#1B2136`), crisp
  /// silver-grey highways (`#8E96AA`) and arterials/streets (`#7C849A` /
  /// `#6B7389`), deep muted slate buildings (`#354054`), and unmistakable
  /// luminous steel-blue enterable highlights (`#4478B8` / `#5F9BE0`).
  static const Gta6MapPalette night = Gta6MapPalette(
    ocean: Color(0xFF2F3669),
    shallowWater: Color(0xFF3D4580),
    land: Color(0xFF14192B),
    coastline: Color(0xFF4C5699),
    urban: Color(0xFF1B2136),
    beach: Color(0xFF252C47),
    park: Color(0xFF1A2C3B),
    paved: Color(0xFF252C46),
    pavedOutline: Color(0xFF434D73),
    railBed: Color(0xFF4B5470),
    railTies: Color(0xFF2A314A),
    highwayFill: Color(0xFF8E96AA),
    mainFill: Color(0xFF7C849A),
    streetFill: Color(0xFF6B7389),
    minorFill: Color(0xFF4E566B),
    buildingStandard: Color(0xFF354054),
    buildingStandardRoof: Color(0xFF435068),
    buildingStandardOutline: Color(0xFF252E3F),
    buildingEnterable: Color(0xFF4478B8),
    buildingEnterableRoof: Color(0xFF5F9BE0),
    buildingEnterableOutline: Color(0xFF5F9BE0),
    buildingEnterableHighlight: Color(0xFF74AFF0),
    mastFill: Color(0xFF4C5873),
    mastRoof: Color(0xFF7A8AA8),
    overviewLabelText: Color(0xFFF2F5FF),
    overviewLabelHalo: Color(0xFF0E1224),
    cityLabelText: Color(0xFFE7EEFF),
    cityLabelHalo: Color(0xFF0F1326),
    neighborhoodLabelText: Color(0xFFD6E1FA),
    neighborhoodLabelHalo: Color(0xFF11162B),
    waterLabelText: Color(0xFF8AA6DE),
    waterLabelHalo: Color(0xFF1A214A),
    clusterTier1Fill: Color(0xFF1D4ED8),
    clusterTier2Fill: Color(0xFF0F766E),
    clusterTier3Fill: Color(0xFFC2410C),
    clusterTier4Fill: Color(0xFFBE123C),
    clusterStroke: Color(0xFFE2E8F0),
    clusterHalo: Color(0xFF60A5FA),
    clusterText: Color(0xFFFFFFFF),
    lightColor: Color(0xFFC4DAFF),
    lightPosition: <num>[1.3, 218, 40],
    lightIntensity: 0.42,
    skyColor: Color(0xFF161B38),
    horizonColor: Color(0xFF2D3668),
  );

  static Gta6MapPalette forTheme(Gta6MapTheme theme) {
    return theme == Gta6MapTheme.night ? night : day;
  }

  /// Hex color string `#RRGGBB` for MapLibre Style Spec JSON serialization.
  static String hex(Color color) {
    final r = (color.r * 255.0).round().clamp(0, 255);
    final g = (color.g * 255.0).round().clamp(0, 255);
    final b = (color.b * 255.0).round().clamp(0, 255);
    return '#${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
  }
}

/// Builds the full-island Leonida MapLibre Style Spec v8 document with three
/// zero-GC GeoJSON sources and performs atomic single-frame Day↔Night and
/// 2D↔3D updates via [StyleController.batch].
class Gta6MapStyleBuilder {
  const Gta6MapStyleBuilder._();

  static const Map<String, Object?> _emptyFc = <String, Object?>{
    'type': 'FeatureCollection',
    'features': <Object?>[],
  };

  /// Builds a complete MapLibre Style Spec v8 JSON object.
  ///
  /// When [baseUrl] is omitted (default zero-GC local path), the three GeoJSON
  /// sources start empty and are populated via `StyleSources.updateGeoJsonData`
  /// directly from raw UTF-8 strings decompressed from `.geojson.gz` assets.
  /// Optionally pass [pmTilesUrl] to target a remote vector PMTiles archive.
  static Map<String, Object?> buildStyleMap({
    required Gta6MapTheme theme,
    required bool is3d,
    String? baseUrl,
    String? pmTilesUrl,
    String? sourceLayer,
    String? hybridRasterBaseUrl,
    int hybridRasterMinZoom = 9,
    int hybridRasterMaxZoom = 17,
  }) {
    final p = Gta6MapPalette.forTheme(theme);
    final normalizedRasterBase =
        (hybridRasterBaseUrl != null && hybridRasterBaseUrl.trim().isNotEmpty)
            ? (hybridRasterBaseUrl.trim().endsWith('/')
                ? hybridRasterBaseUrl
                    .trim()
                    .substring(0, hybridRasterBaseUrl.trim().length - 1)
                : hybridRasterBaseUrl.trim())
            : null;
    final hasHybridRaster = normalizedRasterBase != null;

    Map<String, Object?> geoJsonSourceSpec(String filename, {double maxZoom = 16}) {
      if (pmTilesUrl != null && pmTilesUrl.isNotEmpty) {
        return <String, Object?>{
          'type': 'vector',
          'url': pmTilesUrl,
        };
      }
      if (baseUrl != null && baseUrl.isNotEmpty) {
        final trimmed = baseUrl.endsWith('/')
            ? baseUrl.substring(0, baseUrl.length - 1)
            : baseUrl;
        return <String, Object?>{
          'type': 'geojson',
          'data': '$trimmed/$filename',
          'maxzoom': maxZoom,
          'tolerance': 0.25,
        };
      }
      return <String, Object?>{
        'type': 'geojson',
        'data': _emptyFc,
        'maxzoom': maxZoom,
        'tolerance': 0.25,
      };
    }

    Map<String, Object?> layerBase({
      required String id,
      required String type,
      String? sourceId,
      List<Object?>? filter,
      double? minZoom,
      double? maxZoom,
      bool visible = true,
      Map<String, Object?>? layout,
      Map<String, Object?>? paint,
    }) {
      return <String, Object?>{
        'id': id,
        'type': type,
        if (type != 'background')
          'source': sourceId ?? Gta6StyleIds.baseSourceId,
        if (type != 'background') 'source-layer': ?sourceLayer,
        'filter': ?filter,
        'minzoom': ?minZoom,
        'maxzoom': ?maxZoom,
        'layout': <String, Object?>{
          'visibility': visible ? 'visible' : 'none',
          ...?layout,
        },
        'paint': ?paint,
      };
    }

    List<Object?> buildingWallColorJson() => <Object?>[
          'case',
          <Object?>['==', <Object?>['get', 'building_type'], 'mast'],
          Gta6MapPalette.hex(p.mastFill),
          <Object?>['==', <Object?>['get', 'enterable'], true],
          <Object?>[
            'case',
            <Object?>['==', <Object?>['get', 'building_type'], 'crown'],
            Gta6MapPalette.hex(p.buildingEnterableHighlight),
            Gta6MapPalette.hex(p.buildingEnterable),
          ],
          <Object?>['==', <Object?>['get', 'building_type'], 'crown'],
          Gta6MapPalette.hex(p.buildingStandardRoof),
          Gta6MapPalette.hex(p.buildingStandard),
        ];

    List<Object?> buildingRoofColorJson() => <Object?>[
          'case',
          <Object?>['==', <Object?>['get', 'building_type'], 'mast'],
          Gta6MapPalette.hex(p.mastRoof),
          <Object?>['==', <Object?>['get', 'enterable'], true],
          <Object?>[
            'case',
            <Object?>['==', <Object?>['get', 'building_type'], 'crown'],
            Gta6MapPalette.hex(p.buildingEnterableHighlight),
            Gta6MapPalette.hex(p.buildingEnterableRoof),
          ],
          Gta6MapPalette.hex(p.buildingStandardRoof),
        ];

    List<Object?> labelColorJson(Color landColor) => <Object?>[
          'match',
          <Object?>['get', 'kind'],
          const <String>['ocean', 'major water', 'water'],
          Gta6MapPalette.hex(p.waterLabelText),
          Gta6MapPalette.hex(landColor),
        ];

    List<Object?> labelHaloJson(Color landHalo) => <Object?>[
          'match',
          <Object?>['get', 'kind'],
          const <String>['ocean', 'major water', 'water'],
          Gta6MapPalette.hex(p.waterLabelHalo),
          Gta6MapPalette.hex(landHalo),
        ];

    return <String, Object?>{
      'version': 8,
      'name': theme == Gta6MapTheme.night
          ? 'Leonida Vector Night'
          : 'Leonida Vector Day',
      'glyphs': Gta6StyleIds.glyphsUrl,
      'transition': const <String, Object?>{
        'duration': 0,
        'delay': 0,
      },
      'light': <String, Object?>{
        'anchor': 'map',
        'position': p.lightPosition,
        'color': Gta6MapPalette.hex(p.lightColor),
        'intensity': p.lightIntensity,
      },
      'sky': <String, Object?>{
        'sky-color': Gta6MapPalette.hex(p.skyColor),
        'horizon-color': Gta6MapPalette.hex(p.horizonColor),
      },
      'sources': <String, Object?>{
        Gta6StyleIds.baseSourceId: geoJsonSourceSpec('leonida_base.geojson', maxZoom: 16),
        Gta6StyleIds.buildingsSourceId: geoJsonSourceSpec('leonida_buildings.geojson', maxZoom: 16),
        Gta6StyleIds.labelsSourceId: geoJsonSourceSpec('leonida_labels.geojson', maxZoom: 14),
        Gta6StyleIds.poisSourceId: const <String, Object?>{
          'type': 'geojson',
          'data': _emptyFc,
          'maxzoom': 18,
          'cluster': true,
          'clusterRadius': Gta6StyleIds.poiClusterRadius,
          'clusterMaxZoom': Gta6StyleIds.poiClusterMaxZoom,
          'clusterMinPoints': Gta6StyleIds.poiClusterMinPoints,
        },
        Gta6StyleIds.customPinsSourceId: const <String, Object?>{
          'type': 'geojson',
          'data': _emptyFc,
          'maxzoom': 18,
          'cluster': false,
        },
        Gta6StyleIds.poiSelectedSourceId: const <String, Object?>{
          'type': 'geojson',
          'data': _emptyFc,
          'maxzoom': 18,
          'cluster': false,
        },
        if (hasHybridRaster)
          Gta6StyleIds.rasterDaySourceId: <String, Object?>{
            'type': 'raster',
            'tiles': <String>['$normalizedRasterBase/day/{z}/{x}/{y}.webp'],
            'bounds': Gta6StyleIds.hybridRasterBounds,
            'minzoom': hybridRasterMinZoom,
            'maxzoom': hybridRasterMaxZoom,
            'tileSize': 256,
            'scheme': 'xyz',
          },
        if (hasHybridRaster)
          Gta6StyleIds.rasterNightSourceId: <String, Object?>{
            'type': 'raster',
            'tiles': <String>['$normalizedRasterBase/night/{z}/{x}/{y}.webp'],
            'bounds': Gta6StyleIds.hybridRasterBounds,
            'minzoom': hybridRasterMinZoom,
            'maxzoom': hybridRasterMaxZoom,
            'tileSize': 256,
            'scheme': 'xyz',
          },
      },
      'layers': <Map<String, Object?>>[
        // 1. Deep Ocean Background
        layerBase(
          id: Gta6StyleIds.background,
          type: 'background',
          paint: <String, Object?>{
            'background-color': Gta6MapPalette.hex(p.ocean),
          },
        ),
        // 2. Shallow Coastal Water Shelves (ABOVE deep ocean, BELOW land for authentic two-tone halo)
        layerBase(
          id: Gta6StyleIds.shallowWater,
          type: 'fill',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'shallow',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.shallowWater),
            'fill-antialias': true,
          },
        ),
        // 3. Leonida Landmass (762 polygons + 1,354 water holes) & Coastline
        layerBase(
          id: Gta6StyleIds.land,
          type: 'fill',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'land',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.land),
            'fill-antialias': true,
          },
        ),
        layerBase(
          id: Gta6StyleIds.landCoastline,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'land',
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.coastline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              9.2,
              0.7,
              15.0,
              1.4,
            ],
            'line-opacity': 0.42,
          },
        ),
        // 4. Urban zones, Sand beaches, Parks & VCIA Paved Runways/Aprons
        layerBase(
          id: Gta6StyleIds.urban,
          type: 'fill',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'urban',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.urban),
          },
        ),
        layerBase(
          id: Gta6StyleIds.beach,
          type: 'fill',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'sand',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.beach),
          },
        ),
        layerBase(
          id: Gta6StyleIds.park,
          type: 'fill',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'park',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.park),
          },
        ),
        layerBase(
          id: Gta6StyleIds.paved,
          type: 'fill',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'paved',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.paved),
          },
        ),
        layerBase(
          id: Gta6StyleIds.pavedOutline,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 11.0,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'paved',
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.pavedOutline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.0,
              0.8,
              15.5,
              2.0,
            ],
            'line-opacity': 0.85,
          },
        ),
        // 5. Railways (302 polylines: understated matte steel track, never distracting)
        layerBase(
          id: Gta6StyleIds.railBed,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 11.8,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'rail',
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.railBed),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 2],
              <Object?>['zoom'],
              11.8,
              0.65,
              15.0,
              1.8,
              18.5,
              3.6,
            ],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.8,
              0.0,
              12.4,
              0.62,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.railTies,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 13.4,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'rail',
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.railTies),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 2],
              <Object?>['zoom'],
              13.4,
              0.5,
              16.0,
              1.0,
              18.5,
              1.6,
            ],
            'line-dasharray': const <num>[1.6, 3.2],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.4,
              0.0,
              14.2,
              0.48,
            ],
          },
        ),
        // 6. Road Hierarchy (minor -> street -> main -> highway):
        // Flat, matte, borderless ribbons with `line-cap: butt`, `line-join: round`,
        // and base-2 exponential zoom widths so interchanges and ramps join cleanly
        // with zero casing overlaps or rounded-cap bulges.
        layerBase(
          id: Gta6StyleIds.roadMinorFill,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 13.2,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'minor'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.minorFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 2],
              <Object?>['zoom'],
              13.2,
              0.45,
              15.2,
              1.6,
              17.2,
              4.4,
              18.5,
              8.0,
            ],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.2,
              0.0,
              13.8,
              0.92,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadStreetFill,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 12.2,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'street'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.streetFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 2],
              <Object?>['zoom'],
              12.2,
              0.55,
              14.2,
              2.0,
              16.2,
              5.8,
              18.5,
              14.0,
            ],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.2,
              0.0,
              12.8,
              1.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadMainFill,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 11.4,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'main'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.mainFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 2],
              <Object?>['zoom'],
              11.4,
              0.65,
              13.5,
              2.0,
              15.5,
              5.4,
              18.5,
              19.5,
            ],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.4,
              0.0,
              12.0,
              1.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadHighwayFill,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'highway'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 2],
              <Object?>['zoom'],
              9.2,
              0.75,
              12.0,
              2.0,
              14.0,
              4.6,
              16.0,
              11.0,
              18.5,
              27.0,
            ],
          },
        ),
        // 7A-1. Option A 2D Non-Enterable Buildings (BELOW hybrid raster!).
        // Guarantees a complete offline & pre-stream Option A map (including
        // 2D buildings) while letting loaded opaque Day/Night raster art render
        // unobstructed rooftops and (H) helipads with zero brittle flags.
        layerBase(
          id: Gta6StyleIds.buildings2dStandard,
          type: 'fill',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 11.8,
          visible: !is3d,
          filter: const <Object?>[
            '!=',
            <Object?>['get', 'enterable'],
            true,
          ],
          layout: const <String, Object?>{
            'fill-sort-key': <Object?>[
              'coalesce',
              <Object?>['get', 'min_height'],
              0,
            ],
          },
          paint: <String, Object?>{
            'fill-color': buildingWallColorJson(),
            'fill-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.8,
              0.0,
              12.4,
              1.0,
            ],
            'fill-antialias': true,
          },
        ),
        layerBase(
          id: Gta6StyleIds.buildings2dStandardOutline,
          type: 'line',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 13.0,
          visible: !is3d,
          filter: const <Object?>[
            '!=',
            <Object?>['get', 'enterable'],
            true,
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.buildingStandardOutline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.0,
              0.45,
              15.5,
              0.8,
              18.5,
              1.0,
            ],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.0,
              0.0,
              13.8,
              0.58,
            ],
          },
        ),
        // 7A-2. Hybrid In-Game-Quality Day & Night Raster Base Layers.
        // Both sources live in the immutable style and toggle atomically via
        // StyleController.batch() with 0ms fade duration (zero flash).
        if (hasHybridRaster)
          layerBase(
            id: Gta6StyleIds.rasterDayLayer,
            type: 'raster',
            sourceId: Gta6StyleIds.rasterDaySourceId,
            visible: theme == Gta6MapTheme.day,
            paint: const <String, Object?>{
              'raster-opacity': 1.0,
              'raster-fade-duration': 0,
              'raster-resampling': 'linear',
            },
          ),
        if (hasHybridRaster)
          layerBase(
            id: Gta6StyleIds.rasterNightLayer,
            type: 'raster',
            sourceId: Gta6StyleIds.rasterNightSourceId,
            visible: theme == Gta6MapTheme.night,
            paint: const <String, Object?>{
              'raster-opacity': 1.0,
              'raster-fade-duration': 0,
              'raster-resampling': 'linear',
            },
          ),
        // 7A-3. 2D Enterable Building Highlights (ABOVE hybrid raster!).
        // Balanced translucent slate/steel-blue fill (~0.66) + crisp 1.9px
        // border makes enterables unmistakable while letting raster roof art
        // read through cleanly.
        layerBase(
          id: Gta6StyleIds.buildings2dEnterable,
          type: 'fill',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 11.8,
          visible: !is3d,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'enterable'],
            true,
          ],
          layout: const <String, Object?>{
            'fill-sort-key': <Object?>[
              'coalesce',
              <Object?>['get', 'min_height'],
              0,
            ],
          },
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.buildingEnterable),
            'fill-opacity': <Object?>[
              'interpolate',
              const <Object?>['linear'],
              const <Object?>['zoom'],
              11.8,
              0.0,
              12.4,
              hasHybridRaster ? 0.66 : 0.94,
            ],
            'fill-antialias': true,
          },
        ),
        layerBase(
          id: Gta6StyleIds.buildings2dEnterableOutline,
          type: 'line',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 11.8,
          visible: !is3d,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'enterable'],
            true,
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.buildingEnterableOutline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.8,
              1.1,
              15.5,
              1.85,
              18.5,
              2.0,
            ],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.8,
              0.0,
              12.4,
              0.94,
            ],
          },
        ),
        // 7B. True 3D Extruded Buildings (zoom-culled LOD for 60 FPS)
        layerBase(
          id: Gta6StyleIds.buildings3dBaseOutline,
          type: 'line',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 12.4,
          visible: is3d,
          filter: const <Object?>[
            '==',
            <Object?>['coalesce', <Object?>['get', 'min_height'], 0],
            0,
          ],
          paint: <String, Object?>{
            'line-color': <Object?>[
              'case',
              <Object?>['==', <Object?>['get', 'enterable'], true],
              Gta6MapPalette.hex(p.buildingEnterableOutline),
              Gta6MapPalette.hex(p.buildingStandardOutline),
            ],
            'line-width': const <Object?>[
              'case',
              <Object?>['==', <Object?>['get', 'enterable'], true],
              1.45,
              0.75,
            ],
            'line-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.4,
              0.0,
              13.0,
              0.65,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.buildings3dLandmarks,
          type: 'fill-extrusion',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 11.3,
          visible: is3d,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'is_landmark'],
            true,
          ],
          paint: <String, Object?>{
            'fill-extrusion-color': buildingWallColorJson(),
            'fill-extrusion-roof-color': buildingRoofColorJson(),
            'fill-extrusion-height': const <Object?>[
              'coalesce',
              <Object?>['get', 'height'],
              40,
            ],
            'fill-extrusion-base': const <Object?>[
              'coalesce',
              <Object?>['get', 'min_height'],
              0,
            ],
            'fill-extrusion-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.3,
              0.0,
              11.8,
              0.96,
            ],
            'fill-extrusion-opacity-transition': const <String, Object?>{
              'duration': 220,
              'delay': 0,
            },
            'fill-extrusion-vertical-gradient': true,
          },
        ),
        layerBase(
          id: Gta6StyleIds.buildings3dExtrusion,
          type: 'fill-extrusion',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 12.2,
          visible: is3d,
          filter: const <Object?>[
            '!=',
            <Object?>['get', 'is_landmark'],
            true,
          ],
          paint: <String, Object?>{
            'fill-extrusion-color': buildingWallColorJson(),
            'fill-extrusion-roof-color': buildingRoofColorJson(),
            'fill-extrusion-height': const <Object?>[
              'coalesce',
              <Object?>['get', 'height'],
              12,
            ],
            'fill-extrusion-base': const <Object?>[
              'coalesce',
              <Object?>['get', 'min_height'],
              0,
            ],
            'fill-extrusion-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.2,
              0.0,
              12.7,
              0.96,
            ],
            'fill-extrusion-opacity-transition': const <String, Object?>{
              'duration': 220,
              'delay': 0,
            },
            'fill-extrusion-vertical-gradient': true,
          },
        ),
        // 8. 3-Tier Calibrated, Collision-Free Leonida Labels
        layerBase(
          id: Gta6StyleIds.overviewLabels,
          type: 'symbol',
          sourceId: Gta6StyleIds.labelsSourceId,
          minZoom: 9.0,
          maxZoom: 13.4,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'tier'],
            'overview',
          ],
          layout: const <String, Object?>{
            'symbol-sort-key': <Object?>['coalesce', <Object?>['get', 'rank'], 1],
            'text-field': <Object?>['get', 'name'],
            'text-font': Gta6StyleIds.overviewFontStack,
            'text-size': <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              9.2,
              10.2,
              12.2,
              13.8,
            ],
            'text-transform': 'uppercase',
            'text-letter-spacing': 0.09,
            'text-justify': 'center',
            'text-max-width': 6.5,
            'text-padding': 14,
            'text-allow-overlap': false,
            'text-ignore-placement': false,
          },
          paint: <String, Object?>{
            'text-color': labelColorJson(p.overviewLabelText),
            'text-halo-color': labelHaloJson(p.overviewLabelHalo),
            'text-halo-width': 1.8,
            'text-halo-blur': 0.55,
            'text-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.6,
              1.0,
              13.3,
              0.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.cityLabels,
          type: 'symbol',
          sourceId: Gta6StyleIds.labelsSourceId,
          minZoom: 11.6,
          maxZoom: 16.4,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'tier'],
            'city',
          ],
          layout: const <String, Object?>{
            'symbol-sort-key': <Object?>['coalesce', <Object?>['get', 'rank'], 1],
            'text-field': <Object?>['get', 'name'],
            'text-font': Gta6StyleIds.cityFontStack,
            'text-size': <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.8,
              10.5,
              14.5,
              13.8,
            ],
            'text-letter-spacing': 0.05,
            'text-max-width': 9,
            'text-padding': 9,
            'text-allow-overlap': false,
            'text-ignore-placement': false,
          },
          paint: <String, Object?>{
            'text-color': labelColorJson(p.cityLabelText),
            'text-halo-color': labelHaloJson(p.cityLabelHalo),
            'text-halo-width': 1.8,
            'text-halo-blur': 0.5,
            'text-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              11.6,
              0.0,
              12.2,
              1.0,
              15.5,
              1.0,
              16.3,
              0.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.neighborhoodLabels,
          type: 'symbol',
          sourceId: Gta6StyleIds.labelsSourceId,
          minZoom: 13.8,
          maxZoom: 18.6,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'tier'],
            'neighborhood',
          ],
          layout: const <String, Object?>{
            'symbol-sort-key': <Object?>['coalesce', <Object?>['get', 'rank'], 1],
            'text-field': <Object?>['get', 'name'],
            'text-font': Gta6StyleIds.neighborhoodFontStack,
            'text-size': <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              14.0,
              10.5,
              16.5,
              13.2,
            ],
            'text-letter-spacing': 0.04,
            'text-max-width': 9,
            'text-padding': 8,
            'text-allow-overlap': false,
            'text-ignore-placement': false,
          },
          paint: <String, Object?>{
            'text-color': labelColorJson(p.neighborhoodLabelText),
            'text-halo-color': labelHaloJson(p.neighborhoodLabelHalo),
            'text-halo-width': 1.7,
            'text-halo-blur': 0.5,
            'text-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.8,
              0.0,
              14.4,
              0.96,
            ],
          },
        ),
        // 9. Milestone 4 GPU-Native POI Clusters, Individual Markers, Custom Pins & Selected Highlight
        // Strictly ABOVE 3D buildings and vector labels with viewport-aligned billboards.
        layerBase(
          id: Gta6StyleIds.poiClustersHalo,
          type: 'circle',
          sourceId: Gta6StyleIds.poisSourceId,
          filter: const <Object?>['has', 'point_count'],
          paint: <String, Object?>{
            'circle-color': Gta6MapPalette.hex(p.clusterHalo),
            'circle-radius': const <Object?>[
              'step',
              <Object?>['get', 'point_count'],
              22.0,
              10,
              26.0,
              50,
              30.0,
              200,
              34.0,
            ],
            'circle-opacity': theme == Gta6MapTheme.night ? 0.28 : 0.22,
            'circle-blur': 0.55,
            'circle-pitch-alignment': 'viewport',
            'circle-pitch-scale': 'viewport',
          },
        ),
        layerBase(
          id: Gta6StyleIds.poiClustersCircle,
          type: 'circle',
          sourceId: Gta6StyleIds.poisSourceId,
          filter: const <Object?>['has', 'point_count'],
          paint: <String, Object?>{
            'circle-color': <Object?>[
              'step',
              const <Object?>['get', 'point_count'],
              Gta6MapPalette.hex(p.clusterTier1Fill),
              10,
              Gta6MapPalette.hex(p.clusterTier2Fill),
              50,
              Gta6MapPalette.hex(p.clusterTier3Fill),
              200,
              Gta6MapPalette.hex(p.clusterTier4Fill),
            ],
            'circle-radius': const <Object?>[
              'step',
              <Object?>['get', 'point_count'],
              17.0,
              10,
              21.0,
              50,
              25.0,
              200,
              29.0,
            ],
            'circle-stroke-width': 2.5,
            'circle-stroke-color': Gta6MapPalette.hex(p.clusterStroke),
            'circle-stroke-opacity': 0.96,
            'circle-pitch-alignment': 'viewport',
            'circle-pitch-scale': 'viewport',
          },
        ),
        layerBase(
          id: Gta6StyleIds.poiClustersCount,
          type: 'symbol',
          sourceId: Gta6StyleIds.poisSourceId,
          filter: const <Object?>['has', 'point_count'],
          layout: const <String, Object?>{
            'text-field': <Object?>['get', 'point_count_abbreviated'],
            'text-font': Gta6StyleIds.cityFontStack,
            'text-size': <Object?>[
              'step',
              <Object?>['get', 'point_count'],
              12.5,
              50,
              13.5,
              200,
              14.5,
            ],
            'text-allow-overlap': true,
            'text-ignore-placement': true,
            'text-pitch-alignment': 'viewport',
            'text-rotation-alignment': 'viewport',
          },
          paint: <String, Object?>{
            'text-color': Gta6MapPalette.hex(p.clusterText),
            'text-halo-color': '#0B1220',
            'text-halo-width': 0.8,
          },
        ),
        layerBase(
          id: Gta6StyleIds.poiUnclusteredSymbol,
          type: 'symbol',
          sourceId: Gta6StyleIds.poisSourceId,
          filter: const <Object?>['!', <Object?>['has', 'point_count']],
          layout: const <String, Object?>{
            'symbol-sort-key': <Object?>['coalesce', <Object?>['get', 'sortKey'], 1],
            'icon-image': <Object?>['get', 'iconId'],
            'icon-size': <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              9.2,
              0.78,
              14.0,
              0.92,
              16.5,
              0.84,
              18.5,
              0.80,
            ],
            'icon-allow-overlap': true,
            'icon-ignore-placement': true,
            'icon-pitch-alignment': 'viewport',
            'icon-rotation-alignment': 'viewport',
          },
        ),
        layerBase(
          id: Gta6StyleIds.customPinsSymbol,
          type: 'symbol',
          sourceId: Gta6StyleIds.customPinsSourceId,
          layout: const <String, Object?>{
            'icon-image': <Object?>['get', 'iconId'],
            'icon-anchor': 'bottom',
            'icon-size': <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              9.2,
              0.85,
              14.5,
              0.96,
              18.5,
              0.92,
            ],
            'icon-allow-overlap': true,
            'icon-ignore-placement': true,
            'icon-pitch-alignment': 'viewport',
            'icon-rotation-alignment': 'viewport',
          },
        ),
        layerBase(
          id: Gta6StyleIds.poiSelectedHalo,
          type: 'circle',
          sourceId: Gta6StyleIds.poiSelectedSourceId,
          paint: const <String, Object?>{
            'circle-color': <Object?>[
              'coalesce',
              <Object?>['get', 'accentColor'],
              '#FFFFFF',
            ],
            'circle-radius': 28.0,
            'circle-opacity': 0.36,
            'circle-blur': 0.55,
            'circle-pitch-alignment': 'viewport',
            'circle-pitch-scale': 'viewport',
          },
        ),
        layerBase(
          id: Gta6StyleIds.poiSelectedSymbol,
          type: 'symbol',
          sourceId: Gta6StyleIds.poiSelectedSourceId,
          layout: const <String, Object?>{
            'icon-image': <Object?>['get', 'iconId'],
            'icon-size': 1.0,
            'icon-allow-overlap': true,
            'icon-ignore-placement': true,
            'icon-pitch-alignment': 'viewport',
            'icon-rotation-alignment': 'viewport',
          },
        ),
      ],
    };
  }

  /// Serializes [buildStyleMap] to a JSON string for [MapStyle.json].
  static String buildStyleJson({
    required Gta6MapTheme theme,
    required bool is3d,
    String? baseUrl,
    String? pmTilesUrl,
    String? sourceLayer,
    String? hybridRasterBaseUrl,
    int hybridRasterMinZoom = 9,
    int hybridRasterMaxZoom = 17,
  }) {
    return jsonEncode(
      buildStyleMap(
        theme: theme,
        is3d: is3d,
        baseUrl: baseUrl,
        pmTilesUrl: pmTilesUrl,
        sourceLayer: sourceLayer,
        hybridRasterBaseUrl: hybridRasterBaseUrl,
        hybridRasterMinZoom: hybridRasterMinZoom,
        hybridRasterMaxZoom: hybridRasterMaxZoom,
      ),
    );
  }

  /// Typed building wall color expression shared across 2D and 3D layers.
  static Expression<Color> buildingColorExpression(Gta6MapPalette p) {
    return Expression.select<Color>(
      <(Expression<bool>, Expression<Color>)>[
        (
          Expression.equal(
            Expression.get('building_type'),
            const Literal<String>('mast'),
          ),
          Literal<Color>(p.mastFill),
        ),
        (
          Expression.all(<Expression<bool>>[
            Expression.equal(
              Expression.get('enterable'),
              const Literal<bool>(true),
            ),
            Expression.equal(
              Expression.get('building_type'),
              const Literal<String>('crown'),
            ),
          ]),
          Literal<Color>(p.buildingEnterableHighlight),
        ),
        (
          Expression.equal(
            Expression.get('enterable'),
            const Literal<bool>(true),
          ),
          Literal<Color>(p.buildingEnterable),
        ),
        (
          Expression.equal(
            Expression.get('building_type'),
            const Literal<String>('crown'),
          ),
          Literal<Color>(p.buildingStandardRoof),
        ),
      ],
      fallback: Literal<Color>(p.buildingStandard),
    );
  }

  /// Typed 3D roof color expression creating crisp architectural roof-vs-wall
  /// separation in both Day and Night lighting.
  static Expression<Color> buildingRoofColorExpression(Gta6MapPalette p) {
    return Expression.select<Color>(
      <(Expression<bool>, Expression<Color>)>[
        (
          Expression.equal(
            Expression.get('building_type'),
            const Literal<String>('mast'),
          ),
          Literal<Color>(p.mastRoof),
        ),
        (
          Expression.all(<Expression<bool>>[
            Expression.equal(
              Expression.get('enterable'),
              const Literal<bool>(true),
            ),
            Expression.equal(
              Expression.get('building_type'),
              const Literal<String>('crown'),
            ),
          ]),
          Literal<Color>(p.buildingEnterableHighlight),
        ),
        (
          Expression.equal(
            Expression.get('enterable'),
            const Literal<bool>(true),
          ),
          Literal<Color>(p.buildingEnterableRoof),
        ),
      ],
      fallback: Literal<Color>(p.buildingStandardRoof),
    );
  }

  /// Typed hydrography-aware label color expression so ocean/bay/lake names
  /// carry a distinct water tint compared to land counties and districts.
  static Expression<Color> labelColorExpression({
    required Color landColor,
    required Color waterColor,
  }) {
    return Expression.match<Color>(
      Expression.get('kind'),
      <Object, Expression<Color>>{
        const <String>['ocean', 'major water', 'water']:
            Literal<Color>(waterColor),
      },
      fallback: Literal<Color>(landColor),
    );
  }

  /// Atomically mutates a loaded [StyleController] in a single GPU command
  /// batch via [StyleController.batch], guaranteeing **zero reload and zero
  /// flash** on Day ↔ Night and 2D ↔ 3D toggles while preserving exact camera
  /// center, zoom, pitch, and bearing.
  static Future<void> applyToStyleController(
    StyleController style, {
    required Gta6MapTheme theme,
    required bool is3d,
  }) async {
    final p = Gta6MapPalette.forTheme(theme);
    final buildingColor = buildingColorExpression(p);
    final buildingRoofColor = buildingRoofColorExpression(p);

    await style.batch(() {
      style.transition = const StyleTransition(duration: Duration.zero);

      style.light
        ..anchor = const Literal<LightAnchor>(LightAnchor.map)
        ..position = Literal<List<num>>(p.lightPosition)
        ..color = Literal<Color>(p.lightColor)
        ..intensity = Literal<num>(p.lightIntensity);

      style.sky
        ..skyColor = Literal<Color>(p.skyColor)
        ..horizonColor = Literal<Color>(p.horizonColor);

      style.layers.get<BackgroundStyleLayer>(Gta6StyleIds.background)?.color =
          Literal<Color>(p.ocean);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.shallowWater)?.color =
          Literal<Color>(p.shallowWater);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.land)?.color =
          Literal<Color>(p.land);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.landCoastline)?.color =
          Literal<Color>(p.coastline);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.urban)?.color =
          Literal<Color>(p.urban);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.beach)?.color =
          Literal<Color>(p.beach);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.park)?.color =
          Literal<Color>(p.park);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.paved)?.color =
          Literal<Color>(p.paved);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.pavedOutline)?.color =
          Literal<Color>(p.pavedOutline);

      style.layers.get<LineStyleLayer>(Gta6StyleIds.railBed)?.color =
          Literal<Color>(p.railBed);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.railTies)?.color =
          Literal<Color>(p.railTies);

      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadMinorFill)?.color =
          Literal<Color>(p.minorFill);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadStreetFill)?.color =
          Literal<Color>(p.streetFill);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadMainFill)?.color =
          Literal<Color>(p.mainFill);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadHighwayFill)?.color =
          Literal<Color>(p.highwayFill);

      // Hybrid Day & Night raster layers: atomic zero-flash visibility flip
      final rasterDay =
          style.layers.get<RasterStyleLayer>(Gta6StyleIds.rasterDayLayer);
      if (rasterDay != null) {
        rasterDay.visible = theme == Gta6MapTheme.day;
      }
      final rasterNight =
          style.layers.get<RasterStyleLayer>(Gta6StyleIds.rasterNightLayer);
      if (rasterNight != null) {
        rasterNight.visible = theme == Gta6MapTheme.night;
      }

      // True flat 2D footprints (standard below raster, enterable above) vs. 3D extrusions
      final b2dStd =
          style.layers.get<FillStyleLayer>(Gta6StyleIds.buildings2dStandard);
      if (b2dStd != null) {
        b2dStd
          ..visible = !is3d
          ..color = buildingColor;
      }
      final b2dStdOutline = style.layers
          .get<LineStyleLayer>(Gta6StyleIds.buildings2dStandardOutline);
      if (b2dStdOutline != null) {
        b2dStdOutline
          ..visible = !is3d
          ..color = Literal<Color>(p.buildingStandardOutline);
      }
      final b2dEnt =
          style.layers.get<FillStyleLayer>(Gta6StyleIds.buildings2dEnterable);
      if (b2dEnt != null) {
        b2dEnt
          ..visible = !is3d
          ..color = Literal<Color>(p.buildingEnterable);
      }
      final b2dEntOutline = style.layers
          .get<LineStyleLayer>(Gta6StyleIds.buildings2dEnterableOutline);
      if (b2dEntOutline != null) {
        b2dEntOutline
          ..visible = !is3d
          ..color = Literal<Color>(p.buildingEnterableOutline);
      }

      final b3dBase =
          style.layers.get<LineStyleLayer>(Gta6StyleIds.buildings3dBaseOutline);
      if (b3dBase != null) {
        b3dBase
          ..visible = is3d
          ..color = Expression.select<Color>(
            <(Expression<bool>, Expression<Color>)>[
              (
                Expression.equal(
                  Expression.get('enterable'),
                  const Literal<bool>(true),
                ),
                Literal<Color>(p.buildingEnterableOutline),
              ),
            ],
            fallback: Literal<Color>(p.buildingStandardOutline),
          );
      }
      final b3dLandmarks = style.layers
          .get<FillExtrusionStyleLayer>(Gta6StyleIds.buildings3dLandmarks);
      if (b3dLandmarks != null) {
        b3dLandmarks
          ..visible = is3d
          ..color = buildingColor
          ..roofColor = buildingRoofColor;
      }
      final b3dExtrusion = style.layers
          .get<FillExtrusionStyleLayer>(Gta6StyleIds.buildings3dExtrusion);
      if (b3dExtrusion != null) {
        b3dExtrusion
          ..visible = is3d
          ..color = buildingColor
          ..roofColor = buildingRoofColor;
      }

      final overviewLabels =
          style.layers.get<SymbolStyleLayer>(Gta6StyleIds.overviewLabels);
      if (overviewLabels != null) {
        overviewLabels
          ..textColor = labelColorExpression(
            landColor: p.overviewLabelText,
            waterColor: p.waterLabelText,
          )
          ..textHaloColor = labelColorExpression(
            landColor: p.overviewLabelHalo,
            waterColor: p.waterLabelHalo,
          );
      }
      final cityLabels =
          style.layers.get<SymbolStyleLayer>(Gta6StyleIds.cityLabels);
      if (cityLabels != null) {
        cityLabels
          ..textColor = labelColorExpression(
            landColor: p.cityLabelText,
            waterColor: p.waterLabelText,
          )
          ..textHaloColor = labelColorExpression(
            landColor: p.cityLabelHalo,
            waterColor: p.waterLabelHalo,
          );
      }
      final neighborhoodLabels =
          style.layers.get<SymbolStyleLayer>(Gta6StyleIds.neighborhoodLabels);
      if (neighborhoodLabels != null) {
        neighborhoodLabels
          ..textColor = labelColorExpression(
            landColor: p.neighborhoodLabelText,
            waterColor: p.waterLabelText,
          )
          ..textHaloColor = labelColorExpression(
            landColor: p.neighborhoodLabelHalo,
            waterColor: p.waterLabelHalo,
          );
      }

      // Milestone 4 cluster bubbles adapt atomically to Day vs Night with zero flash
      final clusterHalo =
          style.layers.get<CircleStyleLayer>(Gta6StyleIds.poiClustersHalo);
      if (clusterHalo != null) {
        clusterHalo
          ..color = Literal<Color>(p.clusterHalo)
          ..opacity = Literal<num>(theme == Gta6MapTheme.night ? 0.28 : 0.22);
      }
      final clusterCircle =
          style.layers.get<CircleStyleLayer>(Gta6StyleIds.poiClustersCircle);
      if (clusterCircle != null) {
        clusterCircle
          ..color = Expression.step<Color>(
            Expression.get('point_count').asNumber(),
            Literal<Color>(p.clusterTier1Fill),
            <num, Expression<Color>>{
              10: Literal<Color>(p.clusterTier2Fill),
              50: Literal<Color>(p.clusterTier3Fill),
              200: Literal<Color>(p.clusterTier4Fill),
            },
          )
          ..strokeColor = Literal<Color>(p.clusterStroke);
      }
      final clusterCount =
          style.layers.get<SymbolStyleLayer>(Gta6StyleIds.poiClustersCount);
      if (clusterCount != null) {
        clusterCount.textColor = Literal<Color>(p.clusterText);
      }
    });
  }
}
