import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_level.dart';
import 'package:novyse/core/logging/log_record.dart';
import 'package:novyse/core/logging/log_sink.dart';
import 'package:novyse/core/logging/log_sink_io.dart';
import 'package:novyse/core/logging/log_writer.dart';

class _FakeSink implements LogSink {
  final List<String> lines = <String>[];
  bool fail = false;
  bool closed = false;

  @override
  Future<void> write(Iterable<String> batch) async {
    if (fail) throw StateError('disk on fire');
    lines.addAll(batch);
  }

  @override
  Future<List<String>> read() async => List<String>.of(lines);

  @override
  Future<int> sizeBytes() async =>
      lines.fold<int>(0, (sum, line) => sum + line.length + 1);

  @override
  Future<void> close() async {
    closed = true;
  }
}

LogRecord _record(int seq) {
  return LogRecord(
    seq: seq,
    timestamp: DateTime.utc(2026, 12, 11),
    level: LogLevel.info,
    event: 'app.start',
    message: 'record $seq',
  );
}

void main() {
  group('LogWriter', () {
    test('flushes the queued records in order', () async {
      final sink = _FakeSink();
      final writer = LogWriter(sink: sink);

      writer.add(_record(1));
      writer.add(_record(2));
      await writer.flush();

      expect(sink.lines, hasLength(2));
      expect(sink.lines.first, contains('"seq":1'));
      expect(sink.lines.last, contains('"seq":2'));
    });

    test('a burst is written without an explicit flush', () async {
      final sink = _FakeSink();
      final writer = LogWriter(sink: sink);

      writer.add(_record(1));
      await Future<void>.delayed(Duration.zero);

      expect(sink.lines, hasLength(1));
    });

    test('a failing sink disables the writer instead of throwing', () async {
      final sink = _FakeSink()..fail = true;
      final writer = LogWriter(sink: sink);

      writer.add(_record(1));
      await writer.flush();

      expect(writer.isBroken, isTrue);
      expect(writer.dropped, 1);

      writer.add(_record(2));
      expect(writer.dropped, 2);
      await writer.flush();
    });

    test('close flushes and closes the sink', () async {
      final sink = _FakeSink();
      final writer = LogWriter(sink: sink);

      writer.add(_record(1));
      await writer.close();

      expect(sink.lines, hasLength(1));
      expect(sink.closed, isTrue);
    });
  });

  group('IoLogSink', () {
    late Directory directory;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('novyse-logs-test');
    });

    tearDown(() async {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    test('writes NDJSON lines and reads them back', () async {
      final sink = await IoLogSink.forTesting(directory);

      await sink.write(<String>['{"seq":1}', '{"seq":2}']);

      expect(await sink.read(), <String>['{"seq":1}', '{"seq":2}']);
      expect(await sink.sizeBytes(), greaterThan(0));
      await sink.close();
    });

    test('rotates when the current file is full', () async {
      final sink = await IoLogSink.forTesting(
        directory,
        maxFileBytes: 120,
        maxFiles: 8,
      );

      for (var i = 0; i < 10; i++) {
        await sink.write(<String>{'{"seq":$i,"pad":"xxxxxxxxxxxxxxxx"}'});
      }

      final files = directory
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.ndjson'))
          .toList();

      expect(files.length, greaterThan(1));
      expect(await sink.read(), hasLength(10));
      await sink.close();
    });

    test('keeps at most maxFiles files', () async {
      final sink = await IoLogSink.forTesting(
        directory,
        maxFileBytes: 80,
        maxFiles: 2,
      );

      for (var i = 0; i < 12; i++) {
        await sink.write(<String>{'{"seq":$i,"pad":"xxxxxxxxxxxxxxxx"}'});
      }

      final files = directory
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.ndjson'))
          .toList();

      expect(files.length, lessThanOrEqualTo(2));
      expect(await sink.read(), isNotEmpty);
      await sink.close();
    });

    test('a truncated final line is skipped, not fatal', () async {
      final file = File('${directory.path}/novyse-testsession-0.ndjson');
      await file.writeAsString('{"seq":1}\n{"seq":');

      final sink = await IoLogSink.forTesting(directory);

      expect(await sink.read(), <String>['{"seq":1}']);
      await sink.close();
    });

    test('a write after close is ignored', () async {
      final sink = await IoLogSink.forTesting(directory);
      await sink.close();

      await sink.write(<String>['{"seq":9}']);
      expect(await sink.read(), isEmpty);
    });
  });

  group('MemoryLogSink', () {
    test('keeps the newest records within the capacity', () async {
      final sink = MemoryLogSink(capacity: 3);

      await sink.write(<String>['a', 'b', 'c', 'd']);

      expect(await sink.read(), <String>['b', 'c', 'd']);
    });
  });
}
