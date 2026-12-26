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

  // Road hierarchy: minor -> street -> main -> highway
  static const String roadMinorFill = 'gta6_road_minor_fill';
  static const String roadStreetCasing = 'gta6_road_street_casing';
  static const String roadStreetFill = 'gta6_road_street_fill';
  static const String roadMainCasing = 'gta6_road_main_casing';
  static const String roadMainFill = 'gta6_road_main_fill';
  static const String roadHighwayCasing = 'gta6_road_highway_casing';
  static const String roadHighwayFill = 'gta6_road_highway_fill';
  static const String roadHighwayCenterline = 'gta6_road_highway_centerline';

  // 2D flat building footprints (active when is3d == false: zero edge lean)
  static const String buildings2dFill = 'gta6_buildings_2d_fill';
  static const String buildings2dOutline = 'gta6_buildings_2d_outline';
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

  final Color highwayCasing;
  final Color highwayFill;
  final Color highwayCenterline;
  final Color mainCasing;
  final Color mainFill;
  final Color streetCasing;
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
    required this.highwayCasing,
    required this.highwayFill,
    required this.highwayCenterline,
    required this.mainCasing,
    required this.mainFill,
    required this.streetCasing,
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
    required this.lightColor,
    required this.lightPosition,
    required this.lightIntensity,
    required this.skyColor,
    required this.horizonColor,
  });

  /// Crisp turquoise ocean + bright shallow shelf, warm sand & verdant parks,
  /// warm cream multi-lane highways, light grey urban terrain/streets, muted
  /// slate standard buildings, and unmistakable dark slate-blue enterables.
  static const Gta6MapPalette day = Gta6MapPalette(
    ocean: Color(0xFF2B97B5),
    shallowWater: Color(0xFF47BCD8),
    land: Color(0xFFDCE0D9),
    coastline: Color(0xFF1F7B96),
    urban: Color(0xFFD1D6DC),
    beach: Color(0xFFEBE1BF),
    park: Color(0xFFA2CD96),
    paved: Color(0xFFBCC4CE),
    pavedOutline: Color(0xFF838F9F),
    railBed: Color(0xFF7A8390),
    railTies: Color(0xFFDCE1E7),
    highwayCasing: Color(0xFFC1A368),
    highwayFill: Color(0xFFF7E2B5),
    highwayCenterline: Color(0xFFD6B778),
    mainCasing: Color(0xFFB4BDC7),
    mainFill: Color(0xFFF6F8FA),
    streetCasing: Color(0xFFBEC6CF),
    streetFill: Color(0xFFEAEFF4),
    minorFill: Color(0xFFD8DEE5),
    buildingStandard: Color(0xFF8B99AC),
    buildingStandardRoof: Color(0xFFAEBACC),
    buildingStandardOutline: Color(0xFF647285),
    buildingEnterable: Color(0xFF285684),
    buildingEnterableRoof: Color(0xFF3E77B0),
    buildingEnterableOutline: Color(0xFF18385A),
    buildingEnterableHighlight: Color(0xFF4886C4),
    mastFill: Color(0xFF707D8F),
    mastRoof: Color(0xFFCFD8E2),
    overviewLabelText: Color(0xFFFFFFFF),
    overviewLabelHalo: Color(0xFF10202E),
    cityLabelText: Color(0xFFF8FAFC),
    cityLabelHalo: Color(0xFF132230),
    neighborhoodLabelText: Color(0xFFF1F5F9),
    neighborhoodLabelHalo: Color(0xFF18293A),
    waterLabelText: Color(0xFFC5F2FF),
    waterLabelHalo: Color(0xFF144B63),
    lightColor: Color(0xFFFFF8EC),
    lightPosition: <num>[1.35, 205, 32],
    lightIntensity: 0.46,
    skyColor: Color(0xFF6BC0DF),
    horizonColor: Color(0xFFD5EFF8),
  );

  /// Deep navy land (`#161A2C`), rich indigo ocean (`#2E356B`) & luminous
  /// coastal shallows (`#3A4485`), high-contrast silver-slate highways
  /// (`#7D8498`) and streets (`#60687E`), muted slate standard buildings
  /// (`#384154`), and unmistakable steel-blue enterable buildings (`#3A669E` /
  /// `#5A93D6`).
  static const Gta6MapPalette night = Gta6MapPalette(
    ocean: Color(0xFF2E356B),
    shallowWater: Color(0xFF3A4485),
    land: Color(0xFF161A2C),
    coastline: Color(0xFF46529A),
    urban: Color(0xFF1B2036),
    beach: Color(0xFF232945),
    park: Color(0xFF162839),
    paved: Color(0xFF28304B),
    pavedOutline: Color(0xFF4B577D),
    railBed: Color(0xFF4B5572),
    railTies: Color(0xFF1D2338),
    highwayCasing: Color(0xFF3C4461),
    highwayFill: Color(0xFF7D8498),
    highwayCenterline: Color(0xFFAAB2C8),
    mainCasing: Color(0xFF2E3650),
    mainFill: Color(0xFF6E768E),
    streetCasing: Color(0xFF242B42),
    streetFill: Color(0xFF60687E),
    minorFill: Color(0xFF464E66),
    buildingStandard: Color(0xFF384154),
    buildingStandardRoof: Color(0xFF4E5974),
    buildingStandardOutline: Color(0xFF232A3A),
    buildingEnterable: Color(0xFF3A669E),
    buildingEnterableRoof: Color(0xFF5A93D6),
    buildingEnterableOutline: Color(0xFF5A93D6),
    buildingEnterableHighlight: Color(0xFF6CA5E8),
    mastFill: Color(0xFF4E5B78),
    mastRoof: Color(0xFF8396B8),
    overviewLabelText: Color(0xFFF3F6FF),
    overviewLabelHalo: Color(0xFF0C0F1F),
    cityLabelText: Color(0xFFE8EFFF),
    cityLabelHalo: Color(0xFF0D1124),
    neighborhoodLabelText: Color(0xFFD6E2FF),
    neighborhoodLabelHalo: Color(0xFF0E1328),
    waterLabelText: Color(0xFF8FB0F2),
    waterLabelHalo: Color(0xFF141B3E),
    lightColor: Color(0xFFC9DEFF),
    lightPosition: <num>[1.3, 218, 36],
    lightIntensity: 0.54,
    skyColor: Color(0xFF131836),
    horizonColor: Color(0xFF2B3466),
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
  }) {
    final p = Gta6MapPalette.forTheme(theme);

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
              9.5,
              0.8,
              15.0,
              1.9,
            ],
            'line-opacity': 0.52,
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
        // 5. Railways (302 polylines: bed + dashed crosstie track detailing)
        layerBase(
          id: Gta6StyleIds.railBed,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 11.4,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'rail',
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.railBed),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.5],
              <Object?>['zoom'],
              11.4,
              1.0,
              15.0,
              2.8,
              18.0,
              5.0,
            ],
            'line-opacity': 0.85,
          },
        ),
        layerBase(
          id: Gta6StyleIds.railTies,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 12.2,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'rail',
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.railTies),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.5],
              <Object?>['zoom'],
              12.2,
              0.7,
              15.0,
              1.6,
              18.0,
              2.8,
            ],
            'line-dasharray': const <num>[2.2, 2.2],
            'line-opacity': 0.9,
          },
        ),
        // 6. Road Hierarchy (minor -> street -> main -> highway, round joins/caps)
        layerBase(
          id: Gta6StyleIds.roadMinorFill,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 12.6,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'minor'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.minorFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              12.6,
              0.7,
              15.0,
              2.4,
              18.0,
              6.0,
            ],
            'line-opacity': 0.85,
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadStreetCasing,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 12.0,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'street'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.streetCasing),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              12.0,
              1.2,
              15.0,
              4.6,
              18.0,
              12.5,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadStreetFill,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 12.0,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'street'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.streetFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              12.0,
              0.75,
              15.0,
              3.2,
              18.0,
              10.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadMainCasing,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 10.8,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'main'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.mainCasing),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              10.8,
              1.5,
              14.0,
              5.4,
              18.0,
              16.5,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadMainFill,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 10.8,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'main'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.mainFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              10.8,
              0.95,
              14.0,
              3.8,
              18.0,
              13.5,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadHighwayCasing,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'highway'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayCasing),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              9.5,
              2.0,
              13.0,
              6.2,
              17.5,
              20.0,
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
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              9.5,
              1.2,
              13.0,
              4.4,
              17.5,
              16.5,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadHighwayCenterline,
          type: 'line',
          sourceId: Gta6StyleIds.baseSourceId,
          minZoom: 13.4,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'highway'],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayCenterline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.4,
              0.6,
              17.5,
              1.6,
            ],
            'line-dasharray': const <num>[3, 3],
          },
        ),
        // 7A. True Flat 2D Buildings (sorted by min_height so stepped towers stack cleanly)
        layerBase(
          id: Gta6StyleIds.buildings2dFill,
          type: 'fill',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 11.8,
          visible: !is3d,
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
          id: Gta6StyleIds.buildings2dOutline,
          type: 'line',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 12.4,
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
              12.4,
              0.45,
              16.5,
              1.25,
            ],
            'line-opacity': 0.82,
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
              16.5,
              2.4,
            ],
            'line-opacity': 0.96,
          },
        ),
        // 7B. True 3D Extruded Buildings (zoom-culled LOD for 60 FPS)
        layerBase(
          id: Gta6StyleIds.buildings3dBaseOutline,
          type: 'line',
          sourceId: Gta6StyleIds.buildingsSourceId,
          minZoom: 12.0,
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
              2.4,
              1.0,
            ],
            'line-opacity': 0.88,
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
          minZoom: 9.4,
          maxZoom: 13.5,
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
              9.6,
              11.0,
              12.2,
              15.0,
            ],
            'text-transform': 'uppercase',
            'text-letter-spacing': 0.14,
            'text-max-width': 9,
            'text-padding': 10,
            'text-allow-overlap': false,
            'text-ignore-placement': false,
          },
          paint: <String, Object?>{
            'text-color': labelColorJson(p.overviewLabelText),
            'text-halo-color': labelHaloJson(p.overviewLabelHalo),
            'text-halo-width': 2.0,
            'text-halo-blur': 0.6,
            'text-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.6,
              1.0,
              13.4,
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
  }) {
    return jsonEncode(
      buildStyleMap(
        theme: theme,
        is3d: is3d,
        baseUrl: baseUrl,
        pmTilesUrl: pmTilesUrl,
        sourceLayer: sourceLayer,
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
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadStreetCasing)?.color =
          Literal<Color>(p.streetCasing);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadStreetFill)?.color =
          Literal<Color>(p.streetFill);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadMainCasing)?.color =
          Literal<Color>(p.mainCasing);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadMainFill)?.color =
          Literal<Color>(p.mainFill);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadHighwayCasing)?.color =
          Literal<Color>(p.highwayCasing);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadHighwayFill)?.color =
          Literal<Color>(p.highwayFill);
      style.layers
          .get<LineStyleLayer>(Gta6StyleIds.roadHighwayCenterline)
          ?.color = Literal<Color>(p.highwayCenterline);

      // True flat 2D footprints vs. 3D extrusions
      final b2dFill =
          style.layers.get<FillStyleLayer>(Gta6StyleIds.buildings2dFill);
      if (b2dFill != null) {
        b2dFill
          ..visible = !is3d
          ..color = buildingColor;
      }
      final b2dOutline =
          style.layers.get<LineStyleLayer>(Gta6StyleIds.buildings2dOutline);
      if (b2dOutline != null) {
        b2dOutline
          ..visible = !is3d
          ..color = Literal<Color>(p.buildingStandardOutline);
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
    });
  }
}
