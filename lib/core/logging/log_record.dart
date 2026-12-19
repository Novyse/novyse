import 'dart:convert';

import 'log_level.dart';

/// One NDJSON record, schema v1.
class LogRecord {
  const LogRecord({
    required this.seq,
    required this.timestamp,
    required this.level,
    required this.event,
    this.message = '',
    this.data,
    this.session,
    this.app,
    this.err,
  });

  /// The schema version written in the `v` field.
  static const int schemaVersion = 1;

  /// Monotone sequence number within the session.
  final int seq;

  /// Event time, written in UTC.
  final DateTime timestamp;

  final LogLevel level;

  /// A name from [LogEvents], e.g. `http.response`.
  final String event;

  /// A technical template with no user data.
  final String message;

  /// Already redacted by `Redactor`.
  final Map<String, Object?>? data;

  /// Local identifiers: `appSessionId` and `userRef`. No server session; the
  /// correlation identifier lives in `data.correlationId`, or in the `http`
  /// block for HTTP records.
  final Map<String, Object?>? session;

  /// Build that wrote the record.
  final Map<String, Object?>? app;

  /// Type, code, scrubbed message and, in debug only, the stack.
  final Map<String, Object?>? err;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'v': schemaVersion,
      'ts': timestamp.toUtc().toIso8601String(),
      'seq': seq,
      'lvl': level.label,
      'evt': event,
      if (app != null && app!.isNotEmpty) 'app': app,
      if (message.isNotEmpty) 'msg': message,
      if (session != null && session!.isNotEmpty) 'session': session,
      if (data != null && data!.isNotEmpty) 'data': data,
      if (err != null && err!.isNotEmpty) 'err': err,
    };
  }

  /// One NDJSON line, without the trailing newline.
  String toLine() => jsonEncode(toJson());
}
