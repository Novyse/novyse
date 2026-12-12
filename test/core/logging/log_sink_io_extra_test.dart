import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_sink_io.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('novyse_logs_extra_');
  });

  tearDown(() async {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  test('a new session continues the highest existing file', () async {
    final existing = File('${directory.path}/novyse-testsession-3.ndjson')
      ..writeAsStringSync('{"seq":1}\n');

    final sink = await IoLogSink.forTesting(directory);
    await sink.write(<String>['{"seq":2}']);
    await sink.close();

    expect(existing.readAsLinesSync(), contains('{"seq":2}'));
    expect(File('${directory.path}/novyse-testsession-0.ndjson').existsSync(), isFalse);
  });

  test('a full file is left behind and the next one starts', () async {
    File('${directory.path}/novyse-testsession-2.ndjson')
        .writeAsStringSync('{"seq":1}\n{"seq":2}\n');

    final sink = await IoLogSink.forTesting(directory, maxFileBytes: 20);
    await sink.write(<String>['{"seq":3}']);
    await sink.close();

    expect(
      File('${directory.path}/novyse-testsession-3.ndjson').existsSync(),
      isTrue,
    );
  });

  test('files older than the retention window are pruned', () async {
    final old = File('${directory.path}/novyse-other-0.ndjson')
      ..writeAsStringSync('{"seq":1}\n');
    old.setLastModifiedSync(
      DateTime.now().subtract(const Duration(days: 30)),
    );

    final sink = await IoLogSink.forTesting(directory);
    await sink.write(<String>['{"seq":2}']);
    await sink.close();

    expect(old.existsSync(), isFalse);
  });

  test('sizeBytes adds every file of the sink', () async {
    final sink = await IoLogSink.forTesting(directory);
    await sink.write(<String>['{"seq":1}', '{"seq":2}']);

    expect(await sink.sizeBytes(), greaterThan(10));
    await sink.close();
  });

  test('an empty batch writes nothing at all', () async {
    final sink = await IoLogSink.forTesting(directory);

    await sink.write(const <String>[]);
    await sink.write(const <String>['']);

    expect(await sink.read(), isEmpty);
    await sink.close();
  });

  test('a vanished directory surfaces as a filesystem error', () async {
    final sink = await IoLogSink.forTesting(directory);
    directory.deleteSync(recursive: true);

    await expectLater(
      sink.write(<String>['{"seq":1}']),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('the buffer is flushed on close and readable afterwards', () async {
    final sink = await IoLogSink.forTesting(directory);
    await sink.write(<String>['{"seq":1}', '{"seq":2}']);
    await sink.close();

    final reopened = await IoLogSink.forTesting(directory);
    expect(await reopened.read(), <String>['{"seq":1}', '{"seq":2}']);
    await reopened.close();
  });
}
