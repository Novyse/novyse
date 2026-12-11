/// Saves or shares the archive: the share sheet on mobile, a save dialog on
/// desktop and a browser download on the web.
library;

export 'log_export_delivery_stub.dart'
    if (dart.library.io) 'log_export_delivery_io.dart'
    if (dart.library.html) 'log_export_delivery_web.dart';
