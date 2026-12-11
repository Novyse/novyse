import 'package:flutter/foundation.dart';

import 'log_record.dart';

/// Human-readable console line for debug builds.
///
/// The file keeps the full NDJSON record; this is only what a developer reads
/// while the app runs. Build and session blocks are deliberately not printed.
class LogConsole {
  const LogConsole._();

  /// How many `key=value` details fit on one line.
  static const int maxDetails = 8;

  /// Body shape keys: such a map is summarized, not flattened.
  static const Set<String> _shapeKeys = <String>{
    'present',
    'type',
    'len',
    'count',
    'fields',
  };

  static void write(LogRecord record) => debugPrint(format(record));

  static String format(LogRecord record) {
    final buffer = StringBuffer()
      ..write(_time(record.timestamp))
      ..write(' ')
      ..write(record.level.label.toUpperCase().padRight(5))
      ..write(' ')
      ..write(record.event);

    if (record.message.isNotEmpty) buffer.write('  ${record.message}');

    final details = _details(record.data);
    if (details.isNotEmpty) buffer.write('  $details');

    final err = record.err;
    if (err != null) {
      buffer.write('  error=${err['type'] ?? 'error'}');
      final message = err['msg'];
      if (message is String && message.isNotEmpty) buffer.write(': $message');
    }

    return buffer.toString();
  }

  static String _details(Map<String, Object?>? data) {
    if (data == null || data.isEmpty) return '';

    final parts = <String>[];
    for (final entry in data.entries) {
      if (parts.length >= maxDetails) {
        parts.add('…');
        break;
      }
      _add(parts, entry.key, entry.value);
    }

    return parts.join(' ');
  }

  static void _add(List<String> parts, String key, Object? value) {
    if (value is Map) {
      final isShape = value.keys.any(_shapeKeys.contains);
      final scalars = value.entries.where((e) => _isScalar(e.value));

      if (!isShape && scalars.length == value.length) {
        for (final entry in scalars) {
          if (parts.length >= maxDetails) return;
          parts.add('${entry.key}=${_value(entry.value)}');
        }
        return;
      }
      parts.add('$key={${value.length}}');
      return;
    }

    if (value is Iterable) {
      parts.add('$key=[${value.length}]');
      return;
    }

    if (_isScalar(value)) parts.add('$key=${_value(value)}');
  }

  static bool _isScalar(Object? value) =>
      value is String || value is num || value is bool;

  static String _value(Object? value) {
    if (value is String) return value.isEmpty ? '""' : value;
    return '$value';
  }

  static String _time(DateTime timestamp) {
    final local = timestamp.toLocal();

    String two(int value) => value.toString().padLeft(2, '0');
    String three(int value) => value.toString().padLeft(3, '0');

    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}'
        '.${three(local.millisecond)}';
  }
}
