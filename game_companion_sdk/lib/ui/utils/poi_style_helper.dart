import 'package:flutter/material.dart';
import '../../sdk/models/game_manifest.dart';
import '../../sdk/models/map_poi.dart';
import '../../sdk/utils/icon_registry.dart';

/// Presentation styling metadata for a POI marker.
class PoiStyle {
  final IconData icon;
  final Color color;
  final String label;

  const PoiStyle({
    required this.icon,
    required this.color,
    required this.label,
  });
}

/// Returns the visual style (distinct icon, color, and label) for a given POI.
PoiStyle getPoiStyle(MapPointOfInterest poi, {GameManifest? manifest}) {
  return getPoiStyleForSubcategory(poi.subCategory, manifest: manifest);
}

/// Returns the visual style for a top-level POI category identifier.
PoiStyle getPoiStyleForCategory(String category, {GameManifest? manifest}) {
  final fromManifest = manifest?.findPoiCategory(category);
  if (fromManifest != null) {
    return PoiStyle(
      icon: IconRegistry.resolve(
        fromManifest.iconKey,
        fallback: Icons.category,
      ),
      color: IconRegistry.parseHexColor(fromManifest.colorHex),
      label: fromManifest.label,
    );
  }

  switch (category) {
    case 'shops_customization':
      return const PoiStyle(
        icon: Icons.storefront,
        color: Color(0xFFFF9100),
        label: 'Shops & Customization',
      );
    case 'safehouses_properties':
      return const PoiStyle(
        icon: Icons.home,
        color: Color(0xFF00897B),
        label: 'Safehouses & Properties',
      );
    case 'activities':
      return const PoiStyle(
        icon: Icons.flag,
        color: Color(0xFF29B6F6),
        label: 'Activities & Challenges',
      );
    case 'collectibles_secrets':
      return const PoiStyle(
        icon: Icons.auto_awesome,
        color: Color(0xFF00E676),
        label: 'Collectibles & Secrets',
      );
    case 'rare_spawns':
      return const PoiStyle(
        icon: Icons.directions_car,
        color: Color(0xFFFFB300),
        label: 'Rare Vehicles & Pickups',
      );
    case 'collectibles':
      return const PoiStyle(
        icon: Icons.auto_awesome,
        color: Color(0xFF00E676),
        label: 'Collectibles',
      );
    case 'stunts':
      return const PoiStyle(
        icon: Icons.sports_motorsports,
        color: Color(0xFFFF6D00),
        label: 'Stunts & Aerial',
      );
    case 'services':
      return const PoiStyle(
        icon: Icons.apartment,
        color: Color(0xFF26A69A),
        label: 'Services',
      );
    case 'secrets_world':
      return const PoiStyle(
        icon: Icons.auto_awesome,
        color: Color(0xFFFF4081),
        label: 'Secrets & World',
      );
    default:
      final label = category.isEmpty
          ? 'Category'
          : category
              .split('_')
              .where((w) => w.isNotEmpty)
              .map((w) => w[0].toUpperCase() + w.substring(1))
              .join(' ');
      return PoiStyle(
        icon: Icons.category,
        color: const Color(0xFF448AFF),
        label: label,
      );
  }
}

