import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

/// Clean-room generator for `assets/data/gta6_vector_prototype.geojson`.
///
/// Authors all geometry in native GTA 6 meter coordinates `(gameX, gameY)`
/// (`+X` East, `+Y` North) and projects every vertex using the exact same
/// equatorial inverse Web Mercator formula as [GameCoordinateProjection.gta6].
///
/// Run from `game_companion_sdk/`:
/// ```bash
/// dart run tools/generate_gta6_vector_prototype.dart
/// ```
void main() {
  final features = <Map<String, Object?>>[];

  // ---------------------------------------------------------------------------
  // 1. MACRO LEONIDA ISLAND + LEONIDA KEYS SILHOUETTE (Overview Zoom 9..13)
  // ---------------------------------------------------------------------------
  features.add(_polygonFeature(
    id: 'leonida_mainland',
    properties: const {'class': 'land', 'name': 'Leonida Mainland'},
    ring: const [
      (-8600, 9600),
      (-5400, 10600),
      (-1400, 10800),
      (2200, 9600),
      (3400, 7000),
      (3100, 4200),
      (2900, 1400),
      (2500, -400),
      // Vice Bay indentation on the east coast (Downtown Vice sits on west shore)
      (2450, -900),
      (2430, -1450),
      (2410, -2100),
      (2360, -2650),
      (1950, -3400),
      (800, -4300),
      (-1200, -4900),
      (-4100, -5200),
      (-6600, -4400),
      (-8200, -2500),
      (-9100, -200),
      (-8400, 1600),
      (-9600, 3400),
      (-9400, 6600),
    ],
  ));

  // Vice Beach barrier island (east of Vice Bay)
  features.add(_polygonFeature(
    id: 'vice_beach_island',
    properties: const {'class': 'land', 'name': 'Vice Beach Barrier Island'},
    ring: const [
      (2920, -680),
      (3440, -760),
      (3540, -1400),
      (3520, -2150),
      (3410, -2780),
      (2960, -2840),
      (2890, -2220),
      (2930, -1520),
      (2910, -1040),
    ],
  ));

  // Starfish Island (mid-bay luxury island between Downtown & Vice Beach)
  features.add(_polygonFeature(
    id: 'starfish_island',
    properties: const {'class': 'land', 'name': 'Starfish Island'},
    ring: const [
      (2575, -1490),
      (2755, -1465),
      (2835, -1560),
      (2825, -1725),
      (2715, -1790),
      (2580, -1750),
      (2540, -1620),
    ],
  ));

  // Port Marina Peninsula (south-east of Downtown Vice)
  features.add(_polygonFeature(
    id: 'vice_marina_pier_island',
    properties: const {'class': 'land', 'name': 'Bayside Marina Key'},
    ring: const [
      (2510, -2250),
      (2770, -2260),
      (2815, -2440),
      (2740, -2590),
      (2525, -2565),
      (2475, -2400),
    ],
  ));

  // Leonida Keys chain arching southwest
  const keys = <(String, double, double, double, double, double)>[
    ('key_1', -1500, -5650, 420, 140, -22),
    ('key_2', -2350, -6180, 520, 150, -28),
    ('key_3', -3300, -6780, 480, 140, -25),
    ('key_4', -4320, -7320, 560, 160, -18),
    ('key_5', -5420, -7720, 460, 145, -12),
    ('key_6', -6480, -7920, 390, 155, -5),
  ];
  for (final (id, cx, cy, rx, ry, angleDeg) in keys) {
    features.add(_polygonFeature(
      id: id,
      properties: const {'class': 'land', 'name': 'Leonida Key'},
      ring: _ellipseRing(cx, cy, rx, ry, angleDeg, segments: 16),
    ));
  }

  // ---------------------------------------------------------------------------
  // 2. BEACHES, PARKS & URBAN WATERWAYS / CANALS
  // ---------------------------------------------------------------------------
  // Golden Vice Beach sand strip along the eastern Atlantic shore
  features.add(_polygonFeature(
    id: 'vice_beach_sand',
    properties: const {'class': 'beach', 'name': 'Vice Beach Strip'},
    ring: const [
      (3320, -780),
      (3440, -760),
      (3540, -1400),
      (3520, -2150),
      (3410, -2780),
      (3290, -2760),
      (3390, -2140),
      (3410, -1410),
    ],
  ));

  // Parks
  features.add(_polygonFeature(
    id: 'bayfront_park',
    properties: const {'class': 'park', 'name': 'Bayfront Park'},
    ring: const [
      (2150, -1490),
      (2400, -1490),
      (2395, -1730),
      (2150, -1730),
    ],
  ));
  features.add(_polygonFeature(
    id: 'vice_beach_palm_park',
    properties: const {'class': 'park', 'name': 'Ocean Palm Park'},
    ring: const [
      (3190, -1260),
      (3325, -1260),
      (3325, -1510),
      (3190, -1510),
    ],
  ));
  features.add(_polygonFeature(
    id: 'starfish_central_garden',
    properties: const {'class': 'park', 'name': 'Starfish Plaza Gardens'},
    ring: const [
      (2640, -1580),
      (2730, -1580),
      (2730, -1660),
      (2640, -1660),
    ],
  ));
  features.add(_polygonFeature(
    id: 'riverfront_greenway',
    properties: const {'class': 'park', 'name': 'Vice River Greenway'},
    ring: const [
      (1630, -1870),
      (1910, -1870),
      (1910, -1980),
      (1630, -1980),
    ],
  ));
  // Central Lake Leonida (macro inland lake near Ambrosia)
  features.add(_polygonFeature(
    id: 'lake_leonida',
    properties: const {'class': 'waterway', 'name': 'Lake Leonida'},
    ring: _ellipseRing(-2050, 2950, 1250, 920, 12, segments: 24),
  ));

  // Vice River cutting east-west through Downtown Vice into Vice Bay
  features.add(_polygonFeature(
    id: 'vice_river',
    properties: const {'class': 'waterway', 'name': 'Vice River'},
    ring: const [
      (1280, -2030),
      (1620, -2010),
      (1960, -2050),
      (2220, -2020),
      (2435, -1990),
      (2435, -2105),
      (2210, -2135),
      (1940, -2165),
      (1610, -2120),
      (1280, -2140),
    ],
  ));

  // North Downtown Canal
  features.add(_polygonFeature(
    id: 'downtown_north_canal',
    properties: const {'class': 'waterway', 'name': 'Midtown Canal'},
    ring: const [
      (1760, -1120),
      (2445, -1120),
      (2445, -1185),
      (1760, -1185),
    ],
  ));

  // Vice Beach Inner Canal & Marina Slips
  features.add(_polygonFeature(
    id: 'vice_beach_canal',
    properties: const {'class': 'waterway', 'name': 'Vice Beach Canal'},
    ring: const [
      (2975, -960),
      (3035, -960),
      (3035, -2620),
      (2975, -2620),
    ],
  ));
  features.add(_polygonFeature(
    id: 'marina_basin_cut',
    properties: const {'class': 'waterway', 'name': 'Bayside Marina Basin'},
    ring: const [
      (2595, -2340),
      (2755, -2340),
      (2755, -2460),
      (2595, -2460),
    ],
  ));

  // Bayside Marina floating boat piers jutting into the marina basin
  const marinaPiers = <(String, List<(double, double)>)>[
    ('pier_marina_1', [(2615, -2340), (2615, -2415)]),
    ('pier_marina_2', [(2655, -2340), (2655, -2425)]),
    ('pier_marina_3', [(2695, -2340), (2695, -2425)]),
    ('pier_marina_4', [(2735, -2340), (2735, -2410)]),
    ('pier_bayfront_1', [(2395, -1560), (2460, -1560)]),
    ('pier_bayfront_2', [(2395, -1680), (2465, -1680)]),
  ];
  for (final (id, pts) in marinaPiers) {
    features.add(_lineFeature(
      id: id,
      properties: const {'class': 'pier', 'name': 'Marina Pier'},
      points: pts,
    ));
  }

  // Resort swimming pools (Vice Beach & Starfish Island luxury details)
  features.add(_polygonFeature(
    id: 'pool_palm_royale',
    properties: const {'class': 'pool', 'name': 'Palm Royale Pool'},
    ring: _rectRing(3302, -1160, 22, 40),
  ));
  features.add(_polygonFeature(
    id: 'pool_oceanview_hotel',
    properties: const {'class': 'pool', 'name': 'Oceanview Pool'},
    ring: _rectRing(3304, -1720, 20, 36),
  ));
  features.add(_polygonFeature(
    id: 'pool_starfish_villa',
    properties: const {'class': 'pool', 'name': 'Starfish Villa Pool'},
    ring: _rectRing(2685, -1562, 26, 14),
  ));

  // VC International Airport tarmac apron & dual intersecting runways
  features.add(_polygonFeature(
    id: 'vcia_tarmac_apron',
    properties: const {'class': 'tarmac', 'name': 'VCIA Tarmac'},
    ring: const [
      (220, -2480),
      (1080, -2480),
      (1120, -3120),
      (260, -3120),
    ],
  ));
  features.add(_lineFeature(
    id: 'vcia_runway_main',
    properties: const {'class': 'runway', 'name': 'Runway 09/27'},
    points: const [(280, -2960), (1060, -2960)],
  ));
  features.add(_lineFeature(
    id: 'vcia_runway_cross',
    properties: const {'class': 'runway', 'name': 'Runway 14/32'},
    points: const [(340, -2540), (960, -3060)],
  ));

  // ---------------------------------------------------------------------------
  // 3. ROAD HIERARCHY (Macro Highways + Vice City Interchange, Arterials, Grid)
  // ---------------------------------------------------------------------------
  // Macro Leonida highway ring / spines
  features.add(_lineFeature(
    id: 'hw_leonida_west_corridor',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (-6600, 1200),
      (-5400, 3200),
      (-3200, 4800),
      (-1000, 5200),
      (1400, 4000),
      (1820, 1500),
      (1820, -700),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_leonida_south_overseas',
    properties: const {'class': 'road', 'road_type': 'highway', 'bridge': true},
    points: const [
      (1820, -2800),
      (800, -3900),
      (-700, -4950),
      (-1500, -5650),
      (-2350, -6180),
      (-3300, -6780),
      (-4320, -7320),
      (-5420, -7720),
      (-6480, -7920),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_ambrosia_crosscut',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (-6600, 1200),
      (-4200, 1200),
      (-1600, 400),
      (600, -800),
      (1820, -1620),
    ],
  ));

  // North–South Vice Expressway (runs through the district at x = 1820)
  features.add(_lineFeature(
    id: 'hw_vice_ns_north',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (1820, -700),
      (1820, -1480),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_vice_ns_south',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (1820, -1760),
      (1820, -1980),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_vice_ns_river_bridge',
    properties: const {'class': 'road', 'road_type': 'highway', 'bridge': true},
    points: const [
      (1820, -1980),
      (1820, -2180),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_vice_ns_south_ext',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (1820, -2180),
      (1820, -2800),
    ],
  ));

  // Elevated Starfish Causeway Expressway (East–West bridge over Interchange + Bay!)
  features.add(_lineFeature(
    id: 'hw_starfish_ew_west',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (1150, -1620),
      (1680, -1620),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_starfish_interchange_overpass',
    properties: const {'class': 'road', 'road_type': 'highway', 'bridge': true},
    points: const [
      (1680, -1620),
      (1960, -1620),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_starfish_downtown_run',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (1960, -1620),
      (2415, -1620),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_starfish_causeway_bridge_w',
    properties: const {'class': 'road', 'road_type': 'highway', 'bridge': true},
    points: const [
      (2415, -1620),
      (2560, -1620),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_starfish_island_run',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (2560, -1620),
      (2825, -1620),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_starfish_causeway_bridge_e',
    properties: const {'class': 'road', 'road_type': 'highway', 'bridge': true},
    points: const [
      (2825, -1620),
      (2945, -1620),
    ],
  ));
  features.add(_lineFeature(
    id: 'hw_starfish_beach_approach',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: const [
      (2945, -1620),
      (3320, -1620),
    ],
  ));

  // Sweeping Curved Highway Interchange Ramps at (1820, -1620)
  features.add(_lineFeature(
    id: 'ramp_ne_loop',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: _bezierPoints(
      (1820, -1450),
      (1820, -1550),
      (1910, -1620),
      (2010, -1620),
      steps: 12,
    ),
  ));
  features.add(_lineFeature(
    id: 'ramp_nw_loop',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: _bezierPoints(
      (1630, -1620),
      (1730, -1620),
      (1820, -1550),
      (1820, -1450),
      steps: 12,
    ),
  ));
  features.add(_lineFeature(
    id: 'ramp_se_loop',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: _bezierPoints(
      (1820, -1790),
      (1820, -1690),
      (1910, -1620),
      (2010, -1620),
      steps: 12,
    ),
  ));
  features.add(_lineFeature(
    id: 'ramp_sw_clover',
    properties: const {'class': 'road', 'road_type': 'highway'},
    points: _bezierPoints(
      (1630, -1620),
      (1720, -1620),
      (1820, -1700),
      (1820, -1790),
      steps: 12,
    ),
  ));

  // Southern Marina Causeway Bridge
  features.add(_lineFeature(
    id: 'bridge_marina_west',
    properties: const {'class': 'road', 'road_type': 'arterial', 'bridge': true},
    points: const [
      (2385, -2400),
      (2510, -2400),
    ],
  ));
  features.add(_lineFeature(
    id: 'bridge_marina_east',
    properties: const {'class': 'road', 'road_type': 'arterial', 'bridge': true},
    points: const [
      (2790, -2400),
      (2940, -2400),
    ],
  ));

  // Arterial Boulevards (Downtown + Vice Beach Ocean Drive + Riverfront Blvd)
  final arterials = <(String, List<(double, double)>)>[
    ('art_bayshore_ave', [(2360, -820), (2360, -1980), (2360, -2640)]),
    ('art_biscayne_ave', [(2120, -820), (2120, -2640)]),
    ('art_midtown_blvd', [(1520, -1040), (2360, -1040)]),
    ('art_downtown_main', [(1520, -1350), (2360, -1350)]),
    ('art_riverfront_n', [(1480, -1920), (2360, -1920)]),
    ('art_riverfront_s', [(1480, -2220), (2360, -2220)]),
    ('art_south_port', [(1520, -2520), (2360, -2520)]),
    // Vice Beach Island arterials
    ('art_ocean_drive', [(3310, -840), (3360, -1420), (3345, -2140), (3265, -2700)]),
    ('art_collins_ave', [(3145, -840), (3160, -1620), (3140, -2700)]),
    ('art_beach_north', [(2950, -900), (3310, -900)]),
    ('art_beach_south', [(2950, -2680), (3265, -2680)]),
    // Starfish Island loop
    (
      'art_starfish_ring',
      const [
        (2610, -1535),
        (2740, -1525),
        (2780, -1620),
        (2730, -1730),
        (2610, -1705),
        (2590, -1620),
        (2610, -1535),
      ]
    ),
  ];
  for (final (id, pts) in arterials) {
    features.add(_lineFeature(
      id: id,
      properties: const {'class': 'road', 'road_type': 'arterial'},
      points: pts,
    ));
  }

  // Local Urban Street Grid (Downtown & Vice Beach cross-streets)
  final locals = <(String, List<(double, double)>)>[
    ('loc_dt_w1', [(1640, -920), (1640, -1460)]),
    ('loc_dt_w2', [(1640, -1780), (1640, -2520)]),
    ('loc_dt_mid1', [(1970, -920), (1970, -1490)]),
    ('loc_dt_mid2', [(1970, -1760), (1970, -2520)]),
    ('loc_dt_e1', [(2240, -920), (2240, -1480)]),
    ('loc_dt_e2', [(2240, -1760), (2240, -2520)]),
    ('loc_dt_h1', [(1640, -1220), (2360, -1220)]),
    ('loc_dt_h2', [(1970, -1480), (2360, -1480)]),
    ('loc_dt_h3', [(1970, -1770), (2360, -1770)]),
    ('loc_dt_h4', [(1640, -2370), (2360, -2370)]),
    // Vice Beach cross-streets
    ('loc_vb_1', [(3050, -1080), (3330, -1080)]),
    ('loc_vb_2', [(3050, -1240), (3345, -1240)]),
    ('loc_vb_3', [(3050, -1420), (3360, -1420)]),
    ('loc_vb_4', [(3050, -1820), (3350, -1820)]),
    ('loc_vb_5', [(3050, -2020), (3345, -2020)]),
    ('loc_vb_6', [(3050, -2220), (3320, -2220)]),
    ('loc_vb_7', [(3050, -2420), (3295, -2420)]),
    ('loc_vb_canal_rd', [(3065, -900), (3065, -2680)]),
  ];
  for (final (id, pts) in locals) {
    features.add(_lineFeature(
      id: id,
      properties: const {'class': 'road', 'road_type': 'local'},
      points: pts,
    ));
  }

  // ---------------------------------------------------------------------------
  // 4. RICH ARCHITECTURAL BUILDINGS (38+ footprints incl. stepped skyscrapers,
  //    rooftop helipads, and 10 clearly marked `enterable: true` landmarks)
  // ---------------------------------------------------------------------------
  void addRectBuilding({
    required String id,
    required String name,
    required double cx,
    required double cy,
    required double w,
    required double h,
    required double height,
    double minHeight = 0,
    bool enterable = false,
    String buildingType = 'midrise',
    double angleDeg = 0,
  }) {
    features.add(_polygonFeature(
      id: id,
      properties: <String, Object?>{
        'class': 'building',
        'name': name,
        'height': height,
        'min_height': minHeight,
        'enterable': enterable,
        'building_type': buildingType,
      },
      ring: _rectRing(cx, cy, w, h, angleDeg: angleDeg),
    ));
  }

  void addSteppedSkyscraper({
    required String id,
    required String name,
    required double cx,
    required double cy,
    required double baseW,
    required double baseH,
    required double podiumH,
    required double shaftH,
    required double crownH,
    bool enterable = false,
    bool withHelipad = false,
  }) {
    // Tier 1: Podium
    addRectBuilding(
      id: '${id}_podium',
      name: '$name Podium',
      cx: cx,
      cy: cy,
      w: baseW,
      h: baseH,
      height: podiumH,
      minHeight: 0,
      enterable: enterable,
      buildingType: 'skyscraper',
    );
    // Tier 2: Main Tower Shaft
    addRectBuilding(
      id: '${id}_shaft',
      name: name,
      cx: cx,
      cy: cy,
      w: baseW * 0.72,
      h: baseH * 0.72,
      height: shaftH,
      minHeight: podiumH,
      enterable: enterable,
      buildingType: 'skyscraper',
    );
    // Tier 3: Crown
    addRectBuilding(
      id: '${id}_crown',
      name: '$name Crown',
      cx: cx,
      cy: cy,
      w: baseW * 0.46,
      h: baseH * 0.46,
      height: crownH,
      minHeight: shaftH,
      enterable: enterable,
      buildingType: 'crown',
    );
    if (withHelipad) {
      features.add(_polygonFeature(
        id: '${id}_helipad',
        properties: <String, Object?>{
          'class': 'building',
          'name': '$name Helipad',
          'height': crownH + 3.0,
          'min_height': crownH,
          'enterable': false,
          'building_type': 'helipad',
        },
        ring: _ellipseRing(cx, cy, baseW * 0.17, baseH * 0.17, 0, segments: 12),
      ));
    }
  }

  // --- Downtown Vice Skyline (Stepped High-Rises + Enterable Landmarks) ---
  addSteppedSkyscraper(
    id: 'bldg_vice_financial_tower',
    name: 'Vice Financial Plaza',
    cx: 2180,
    cy: -1285,
    baseW: 86,
    baseH: 76,
    podiumH: 20,
    shaftH: 88,
    crownH: 126,
    enterable: false,
    withHelipad: true,
  );
  addSteppedSkyscraper(
    id: 'bldg_vault_tower',
    name: 'Downtown Vault & Exchange',
    cx: 2045,
    cy: -1285,
    baseW: 84,
    baseH: 74,
    podiumH: 18,
    shaftH: 74,
    crownH: 102,
    enterable: true, // Enterable #1
    withHelipad: true,
  );
  addSteppedSkyscraper(
    id: 'bldg_bayfront_spire',
    name: 'Biscayne Trade Center',
    cx: 2300,
    cy: -1285,
    baseW: 78,
    baseH: 72,
    podiumH: 16,
    shaftH: 78,
    crownH: 112,
    enterable: false,
  );
  addSteppedSkyscraper(
    id: 'bldg_horizon_hotel',
    name: 'Vice Horizon Tower',
    cx: 2045,
    cy: -1415,
    baseW: 82,
    baseH: 68,
    podiumH: 16,
    shaftH: 66,
    crownH: 92,
    enterable: false,
  );

  // Downtown Mid-Rises & Enterable Structures
  addRectBuilding(
    id: 'bldg_dt_neon_club',
    name: 'Club Neon Vice',
    cx: 2180,
    cy: -1415,
    w: 74,
    h: 62,
    height: 32,
    enterable: true, // Enterable #2
    buildingType: 'club',
  );
  addRectBuilding(
    id: 'bldg_dt_galleria',
    name: 'Bayfront Galleria',
    cx: 2300,
    cy: -1415,
    w: 72,
    h: 64,
    height: 44,
  );
  addRectBuilding(
    id: 'bldg_dt_auto_showroom',
    name: 'Vice Auto Showroom',
    cx: 2045,
    cy: -1845,
    w: 84,
    h: 64,
    height: 24,
    enterable: true, // Enterable #3
    buildingType: 'showroom',
  );
  addRectBuilding(
    id: 'bldg_dt_river_tower',
    name: 'Riverfront Residences',
    cx: 2180,
    cy: -1845,
    w: 76,
    h: 62,
    height: 62,
  );
  addRectBuilding(
    id: 'bldg_dt_civic_hall',
    name: 'Vice Civic Annex',
    cx: 2300,
    cy: -1845,
    w: 74,
    h: 62,
    height: 38,
  );
  addRectBuilding(
    id: 'bldg_dt_midtown_1',
    name: 'Midtown Block A',
    cx: 2045,
    cy: -975,
    w: 82,
    h: 64,
    height: 48,
  );
  addRectBuilding(
    id: 'bldg_dt_midtown_2',
    name: 'Midtown Block B',
    cx: 2180,
    cy: -975,
    w: 78,
    h: 64,
    height: 54,
  );
  addRectBuilding(
    id: 'bldg_dt_armory',
    name: 'Bayside Tactical Armory',
    cx: 2300,
    cy: -975,
    w: 70,
    h: 60,
    height: 22,
    enterable: true, // Enterable #4
    buildingType: 'armory',
  );
  addRectBuilding(
    id: 'bldg_dt_west_1',
    name: 'Westgate Lofts',
    cx: 1730,
    cy: -1285,
    w: 76,
    h: 64,
    height: 34,
  );
  addRectBuilding(
    id: 'bldg_dt_west_2',
    name: 'Westgate Commerce',
    cx: 1560,
    cy: -1285,
    w: 82,
    h: 66,
    height: 28,
  );
  addRectBuilding(
    id: 'bldg_dt_garage',
    name: 'Riverfront Custom Garage',
    cx: 1730,
    cy: -2295,
    w: 82,
    h: 66,
    height: 20,
    enterable: true, // Enterable #5
    buildingType: 'garage',
  );
  addRectBuilding(
    id: 'bldg_dt_south_1',
    name: 'Southside Warehouse A',
    cx: 2045,
    cy: -2295,
    w: 84,
    h: 64,
    height: 26,
  );
  addRectBuilding(
    id: 'bldg_dt_south_2',
    name: 'Southside Condos',
    cx: 2180,
    cy: -2295,
    w: 76,
    h: 64,
    height: 52,
  );
  addRectBuilding(
    id: 'bldg_dt_south_3',
    name: 'Portside Offices',
    cx: 2300,
    cy: -2295,
    w: 72,
    h: 62,
    height: 36,
  );
  addRectBuilding(
    id: 'bldg_dt_south_4',
    name: 'Harbor Logistics Hub',
    cx: 2045,
    cy: -2445,
    w: 84,
    h: 58,
    height: 22,
  );
  addRectBuilding(
    id: 'bldg_dt_south_5',
    name: 'Dockside Lofts',
    cx: 2180,
    cy: -2445,
    w: 76,
    h: 58,
    height: 40,
  );

  // --- Starfish Island Estates (1 Enterable Villa + 3 Luxury Residences) ---
  addRectBuilding(
    id: 'bldg_starfish_villa',
    name: 'Starfish Safehouse Villa',
    cx: 2685,
    cy: -1525,
    w: 58,
    h: 42,
    height: 18,
    enterable: true, // Enterable #6
    buildingType: 'safehouse',
  );
  addRectBuilding(
    id: 'bldg_starfish_east',
    name: 'Starfish Estate East',
    cx: 2770,
    cy: -1680,
    w: 44,
    h: 40,
    height: 14,
  );
  addRectBuilding(
    id: 'bldg_starfish_west',
    name: 'Starfish Estate West',
    cx: 2610,
    cy: -1685,
    w: 46,
    h: 38,
    height: 15,
  );

  // --- Bayside Marina Pier Buildings ---
  addRectBuilding(
    id: 'bldg_marina_boathouse',
    name: 'Bayside Marina Lounge',
    cx: 2665,
    cy: -2295,
    w: 84,
    h: 42,
    height: 16,
    enterable: true, // Enterable #7
    buildingType: 'marina',
  );
  addRectBuilding(
    id: 'bldg_marina_dock',
    name: 'Yacht Club Slip Office',
    cx: 2665,
    cy: -2515,
    w: 78,
    h: 40,
    height: 14,
  );

  // --- Vice Beach Barrier Island (Art Deco Strip, Resorts & Enterable Clubs) ---
  addSteppedSkyscraper(
    id: 'bldg_palm_royale',
    name: 'Palm Royale Resort',
    cx: 3240,
    cy: -1160,
    baseW: 84,
    baseH: 72,
    podiumH: 16,
    shaftH: 58,
    crownH: 78,
    enterable: true, // Enterable #8
    withHelipad: true,
  );
  addRectBuilding(
    id: 'bldg_vb_north_condo',
    name: 'North Beach Towers',
    cx: 3230,
    cy: -990,
    w: 80,
    h: 64,
    height: 54,
  );
  addRectBuilding(
    id: 'bldg_vb_canal_1',
    name: 'Sunset Canal Suites',
    cx: 3105,
    cy: -1160,
    w: 48,
    h: 66,
    height: 28,
  );
  addRectBuilding(
    id: 'bldg_vb_canal_2',
    name: 'Lagoon Terrace',
    cx: 3105,
    cy: -1330,
    w: 48,
    h: 72,
    height: 32,
  );
  addRectBuilding(
    id: 'bldg_vb_oceanview_safehouse',
    name: 'Oceanview Safehouse Hotel',
    cx: 3250,
    cy: -1720,
    w: 78,
    h: 68,
    height: 34,
    enterable: true, // Enterable #9
    buildingType: 'safehouse',
  );
  addRectBuilding(
    id: 'bldg_vb_artdeco_1',
    name: 'Flamingo Art Deco',
    cx: 3245,
    cy: -1920,
    w: 74,
    h: 66,
    height: 24,
  );
  addRectBuilding(
    id: 'bldg_vb_boutique',
    name: 'Boardwalk Style Boutique',
    cx: 3240,
    cy: -2120,
    w: 76,
    h: 64,
    height: 20,
    enterable: true, // Enterable #10
    buildingType: 'shop',
  );
  addRectBuilding(
    id: 'bldg_vb_south_resort',
    name: 'South Beach Grand',
    cx: 3225,
    cy: -2320,
    w: 80,
    h: 66,
    height: 64,
  );
  addRectBuilding(
    id: 'bldg_vb_south_club',
    name: 'Atlantic Promenade Suites',
    cx: 3210,
    cy: -2535,
    w: 78,
    h: 72,
    height: 46,
  );
  addRectBuilding(
    id: 'bldg_vb_west_1',
    name: 'Marina View Flats',
    cx: 3105,
    cy: -1720,
    w: 48,
    h: 68,
    height: 30,
  );
  addRectBuilding(
    id: 'bldg_vb_west_2',
    name: 'Baywatch Lofts',
    cx: 3105,
    cy: -1920,
    w: 48,
    h: 68,
    height: 36,
  );
  addRectBuilding(
    id: 'bldg_vb_west_3',
    name: 'Coral Way Apartments',
    cx: 3105,
    cy: -2120,
    w: 48,
    h: 64,
    height: 26,
  );
  addRectBuilding(
    id: 'bldg_vb_west_4',
    name: 'South Canal Garage',
    cx: 3105,
    cy: -2320,
    w: 48,
    h: 64,
    height: 18,
  );

  // --- VC International Airport Terminals & Control Tower ---
  addRectBuilding(
    id: 'bldg_vcia_concourse',
    name: 'VCIA Main Terminal Concourse',
    cx: 680,
    cy: -2600,
    w: 220,
    h: 72,
    height: 22,
    enterable: true, // Enterable #11
    buildingType: 'terminal',
  );
  addRectBuilding(
    id: 'bldg_vcia_hangar_1',
    name: 'VCIA Charter Hangar',
    cx: 950,
    cy: -2620,
    w: 96,
    h: 64,
    height: 18,
  );
  addSteppedSkyscraper(
    id: 'bldg_vcia_atc_tower',
    name: 'VCIA Control Tower',
    cx: 500,
    cy: -2610,
    baseW: 40,
    baseH: 40,
    podiumH: 14,
    shaftH: 48,
    crownH: 60,
    enterable: false,
  );

  // ---------------------------------------------------------------------------
  // 5. ZOOM-TIERED LABELS (Region Overview + Vice City Districts)
  // ---------------------------------------------------------------------------
  const regionLabels = <(String, String, double, double)>[
    ('vice_city', 'Vice City', 2600, -1800),
    ('vice_dale_county', 'Vice-Dale County', 1400, -200),
    ('port_gellhorn', 'Port Gellhorn', -6600, 1200),
    ('kelly_county', 'Kelly County', -6800, 5600),
    ('leonard_county', 'Leonard County', -1800, 6200),
    ('mariana_county', 'Mariana County', 1400, 5200),
    ('ambrosia', 'Ambrosia', -2200, 2600),
    ('grassrivers', 'Grassrivers', -4800, -3200),
    ('leonida_keys', 'Leonida Keys', -3600, -7600),
  ];
  for (final (id, name, x, y) in regionLabels) {
    features.add(_pointFeature(
      id: 'label_region_$id',
      properties: <String, Object?>{
        'class': 'label',
        'tier': 'region',
        'name': name,
      },
      x: x,
      y: y,
    ));
  }

  const districtLabels = <(String, String, double, double)>[
    ('downtown_vice', 'Downtown Vice', 2140, -1350),
    ('vice_beach', 'Vice Beach', 3260, -1720),
    ('starfish_island', 'Starfish Island', 2685, -1620),
    ('bayside_marina', 'Bayside Marina', 2655, -2400),
    ('vice_riverfront', 'Vice Riverfront', 2020, -2080),
    ('starfish_interchange', 'Starfish Interchange', 1820, -1620),
    ('ocean_promenade', 'Ocean Promenade', 3390, -1240),
    ('vc_international_airport', 'VC International Airport', 600, -2800),
  ];
  for (final (id, name, x, y) in districtLabels) {
    features.add(_pointFeature(
      id: 'label_district_$id',
      properties: <String, Object?>{
        'class': 'label',
        'tier': 'district',
        'name': name,
      },
      x: x,
      y: y,
    ));
  }

  final collection = <String, Object?>{
    'type': 'FeatureCollection',
    'metadata': <String, Object?>{
      'generator': 'tools/generate_gta6_vector_prototype.dart',
      'coordinate_origin': <double>[_originX, _originY],
      'license': 'Original clean-room prototype for game_companion_sdk',
    },
    'features': features,
  };

  final outFile = File('assets/data/gta6_vector_prototype.geojson');
  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(collection),
  );

  final buildingCount = features
      .where((f) => (f['properties'] as Map)['class'] == 'building')
      .length;
  final enterableCount = features
      .where((f) =>
          (f['properties'] as Map)['class'] == 'building' &&
          (f['properties'] as Map)['enterable'] == true)
      .length;
  stdout.writeln(
    'Generated ${outFile.path}: ${features.length} features '
    '($buildingCount building footprints/tiers, $enterableCount enterable).',
  );
}

// Exact mirror of GameCoordinateProjection.gta6
const double _earthRadius = 6378137.0;
const double _metersPerDeg = _earthRadius * math.pi / 180.0;
const double _originX = -3456.0;
const double _originY = 960.0;

List<double> _proj(double gameX, double gameY) {
  final lon = (gameX - _originX) / _metersPerDeg;
  final latRad =
      2.0 * math.atan(math.exp((gameY - _originY) / _earthRadius)) -
          (math.pi / 2.0);
  final lat = latRad * (180.0 / math.pi);
  return <double>[
    double.parse(lon.toStringAsFixed(7)),
    double.parse(lat.toStringAsFixed(7)),
  ];
}

Map<String, Object?> _polygonFeature({
  required String id,
  required Map<String, Object?> properties,
  required List<(double, double)> ring,
}) {
  final coords = <List<double>>[
    for (final (x, y) in ring) _proj(x, y),
  ];
  if (coords.first[0] != coords.last[0] || coords.first[1] != coords.last[1]) {
    coords.add(<double>[coords.first[0], coords.first[1]]);
  }
  return <String, Object?>{
    'type': 'Feature',
    'id': id,
    'properties': properties,
    'geometry': <String, Object?>{
      'type': 'Polygon',
      'coordinates': <List<List<double>>>[coords],
    },
  };
}

Map<String, Object?> _lineFeature({
  required String id,
  required Map<String, Object?> properties,
  required List<(double, double)> points,
}) {
  return <String, Object?>{
    'type': 'Feature',
    'id': id,
    'properties': properties,
    'geometry': <String, Object?>{
      'type': 'LineString',
      'coordinates': <List<double>>[
        for (final (x, y) in points) _proj(x, y),
      ],
    },
  };
}

Map<String, Object?> _pointFeature({
  required String id,
  required Map<String, Object?> properties,
  required double x,
  required double y,
}) {
  return <String, Object?>{
    'type': 'Feature',
    'id': id,
    'properties': properties,
    'geometry': <String, Object?>{
      'type': 'Point',
      'coordinates': _proj(x, y),
    },
  };
}

List<(double, double)> _rectRing(
  double cx,
  double cy,
  double w,
  double h, {
  double angleDeg = 0,
}) {
  final hw = w / 2.0;
  final hh = h / 2.0;
  final rad = angleDeg * math.pi / 180.0;
  final cosA = math.cos(rad);
  final sinA = math.sin(rad);
  final corners = <(double, double)>[
    (-hw, -hh),
    (hw, -hh),
    (hw, hh),
    (-hw, hh),
  ];
  return [
    for (final (lx, ly) in corners)
      (cx + lx * cosA - ly * sinA, cy + lx * sinA + ly * cosA),
  ];
}

List<(double, double)> _ellipseRing(
  double cx,
  double cy,
  double rx,
  double ry,
  double angleDeg, {
  int segments = 16,
}) {
  final rad = angleDeg * math.pi / 180.0;
  final cosA = math.cos(rad);
  final sinA = math.sin(rad);
  return [
    for (var i = 0; i < segments; i++)
      () {
        final t = (2.0 * math.pi * i) / segments;
        final lx = rx * math.cos(t);
        final ly = ry * math.sin(t);
        return (cx + lx * cosA - ly * sinA, cy + lx * sinA + ly * cosA);
      }(),
  ];
}

List<(double, double)> _bezierPoints(
  (double, double) p0,
  (double, double) p1,
  (double, double) p2,
  (double, double) p3, {
  int steps = 12,
}) {
  return [
    for (var i = 0; i <= steps; i++)
      () {
        final t = i / steps;
        final u = 1.0 - t;
        final x = u * u * u * p0.$1 +
            3 * u * u * t * p1.$1 +
            3 * u * t * t * p2.$1 +
            t * t * t * p3.$1;
        final y = u * u * u * p0.$2 +
            3 * u * u * t * p1.$2 +
            3 * u * t * t * p2.$2 +
            t * t * t * p3.$2;
        return (x, y);
      }(),
  ];
}
