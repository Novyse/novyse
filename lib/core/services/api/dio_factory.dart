import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:novyse/core/config/global.dart' as config;
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/logging/http_logging.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/services/auth.dart';
import 'package:novyse/core/utils/platform.dart';

/// Builds a [Dio] client with platform headers, auth injection, session
/// persistence and the update-required interceptor.
Dio createDefaultDio({Map<String, dynamic>? extraHeaders}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        'x-platform': currentPlatform.name,
        'x-operating-system': currentOS.name,
        'x-app-version': config.appVersion,
        ...?extraHeaders,
      },
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final skipAuth = options.extra['skipAuth'] == true;
        if (!skipAuth) {
          final accessToken = await auth.token.get();
          if (accessToken != null && accessToken.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $accessToken';
          }
        }
        return handler.next(options);
      },
      onResponse: (response, handler) async {
        // Authentication session ID, persisted when the server sends one.
        // It is not a log identifier and is never written to a record.
        final newSessionId = response.headers.value('x-set-session-id');
        if (newSessionId != null) {
          switch (currentPlatform) {
            case AppPlatform.mobile:
            case AppPlatform.desktop:
              const storage = FlutterSecureStorage();
              await storage.write(key: 'sessionId', value: newSessionId);
              break;
            case AppPlatform.web:
              break;
          }
        }

        return handler.next(response);
      },
      onError: (error, handler) async {
        final status = error.response?.statusCode;

        if (status == 426) {
          AppLog.warn(LogEvents.httpError, message: 'client update required', data: <String, Object?>{'status': 426});
          final responseData = error.response?.data;
          final innerData = responseData is Map ? responseData['data'] : null;
          final minVersion = innerData is Map
              ? innerData['minVersion'] as String?
              : null;
          EventBus.instance.emit(
            ClientUpdateRequiredEvent(minVersion: minVersion),
          );
          return handler.next(error);
        }

        return handler.next(error);
      },
    ),
  );

  dio.interceptors.add(HttpLoggingInterceptor());

  return dio;
}
