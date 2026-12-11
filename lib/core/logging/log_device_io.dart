import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import '../config/global.dart' as config;
import '../utils/platform.dart';
import 'app_environment.dart';

/// Device and environment block of the manifest.
Map<String, Object?> deviceInfo() {
  return <String, Object?>{
    ...AppEnvironment.record,
    'appId': config.appId,
    'installSource': currentInstallSource.name,
    'store': currentStoreName ?? 'direct',
    'locale': PlatformDispatcher.instance.locale.toLanguageTag(),
    'osVersion': Platform.operatingSystemVersion,
  };
}
