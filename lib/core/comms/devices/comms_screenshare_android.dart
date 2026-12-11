import 'dart:io' as io;

import 'package:flutter/foundation.dart'
    show kIsWeb, visibleForTesting;
import 'package:flutter_background/flutter_background.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';

/// Android MediaProjection foreground-service setup for screen share.
abstract final class CommsScreenshareAndroid {
  static bool get isAndroid => !kIsWeb && io.Platform.isAndroid;

  static FlutterBackgroundAndroidConfig _androidConfig() {
    final l10n = lookupAppL10n();
    return FlutterBackgroundAndroidConfig(
      notificationTitle: l10n.notifShareTitle,
      notificationText: l10n.notifShareText,
      notificationImportance: AndroidNotificationImportance.normal,
      notificationIcon: const AndroidResource(
        name: 'notification_icon',
        defType: 'drawable',
      ),
      shouldRequestBatteryOptimizationsOff: false,
    );
  }

  /// Runs permission dialog + FGS startup. Returns true when it is safe to
  /// call the LiveKit screen-capture APIs.
  static Future<bool> ensureProjectionReady({bool isRetry = false}) async {
    if (!isAndroid) return true;
    try {
      // ignore: experimental_member_use
      final granted = await Hardware.instance.requestCapturePermission();
      if (!granted) {
        AppLog.warn(LogEvents.commsScreen, message: 'capture permission denied');
        return false;
      }
      return await _ensureBackgroundExecution(isRetry: isRetry);
    } catch (e) {
      AppLog.error(LogEvents.commsScreen, message: 'permission or foreground service setup failed', err: e);
      if (!isRetry) {
        await Future<void>.delayed(const Duration(seconds: 1));
        return ensureProjectionReady(isRetry: true);
      }
      return false;
    }
  }

  static Future<bool> _ensureBackgroundExecution({
    required bool isRetry,
  }) async {
    try {
      var hasPermissions = await FlutterBackground.hasPermissions;
      if (!isRetry) {
        hasPermissions = await FlutterBackground.initialize(
          androidConfig: _androidConfig(),
        );
      }
      if (hasPermissions && !FlutterBackground.isBackgroundExecutionEnabled) {
        await FlutterBackground.enableBackgroundExecution();
      }
      AppLog.debug(LogEvents.commsScreen, message: 'foreground service ready');
      return hasPermissions;
    } catch (e) {
      AppLog.error(LogEvents.commsScreen, message: 'foreground service start failed', err: e);
      if (!isRetry) {
        await Future<void>.delayed(const Duration(seconds: 1));
        return _ensureBackgroundExecution(isRetry: true);
      }
      return false;
    }
  }

  @visibleForTesting
  static Future<void> Function()? onTeardown;

  /// Best-effort teardown after stop/cancel. Never throws.
  static Future<void> teardownProjectionService() async {
    if (onTeardown != null) {
      await onTeardown!();
    }
    if (!isAndroid) return;
    try {
      if (FlutterBackground.isBackgroundExecutionEnabled) {
        await FlutterBackground.disableBackgroundExecution();
        AppLog.debug(LogEvents.commsScreen, message: 'foreground service disabled');
      }
    } catch (e) {
      AppLog.warn(LogEvents.commsScreen, message: 'foreground service teardown failed', err: e);
    }
  }
}
