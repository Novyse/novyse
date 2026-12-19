import 'package:flutter/foundation.dart';

import 'app_environment.dart';
import 'app_session.dart';
import 'correlation.dart';
import 'log_level.dart';
import 'log_record.dart';
import 'log_sink.dart';
import 'log_writer.dart';
import 'redactor.dart';

/// Local diagnostics: structured records, redacted before disk.
class AppLog {
  const AppLog._();

  static LogWriter? _writer;

  /// `debug` is off in release by default; `info` and above are always on.
  static LogLevel minLevel = kReleaseMode ? LogLevel.info : LogLevel.debug;

  static int _seq = 0;

  /// Whether a sink is attached: before the bootstrap, logging is a no-op.
  static bool get isEnabled => _writer != null;

  /// The sink records are appended to, or `null` before the bootstrap.
  static LogSink? get sink => _writer?.sink;

  /// How many records the writer lost after a sink failure.
  static int get dropped => _writer?.dropped ?? 0;

  /// Attaches [writer] and optionally raises the minimum level.
  static void configure({required LogWriter writer, LogLevel? level}) {
    _writer = writer;
    if (level != null) minLevel = level;
  }

  /// Detaches the writer and resets state, for the tests.
  @visibleForTesting
  static void reset() {
    _writer = null;
    _seq = 0;
    minLevel = kReleaseMode ? LogLevel.info : LogLevel.debug;
  }

  static void debug(
    String event, {
    String? message,
    Map<String, Object?>? data,
    Object? err,
    StackTrace? stack,
  }) {
    _emit(
      LogLevel.debug,
      event,
      message: message,
      data: data,
      err: err,
      stack: stack,
    );
  }

  static void info(
    String event, {
    String? message,
    Map<String, Object?>? data,
    Object? err,
    StackTrace? stack,
  }) {
    _emit(
      LogLevel.info,
      event,
      message: message,
      data: data,
      err: err,
      stack: stack,
    );
  }

  static void warn(
    String event, {
    String? message,
    Map<String, Object?>? data,
    Object? err,
    StackTrace? stack,
  }) {
    _emit(
      LogLevel.warn,
      event,
      message: message,
      data: data,
      err: err,
      stack: stack,
    );
  }

  static void error(
    String event, {
    String? message,
    Map<String, Object?>? data,
    Object? err,
    StackTrace? stack,
    bool fatal = false,
  }) {
    _emit(
      LogLevel.error,
      event,
      message: message,
      data: data,
      err: err,
      stack: stack,
      fatal: fatal,
    );
  }

  /// Forces the queued records to the sink.
  static Future<void> flush() async {
    await _writer?.flush();
  }

  static void _emit(
    LogLevel level,
    String event, {
    String? message,
    Map<String, Object?>? data,
    Object? err,
    StackTrace? stack,
    bool fatal = false,
  }) {
    final writer = _writer;
    if (writer == null) return;
    if (!minLevel.allows(level)) return;
    if (kReleaseMode && level == LogLevel.debug) return;

    final redacted = Map<String, Object?>.of(Redactor.redact(data));
    final correlationId = CorrelationId.current;
    if (correlationId != null && !_hasCorrelation(redacted)) {
      redacted['correlationId'] = correlationId;
    }

    final record = LogRecord(
      seq: ++_seq,
      timestamp: DateTime.now(),
      level: level,
      event: event,
      app: AppEnvironment.record,
      message: message == null ? '' : Redactor.scrubText(message),
      data: redacted,
      session: AppSession.instance.identity(),
      err: err == null ? null : _errorBlock(err, stack, fatal: fatal),
    );

    writer.add(record);
  }

  static bool _hasCorrelation(Map<String, Object?> data) {
    if (data.containsKey('correlationId')) return true;
    final http = data['http'];
    return http is Map && http['correlationId'] != null;
  }

  static Map<String, Object?> _errorBlock(
    Object err,
    StackTrace? stack, {
    required bool fatal,
  }) {
    final block = <String, Object?>{
      'type': err.runtimeType.toString(),
      'msg': Redactor.scrubText(err.toString()),
    };

    final code = _codeOf(err);
    if (code != null) block['code'] = code;
    if (fatal) block['fatal'] = true;
    if (kDebugMode && stack != null) {
      block['stack'] = Redactor.scrubStack(stack);
    }

    return block;
  }

  /// Reads an optional `code` from an exception without importing its type.
  static String? _codeOf(Object err) {
    try {
      final dynamic value = err;
      final code = value.code;
      return code is String ? code : null;
    } catch (_) {
      return null;
    }
  }
}
