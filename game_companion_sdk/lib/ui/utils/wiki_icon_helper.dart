import 'package:flutter/material.dart';
import '../../sdk/models/game_manifest.dart';
import '../../sdk/models/wiki_item.dart';
import '../../sdk/utils/icon_registry.dart';

class WikiItemMetadata {
  final IconData icon;
  final String subType;
  final String subCategory;
  final Color accentColor;

  const WikiItemMetadata({
    required this.icon,
    required this.subType,
    String? subCategory,
    required this.accentColor,
  }) : subCategory = subCategory ?? subType;
}

const List<WikiItemMetadata> kVehicleSubcategories = [
  WikiItemMetadata(
    icon: Icons.speed,
    subType: 'Supercar',
    subCategory: 'Supercars',
    accentColor: Color(0xFFFFB300), // Amber / Gold
  ),
  WikiItemMetadata(
    icon: Icons.directions_car,
    subType: 'Sports',
    subCategory: 'Sports',
    accentColor: Color(0xFF00B0FF), // Light Blue
  ),
  WikiItemMetadata(
    icon: Icons.local_fire_department,
    subType: 'Muscle',
    subCategory: 'Muscle',
    accentColor: Color(0xFFFF6D00), // Deep Orange
  ),
  WikiItemMetadata(
    icon: Icons.two_wheeler,
    subType: 'Motorcycle',
    subCategory: 'Motorcycles',
    accentColor: Color(0xFF00E676), // Green
  ),
  WikiItemMetadata(
    icon: Icons.flight,
    subType: 'Aircraft',
    subCategory: 'Aircraft',
    accentColor: Color(0xFF40C4FF), // Cyan
  ),
  WikiItemMetadata(
    icon: Icons.terrain,
    subType: 'Off-Road',
    subCategory: 'Off-Road',
    accentColor: Color(0xFFA1887F), // Earth Brown
  ),
];

const List<WikiItemMetadata> kWeaponSubcategories = [
  WikiItemMetadata(
    icon: Icons.security,
    subType: 'Handgun',
    subCategory: 'Pistols',
    accentColor: Color(0xFF536DFE), // Indigo
  ),
  WikiItemMetadata(
    icon: Icons.flash_on,
    subType: 'SMG',
    subCategory: 'SMGs',
    accentColor: Color(0xFFE040FB), // Purple
  ),
  WikiItemMetadata(
    icon: Icons.whatshot,
    subType: 'Shotgun',
    subCategory: 'Shotguns',
    accentColor: Color(0xFFFF5722), // Flame Orange
  ),
  WikiItemMetadata(
    icon: Icons.track_changes,
    subType: 'Rifle',
    subCategory: 'Rifles',
    accentColor: Color(0xFF00BFA5), // Teal
  ),
  WikiItemMetadata(
    icon: Icons.filter_center_focus,
    subType: 'Sniper',
    subCategory: 'Snipers',
    accentColor: Color(0xFF448AFF), // Blue
  ),
  WikiItemMetadata(
    icon: Icons.rocket_launch,
    subType: 'Heavy',
    subCategory: 'Heavy',
    accentColor: Color(0xFFFF1744), // Crimson
  ),
  WikiItemMetadata(
    icon: Icons.colorize,
    subType: 'Melee',
    subCategory: 'Melee',
    accentColor: Color(0xFF78909C), // Steel
  ),
];

const List<WikiItemMetadata> kClothingSubcategories = [
  WikiItemMetadata(
    icon: Icons.checkroom,
    subType: 'Streetwear',
    subCategory: 'Streetwear',
    accentColor: Color(0xFFEC407A),
  ),
  WikiItemMetadata(
    icon: Icons.beach_access,
    subType: 'Beach & Resort',
    subCategory: 'Beach & Resort',
    accentColor: Color(0xFF29B6F6),
  ),
  WikiItemMetadata(
    icon: Icons.nightlife,
    subType: 'Formal & Nightlife',
    subCategory: 'Formal & Nightlife',
    accentColor: Color(0xFFAB47BC),
  ),
  WikiItemMetadata(
    icon: Icons.work,
    subType: 'Tactical & Workwear',
    subCategory: 'Tactical & Workwear',
    accentColor: Color(0xFF78909C),
  ),
  WikiItemMetadata(
    icon: Icons.watch,
    subType: 'Accessories',
    subCategory: 'Accessories',
    accentColor: Color(0xFFFFB300),
  ),
];

