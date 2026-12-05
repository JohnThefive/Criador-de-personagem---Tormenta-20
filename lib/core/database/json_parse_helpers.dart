import 'dart:convert';

/// Utilitários seguros para decodificação de colunas JSON do SQLite.
class JsonParseHelpers {
  JsonParseHelpers._();

  static List<dynamic> decodeList(Object? raw) {
    if (raw == null) return const [];
    if (raw is List) return raw;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return const [];
      final decoded = jsonDecode(trimmed);
      if (decoded is List) return decoded;
      return [decoded];
    }
    return [raw];
  }

  static Map<String, dynamic> decodeMap(Object? raw) {
    if (raw == null) return const {};
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return const {};
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    }
    return const {};
  }

  static List<String> decodeStringList(Object? raw) {
    return decodeList(raw).map((e) => e.toString()).toList(growable: false);
  }

  static List<Map<String, dynamic>> decodeMapList(Object? raw) {
    return decodeList(raw)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  static Map<String, int> decodeIntMap(Object? raw) {
    final map = decodeMap(raw);
    final result = <String, int>{};
    map.forEach((key, value) {
      final parsed = toInt(value);
      if (parsed != null) {
        result[key] = parsed;
      }
    });
    return Map.unmodifiable(result);
  }

  static int? toInt(Object? raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  static double? toDouble(Object? raw) {
    if (raw == null) return null;
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
  }

  static bool toBool(Object? raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final s = raw.trim().toLowerCase();
      return s == 'true' || s == '1';
    }
    return false;
  }
}
