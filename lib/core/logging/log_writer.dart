import 'dart:async';

import 'package:flutter/foundation.dart';

import 'log_console.dart';
import 'log_record.dart';
import 'log_sink.dart';

/// Batches records to the sink; a broken sink never stops the app.
class LogWriter {
  LogWriter({required this.sink, this.maxPending = 256});

  /// How many records may wait in memory before an immediate flush.
  final int maxPending;

  /// The sink this writer appends to.
  final LogSink sink;
  final List<LogRecord> _pending = <LogRecord>[];

  Future<void>? _current;
  bool _broken = false;
  bool _scheduled = false;
  int _dropped = 0;

  /// Whether the sink failed and records are now being dropped.
  bool get isBroken => _broken;

  /// How many records were lost since the sink failed.
  int get dropped => _dropped;

  /// Queues [record]; the encoding and the write happen in [flush].
  void add(LogRecord record) {
    if (_broken) {
      _dropped++;
      return;
    }

    _pending.add(record);

    if (_pending.length >= maxPending) {
      unawaited(flush());
      return;
    }

    if (_scheduled) return;
    _scheduled = true;
    // A burst in the same turn becomes one append.
    scheduleMicrotask(() {
      _scheduled = false;
      unawaited(flush());
    });
  }

  /// Drains the queue; concurrent calls share the same drain.
  Future<void> flush() {
    final running = _current;
    if (running != null) return running;

    final task = _drain().whenComplete(() => _current = null);
    _current = task;
    return task;
  }

  Future<void> _drain() async {
    while (_pending.isNotEmpty && !_broken) {
      final batch = List<LogRecord>.of(_pending);
      _pending.clear();

      final lines = <String>[];
      for (final record in batch) {
        try {
          lines.add(record.toLine());
          // Same visibility as the old debugPrint, but not in release.
          if (kDebugMode) LogConsole.write(record);
        } catch (_) {
          _dropped++;
        }
      }

      if (lines.isEmpty) continue;

      try {
        await sink.write(lines);
      } catch (error) {
        _broken = true;
        _dropped += batch.length;
        debugPrint('[log] sink write failed: ${error.runtimeType}');
      }
    }
  }

  /// Flushes and closes the sink.
  Future<void> close() async {
    await flush();
    await sink.close();
  }
}
