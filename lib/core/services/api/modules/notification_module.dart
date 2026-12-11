import 'package:dio/dio.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';

import '../api_response.dart';

// Push notification token endpoints.

class NotificationModule {
  final Dio _dio;
  NotificationModule(this._dio);

  /// Set the FCM push token for the current user.
  Future<bool> setFCMToken(String token) async {
    final res = await _dio.patch(
      '/notification/push-token',
      data: {'pushToken': token},
    );
    return isOk(res);
  }

  Future<bool> deleteFCMToken() async {
    try {
      final res = await _dio.delete('/notification/push-token');
      return isOk(res);
    } catch (e) {
      AppLog.warn(
        LogEvents.notifToken,
        message: 'server token delete failed',
        err: e,
      );
      return false;
    }
  }
}
