import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_export_service.dart';
import 'package:novyse/core/logging/log_sink_api.dart';

Map<String, Object?> _record({
  int seq = 1,
  String level = 'info',
  String event = 'http.response',
  String? message,
  Map<String, Object?>? data,
  Map<String, Object?>? session,
  Map<String, Object?>? err,
}) {
  return <String, Object?>{
    'v': 1,
    'ts': '2026-12-11T10:00:0$seq.000Z',
    'seq': seq,
    'lvl': level,
    'evt': event,
    'msg': ?message,
    'session': ?session,
    'data': ?data,
    'err': ?err,
  };
}

Archive _archive(LogExportBundle bundle) =>
    ZipDecoder().decodeBytes(bundle.bytes);

String _entry(Archive archive, String name) {
  final file = archive.files.firstWhere((entry) => entry.name == name);
  return utf8.decode(file.readBytes()!);
}

void main() {
  final generatedAt = DateTime.utc(2026, 12, 11, 15, 30, 12);

  test('the archive has the three expected entries', () async {
    final sink = MemoryLogSink();
    await sink.write(<String>[jsonEncode(_record())]);

    final bundle = await LogExportService(
      sink: sink,
      generatedAt: generatedAt,
    ).build();

    final archive = _archive(bundle);
    expect(archive.files.map((file) => file.name).toSet(), <String>{
      'manifest.json',
      'events.ndjson',
      'device.json',
    });
    expect(bundle.records, 1);
    expect(bundle.isEmpty, isFalse);
  });

  test('the manifest describes the export and the archive', () async {
    final sink = MemoryLogSink();
    await sink.write(<String>[
      jsonEncode(_record(seq: 1)),
      jsonEncode(_record(seq: 2, level: 'error')),
    ]);

    final bundle = await LogExportService(
      sink: sink,
      generatedAt: generatedAt,
    ).build();

    final archive = _archive(bundle);
    final manifest =
        jsonDecode(_entry(archive, 'manifest.json')) as Map<String, Object?>;
    final eventsBytes = utf8.encode(_entry(archive, 'events.ndjson'));

    expect(manifest['schemaVersion'], 1);
    expect(manifest['redactionPolicy'], 'novyse-redact/1');
    expect(manifest['generatedAt'], '2026-12-11T15:30:12.000Z');

    final app = manifest['app']! as Map<String, Object?>;
    expect(app['version'], isA<String>());

    final session = manifest['session']! as Map<String, Object?>;
    expect(session['appSessionId'], isA<String>());
    expect(session['installId'], isA<String>());

    final export = manifest['export']! as Map<String, Object?>;
    expect(export['records'], 2);
    expect(export['dropped'], 0);
    expect(export['from'], '2026-12-11T10:00:01.000Z');
    expect(export['to'], '2026-12-11T10:00:02.000Z');

    final integrity = manifest['integrity']! as Map<String, Object?>;
    expect(integrity['eventsSha256'], sha256.convert(eventsBytes).toString());

    final device =
        jsonDecode(_entry(archive, 'device.json')) as Map<String, Object?>;
    expect(device['version'], isA<String>());
    expect(device['locale'], isA<String>());
  });

  test('events.ndjson is one valid JSON record per line', () async {
    final sink = MemoryLogSink();
    await sink.write(<String>[
      jsonEncode(_record(seq: 1)),
      jsonEncode(_record(seq: 2, level: 'warn')),
      jsonEncode(_record(seq: 3, level: 'error')),
    ]);

    final bundle = await LogExportService(sink: sink).build();
    final lines = _entry(
      _archive(bundle),
      'events.ndjson',
    ).split('\n').where((line) => line.isNotEmpty).toList();

    expect(lines, hasLength(3));
    for (final line in lines) {
      expect(jsonDecode(line), isA<Map<String, Object?>>());
    }
  });

  test('the second pass removes tokens, emails and message text', () async {
    final sink = MemoryLogSink();
    await sink.write(<String>[
      jsonEncode(
        _record(
          message: 'failed for person@example.com with Bearer abc.def',
          data: <String, Object?>{
            'token': 'super-secret',
            'content': 'hello world',
            'email': 'person@example.com',
            'correlationId': 'corr-1',
            'status': 200,
          },
          err: <String, Object?>{
            'type': 'StateError',
            'msg': 'token=abcdef123456',
          },
        ),
      ),
    ]);

    final bundle = await LogExportService(sink: sink).build();
    final events = _entry(_archive(bundle), 'events.ndjson');

    expect(events, isNot(contains('super-secret')));
    expect(events, isNot(contains('hello world')));
    expect(events, isNot(contains('person@example.com')));
    expect(events, isNot(contains('abc.def')));
    expect(events, isNot(contains('abcdef123456')));
    expect(events, contains('"status":200'));
    expect(events, contains('"correlationId":"corr-1"'));

    final record = jsonDecode(events.trim()) as Map<String, Object?>;
    expect(record['app'], isA<Map<String, Object?>>());
  });

  test('an empty export is valid and reports no records', () async {
    final bundle = await LogExportService(
      sink: MemoryLogSink(),
      generatedAt: generatedAt,
    ).build();

    expect(bundle.isEmpty, isTrue);
    expect(bundle.records, 0);

    final archive = _archive(bundle);
    expect(archive.files, hasLength(3));

    final manifest =
        jsonDecode(_entry(archive, 'manifest.json')) as Map<String, Object?>;
    final export = manifest['export']! as Map<String, Object?>;
    expect(export['records'], 0);
    expect(export.containsKey('from'), isFalse);
    expect(_entry(archive, 'events.ndjson'), isEmpty);
  });

  test('a corrupt line is skipped without failing the export', () async {
    final sink = MemoryLogSink();
    await sink.write(<String>['{"v":1,"truncated":', 'not json']);

    final bundle = await LogExportService(sink: sink).build();

    expect(bundle.records, 0);
    expect(bundle.bytes, isNotEmpty);
  });

  test('the file name is stable and filesystem-safe', () async {
    final bundle = await LogExportService(
      sink: MemoryLogSink(),
      generatedAt: generatedAt,
    ).build();

    // The version comes from `appVersion`, whose build stamp changes with each
    // release, so only its shape is checked here.
    expect(
      bundle.fileName,
      matches(
        RegExp(r'^novyse-logs-\d+\.\d+\.\d+-\d{8}\.\d+-20261211-153012\.zip$'),
      ),
    );
    expect(bundle.fileName, isNot(contains('/')));
    expect(bundle.fileName, isNot(contains(' ')));
  });
}
