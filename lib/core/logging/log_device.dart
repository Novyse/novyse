/// The device block of the export: the fields every platform can provide,
/// plus the OS version on a platform with `dart:io`.
library;

export 'log_device_stub.dart' if (dart.library.io) 'log_device_io.dart';
