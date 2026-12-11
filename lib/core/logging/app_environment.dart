import '../config/global.dart' as config;
import '../utils/platform.dart';

/// Build that wrote the record.
class AppEnvironment {
  const AppEnvironment._();

  /// The `app` block of every record: version, platform and OS.
  static final Map<String, Object?> record = <String, Object?>{
    'version': config.appVersion,
    'platform': currentPlatform.name,
    'os': currentOS.name,
  };
}