/// Returns the visual style for a subcategory identifier.
PoiStyle getPoiStyleForSubcategory(
  String subCategory, {
  GameManifest? manifest,
}) {
  final fromManifest = manifest?.findPoiSubcategory(subCategory);
  if (fromManifest != null) {
    return PoiStyle(
      icon: IconRegistry.resolve(
        fromManifest.iconKey,
        fallback: Icons.location_on,
      ),
      color: IconRegistry.parseHexColor(fromManifest.colorHex),
      label: fromManifest.label,
    );
  }

  switch (subCategory) {
    case 'spaceship_parts':
      return const PoiStyle(
        icon: Icons.rocket_launch,
        color: Color(0xFF00E676),
        label: 'Spaceship Part',
      );
    case 'letter_scraps':
      return const PoiStyle(
        icon: Icons.mark_email_unread,
        color: Color(0xFFFFD600),
        label: 'Letter Scrap',
      );
    case 'submarine_pieces':
      return const PoiStyle(
        icon: Icons.sailing,
        color: Color(0xFF00B0FF),
        label: 'Submarine Piece',
      );
    case 'nuclear_waste':
      return const PoiStyle(
        icon: Icons.warning_amber,
        color: Color(0xFFAEEA00),
        label: 'Nuclear Waste',
      );
    case 'peyote_plants':
      return const PoiStyle(
        icon: Icons.eco,
        color: Color(0xFF76FF03),
        label: 'Peyote Plant',
      );
    case 'stunt_jumps':
      return const PoiStyle(
        icon: Icons.sports_motorsports,
        color: Color(0xFFFF6D00),
        label: 'Stunt Jump',
      );
    case 'under_the_bridge':
      return const PoiStyle(
        icon: Icons.flight,
        color: Color(0xFF7C4DFF),
        label: 'Under the Bridge',
      );
    case 'knife_flights':
      return const PoiStyle(
        icon: Icons.airplanemode_active,
        color: Color(0xFFE040FB),
        label: 'Knife Flight',
      );
    case 'properties':
      return const PoiStyle(
        icon: Icons.apartment,
        color: Color(0xFF26A69A),
        label: 'Property / Safehouse',
      );
    case 'safehouses':
      return const PoiStyle(
        icon: Icons.home,
        color: Color(0xFF00897B),
        label: 'Safehouse',
      );
    case 'ammunation':
      return const PoiStyle(
        icon: Icons.shield,
        color: Color(0xFFFF5252),
        label: 'Ammu-Nation',
      );
    case 'secrets_easter_eggs':
    case 'easter_eggs':
      return const PoiStyle(
        icon: Icons.auto_awesome,
        color: Color(0xFFFF4081),
        label: 'Secret / Easter Egg',
      );
    case 'vehicle_spawns':
      return const PoiStyle(
        icon: Icons.directions_car,
        color: Color(0xFFFF9100),
        label: 'Rare Vehicle Spawn',
      );
    case 'encounters':
      return const PoiStyle(
        icon: Icons.person_pin_circle,
        color: Color(0xFF40C4FF),
        label: 'World Encounter',
      );
    // GTA VI subcategories (aligned with GameRegistry)
    case 'vehicle_workshops':
      return const PoiStyle(
        icon: Icons.build,
        color: Color(0xFFFF9100),
        label: 'Vehicle Workshop',
      );
    case 'clothing_stores':
      return const PoiStyle(
        icon: Icons.checkroom,
        color: Color(0xFFEC407A),
        label: 'Clothing Store',
      );
    case 'salons_barbers':
      return const PoiStyle(
        icon: Icons.content_cut,
        color: Color(0xFFAB47BC),
        label: 'Salon & Barber',
      );
    case 'weapon_shops':
      return const PoiStyle(
        icon: Icons.shield,
        color: Color(0xFFFF5252),
        label: 'Weapon Shop',
      );
    case 'tattoo_parlors':
      return const PoiStyle(
        icon: Icons.brush,
        color: Color(0xFF7E57C2),
        label: 'Tattoo Parlor',
      );
    case 'world_activities':
      return const PoiStyle(
        icon: Icons.local_activity,
        color: Color(0xFF29B6F6),
        label: 'World Activity',
      );
    case 'races':
      return const PoiStyle(
        icon: Icons.sports_motorsports,
        color: Color(0xFFFF6D00),
        label: 'Race',
      );
    case 'challenges':
      return const PoiStyle(
        icon: Icons.flight,
        color: Color(0xFF7C4DFF),
        label: 'Stunt & Challenge',
      );
    case 'collectibles':
      return const PoiStyle(
        icon: Icons.auto_awesome,
        color: Color(0xFF00E676),
        label: 'Collectible',
      );
    case 'wildlife_scans':
      return const PoiStyle(
        icon: Icons.camera_alt,
        color: Color(0xFFAEEA00),
        label: 'Wildlife & Photo Spot',
      );
    case 'weapon_pickups':
      return const PoiStyle(
        icon: Icons.gps_fixed,
        color: Color(0xFFFF1744),
        label: 'Weapon Pickup',
      );
    default:
      return const PoiStyle(
        icon: Icons.location_on,
        color: Color(0xFF448AFF),
        label: 'Location',
      );
  }
}
