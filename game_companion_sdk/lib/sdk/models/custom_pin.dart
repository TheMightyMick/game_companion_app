import 'dart:convert';
import 'dart:math' as math;

/// User-created pin placed on the in-game map.
class CustomPin {
  final String id;
  final String title;
  final String? note;
  final double gameX;
  final double gameY;
  final String iconKey;
  final String colorHex;

  const CustomPin({
    required this.id,
    required this.title,
    this.note,
    required this.gameX,
    required this.gameY,
    this.iconKey = 'push_pin',
    this.colorHex = '#FF448AFF',
  });

  factory CustomPin.fromJson(Map<String, dynamic> json) {
    return CustomPin(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Custom Pin',
      note: json['note'] as String?,
      gameX: (json['gameX'] as num?)?.toDouble() ?? 0.0,
      gameY: (json['gameY'] as num?)?.toDouble() ?? 0.0,
      iconKey: json['iconKey'] as String? ?? 'push_pin',
      colorHex: json['colorHex'] as String? ?? '#FF448AFF',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'note': note,
      'gameX': gameX,
      'gameY': gameY,
      'iconKey': iconKey,
      'colorHex': colorHex,
    };
  }

  CustomPin copyWith({
    String? id,
    String? title,
    String? note,
    double? gameX,
    double? gameY,
    String? iconKey,
    String? colorHex,
  }) {
    return CustomPin(
      id: id ?? this.id,
      title: title ?? this.title,
      note: note ?? this.note,
      gameX: gameX ?? this.gameX,
      gameY: gameY ?? this.gameY,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
    );
  }

  /// Generate a unique ID using a simple timestamp-based approach.
  static String generateId() {
    return 'custom_pin_${DateTime.now().millisecondsSinceEpoch}_${math.Random().nextInt(10000)}';
  }
}

/// Helper to encode/decode the full user data JSON blob.
class UserDataSerializer {
  UserDataSerializer._();

  static const String kCustomPinsKey = 'customPins';

  static Map<String, dynamic> decode(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) return {};
    try {
      return jsonDecode(jsonStr) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static String encode(Map<String, dynamic> data) {
    return jsonEncode(data);
  }

  static List<CustomPin> getPins(String? jsonStr) {
    final data = decode(jsonStr);
    final pinsJson = data[kCustomPinsKey] as List<dynamic>? ?? [];
    return pinsJson
        .map((e) => CustomPin.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// Returns the full user data map with [pins] merged in (preserving other keys).
  static Map<String, dynamic> setPins(String? existingJson, List<CustomPin> pins) {
    final data = decode(existingJson);
    data[kCustomPinsKey] = pins.map((p) => p.toJson()).toList();
    return data;
  }

  /// Encodes [pins] into the full user data JSON string, preserving other keys.
  static String encodePins(String? existingJson, List<CustomPin> pins) {
    return encode(setPins(existingJson, pins));
  }
}
