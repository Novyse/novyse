import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_bootstrap.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/logging/log_level.dart';
import 'package:novyse/core/logging/log_sink_api.dart';
import 'package:novyse/core/logging/log_writer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LogBootstrap.debugReset();
  });

  tearDown(() {
    AppLog.reset();
    LogBootstrap.debugReset();
  });

  test('the catalog declares unique, well-formed event names', () {
    expect(
      LogEvents.all.length,
      LogEvents.all.map((event) => event.toLowerCase()).toSet().length,
    );

    for (final event in LogEvents.all) {
      expect(
        RegExp(r'^[a-z]+\.[a-z]+(\.[a-z]+)*$').hasMatch(event),
        isTrue,
        reason: event,
      );
    }
  });

  test('before the bootstrap a call is a no-op', () {
    expect(AppLog.isEnabled, isFalse);
    AppLog.info(LogEvents.appStart);
  });

  test('the bootstrap writes app.start and app.ready', () async {
    final sink = MemoryLogSink();

    await LogBootstrap.init(sink: sink);
    AppLog.info(LogEvents.appReady, data: <String, Object?>{'initMs': 12});
    await AppLog.flush();

    final lines = await sink.read();
    expect(lines, hasLength(2));

    final start = jsonDecode(lines.first) as Map<String, Object?>;
    expect(start['evt'], LogEvents.appStart);
    expect(start['v'], 1);
    expect((start['data']! as Map<String, Object?>)['store'], isA<String>());
    expect((start['app']! as Map<String, Object?>)['version'], isA<String>());

    final ready = jsonDecode(lines.last) as Map<String, Object?>;
    expect(ready['evt'], LogEvents.appReady);
    expect(ready['data'], <String, Object?>{'initMs': 12});
    expect(ready['app'], isA<Map<String, Object?>>());
  });

  test('the minimum level filters debug records', () async {
    final sink = MemoryLogSink();
    AppLog.configure(
      writer: LogWriter(sink: sink),
      level: LogLevel.warn,
    );

    AppLog.debug(LogEvents.uiAction);
    AppLog.info(LogEvents.uiAction);
    AppLog.warn(LogEvents.httpRetry);
    await AppLog.flush();

    final lines = await sink.read();
    expect(lines, hasLength(1));
    expect(jsonDecode(lines.single)['lvl'], 'warn');
  });

  test('an error record carries a scrubbed error block', () async {
    final sink = MemoryLogSink();
    AppLog.configure(writer: LogWriter(sink: sink));

    AppLog.error(
      LogEvents.httpError,
      message: 'request failed',
      err: StateError('failed for person@example.com'),
      stack: StackTrace.fromString(
        '#0 main (/home/user/app/lib/main.dart:1:1)',
      ),
      fatal: true,
    );
    await AppLog.flush();

    final line = (await sink.read()).single;
    final record = jsonDecode(line) as Map<String, Object?>;

    expect(line, isNot(contains('person@example.com')));
    expect(line, isNot(contains('/home/user')));
    expect(record['err'], isA<Map<String, Object?>>());

    final error = record['err']! as Map<String, Object?>;
    expect(error['type'], 'StateError');
    expect(error['fatal'], isTrue);
  });

  test('the data of a record is redacted before it reaches the sink', () async {
    final sink = MemoryLogSink();
    AppLog.configure(writer: LogWriter(sink: sink));

    AppLog.info(
      LogEvents.chatSend,
      data: <String, Object?>{
        'chatUUID': 'c_7d2a',
        'content': 'private message',
        'token': 'abc123',
      },
    );
    await AppLog.flush();

    final line = (await sink.read()).single;
    expect(line, isNot(contains('private message')));
    expect(line, isNot(contains('abc123')));
    expect(line, contains('c_7d2a'));
  });
}
