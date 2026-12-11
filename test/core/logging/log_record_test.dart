import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_level.dart';
import 'package:novyse/core/logging/log_record.dart';

void main() {
  LogRecord record({
    String message = '',
    Map<String, Object?>? data,
    Map<String, Object?>? app,
  }) {
    return LogRecord(
      seq: 7,
      timestamp: DateTime.utc(2026, 12, 11, 14, 32, 7, 412),
      level: LogLevel.info,
      event: 'app.start',
      message: message,
      data: data,
      app: app,
    );
  }

  test('the record is schema v1 with the expected fields', () {
    final json = record().toJson();

    expect(json['v'], 1);
    expect(json['ts'], '2026-12-11T14:32:07.412Z');
    expect(json['seq'], 7);
    expect(json['lvl'], 'info');
    expect(json['evt'], 'app.start');
  });

  test('empty fields are omitted, not written as null', () {
    final json = record().toJson();

    expect(json.containsKey('msg'), isFalse);
    expect(json.containsKey('data'), isFalse);
    expect(json.containsKey('err'), isFalse);
    expect(json.containsKey('session'), isFalse);
  });

  test('the app block says which build wrote the record', () {
    final json = record(
      app: <String, Object?>{
        'version': '1.4.1-20261207.0',
        'platform': 'desktop',
        'os': 'linux',
      },
    ).toJson();

    expect(json['app'], <String, Object?>{
      'version': '1.4.1-20261207.0',
      'platform': 'desktop',
      'os': 'linux',
    });
  });

  test('a record is exactly one line of valid JSON', () {
    final line = record(
      message: 'starting',
      data: <String, Object?>{'platform': 'linux'},
    ).toLine();

    expect(line.contains('\n'), isFalse);
    final decoded = jsonDecode(line) as Map<String, Object?>;
    expect(decoded['msg'], 'starting');
    expect(decoded['data'], <String, Object?>{'platform': 'linux'});
  });

  test('the level is written and parsed back', () {
    for (final level in LogLevel.values) {
      expect(LogLevel.parse(level.label), level);
    }
    expect(LogLevel.parse('verbose'), isNull);
  });

  test('a minimum level filters the lower ones', () {
    expect(LogLevel.info.allows(LogLevel.info), isTrue);
    expect(LogLevel.info.allows(LogLevel.warn), isTrue);
    expect(LogLevel.info.allows(LogLevel.debug), isFalse);
    expect(LogLevel.debug.allows(LogLevel.info), isTrue);
  });
}
