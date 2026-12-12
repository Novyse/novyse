import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_lifecycle.dart';
import 'package:novyse/core/logging/log_navigation.dart';
import 'package:novyse/core/logging/log_sink_api.dart';
import 'package:novyse/core/logging/log_writer.dart';

/// Records every line written, so an observer can be asserted on.
class _CapturingSink implements LogSink {
  final List<String> lines = <String>[];

  @override
  Future<void> write(Iterable<String> batch) async => lines.addAll(batch);

  @override
  Future<List<String>> read() async => List<String>.of(lines);

  @override
  Future<int> sizeBytes() async => lines.length;

  @override
  Future<void> close() async {}
}

Map<String, dynamic> _last(_CapturingSink sink) =>
    jsonDecode(sink.lines.last) as Map<String, dynamic>;

/// The observer is a singleton: a pause left by a previous test would leak
/// its background time into the next one.
void _resetLifecycle() {
  LogLifecycleObserver.instance.didChangeAppLifecycleState(
    AppLifecycleState.resumed,
  );
}

Route<dynamic> _route(String? name) => MaterialPageRoute<void>(
  builder: (_) => const SizedBox.shrink(),
  settings: RouteSettings(name: name),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CapturingSink sink;

  setUp(() {
    sink = _CapturingSink();
    AppLog.configure(writer: LogWriter(sink: sink), level: null);
  });

  tearDown(AppLog.reset);

  group('LogNavigatorObserver', () {
    test('records a push with the route it came from', () {
      LogNavigatorObserver().didPush(_route('/chats/u1'), _route('/chats'));
      // Let the writer batch drain.
      return AppLog.flush().then((_) {
        final record = _last(sink);
        expect(record['evt'], 'ui.navigate');
        expect(record['msg'], 'ui.navigate.push');
        expect(jsonEncode(record['data']), contains('/chats/u1'));
        expect(jsonEncode(record['data']), contains('/chats'));
      });
    });

    test('records a pop and a replace', () async {
      final observer = LogNavigatorObserver();
      observer.didPop(_route('/chats/u1'), _route('/chats'));
      await AppLog.flush();
      expect(_last(sink)['msg'], 'ui.navigate.pop');

      observer.didReplace(newRoute: _route('/settings'), oldRoute: _route('/chats'));
      await AppLog.flush();
      expect(_last(sink)['msg'], 'ui.navigate.replace');
      expect(jsonEncode(_last(sink)['data']), contains('/settings'));
    });

    test('a route without a name is not logged', () async {
      final observer = LogNavigatorObserver();
      observer.didPush(_route(null), null);
      observer.didPush(_route(''), null);
      await AppLog.flush();
      expect(sink.lines, isEmpty);
    });
  });

  group('LogLifecycleObserver', () {
    test('records pause and the time spent in background on resume', () async {
      final observer = LogLifecycleObserver.instance;
      _resetLifecycle();
      sink.lines.clear();

      observer.didChangeAppLifecycleState(AppLifecycleState.paused);
      await AppLog.flush();
      expect(_last(sink)['msg'], 'app paused');
      expect(jsonEncode(_last(sink)['data']), contains('"state":"paused"'));

      observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await AppLog.flush();
      expect(_last(sink)['msg'], 'app resumed');
      expect(_last(sink)['data'], contains('backgroundMs'));
    });

    test('a resume without a pause carries no background time', () async {
      _resetLifecycle();
      sink.lines.clear();

      LogLifecycleObserver.instance.didChangeAppLifecycleState(
        AppLifecycleState.resumed,
      );
      await AppLog.flush();

      expect(_last(sink)['msg'], 'app resumed');
      expect(_last(sink)['data'], isNot(contains('backgroundMs')));
    });

    test('transient states are ignored and detach is recorded', () async {
      _resetLifecycle();
      sink.lines.clear();

      LogLifecycleObserver.instance.didChangeAppLifecycleState(
        AppLifecycleState.inactive,
      );
      expect(sink.lines, isEmpty);

      LogLifecycleObserver.instance.didChangeAppLifecycleState(
        AppLifecycleState.detached,
      );
      await AppLog.flush();
      expect(_last(sink)['msg'], 'app detached');
    });
  });
}
