import 'dart:convert';
import 'dart:ui';
import 'package:maplibre/maplibre.dart';

/// Visual lighting/time-of-day theme for the GTA 6 MapLibre vector map.
enum Gta6MapTheme {
  day,
  night,
}

/// Canonical layer & source identifiers shared between the MapLibre Style JSON
/// builder and live [StyleController] mutations (zero-flash Day/Night and
/// flat-2D/extruded-3D transitions).
abstract final class Gta6StyleIds {
  static const String sourceId = 'gta6_vector_source';

  static const String background = 'gta6_ocean_bg';
  static const String land = 'gta6_land_fill';
  static const String landCoastline = 'gta6_land_coastline';
  static const String beach = 'gta6_beach_fill';
  static const String park = 'gta6_park_fill';
  static const String tarmac = 'gta6_airport_tarmac';
  static const String runway = 'gta6_airport_runway';
  static const String runwayMarkings = 'gta6_airport_runway_markings';
  static const String waterway = 'gta6_waterway_fill';
  static const String waterwayOutline = 'gta6_waterway_outline';
  static const String pool = 'gta6_resort_pool_fill';
  static const String pier = 'gta6_marina_pier_line';

  static const String roadLocalCasing = 'gta6_road_local_casing';
  static const String roadLocalFill = 'gta6_road_local_fill';
  static const String roadArterialCasing = 'gta6_road_arterial_casing';
  static const String roadArterialFill = 'gta6_road_arterial_fill';
  static const String roadHighwayCasing = 'gta6_road_highway_casing';
  static const String roadHighwayFill = 'gta6_road_highway_fill';
  static const String roadHighwayCenterline = 'gta6_road_highway_centerline';
  static const String roadBridgeShadow = 'gta6_road_bridge_shadow';
  static const String roadBridgeCasing = 'gta6_road_bridge_casing';
  static const String roadBridgeFill = 'gta6_road_bridge_fill';
  static const String roadBridgeCenterline = 'gta6_road_bridge_centerline';

  // 2D flat footprints (active at pitch 0° to prevent extrusion edge lean)
  static const String buildings2dFill = 'gta6_buildings_2d_fill';
  static const String buildings2dOutline = 'gta6_buildings_2d_outline';
  static const String buildings2dEnterableOutline =
      'gta6_buildings_2d_enterable_outline';

  // 3D extrusions (active in 3D mode with roof vs. wall shading & lighting)
  static const String buildings3dBaseOutline = 'gta6_buildings_3d_base_outline';
  static const String buildings3dExtrusion = 'gta6_buildings_3d_extrusion';

  // Collision-free zoom-tiered symbol layers
  static const String regionLabels = 'gta6_region_labels';
  static const String districtLabels = 'gta6_district_labels';

  /// Verified public MapLibre PBF glyph server.
  static const String glyphsUrl =
      'https://demotiles.maplibre.org/font/{fontstack}/{range}.pbf';

  /// Verified HTTP 200 font stacks on `demotiles.maplibre.org`.
  /// Single-font arrays prevent comma-joined fontstack 404s.
  static const List<String> regionFontStack = <String>['Open Sans Semibold'];
  static const List<String> districtFontStack = <String>['Noto Sans Bold'];
}

/// Complete cartographic color & directional lighting specification for one
/// GTA 6 map theme (Day or Night).
class Gta6MapPalette {
  final Color ocean;
  final Color land;
  final Color coastline;
  final Color beach;
  final Color park;
  final Color tarmac;
  final Color runway;
  final Color runwayMarking;
  final Color waterway;
  final Color waterwayOutline;
  final Color pool;
  final Color pier;

  final Color highwayCasing;
  final Color highwayFill;
  final Color highwayCenterline;
  final Color arterialCasing;
  final Color arterialFill;
  final Color localCasing;
  final Color localFill;
  final Color bridgeShadow;

  final Color buildingStandard;
  final Color buildingStandardRoof;
  final Color buildingStandardOutline;
  final Color buildingEnterable;
  final Color buildingEnterableRoof;
  final Color buildingEnterableOutline;
  final Color buildingEnterableHighlight;
  final Color helipadFill;
  final Color helipadRoof;

  final Color regionLabelText;
  final Color regionLabelHalo;
  final Color districtLabelText;
  final Color districtLabelHalo;

  final Color lightColor;
  final List<num> lightPosition;
  final double lightIntensity;
  final Color skyColor;
  final Color horizonColor;

