import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/game_manifest.dart';

final gameRegistryProvider = Provider<GameRegistry>((ref) {
  return GameRegistry();
});

final currentGameIdProvider = StateProvider<String>((ref) => 'gta6');

final activeGameManifestProvider = Provider<GameManifest?>((ref) {
  final gameId = ref.watch(currentGameIdProvider);
  return ref.watch(gameRegistryProvider).getGame(gameId);
});

class GameRegistry {
  final Map<String, GameManifest> _games = const {
    'gta6': GameManifest(
      id: 'gta6',
      title: 'Grand Theft Auto VI',
      releaseYear: 2026,
      status: GameStatus.active,
      regionName: 'Leonida & Vice City',
      poisDataFile: 'map_pois',
      guidesDataFile: 'guides',
      wikiDataFiles: [
        'vehicles',
        'weapons',
        'clothing',
        'styles',
        'activities',
      ],
      mapConfig: GameMapConfig(
        engine: MapEngine.mapLibre,
        // Standardized gtadb.org in-game meter grid:
        // x ∈ [-16384, +16384] (east), y ∈ [-16384, +16384] (north),
        // mapW = 32768, mapH = 32768, zeroX = 16384, zeroY = 16384.
        // At z=0 the full world is 4×4 tiles (1024 px -> mapSize = 4.0, 4*2^z tiles/axis).
        calibration: MapCalibration(
          mapSize: 4.0,
          leftX: -16384.0,
          topY: 16384.0,
          worldWidth: 32768.0,
          worldHeight: 32768.0,
          initialZoom: 1.5,
          minZoom: 0.0,
          // Allow smooth overzooming down to street/building-footprint level.
          maxZoom: 7.0,
          // Skip sparse z=1 (missing day/1/4/4.jpg); z=2 is 100% complete (99/99 tiles)
          // and scales down cleanly for z < 2 with no blank ocean holes.
          minNativeZoom: 2,
          // Bump to 5 or 6 once higher-zoom tiles are published to GitHub Pages.
          maxNativeZoom: 4,
          panMarginFactor: 0.0,
        ),
        fallbackAsset: 'assets/maps/fallback_tile.png',
        // Exact gtadb.org `day` tile pyramid coverage bounds (z6 tiles x=34..167, y=34..206).
        baseMapLeftX: -12032.0,
        baseMapTopY: 12032.0,
        baseMapRightX: 5120.0,
        baseMapBottomY: -10112.0,
        initialCenterX: -3400.0,
        initialCenterY: 800.0,
        vectorBaseAsset: 'assets/data/leonida_base.geojson.gz',
        vectorBuildingsAsset: 'assets/data/leonida_buildings.geojson.gz',
        vectorLabelsAsset: 'assets/data/leonida_labels.geojson.gz',
        vectorPackBaseUrl:
            'https://themightymick.github.io/gta6-map-tiles/vector',
        // Milestone 3 hybrid Day/Night 512px WebP tiles (z=9..17, 0.597 m/px)
        // reprojected from gtadb.org `maps/tiles/6/day` (CC BY 4.0).
        // Override locally via `--dart-define=GTA6_TILES_BASE_URL=http://localhost:8081`
        // or disable via `--dart-define=GTA6_TILES_BASE_URL=none`.
        hybridRasterBaseUrl:
            'https://themightymick.github.io/gta6-map-tiles/hybrid',
        hybridRasterMinZoom: 9,
        hybridRasterMaxZoom: 17,
        // Generously padded Leonida island + Leonida Keys + surrounding waters
        // bounds (widescreen-friendly E-W ocean buffer) so full-island overview
        // frames Mount Kalaga -> Leonida Keys AND all ocean labels (Gulf of
        // Leonida, Atlantic Ocean, Leonida Straits) without clipping on mobile
        // or desktop viewports.
        vectorBoundsMinX: -19000.0,
        vectorBoundsMaxX: 12000.0,
        vectorBoundsMinY: -11600.0,
        vectorBoundsMaxY: 12000.0,
        // Initial vector camera centered on Downtown Vice City / Catalan Bay /
        // Tequesta skyline and Vice Beach.
        vectorInitialCenterX: -250.0,
        vectorInitialCenterY: -200.0,
        vectorInitialZoom: 13.8,
        vectorMinZoom: 9.2,
        vectorMaxZoom: 18.5,
        attribution: 'Map tiles © GTA VI Landmarks (map.gtadb.org), CC BY 4.0',
        vectorAttribution:
            'Map vector data © Open GTA 6 Map (fbritoferreira/gta6), CC BY 4.0',
        additionalAttributions: [
          'GTA VI base tiles, 3D landmarks & labels © GTA VI Landmarks (map.gtadb.org), CC BY 4.0',
          'GTA VI POI & collectible data © Open GTA 6 Map (fbritoferreira/gta6), CC BY 4.0',
          'Vector & raster renderer © MapLibre',
        ],
        labelsDataFile: 'assets/data/gta6_map_labels.json',
        defaultLayerId: 'day',
        layers: [
          MapLayerConfig(
            id: 'day',
            displayName: 'Leonida Day',
            // Map tiles © GTA VI Landmarks (map.gtadb.org), CC BY 4.0
            urlTemplate:
                'https://themightymick.github.io/gta6-map-tiles/day/{z}/{y}/{x}.jpg',
            backgroundColorHex: '#2F90B0',
            iconKey: 'light_mode',
          ),
          MapLayerConfig(
            id: 'night',
            displayName: 'Leonida Night',
            urlTemplate:
                'https://themightymick.github.io/gta6-map-tiles/day/{z}/{y}/{x}.jpg',
            backgroundColorHex: '#2F3669',
            iconKey: 'dark_mode',
          ),
          // TODO: Enable gtadb.org `satellite,1` (z=0..7) layer once R2/CDN mirror is hosted.
        ],
      ),
      poiCategories: [
        PoiCategoryConfig(
          id: 'shops_customization',
          label: 'Shops & Customization',
          iconKey: 'storefront',
          colorHex: '#FF9100',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'vehicle_workshops',
              label: 'Vehicle Workshop',
              filterLabel: 'Vehicle Workshops',
              iconKey: 'build',
              colorHex: '#FF9100',
              isCollectable: false,
              enabledByDefault: true,
            ),
            PoiSubcategoryConfig(
              id: 'clothing_stores',
              label: 'Clothing Store',
              filterLabel: 'Clothing Stores',
              iconKey: 'checkroom',
              colorHex: '#EC407A',
              isCollectable: false,
              enabledByDefault: true,
            ),
            PoiSubcategoryConfig(
              id: 'salons_barbers',
              label: 'Salon & Barber',
              filterLabel: 'Salons & Barbers',
              iconKey: 'content_cut',
              colorHex: '#AB47BC',
              isCollectable: false,
              enabledByDefault: true,
            ),
            PoiSubcategoryConfig(
              id: 'weapon_shops',
              label: 'Weapon Shop',
              filterLabel: 'Weapon Shops',
              iconKey: 'shield',
              colorHex: '#FF5252',
              isCollectable: false,
              enabledByDefault: true,
            ),
            PoiSubcategoryConfig(
              id: 'tattoo_parlors',
              label: 'Tattoo Parlor',
              filterLabel: 'Tattoo Parlors',
              iconKey: 'brush',
              colorHex: '#7E57C2',
              isCollectable: false,
              enabledByDefault: false,
            ),
          ],
        ),
        PoiCategoryConfig(
          id: 'safehouses_properties',
          label: 'Safehouses & Properties',
          iconKey: 'home',
          colorHex: '#00897B',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'safehouses',
              label: 'Safehouse',
              filterLabel: 'Safehouses',
              iconKey: 'home',
              colorHex: '#00897B',
              isCollectable: false,
              enabledByDefault: true,
            ),
            PoiSubcategoryConfig(
              id: 'properties',
              label: 'Property & Business',
              filterLabel: 'Properties & Businesses',
              iconKey: 'apartment',
              colorHex: '#26A69A',
              isCollectable: false,
              enabledByDefault: true,
            ),
          ],
        ),
        PoiCategoryConfig(
          id: 'activities',
          label: 'Activities & Challenges',
          iconKey: 'flag',
          colorHex: '#29B6F6',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'world_activities',
              label: 'World Activity',
              filterLabel: 'World Activities',
              iconKey: 'local_activity',
              colorHex: '#29B6F6',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'races',
              label: 'Race',
              filterLabel: 'Races',
              iconKey: 'sports_motorsports',
              colorHex: '#FF6D00',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'challenges',
              label: 'Stunt & Challenge',
              filterLabel: 'Stunts & Challenges',
              iconKey: 'flight',
              colorHex: '#7C4DFF',
              isCollectable: true,
              enabledByDefault: false,
            ),
          ],
        ),
        PoiCategoryConfig(
          id: 'collectibles_secrets',
          label: 'Collectibles & Secrets',
          iconKey: 'auto_awesome',
          colorHex: '#00E676',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'collectibles',
              label: 'Collectible',
              filterLabel: 'Collectibles',
              iconKey: 'auto_awesome',
              colorHex: '#00E676',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'secrets_easter_eggs',
              label: 'Secret / Easter Egg',
              filterLabel: 'Secrets & Easter Eggs',
              iconKey: 'explore',
              colorHex: '#FF4081',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'wildlife_scans',
              label: 'Wildlife & Photo Spot',
              filterLabel: 'Wildlife & Photo Spots',
              iconKey: 'camera_alt',
              colorHex: '#AEEA00',
              isCollectable: true,
              enabledByDefault: false,
            ),
          ],
        ),
        PoiCategoryConfig(
          id: 'rare_spawns',
          label: 'Rare Vehicles & Pickups',
          iconKey: 'directions_car',
          colorHex: '#FFB300',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'vehicle_spawns',
              label: 'Rare Vehicle Spawn',
              filterLabel: 'Rare Vehicle Spawns',
              iconKey: 'directions_car',
              colorHex: '#FFB300',
              isCollectable: false,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'weapon_pickups',
              label: 'Weapon Pickup',
              filterLabel: 'Weapon Pickups',
              iconKey: 'gps_fixed',
              colorHex: '#FF1744',
              isCollectable: true,
              enabledByDefault: false,
            ),
          ],
        ),
      ],
      wikiCategories: [
        WikiCategoryConfig(
          id: 'Vehicles',
          label: 'Vehicles',
          iconKey: 'directions_car',
          accentColorHex: '#FFB300',
          subcategories: [
            WikiSubcategoryConfig(
              id: 'Supercars',
              label: 'Supercars',
              subType: 'Supercar',
              iconKey: 'speed',
              accentColorHex: '#FFB300',
            ),
            WikiSubcategoryConfig(
              id: 'Sports',
              label: 'Sports',
              subType: 'Sports',
              iconKey: 'directions_car',
              accentColorHex: '#00B0FF',
            ),
            WikiSubcategoryConfig(
              id: 'Muscle',
              label: 'Muscle',
              subType: 'Muscle',
              iconKey: 'local_fire_department',
              accentColorHex: '#FF6D00',
            ),
            WikiSubcategoryConfig(
              id: 'Off-Road',
              label: 'Off-Road',
              subType: 'Off-Road',
              iconKey: 'terrain',
              accentColorHex: '#A1887F',
            ),
            WikiSubcategoryConfig(
              id: 'Boats & Airboats',
              label: 'Boats & Airboats',
              subType: 'Watercraft',
              iconKey: 'directions_boat',
              accentColorHex: '#29B6F6',
            ),
            WikiSubcategoryConfig(
              id: 'Motorcycles',
              label: 'Motorcycles',
              subType: 'Motorcycle',
              iconKey: 'two_wheeler',
              accentColorHex: '#00E676',
            ),
            WikiSubcategoryConfig(
              id: 'Aircraft',
              label: 'Aircraft',
              subType: 'Aircraft',
              iconKey: 'flight',
              accentColorHex: '#40C4FF',
            ),
          ],
        ),
        WikiCategoryConfig(
          id: 'Weapons',
          label: 'Weapons',
          iconKey: 'gps_fixed',
          accentColorHex: '#FF5252',
          subcategories: [
            WikiSubcategoryConfig(
              id: 'Pistols',
              label: 'Pistols',
              subType: 'Handgun',
              iconKey: 'security',
              accentColorHex: '#536DFE',
            ),
            WikiSubcategoryConfig(
              id: 'SMGs',
              label: 'SMGs',
              subType: 'SMG',
              iconKey: 'flash_on',
              accentColorHex: '#E040FB',
            ),
            WikiSubcategoryConfig(
              id: 'Shotguns',
              label: 'Shotguns',
              subType: 'Shotgun',
              iconKey: 'whatshot',
              accentColorHex: '#FF5722',
            ),
            WikiSubcategoryConfig(
              id: 'Rifles',
              label: 'Rifles',
              subType: 'Rifle',
              iconKey: 'track_changes',
              accentColorHex: '#00BFA5',
            ),
            WikiSubcategoryConfig(
              id: 'Snipers',
              label: 'Snipers',
              subType: 'Sniper',
              iconKey: 'filter_center_focus',
              accentColorHex: '#448AFF',
            ),
            WikiSubcategoryConfig(
              id: 'Heavy',
              label: 'Heavy',
              subType: 'Heavy',
              iconKey: 'rocket_launch',
              accentColorHex: '#FF1744',
            ),
            WikiSubcategoryConfig(
              id: 'Melee',
              label: 'Melee',
              subType: 'Melee',
              iconKey: 'colorize',
              accentColorHex: '#78909C',
            ),
          ],
        ),
        WikiCategoryConfig(
          id: 'Clothing',
          label: 'Clothing',
          iconKey: 'checkroom',
          accentColorHex: '#EC407A',
          subcategories: [
            WikiSubcategoryConfig(
              id: 'Streetwear',
              label: 'Streetwear',
              subType: 'Streetwear',
              iconKey: 'checkroom',
              accentColorHex: '#EC407A',
            ),
            WikiSubcategoryConfig(
              id: 'Beach & Resort',
              label: 'Beach & Resort',
              subType: 'Beach & Resort',
              iconKey: 'beach_access',
              accentColorHex: '#29B6F6',
            ),
            WikiSubcategoryConfig(
              id: 'Formal & Nightlife',
              label: 'Formal & Nightlife',
              subType: 'Formal & Nightlife',
              iconKey: 'nightlife',
              accentColorHex: '#AB47BC',
            ),
            WikiSubcategoryConfig(
              id: 'Tactical & Workwear',
              label: 'Tactical & Workwear',
              subType: 'Tactical & Workwear',
              iconKey: 'work',
              accentColorHex: '#78909C',
            ),
            WikiSubcategoryConfig(
              id: 'Accessories',
              label: 'Accessories',
              subType: 'Accessories',
              iconKey: 'watch',
              accentColorHex: '#FFB300',
            ),
          ],
        ),
        WikiCategoryConfig(
          id: 'Styles',
          label: 'Styles',
          iconKey: 'face_retouching_natural',
          accentColorHex: '#AB47BC',
          subcategories: [
            WikiSubcategoryConfig(
              id: 'Hairstyles',
              label: 'Hairstyles',
              subType: 'Hairstyle',
              iconKey: 'content_cut',
              accentColorHex: '#AB47BC',
            ),
            WikiSubcategoryConfig(
              id: 'Beard & Facial Hair',
              label: 'Beard & Facial Hair',
              subType: 'Beard & Facial Hair',
              iconKey: 'face',
              accentColorHex: '#8D6E63',
            ),
            WikiSubcategoryConfig(
              id: 'Makeup & Nails',
              label: 'Makeup & Nails',
              subType: 'Makeup & Nails',
              iconKey: 'face_retouching_natural',
              accentColorHex: '#EC407A',
            ),
            WikiSubcategoryConfig(
              id: 'Tattoos',
              label: 'Tattoos',
              subType: 'Tattoo',
              iconKey: 'brush',
              accentColorHex: '#7E57C2',
            ),
          ],
        ),
        WikiCategoryConfig(
          id: 'Activities',
          label: 'Activities',
          iconKey: 'flag',
          accentColorHex: '#29B6F6',
          subcategories: [
            WikiSubcategoryConfig(
              id: 'Races',
              label: 'Races',
              subType: 'Race',
              iconKey: 'sports_motorsports',
              accentColorHex: '#FF6D00',
            ),
            WikiSubcategoryConfig(
              id: 'Mini-Games',
              label: 'Mini-Games',
              subType: 'Mini-Game',
              iconKey: 'sports_esports',
              accentColorHex: '#29B6F6',
            ),
            WikiSubcategoryConfig(
              id: 'Time Trials',
              label: 'Time Trials',
              subType: 'Time Trial',
              iconKey: 'schedule',
              accentColorHex: '#FFB300',
            ),
            WikiSubcategoryConfig(
              id: 'Heists & Side Jobs',
              label: 'Heists & Side Jobs',
              subType: 'Heist & Side Job',
              iconKey: 'monetization_on',
              accentColorHex: '#00E676',
            ),
            WikiSubcategoryConfig(
              id: 'Challenges',
              label: 'Challenges',
              subType: 'Challenge',
              iconKey: 'emoji_events',
              accentColorHex: '#7C4DFF',
            ),
          ],
        ),
      ],
      guideCategories: [
        GuideCategoryConfig(
          id: 'Money & Economy',
          iconKey: 'monetization_on',
          colorHex: '#00E676',
        ),
        GuideCategoryConfig(
          id: '100% Completion',
          iconKey: 'emoji_events',
          colorHex: '#FFB300',
        ),
        GuideCategoryConfig(
          id: 'Activities & Races',
          iconKey: 'sports_motorsports',
          colorHex: '#FF6D00',
        ),
        GuideCategoryConfig(
          id: 'Customization & Style',
          iconKey: 'checkroom',
          colorHex: '#EC407A',
        ),
        GuideCategoryConfig(
          id: 'Secrets, Weapons & Rare Vehicles',
          iconKey: 'auto_awesome',
          colorHex: '#BA68C8',
        ),
      ],
    ),
    'gtav': GameManifest(
      id: 'gtav',
      title: 'Grand Theft Auto V',
      releaseYear: 2013,
      status: GameStatus.active,
      regionName: 'Los Santos & Blaine County',
      poisDataFile: 'map_pois',
      guidesDataFile: 'guides',
      wikiDataFiles: ['vehicles', 'weapons'],
      mapConfig: GameMapConfig(
        calibration: MapCalibration(
          mapSize: 43.0 / 128.0,
          leftX: -5900.0,
          topY: 8300.0,
          worldWidth: 12250.0,
          worldHeight: 12250.0,
          initialZoom: 2.8,
          minZoom: 1.5,
          maxZoom: 7.0,
          maxNativeZoom: 7,
          panMarginFactor: 0.4,
        ),
        fallbackAsset: 'assets/maps/fallback_tile.png',
        defaultLayerId: 'road',
        layers: [
          MapLayerConfig(
            id: 'road',
            displayName: 'Road',
            urlTemplate:
                'https://gta5-map.github.io/tiles/road/{z}-{x}_{y}.png',
            backgroundColorHex: '#1862AD',
            iconKey: 'map',
          ),
          MapLayerConfig(
            id: 'satellite',
            displayName: 'Satellite',
            urlTemplate:
                'https://gta5-map.github.io/tiles/satellite/{z}-{x}_{y}.png',
            backgroundColorHex: '#143D6B',
            iconKey: 'satellite_alt',
          ),
          MapLayerConfig(
            id: 'atlas',
            displayName: 'Atlas',
            urlTemplate:
                'https://gta5-map.github.io/tiles/atlas/{z}-{x}_{y}.png',
            backgroundColorHex: '#0FA8D2',
            iconKey: 'terrain',
          ),
        ],
      ),
      poiCategories: [
        PoiCategoryConfig(
          id: 'collectibles',
          label: 'Collectibles',
          iconKey: 'auto_awesome',
          colorHex: '#00E676',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'spaceship_parts',
              label: 'Spaceship Part',
              filterLabel: 'Spaceship Parts',
              iconKey: 'rocket_launch',
              colorHex: '#00E676',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'letter_scraps',
              label: 'Letter Scrap',
              filterLabel: 'Letter Scraps',
              iconKey: 'mark_email_unread',
              colorHex: '#FFD600',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'submarine_pieces',
              label: 'Submarine Piece',
              filterLabel: 'Submarine Pieces',
              iconKey: 'sailing',
              colorHex: '#00B0FF',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'nuclear_waste',
              label: 'Nuclear Waste',
              filterLabel: 'Nuclear Waste',
              iconKey: 'warning_amber',
              colorHex: '#AEEA00',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'peyote_plants',
              label: 'Peyote Plant',
              filterLabel: 'Peyote Plants',
              iconKey: 'eco',
              colorHex: '#76FF03',
              isCollectable: true,
              enabledByDefault: false,
            ),
          ],
        ),
        PoiCategoryConfig(
          id: 'stunts',
          label: 'Stunts & Aerial',
          iconKey: 'sports_motorsports',
          colorHex: '#FF6D00',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'stunt_jumps',
              label: 'Stunt Jump',
              filterLabel: 'Stunt Jumps',
              iconKey: 'sports_motorsports',
              colorHex: '#FF6D00',
              isCollectable: true,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'under_the_bridge',
              label: 'Under the Bridge',
              filterLabel: 'Under the Bridge',
              iconKey: 'flight',
              colorHex: '#7C4DFF',
              isCollectable: false,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'knife_flights',
              label: 'Knife Flight',
              filterLabel: 'Knife Flights',
              iconKey: 'airplanemode_active',
              colorHex: '#E040FB',
              isCollectable: false,
              enabledByDefault: false,
            ),
          ],
        ),
        PoiCategoryConfig(
          id: 'services',
          label: 'Services',
          iconKey: 'apartment',
          colorHex: '#26A69A',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'properties',
              label: 'Property / Safehouse',
              filterLabel: 'Safehouses & Properties',
              iconKey: 'apartment',
              colorHex: '#26A69A',
              isCollectable: false,
              enabledByDefault: true,
            ),
            PoiSubcategoryConfig(
              id: 'safehouses',
              label: 'Safehouse',
              filterLabel: 'Safehouses',
              iconKey: 'home',
              colorHex: '#00897B',
              isCollectable: false,
              enabledByDefault: true,
            ),
            PoiSubcategoryConfig(
              id: 'ammunation',
              label: 'Ammu-Nation',
              filterLabel: 'Ammu-Nation',
              iconKey: 'shield',
              colorHex: '#FF5252',
              isCollectable: false,
              enabledByDefault: true,
            ),
          ],
        ),
        PoiCategoryConfig(
          id: 'secrets_world',
          label: 'Secrets & World',
          iconKey: 'auto_awesome',
          colorHex: '#FF4081',
          subcategories: [
            PoiSubcategoryConfig(
              id: 'secrets_easter_eggs',
              label: 'Secret / Easter Egg',
              filterLabel: 'Secrets & Easter Eggs',
              iconKey: 'auto_awesome',
              colorHex: '#FF4081',
              isCollectable: false,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'vehicle_spawns',
              label: 'Rare Vehicle Spawn',
              filterLabel: 'Rare Vehicle Spawns',
              iconKey: 'directions_car',
              colorHex: '#FF9100',
              isCollectable: false,
              enabledByDefault: false,
            ),
            PoiSubcategoryConfig(
              id: 'encounters',
              label: 'World Encounter',
              filterLabel: 'Encounters & Pickups',
              iconKey: 'person_pin_circle',
              colorHex: '#40C4FF',
              isCollectable: false,
              enabledByDefault: false,
            ),
          ],
        ),
      ],
      wikiCategories: [
        WikiCategoryConfig(
          id: 'Vehicles',
          label: 'Vehicles',
          iconKey: 'directions_car',
          accentColorHex: '#FFB300',
          subcategories: [
            WikiSubcategoryConfig(
              id: 'Supercars',
              label: 'Supercars',
              subType: 'Supercar',
              iconKey: 'speed',
              accentColorHex: '#FFB300',
            ),
            WikiSubcategoryConfig(
              id: 'Sports',
              label: 'Sports',
              subType: 'Sports',
              iconKey: 'directions_car',
              accentColorHex: '#00B0FF',
            ),
            WikiSubcategoryConfig(
              id: 'Muscle',
              label: 'Muscle',
              subType: 'Muscle',
              iconKey: 'local_fire_department',
              accentColorHex: '#FF6D00',
            ),
            WikiSubcategoryConfig(
              id: 'Motorcycles',
              label: 'Motorcycles',
              subType: 'Motorcycle',
              iconKey: 'two_wheeler',
              accentColorHex: '#00E676',
            ),
            WikiSubcategoryConfig(
              id: 'Aircraft',
              label: 'Aircraft',
              subType: 'Aircraft',
              iconKey: 'flight',
              accentColorHex: '#40C4FF',
            ),
            WikiSubcategoryConfig(
              id: 'Off-Road',
              label: 'Off-Road',
              subType: 'Off-Road',
              iconKey: 'terrain',
              accentColorHex: '#A1887F',
            ),
          ],
        ),
        WikiCategoryConfig(
          id: 'Weapons',
          label: 'Weapons',
          iconKey: 'gps_fixed',
          accentColorHex: '#FF5252',
          subcategories: [
            WikiSubcategoryConfig(
              id: 'Pistols',
              label: 'Pistols',
              subType: 'Handgun',
              iconKey: 'security',
              accentColorHex: '#536DFE',
            ),
            WikiSubcategoryConfig(
              id: 'SMGs',
              label: 'SMGs',
              subType: 'SMG',
              iconKey: 'flash_on',
              accentColorHex: '#E040FB',
            ),
            WikiSubcategoryConfig(
              id: 'Shotguns',
              label: 'Shotguns',
              subType: 'Shotgun',
              iconKey: 'whatshot',
              accentColorHex: '#FF5722',
            ),
            WikiSubcategoryConfig(
              id: 'Rifles',
              label: 'Rifles',
              subType: 'Rifle',
              iconKey: 'track_changes',
              accentColorHex: '#00BFA5',
            ),
            WikiSubcategoryConfig(
              id: 'Snipers',
              label: 'Snipers',
              subType: 'Sniper',
              iconKey: 'filter_center_focus',
              accentColorHex: '#448AFF',
            ),
            WikiSubcategoryConfig(
              id: 'Heavy',
              label: 'Heavy',
              subType: 'Heavy',
              iconKey: 'rocket_launch',
              accentColorHex: '#FF1744',
            ),
            WikiSubcategoryConfig(
              id: 'Melee',
              label: 'Melee',
              subType: 'Melee',
              iconKey: 'colorize',
              accentColorHex: '#78909C',
            ),
          ],
        ),
      ],
      guideCategories: [
        GuideCategoryConfig(
          id: 'Money & Stock Market',
          iconKey: 'monetization_on',
          colorHex: '#00E676',
        ),
        GuideCategoryConfig(
          id: '100% Completion',
          iconKey: 'emoji_events',
          colorHex: '#FFB300',
        ),
        GuideCategoryConfig(
          id: 'Stunt Jumps',
          iconKey: 'sports_motorsports',
          colorHex: '#FF6D00',
        ),
        GuideCategoryConfig(
          id: 'Aerial & Flight Challenges',
          iconKey: 'flight',
          colorHex: '#00B0FF',
        ),
        GuideCategoryConfig(
          id: 'Secrets, Weapons & Rare Vehicles',
          iconKey: 'auto_awesome',
          colorHex: '#BA68C8',
        ),
      ],
    ),
    'rdr2': GameManifest(
      id: 'rdr2',
      title: 'Red Dead Redemption 2',
      releaseYear: 2018,
      status: GameStatus.comingSoon,
      regionName: 'The Frontier',
    ),
    'witcher3': GameManifest(
      id: 'witcher3',
      title: 'The Witcher 3: Wild Hunt',
      releaseYear: 2015,
      status: GameStatus.comingSoon,
      regionName: 'The Continent',
    ),
  };

  List<GameManifest> get allGames => _games.values.toList();

  GameManifest? getGame(String id) => _games[id];
}