const List<WikiItemMetadata> kStyleSubcategories = [
  WikiItemMetadata(
    icon: Icons.content_cut,
    subType: 'Hairstyle',
    subCategory: 'Hairstyles',
    accentColor: Color(0xFFAB47BC),
  ),
  WikiItemMetadata(
    icon: Icons.face,
    subType: 'Beard & Facial Hair',
    subCategory: 'Beard & Facial Hair',
    accentColor: Color(0xFF8D6E63),
  ),
  WikiItemMetadata(
    icon: Icons.face_retouching_natural,
    subType: 'Makeup & Nails',
    subCategory: 'Makeup & Nails',
    accentColor: Color(0xFFEC407A),
  ),
  WikiItemMetadata(
    icon: Icons.brush,
    subType: 'Tattoo',
    subCategory: 'Tattoos',
    accentColor: Color(0xFF7E57C2),
  ),
];

const List<WikiItemMetadata> kActivitySubcategories = [
  WikiItemMetadata(
    icon: Icons.sports_motorsports,
    subType: 'Race',
    subCategory: 'Races',
    accentColor: Color(0xFFFF6D00),
  ),
  WikiItemMetadata(
    icon: Icons.sports_esports,
    subType: 'Mini-Game',
    subCategory: 'Mini-Games',
    accentColor: Color(0xFF29B6F6),
  ),
  WikiItemMetadata(
    icon: Icons.schedule,
    subType: 'Time Trial',
    subCategory: 'Time Trials',
    accentColor: Color(0xFFFFB300),
  ),
  WikiItemMetadata(
    icon: Icons.monetization_on,
    subType: 'Heist & Side Job',
    subCategory: 'Heists & Side Jobs',
    accentColor: Color(0xFF00E676),
  ),
  WikiItemMetadata(
    icon: Icons.emoji_events,
    subType: 'Challenge',
    subCategory: 'Challenges',
    accentColor: Color(0xFF7C4DFF),
  ),
];

const List<WikiItemMetadata> _kExtraVehicleSubcategories = [
  WikiItemMetadata(
    icon: Icons.directions_boat,
    subType: 'Watercraft',
    subCategory: 'Boats & Airboats',
    accentColor: Color(0xFF29B6F6),
  ),
];

/// Returns the ordered canonical subcategories for a top-level Wiki category.
List<WikiItemMetadata> getWikiSubcategoriesForCategory(
  String category, {
  GameManifest? manifest,
}) {
  final fromManifest = manifest?.findWikiCategory(category);
  if (fromManifest != null && fromManifest.subcategories.isNotEmpty) {
    return fromManifest.subcategories
        .map(
          (sub) => WikiItemMetadata(
            icon: IconRegistry.resolve(
              sub.iconKey,
              fallback: Icons.category,
            ),
            subType: sub.subType,
            subCategory: sub.label,
            accentColor: IconRegistry.parseHexColor(
              sub.accentColorHex,
              fallback: Colors.grey,
            ),
          ),
        )
        .toList(growable: false);
  }

  final cat = category.trim().toLowerCase();
  if (cat.contains('vehicle')) {
    return kVehicleSubcategories;
  }
  if (cat.contains('weapon')) {
    return kWeaponSubcategories;
  }
  if (cat.contains('cloth')) {
    return kClothingSubcategories;
  }
  if (cat.contains('style')) {
    return kStyleSubcategories;
  }
  if (cat.contains('activit')) {
    return kActivitySubcategories;
  }
  return const [];
}

