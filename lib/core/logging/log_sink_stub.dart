import 'log_sink_api.dart';

/// Fallback without `dart:io` or a browser: records stay in memory.
Future<LogSink> createLogSink() async => MemoryLogSink();
