/// Shape of a body: keys, types and sizes, never values.
class BodyShape {
  const BodyShape._();

  static const int maxDepth = 3;
  static const int maxKeys = 40;

  static final RegExp _keyPattern = RegExp(r'^[A-Za-z0-9_.-]{1,64}$');

  /// The shape of [body], safe to serialize.
  static Map<String, Object?> shape(Object? body) => _describe(body, 0);

  static Map<String, Object?> _describe(Object? value, int depth) {
    if (value == null) return const <String, Object?>{'type': 'null'};

    if (value is Map) {
      if (depth >= maxDepth) {
        return <String, Object?>{'type': 'object', 'len': value.length};
      }

      final fields = <String, Object?>{};
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      for (final key in keys.take(maxKeys)) {
        fields[_fieldName(key)] = _field(value[key], depth + 1);
        if (fields.length >= maxKeys) break;
      }

      return <String, Object?>{
        'type': 'object',
        'len': value.length,
        'fields': fields,
      };
    }

    if (value is Iterable) {
      return <String, Object?>{'type': 'array', 'count': value.length};
    }

    if (value is String) {
      return <String, Object?>{'type': 'string', 'len': value.length};
    }

    if (value is bool) return const <String, Object?>{'type': 'bool'};

    if (value is num) {
      return <String, Object?>{
        'type': 'number',
        'len': value.toString().length,
      };
    }

    return <String, Object?>{'type': value.runtimeType.toString()};
  }

  static Map<String, Object?> _field(Object? value, int depth) {
    if (value == null) return const <String, Object?>{'present': false};
    return <String, Object?>{'present': true, ..._describe(value, depth)};
  }

  static String _fieldName(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty || !_keyPattern.hasMatch(trimmed)) return 'other';
    return trimmed;
  }
}