  const Gta6MapPalette({
    required this.ocean,
    required this.land,
    required this.coastline,
    required this.beach,
    required this.park,
    required this.tarmac,
    required this.runway,
    required this.runwayMarking,
    required this.waterway,
    required this.waterwayOutline,
    required this.pool,
    required this.pier,
    required this.highwayCasing,
    required this.highwayFill,
    required this.highwayCenterline,
    required this.arterialCasing,
    required this.arterialFill,
    required this.localCasing,
    required this.localFill,
    required this.bridgeShadow,
    required this.buildingStandard,
    required this.buildingStandardRoof,
    required this.buildingStandardOutline,
    required this.buildingEnterable,
    required this.buildingEnterableRoof,
    required this.buildingEnterableOutline,
    required this.buildingEnterableHighlight,
    required this.helipadFill,
    required this.helipadRoof,
    required this.regionLabelText,
    required this.regionLabelHalo,
    required this.districtLabelText,
    required this.districtLabelHalo,
    required this.lightColor,
    required this.lightPosition,
    required this.lightIntensity,
    required this.skyColor,
    required this.horizonColor,
  });

  /// Crisp turquoise ocean, warm cream highways, light grey streets/terrain,
  /// muted slate standard buildings with lighter architectural roofs, and
  /// distinct darker slate-blue enterable buildings.
  static const Gta6MapPalette day = Gta6MapPalette(
    ocean: Color(0xFF2E9BB8),
    land: Color(0xFFD7DCE1),
    coastline: Color(0xFF217D98),
    beach: Color(0xFFE9DFBD),
    park: Color(0xFFA2CC97),
    tarmac: Color(0xFFC5CCD4),
    runway: Color(0xFF8E97A4),
    runwayMarking: Color(0xFFF3F6FA),
    waterway: Color(0xFF39AAC7),
    waterwayOutline: Color(0xFF2587A3),
    pool: Color(0xFF56CCE8),
    pier: Color(0xFFB59F7E),
    highwayCasing: Color(0xFFC4A76E),
    highwayFill: Color(0xFFF6E0B2),
    highwayCenterline: Color(0xFFD9BC7E),
    arterialCasing: Color(0xFFB6BFC9),
    arterialFill: Color(0xFFF4F6F8),
    localCasing: Color(0xFFC0C7D0),
    localFill: Color(0xFFE7EBF0),
    bridgeShadow: Color(0xFF8C96A5),
    buildingStandard: Color(0xFF8997A9),
    buildingStandardRoof: Color(0xFFADB9C7),
    buildingStandardOutline: Color(0xFF667386),
    buildingEnterable: Color(0xFF2A5885),
    buildingEnterableRoof: Color(0xFF3E76AD),
    buildingEnterableOutline: Color(0xFF1A3A5C),
    buildingEnterableHighlight: Color(0xFF4782BC),
    helipadFill: Color(0xFF687688),
    helipadRoof: Color(0xFFC5CFD9),
    regionLabelText: Color(0xFFFFFFFF),
    regionLabelHalo: Color(0xFF132230),
    districtLabelText: Color(0xFFF8FAFC),
    districtLabelHalo: Color(0xFF162534),
    lightColor: Color(0xFFFFF8EC),
    lightPosition: <num>[1.35, 205, 32],
    lightIntensity: 0.46,
    skyColor: Color(0xFF6EC0DF),
    horizonColor: Color(0xFFD4EFF8),
  );

