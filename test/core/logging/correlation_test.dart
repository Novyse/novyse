import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/correlation.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_sink_api.dart';
import 'package:novyse/core/logging/log_writer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('newId is a lowercase hex identifier', () {
    final id = CorrelationId.newId();

    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(CorrelationId.newId(), isNot(id));
  });

  test('a scope keeps its id across async gaps', () async {
    expect(CorrelationId.current, isNull);

    final id = await CorrelationId.run(() async {
      await Future<void>.delayed(Duration.zero);
      return CorrelationId.current;
    }, id: 'corr-1');

    expect(id, 'corr-1');
    expect(CorrelationId.current, isNull);
  });

  test('AppLog writes the id of the running scope', () async {
    final sink = MemoryLogSink();
    AppLog.configure(writer: LogWriter(sink: sink));
    addTearDown(AppLog.reset);

    CorrelationId.run(() {
      AppLog.info('test.event');
    }, id: 'corr-2');
    await AppLog.flush();

    final record =
        jsonDecode((await sink.read()).single) as Map<String, Object?>;
    final data = record['data']! as Map<String, Object?>;
    expect(data['correlationId'], 'corr-2');
  });
}
