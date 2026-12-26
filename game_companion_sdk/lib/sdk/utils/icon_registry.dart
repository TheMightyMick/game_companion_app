import 'package:flutter/material.dart';

/// Deterministic, tree-shakeable registry mapping string `iconKey` identifiers
/// from [GameManifest] and `CustomPin` metadata to compile-time [IconData]
/// constants.
///
/// Using compile-time `Icons.*` constants ensures Flutter Web icon tree-shaking
/// retains every referenced icon in release builds.
class IconRegistry {
  IconRegistry._();

  static const Map<String, IconData> _icons = {
    // POI Fallbacks & GTAV
    'location_on': Icons.location_on,
    'rocket_launch': Icons.rocket_launch,
    'mark_email_unread': Icons.mark_email_unread,
    'sailing': Icons.sailing,
    'warning_amber': Icons.warning_amber,
    'eco': Icons.eco,
    'sports_motorsports': Icons.sports_motorsports,
    'flight': Icons.flight,
    'airplanemode_active': Icons.airplanemode_active,
    'apartment': Icons.apartment,
    'home': Icons.home,
    'shield': Icons.shield,
    'auto_awesome': Icons.auto_awesome,
    'directions_car': Icons.directions_car,
    'person_pin_circle': Icons.person_pin_circle,
    'category': Icons.category,

    // GTA VI POIs, Shops & Activities
    'storefront': Icons.storefront,
    'shopping_bag': Icons.shopping_bag,
    'build': Icons.build,
    'car_repair': Icons.car_repair,
    'checkroom': Icons.checkroom,
    'content_cut': Icons.content_cut,
    'brush': Icons.brush,
    'sports_esports': Icons.sports_esports,
    'local_activity': Icons.local_activity,
    'explore': Icons.explore,
    'flag': Icons.flag,
    'sports_score': Icons.sports_score,
    'emoji_events': Icons.emoji_events,
    'diamond': Icons.diamond,
    'pets': Icons.pets,
    'camera_alt': Icons.camera_alt,
    'star': Icons.star,
    'stars': Icons.stars,
    'gps_fixed': Icons.gps_fixed,

    // Wiki Categories & Subcategories
    'grid_view': Icons.grid_view,
    'speed': Icons.speed,
    'local_fire_department': Icons.local_fire_department,
    'two_wheeler': Icons.two_wheeler,
    'terrain': Icons.terrain,
    'directions_boat': Icons.directions_boat,
    'security': Icons.security,
    'flash_on': Icons.flash_on,
    'whatshot': Icons.whatshot,
    'track_changes': Icons.track_changes,
    'filter_center_focus': Icons.filter_center_focus,
    'colorize': Icons.colorize,
    'beach_access': Icons.beach_access,
    'work': Icons.work,
    'watch': Icons.watch,
    'hiking': Icons.hiking,
    'face': Icons.face,
    'face_retouching_natural': Icons.face_retouching_natural,
    'palette': Icons.palette,
    'account_balance': Icons.account_balance,
    'sports_tennis': Icons.sports_tennis,
    'nightlife': Icons.nightlife,
    'style': Icons.style,

    // Guides & Map Layers
    'menu_book': Icons.menu_book,
    'monetization_on': Icons.monetization_on,
    'bar_chart': Icons.bar_chart,
    'signal_cellular_alt_1_bar': Icons.signal_cellular_alt_1_bar,
    'signal_cellular_alt_2_bar': Icons.signal_cellular_alt_2_bar,
    'signal_cellular_alt': Icons.signal_cellular_alt,
    'schedule': Icons.schedule,
    'videocam': Icons.videocam,
    'map': Icons.map,
    'satellite_alt': Icons.satellite_alt,
    'layers': Icons.layers,
    'light_mode': Icons.light_mode,
    'dark_mode': Icons.dark_mode,

    // CustomPin Picker & Aliases
    'push_pin': Icons.push_pin,
    'pin': Icons.push_pin,
    'bookmark': Icons.bookmark,
    'favorite': Icons.favorite,
    'anchor': Icons.anchor,
    'visibility': Icons.visibility,
    'local_gas_station': Icons.local_gas_station,
    'warning': Icons.warning_amber,
    'car': Icons.directions_car,
  };

  /// Curated icon keys presented in the CustomPin creation/editing picker.
  static const List<String> customPinIconKeys = [
    'location_on',
    'push_pin',
    'star',
    'flag',
    'bookmark',
    'favorite',
    'home',
    'directions_car',
    'shopping_bag',
    'diamond',
    'warning_amber',
    'camera_alt',
    'anchor',
    'explore',
  ];

  /// Resolves an [iconKey] to a compile-time [IconData], or [fallback] if
  /// `null`, empty, or unknown. Lookup is case-insensitive and trims whitespace.
  static IconData resolve(
    String? key, {
    IconData fallback = Icons.location_on,
  }) {
    if (key == null) return fallback;
    final normalized = key.trim().toLowerCase();
    if (normalized.isEmpty) return fallback;
    return _icons[normalized] ?? fallback;
  }

  /// Whether [key] exists in the registry (case-insensitive, trimmed).
  static bool contains(String? key) {
    if (key == null) return false;
    final normalized = key.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    return _icons.containsKey(normalized);
  }

  /// All registered icon keys.
  static Iterable<String> get keys => _icons.keys;

  /// Map of curated [customPinIconKeys] to their [IconData] values.
  static Map<String, IconData> get customPinIcons => {
        for (final key in customPinIconKeys) key: resolve(key),
      };

  static final RegExp _hexDigitsRegex = RegExp(r'^[0-9a-fA-F]+$');

  /// Parses a hex color string (`#RRGGBB`, `#AARRGGBB`, `RRGGBB`, or
  /// `0xAARRGGBB`) into a [Color], returning [fallback] if invalid or `null`.
  static Color parseHexColor(
    String? hex, {
    Color fallback = const Color(0xFF448AFF),
  }) {
    if (hex == null) return fallback;
    var cleaned = hex.trim();
    if (cleaned.isEmpty) return fallback;
    if (cleaned.startsWith('#')) {
      cleaned = cleaned.substring(1);
    } else if (cleaned.toLowerCase().startsWith('0x')) {
      cleaned = cleaned.substring(2);
    }
    if (cleaned.length == 6) {
      cleaned = 'FF$cleaned';
    } else if (cleaned.length != 8) {
      return fallback;
    }
    if (!_hexDigitsRegex.hasMatch(cleaned)) {
      return fallback;
    }
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return fallback;
    return Color(value);
  }
}