  /// Deep navy land (`#161A2C`), rich indigo ocean/canals (`#2E356B`–`#394078`),
  /// cool light-slate highways (`#7D8498`) and streets (`#60687E`) that pop
  /// sharply against dark blocks, muted slate standard buildings (`#384154`),
  /// and unmistakable steel-blue enterable buildings (`#3A669E` / `#5A93D6`).
  static const Gta6MapPalette night = Gta6MapPalette(
    ocean: Color(0xFF2E356B),
    land: Color(0xFF161A2C),
    coastline: Color(0xFF444E91),
    beach: Color(0xFF212640),
    park: Color(0xFF172738),
    tarmac: Color(0xFF1E243B),
    runway: Color(0xFF2F3752),
    runwayMarking: Color(0xFF8A95B5),
    waterway: Color(0xFF394078),
    waterwayOutline: Color(0xFF252B57),
    pool: Color(0xFF3FA6D6),
    pier: Color(0xFF4B5570),
    highwayCasing: Color(0xFF3C4461),
    highwayFill: Color(0xFF7D8498),
    highwayCenterline: Color(0xFFA8B0C6),
    arterialCasing: Color(0xFF2D344C),
    arterialFill: Color(0xFF6C748A),
    localCasing: Color(0xFF242B40),
    localFill: Color(0xFF60687E),
    bridgeShadow: Color(0xFF0B0E1A),
    buildingStandard: Color(0xFF384154),
    buildingStandardRoof: Color(0xFF4D5872),
    buildingStandardOutline: Color(0xFF232A3A),
    buildingEnterable: Color(0xFF3A669E),
    buildingEnterableRoof: Color(0xFF5A93D6),
    buildingEnterableOutline: Color(0xFF5A93D6),
    buildingEnterableHighlight: Color(0xFF6CA5E8),
    helipadFill: Color(0xFF4A5670),
    helipadRoof: Color(0xFF7A8BA8),
    regionLabelText: Color(0xFFF3F6FF),
    regionLabelHalo: Color(0xFF0C0F1F),
    districtLabelText: Color(0xFFE5ECFF),
    districtLabelHalo: Color(0xFF0E1226),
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

/// Builds reusable MapLibre Style Spec v8 JSON documents AND performs atomic
/// single-frame paint/visibility/light updates on a live [StyleController].
class Gta6MapStyleBuilder {
  const Gta6MapStyleBuilder._();

  /// Builds a complete MapLibre Style Spec v8 JSON object.
  ///
  /// For Milestone 1, pass the decoded GeoJSON FeatureCollection via
  /// [inlineGeoJson]. For Milestone 2, pass [pmTilesUrl] (e.g.
  /// `pmtiles://https://.../leonida.pmtiles`) with an optional [sourceLayer]
  /// to seamlessly swap to full-island vector tiles using the exact same layers.
  static Map<String, Object?> buildStyleMap({
    required Gta6MapTheme theme,
    required bool is3d,
    Map<String, Object?>? inlineGeoJson,
    String? pmTilesUrl,
    String? sourceLayer,
  }) {
    final p = Gta6MapPalette.forTheme(theme);

    final Map<String, Object?> sourceSpec;
    if (pmTilesUrl != null && pmTilesUrl.isNotEmpty) {
      sourceSpec = <String, Object?>{
        'type': 'vector',
        'url': pmTilesUrl,
      };
    } else {
      sourceSpec = <String, Object?>{
        'type': 'geojson',
        'data': inlineGeoJson ??
            const <String, Object?>{
              'type': 'FeatureCollection',
              'features': <Object?>[],
            },
        'maxzoom': 18,
        'tolerance': 0.15,
      };
    }

    Map<String, Object?> layerBase({
      required String id,
      required String type,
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
        if (type != 'background') 'source': Gta6StyleIds.sourceId,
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
          <Object?>['==', <Object?>['get', 'building_type'], 'helipad'],
          Gta6MapPalette.hex(p.helipadFill),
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
          <Object?>['==', <Object?>['get', 'building_type'], 'helipad'],
          Gta6MapPalette.hex(p.helipadRoof),
          <Object?>['==', <Object?>['get', 'enterable'], true],
          <Object?>[
            'case',
            <Object?>['==', <Object?>['get', 'building_type'], 'crown'],
            Gta6MapPalette.hex(p.buildingEnterableHighlight),
            Gta6MapPalette.hex(p.buildingEnterableRoof),
          ],
          Gta6MapPalette.hex(p.buildingStandardRoof),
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
        Gta6StyleIds.sourceId: sourceSpec,
      },
      'layers': <Map<String, Object?>>[
        // 1. Ocean background
        layerBase(
          id: Gta6StyleIds.background,
          type: 'background',
          paint: <String, Object?>{
            'background-color': Gta6MapPalette.hex(p.ocean),
          },
        ),
        // 2. Landmass & coastline
        layerBase(
          id: Gta6StyleIds.land,
          type: 'fill',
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
              9,
              1.0,
              15,
              2.2,
            ],
            'line-opacity': 0.55,
          },
        ),
        // 3. Coastal beaches, parks, and airport apron/runways
        layerBase(
          id: Gta6StyleIds.beach,
          type: 'fill',
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'beach',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.beach),
          },
        ),
        layerBase(
          id: Gta6StyleIds.park,
          type: 'fill',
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
          id: Gta6StyleIds.tarmac,
          type: 'fill',
          minZoom: 10.5,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'tarmac',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.tarmac),
          },
        ),
        layerBase(
          id: Gta6StyleIds.runway,
          type: 'line',
          minZoom: 10.5,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'runway',
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.runway),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              10.5,
              2.0,
              14,
              10.0,
              17,
              26.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.runwayMarkings,
          type: 'line',
          minZoom: 12.5,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'runway',
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.runwayMarking),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.5,
              0.7,
              16,
              1.6,
            ],
            'line-dasharray': const <num>[4, 4],
            'line-opacity': 0.85,
          },
        ),
        // 4. Rivers, canals, resort pools & marina piers
        layerBase(
          id: Gta6StyleIds.waterway,
          type: 'fill',
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'waterway',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.waterway),
          },
        ),
        layerBase(
          id: Gta6StyleIds.waterwayOutline,
          type: 'line',
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'waterway',
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.waterwayOutline),
            'line-width': 1.2,
            'line-opacity': 0.7,
          },
        ),
        layerBase(
          id: Gta6StyleIds.pool,
          type: 'fill',
          minZoom: 13.5,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'pool',
          ],
          paint: <String, Object?>{
            'fill-color': Gta6MapPalette.hex(p.pool),
          },
        ),
        layerBase(
          id: Gta6StyleIds.pier,
          type: 'line',
          minZoom: 13.0,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'pier',
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.pier),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              13,
              1.2,
              16.5,
              4.2,
            ],
          },
        ),
        // 5. Road hierarchy: Local -> Arterial -> Highway -> Elevated Bridges
        layerBase(
          id: Gta6StyleIds.roadLocalCasing,
          type: 'line',
          minZoom: 12.2,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'local'],
            <Object?>['!=', <Object?>['get', 'bridge'], true],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.localCasing),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              12.5,
              1.6,
              15,
              5.2,
              17.5,
              12.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadLocalFill,
          type: 'line',
          minZoom: 12.2,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'local'],
            <Object?>['!=', <Object?>['get', 'bridge'], true],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.localFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              12.5,
              0.9,
              15,
              3.6,
              17.5,
              9.5,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadArterialCasing,
          type: 'line',
          minZoom: 11.0,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'arterial'],
            <Object?>['!=', <Object?>['get', 'bridge'], true],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.arterialCasing),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              11,
              1.8,
              14,
              5.4,
              17,
              15.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadArterialFill,
          type: 'line',
          minZoom: 11.0,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'arterial'],
            <Object?>['!=', <Object?>['get', 'bridge'], true],
          ],
          layout: const <String, Object?>{
            'line-cap': 'round',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.arterialFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              11,
              1.1,
              14,
              3.8,
              17,
              12.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadHighwayCasing,
          type: 'line',
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'highway'],
            <Object?>['!=', <Object?>['get', 'bridge'], true],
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
              2.2,
              13,
              6.5,
              16.5,
              19.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadHighwayFill,
          type: 'line',
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'highway'],
            <Object?>['!=', <Object?>['get', 'bridge'], true],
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
              1.3,
              13,
              4.6,
              16.5,
              15.5,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadHighwayCenterline,
          type: 'line',
          minZoom: 13.5,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'highway'],
            <Object?>['!=', <Object?>['get', 'bridge'], true],
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayCenterline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.5,
              0.6,
              17,
              1.6,
            ],
            'line-dasharray': const <num>[3, 3],
          },
        ),
        // Elevated overpasses & causeway bridges
        layerBase(
          id: Gta6StyleIds.roadBridgeShadow,
          type: 'line',
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'bridge'], true],
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.bridgeShadow),
            'line-opacity': 0.5,
            'line-translate': const <num>[2.5, 2.5],
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              10,
              2.6,
              13.5,
              7.5,
              16.5,
              21.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadBridgeCasing,
          type: 'line',
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'bridge'], true],
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayCasing),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              10,
              2.4,
              13.5,
              7.0,
              16.5,
              19.5,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadBridgeFill,
          type: 'line',
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'bridge'], true],
          ],
          layout: const <String, Object?>{
            'line-cap': 'butt',
            'line-join': 'round',
          },
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayFill),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['exponential', 1.6],
              <Object?>['zoom'],
              10,
              1.4,
              13.5,
              5.0,
              16.5,
              16.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.roadBridgeCenterline,
          type: 'line',
          minZoom: 13.5,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'road'],
            <Object?>['==', <Object?>['get', 'road_type'], 'highway'],
            <Object?>['==', <Object?>['get', 'bridge'], true],
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.highwayCenterline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.5,
              0.6,
              17,
              1.6,
            ],
            'line-dasharray': const <num>[3, 3],
          },
        ),
        // 6A. True Flat 2D Buildings (sorted by min_height so stepped crowns & helipads stack cleanly)
        layerBase(
          id: Gta6StyleIds.buildings2dFill,
          type: 'fill',
          minZoom: 12.0,
          visible: !is3d,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'building',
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
            'fill-antialias': true,
          },
        ),
        layerBase(
          id: Gta6StyleIds.buildings2dOutline,
          type: 'line',
          minZoom: 12.5,
          visible: !is3d,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'building'],
            <Object?>['!=', <Object?>['get', 'enterable'], true],
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.buildingStandardOutline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.5,
              0.5,
              16.5,
              1.3,
            ],
            'line-opacity': 0.85,
          },
        ),
        layerBase(
          id: Gta6StyleIds.buildings2dEnterableOutline,
          type: 'line',
          minZoom: 12.2,
          visible: !is3d,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'building'],
            <Object?>['==', <Object?>['get', 'enterable'], true],
          ],
          paint: <String, Object?>{
            'line-color': Gta6MapPalette.hex(p.buildingEnterableOutline),
            'line-width': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.2,
              1.1,
              16.5,
              2.3,
            ],
            'line-opacity': 0.95,
          },
        ),
        // 6B. True 3D Extruded Buildings (distinct roof vs. wall shading + grounded outlines)
        layerBase(
          id: Gta6StyleIds.buildings3dBaseOutline,
          type: 'line',
          minZoom: 12.2,
          visible: is3d,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'building'],
            <Object?>[
              '==',
              <Object?>['coalesce', <Object?>['get', 'min_height'], 0],
              0,
            ],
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
              1.1,
            ],
            'line-opacity': 0.9,
          },
        ),
        layerBase(
          id: Gta6StyleIds.buildings3dExtrusion,
          type: 'fill-extrusion',
          minZoom: 12.0,
          visible: is3d,
          filter: const <Object?>[
            '==',
            <Object?>['get', 'class'],
            'building',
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
            'fill-extrusion-opacity': 0.96,
            'fill-extrusion-opacity-transition': const <String, Object?>{
              'duration': 220,
              'delay': 0,
            },
            'fill-extrusion-vertical-gradient': true,
          },
        ),
        // 7. Collision-free zoom-tiered labels (native MapLibre SymbolLayer)
        layerBase(
          id: Gta6StyleIds.regionLabels,
          type: 'symbol',
          minZoom: 9.0,
          maxZoom: 13.7,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'label'],
            <Object?>['==', <Object?>['get', 'tier'], 'region'],
          ],
          layout: const <String, Object?>{
            'text-field': <Object?>['get', 'name'],
            'text-font': Gta6StyleIds.regionFontStack,
            'text-size': <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              9.5,
              11.5,
              12.5,
              15.5,
            ],
            'text-transform': 'uppercase',
            'text-letter-spacing': 0.14,
            'text-max-width': 9,
            'text-padding': 10,
            'text-allow-overlap': false,
            'text-ignore-placement': false,
          },
          paint: <String, Object?>{
            'text-color': Gta6MapPalette.hex(p.regionLabelText),
            'text-halo-color': Gta6MapPalette.hex(p.regionLabelHalo),
            'text-halo-width': 2.0,
            'text-halo-blur': 0.6,
            'text-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              12.8,
              1.0,
              13.6,
              0.0,
            ],
          },
        ),
        layerBase(
          id: Gta6StyleIds.districtLabels,
          type: 'symbol',
          minZoom: 13.2,
          maxZoom: 18.5,
          filter: const <Object?>[
            'all',
            <Object?>['==', <Object?>['get', 'class'], 'label'],
            <Object?>['==', <Object?>['get', 'tier'], 'district'],
          ],
          layout: const <String, Object?>{
            'text-field': <Object?>['get', 'name'],
            'text-font': Gta6StyleIds.districtFontStack,
            'text-size': <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.4,
              11.5,
              16.0,
              14.5,
            ],
            'text-letter-spacing': 0.06,
            'text-max-width': 10,
            'text-padding': 8,
            'text-allow-overlap': false,
            'text-ignore-placement': false,
          },
          paint: <String, Object?>{
            'text-color': Gta6MapPalette.hex(p.districtLabelText),
            'text-halo-color': Gta6MapPalette.hex(p.districtLabelHalo),
            'text-halo-width': 1.8,
            'text-halo-blur': 0.5,
            'text-opacity': const <Object?>[
              'interpolate',
              <Object?>['linear'],
              <Object?>['zoom'],
              13.2,
              0.0,
              13.8,
              1.0,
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
    Map<String, Object?>? inlineGeoJson,
    String? pmTilesUrl,
    String? sourceLayer,
  }) {
    return jsonEncode(
      buildStyleMap(
        theme: theme,
        is3d: is3d,
        inlineGeoJson: inlineGeoJson,
        pmTilesUrl: pmTilesUrl,
        sourceLayer: sourceLayer,
      ),
    );
  }

  /// Typed building wall color expression shared between 2D and 3D.
  static Expression<Color> buildingColorExpression(Gta6MapPalette p) {
    return Expression.select<Color>(
      <(Expression<bool>, Expression<Color>)>[
        (
          Expression.equal(
            Expression.get('building_type'),
            const Literal<String>('helipad'),
          ),
          Literal<Color>(p.helipadFill),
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

  /// Typed 3D roof color expression creating distinct architectural roof vs.
  /// wall separation in both Day and Night lighting.
  static Expression<Color> buildingRoofColorExpression(Gta6MapPalette p) {
    return Expression.select<Color>(
      <(Expression<bool>, Expression<Color>)>[
        (
          Expression.equal(
            Expression.get('building_type'),
            const Literal<String>('helipad'),
          ),
          Literal<Color>(p.helipadRoof),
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

      style.layers.get<FillStyleLayer>(Gta6StyleIds.land)?.color =
          Literal<Color>(p.land);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.landCoastline)?.color =
          Literal<Color>(p.coastline);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.beach)?.color =
          Literal<Color>(p.beach);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.park)?.color =
          Literal<Color>(p.park);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.tarmac)?.color =
          Literal<Color>(p.tarmac);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.runway)?.color =
          Literal<Color>(p.runway);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.runwayMarkings)?.color =
          Literal<Color>(p.runwayMarking);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.waterway)?.color =
          Literal<Color>(p.waterway);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.waterwayOutline)?.color =
          Literal<Color>(p.waterwayOutline);
      style.layers.get<FillStyleLayer>(Gta6StyleIds.pool)?.color =
          Literal<Color>(p.pool);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.pier)?.color =
          Literal<Color>(p.pier);

      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadLocalCasing)?.color =
          Literal<Color>(p.localCasing);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadLocalFill)?.color =
          Literal<Color>(p.localFill);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadArterialCasing)?.color =
          Literal<Color>(p.arterialCasing);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadArterialFill)?.color =
          Literal<Color>(p.arterialFill);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadHighwayCasing)?.color =
          Literal<Color>(p.highwayCasing);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadHighwayFill)?.color =
          Literal<Color>(p.highwayFill);
      style.layers
          .get<LineStyleLayer>(Gta6StyleIds.roadHighwayCenterline)
          ?.color = Literal<Color>(p.highwayCenterline);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadBridgeShadow)?.color =
          Literal<Color>(p.bridgeShadow);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadBridgeCasing)?.color =
          Literal<Color>(p.highwayCasing);
      style.layers.get<LineStyleLayer>(Gta6StyleIds.roadBridgeFill)?.color =
          Literal<Color>(p.highwayFill);
      style.layers
          .get<LineStyleLayer>(Gta6StyleIds.roadBridgeCenterline)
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
      final b3dExtrusion = style.layers
          .get<FillExtrusionStyleLayer>(Gta6StyleIds.buildings3dExtrusion);
      if (b3dExtrusion != null) {
        b3dExtrusion
          ..visible = is3d
          ..color = buildingColor
          ..roofColor = buildingRoofColor;
      }

      final regionLabels =
          style.layers.get<SymbolStyleLayer>(Gta6StyleIds.regionLabels);
      if (regionLabels != null) {
        regionLabels
          ..textColor = Literal<Color>(p.regionLabelText)
          ..textHaloColor = Literal<Color>(p.regionLabelHalo);
      }
      final districtLabels =
          style.layers.get<SymbolStyleLayer>(Gta6StyleIds.districtLabels);
      if (districtLabels != null) {
        districtLabels
          ..textColor = Literal<Color>(p.districtLabelText)
          ..textHaloColor = Literal<Color>(p.districtLabelHalo);
      }
    });
  }
}
