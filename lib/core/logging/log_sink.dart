/// Sink entry point: file on `dart:io`, ring buffer in a browser, memory
/// elsewhere.
library;

export 'log_sink_api.dart';
export 'log_sink_stub.dart'
    if (dart.library.io) 'log_sink_io.dart'
    if (dart.library.html) 'log_sink_web.dart';