/// Resolves subcategory metadata by subcategory or subType name.
WikiItemMetadata? getWikiSubcategoryMetadata(
  String subCategoryOrType, {
  GameManifest? manifest,
}) {
  final normalized = subCategoryOrType.trim().toLowerCase();
  if (normalized.isEmpty) return null;

  final fromManifest = manifest?.findWikiSubcategory(subCategoryOrType);
  if (fromManifest != null) {
    return WikiItemMetadata(
      icon: IconRegistry.resolve(
        fromManifest.iconKey,
        fallback: Icons.category,
      ),
      subType: fromManifest.subType,
      subCategory: fromManifest.label,
      accentColor: IconRegistry.parseHexColor(
        fromManifest.accentColorHex,
        fallback: Colors.grey,
      ),
    );
  }

  for (final meta in [
    ...kVehicleSubcategories,
    ...kWeaponSubcategories,
    ..._kExtraVehicleSubcategories,
    ...kClothingSubcategories,
    ...kStyleSubcategories,
    ...kActivitySubcategories,
  ]) {
    if (meta.subCategory.toLowerCase() == normalized ||
        meta.subType.toLowerCase() == normalized) {
      return meta;
    }
  }
  if (normalized == 'pistol' || normalized == 'handguns') {
    return kWeaponSubcategories[0];
  }
  if (normalized == 'boat' ||
      normalized == 'boats' ||
      normalized == 'airboat' ||
      normalized == 'airboats') {
    return _kExtraVehicleSubcategories[0];
  }
  if (normalized == 'hair' || normalized == 'hairstyle') {
    return kStyleSubcategories[0];
  }
  if (normalized == 'beard' || normalized == 'beards') {
    return kStyleSubcategories[1];
  }
  if (normalized == 'makeup' || normalized == 'nails') {
    return kStyleSubcategories[2];
  }
  if (normalized == 'tattoo') {
    return kStyleSubcategories[3];
  }
  if (normalized == 'street race' || normalized == 'street races') {
    return kActivitySubcategories[0];
  }
  return null;
}

