import 'dart:ui' show PlatformDispatcher;

import '../config/global.dart' as config;
import '../utils/platform.dart';
import 'app_environment.dart';

/// What `device.json` contains where `dart:io` is not available.
Map<String, Object?> deviceInfo() {
  return <String, Object?>{
    ...AppEnvironment.record,
    'appId': config.appId,
    'installSource': currentInstallSource.name,
    'store': currentStoreName ?? 'direct',
    'locale': PlatformDispatcher.instance.locale.toLanguageTag(),
  };
}
