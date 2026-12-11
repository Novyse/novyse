import 'log_sink_api.dart';

/// Web sink: a bounded ring buffer, lost on reload.
Future<LogSink> createLogSink() async => MemoryLogSink(capacity: 2000);