WikiItemMetadata getWikiItemMetadata(
  WikiItem item, {
  GameManifest? manifest,
}) {
  if (item.subCategory != null && item.subCategory!.trim().isNotEmpty) {
    final explicit = getWikiSubcategoryMetadata(
      item.subCategory!,
      manifest: manifest,
    );
    if (explicit != null) {
      return explicit;
    }
    final catConfig = manifest?.findWikiCategory(item.category);
    if (catConfig != null) {
      final trimmedSub = item.subCategory!.trim();
      return WikiItemMetadata(
        icon: IconRegistry.resolve(
          catConfig.iconKey,
          fallback: Icons.category,
        ),
        subType: trimmedSub,
        subCategory: trimmedSub,
        accentColor: IconRegistry.parseHexColor(
          catConfig.accentColorHex,
          fallback: Colors.grey,
        ),
      );
    }
  }

  final id = item.id.toLowerCase();
  final cat = item.category.toLowerCase();

  // Vehicles
  if (cat.contains('vehicle') || id.startsWith('v_')) {
    // Supercars / Hypercars
    if (id == 'v_adder' ||
        id == 'v_t20' ||
        id == 'v_zentorno' ||
        id == 'v_entity_xf' ||
        id == 'v_turismo_r' ||
        id == 'v_cheetah' ||
        id == 'v_infernus' ||
        id == 'v_osiris') {
      return kVehicleSubcategories[0];
    }
    // Sports & Tuners
    if (id == 'v_elegy_rh8' ||
        id == 'v_banshee' ||
        id == 'v_comet' ||
        id == 'v_jester' ||
        id == 'v_sultan') {
      return kVehicleSubcategories[1];
    }
    // Muscle Cars
    if (id == 'v_dominator' || id == 'v_gauntlet' || id == 'v_sabre_turbo') {
      return kVehicleSubcategories[2];
    }
    // Motorcycles
    if (id == 'v_bati_801' || id == 'v_akuma' || id == 'v_sanchez') {
      return kVehicleSubcategories[3];
    }
    // Aircraft & Attack Choppers
    if (id == 'v_buzzard' || id == 'v_lazer' || id == 'v_hydra') {
      return kVehicleSubcategories[4];
    }
    // Off-Road & SUVs
    if (id == 'v_sandking_xl' || id == 'v_dubsta' || id == 'v_karin_rebel') {
      return kVehicleSubcategories[5];
    }

    final manifestCategory = manifest?.findWikiCategory(item.category);
    if (manifestCategory != null) {
      return WikiItemMetadata(
        icon: IconRegistry.resolve(
          manifestCategory.iconKey,
          fallback: Icons.category,
        ),
        subType: manifestCategory.label,
        subCategory: manifestCategory.label,
        accentColor: IconRegistry.parseHexColor(
          manifestCategory.accentColorHex,
          fallback: Colors.grey,
        ),
      );
    }

    return const WikiItemMetadata(
      icon: Icons.directions_car,
      subType: 'Vehicle',
      subCategory: 'Other Vehicles',
      accentColor: Color(0xFFFFB300),
    );
  }

  // Weapons
  if (cat.contains('weapon') || id.startsWith('w_')) {
    // Handguns / Pistols
    if (id == 'w_pistol' ||
        id == 'w_combat_pistol' ||
        id == 'w_ap_pistol' ||
        id == 'w_heavy_revolver') {
      return kWeaponSubcategories[0];
    }
    // Submachine Guns
    if (id == 'w_micro_smg' || id == 'w_smg' || id == 'w_combat_pdw') {
      return kWeaponSubcategories[1];
    }
    // Shotguns
    if (id == 'w_pump_shotgun' ||
        id == 'w_sawed_off_shotgun' ||
        id == 'w_assault_shotgun') {
      return kWeaponSubcategories[2];
    }
    // Rifles
    if (id == 'w_carbine_rifle' ||
        id == 'w_assault_rifle' ||
        id == 'w_special_carbine' ||
        id == 'w_advanced_rifle') {
      return kWeaponSubcategories[3];
    }
    // Snipers
    if (id == 'w_sniper_rifle' ||
        id == 'w_heavy_sniper' ||
        id == 'w_marksman_rifle') {
      return kWeaponSubcategories[4];
    }
    // Heavy / Explosive
    if (id == 'w_rpg' || id == 'w_minigun' || id == 'w_sticky_bomb') {
      return kWeaponSubcategories[5];
    }
    // Melee
    if (id == 'w_combat_knife') {
      return kWeaponSubcategories[6];
    }

    final manifestCategory = manifest?.findWikiCategory(item.category);
    if (manifestCategory != null) {
      return WikiItemMetadata(
        icon: IconRegistry.resolve(
          manifestCategory.iconKey,
          fallback: Icons.category,
        ),
        subType: manifestCategory.label,
        subCategory: manifestCategory.label,
        accentColor: IconRegistry.parseHexColor(
          manifestCategory.accentColorHex,
          fallback: Colors.grey,
        ),
      );
    }

    return const WikiItemMetadata(
      icon: Icons.gps_fixed,
      subType: 'Weapon',
      subCategory: 'Other Weapons',
      accentColor: Color(0xFFFF5252),
    );
  }

  final manifestCategory = manifest?.findWikiCategory(item.category);
  if (manifestCategory != null) {
    return WikiItemMetadata(
      icon: IconRegistry.resolve(
        manifestCategory.iconKey,
        fallback: Icons.category,
      ),
      subType: manifestCategory.label,
      subCategory: manifestCategory.label,
      accentColor: IconRegistry.parseHexColor(
        manifestCategory.accentColorHex,
        fallback: Colors.grey,
      ),
    );
  }

  if (cat.contains('cloth')) {
    return const WikiItemMetadata(
      icon: Icons.checkroom,
      subType: 'Clothing',
      subCategory: 'Clothing',
      accentColor: Color(0xFFEC407A),
    );
  }
  if (cat.contains('style')) {
    return const WikiItemMetadata(
      icon: Icons.face_retouching_natural,
      subType: 'Styles',
      subCategory: 'Styles',
      accentColor: Color(0xFFAB47BC),
    );
  }
  if (cat.contains('activit')) {
    return const WikiItemMetadata(
      icon: Icons.flag,
      subType: 'Activities',
      subCategory: 'Activities',
      accentColor: Color(0xFF29B6F6),
    );
  }

  return const WikiItemMetadata(
    icon: Icons.category,
    subType: 'General',
    subCategory: 'General',
    accentColor: Colors.grey,
  );
}
