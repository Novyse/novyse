import 'dart:convert';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_bootstrap.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/logging/log_sink_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<Map<String, Object?>> _records(List<String> lines) => lines
    .map((line) => jsonDecode(line) as Map<String, Object?>)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryLogSink sink;
  void Function(FlutterErrorDetails)? previousFlutterOnError;
  bool Function(Object, StackTrace)? previousPlatformOnError;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LogBootstrap.debugReset();
    AppLog.reset();
    sink = MemoryLogSink();
    previousFlutterOnError = FlutterError.onError;
    previousPlatformOnError = PlatformDispatcher.instance.onError;
  });

  tearDown(() {
    FlutterError.onError = previousFlutterOnError;
    PlatformDispatcher.instance.onError = previousPlatformOnError;
    AppLog.reset();
    LogBootstrap.debugReset();
  });

  test('a second init keeps the first sink', () async {
    final other = MemoryLogSink();

    await LogBootstrap.init(sink: sink);
    await LogBootstrap.init(sink: other);
    await AppLog.flush();

    expect(await sink.read(), isNotEmpty);
    expect(await other.read(), isEmpty);
  });

  test('runGuarded records an uncaught zone error as fatal', () async {
    await LogBootstrap.init(sink: sink);

    LogBootstrap.runGuarded(() async {
      throw StateError('zone boom');
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await AppLog.flush();

    final records = _records(await sink.read());
    final record = records.firstWhere(
      (record) => record['evt'] == LogEvents.appErrorZone,
    );
    final error = record['err']! as Map<String, Object?>;
    expect(error['fatal'], isTrue);
    expect(error['type'], 'StateError');
  });

  test('the Flutter error handler records the framework error', () async {
    await LogBootstrap.init(sink: sink);

    FlutterError.onError!(
      FlutterErrorDetails(
        exception: StateError('flutter boom'),
        library: 'test',
      ),
    );
    await AppLog.flush();

    final records = _records(await sink.read());
    final record = records.firstWhere(
      (record) => record['evt'] == LogEvents.appErrorFlutter,
    );
    final error = record['err']! as Map<String, Object?>;
    expect(error['type'], 'StateError');
  });

  test('the platform error handler records fatal and keeps the app alive', () async {
    await LogBootstrap.init(sink: sink);

    final handler = PlatformDispatcher.instance.onError;
    expect(handler, isNotNull);

    final handled = handler!(StateError('platform boom'), StackTrace.current);
    expect(handled, isTrue);
    await AppLog.flush();

    final records = _records(await sink.read());
    final record = records.firstWhere(
      (record) => record['evt'] == LogEvents.appErrorPlatform,
    );
    final error = record['err']! as Map<String, Object?>;
    expect(error['fatal'], isTrue);
  });
}
