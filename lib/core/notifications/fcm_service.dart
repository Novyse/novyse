import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/services/auth.dart' as auth_service;
import 'package:novyse/core/utils/platform.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kFcmTokenKey = 'fcm_push_token';

/// FCM token sync and message stream (mobile + web only).
class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  bool _initialized = false;
  void Function(RemoteMessage message)? onForegroundMessage;

  /// Forces [isSupported] in tests, where no mobile platform is present.
  @visibleForTesting
  static bool? debugSupported;

  /// Reads the auth token; replaceable in tests.
  @visibleForTesting
  static Future<String?> Function()? debugTokenReader;

  /// Push is mobile-only until a web Firebase app exists.
  bool get isSupported {
    final forced = debugSupported;
    if (forced != null) return forced;
    if (kIsWeb) return false;
    return currentOS == AppOS.android || currentOS == AppOS.ios;
  }

  Future<void> init({
    required void Function(RemoteMessage message) onMessage,
  }) async {
    if (!isSupported || _initialized) return;
    _initialized = true;
    onForegroundMessage = onMessage;

    try {
      await FirebaseMessaging.instance.setAutoInitEnabled(true);

      FirebaseMessaging.onMessage.listen((message) {
        AppLog.info(
          LogEvents.notifReceive,
          message: 'fcm foreground',
          data: <String, Object?>{
            'messageID': ?message.messageId,
            'count': message.data.length,
          },
        );
        onForegroundMessage?.call(message);
      });

      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        AppLog.info(
          LogEvents.notifOpen,
          message: 'fcm opened',
          data: <String, Object?>{'messageID': ?message.messageId},
        );
      });

      FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
        AppLog.info(LogEvents.notifToken, message: 'push token refreshed');
        await saveToken(token);
      });

      await updateToken();
    } catch (e, st) {
      AppLog.error(
        LogEvents.notifError,
        message: 'fcm init failed',
        err: e,
        stack: st,
      );
    }
  }

  /// Explicit user-visible permission prompt.
  /// Call only when logged in
  Future<void> requestPermission() async {
    if (!isSupported) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      AppLog.info(
        LogEvents.notifPermission,
        message: 'permission result',
        data: <String, Object?>{
          'state': settings.authorizationStatus.name,
        },
      );
    } catch (e, st) {
      AppLog.warn(
        LogEvents.notifError,
        message: 'notification permission failed',
        err: e,
        stack: st,
      );
    }
  }

  Future<void> updateToken() async {
    if (!isSupported) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await saveToken(token);
      }
    } catch (e) {
      AppLog.warn(
        LogEvents.notifToken,
        message: 'get token failed',
        err: e,
      );
    }
  }

  /// Sends [token] to the backend and records it as the last confirmed one.
  Future<bool> saveToken(String token) async {
    final readToken = debugTokenReader ?? auth_service.auth.token.get;
    final authToken = await readToken();
    if (authToken == null || authToken.isEmpty) {
      AppLog.debug(
        LogEvents.notifToken,
        message: 'token sync skipped: not logged in',
      );
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    final confirmed = prefs.getString(_kFcmTokenKey);
    if (confirmed == token) return true;

    final ok = await apiGateway.notification.setFCMToken(token);
    if (ok) {
      await prefs.setString(_kFcmTokenKey, token);
      AppLog.info(LogEvents.notifToken, message: 'push token synced');
    } else {
      AppLog.warn(
        LogEvents.notifToken,
        message: 'push token rejected by server',
      );
    }
    return ok;
  }

  /// Forgets the last server-confirmed token, so the next sync re-sends it.
  /// Called on login (a fresh session must always re-register) and on
  /// logout (via [unregister]).
  Future<void> clearConfirmedToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kFcmTokenKey);
    } catch (e) {
      AppLog.warn(
        LogEvents.notifToken,
        message: 'confirmed token clear failed',
        err: e,
      );
    }
  }

  Future<void> unregister() async {
    await clearConfirmedToken();
    if (!isSupported) return;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      AppLog.warn(
        LogEvents.notifToken,
        message: 'token delete failed',
        err: e,
      );
    }
    try {
      await apiGateway.notification.deleteFCMToken();
    } catch (e) {
      AppLog.warn(
        LogEvents.notifToken,
        message: 'server token delete failed',
        err: e,
      );
    }
  }
}
