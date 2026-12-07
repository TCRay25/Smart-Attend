import 'dart:convert';

/// Deterministic canonical JSON encoder matching the Edge Function's
/// `canonicalStringify` (object keys sorted lexicographically, no whitespace).
String canonicalJsonEncode(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return jsonEncode(value);
  }
  if (value is List) {
    return '[${value.map(canonicalJsonEncode).join(',')}]';
  }
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${canonicalJsonEncode(value[k])}').join(',')}}';
  }
  return jsonEncode(value);
}
