import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../config/global.dart' as config;
import '../utils/platform.dart';
import 'app_session.dart';
import 'log.dart';
import 'log_events.dart';
import 'log_level.dart';
import 'log_lifecycle.dart';
import 'log_sink.dart';
import 'log_writer.dart';

/// Starts logging before the first frame and records unhandled errors.
class LogBootstrap {
  const LogBootstrap._();

  static bool _initialized = false;

  /// Opens the sink, attaches the writer and starts the session.
  ///
  /// [sink] is for the tests; the app uses [createLogSink], which never throws.
  static Future<void> init({LogSink? sink, LogLevel? level}) async {
    if (_initialized) return;
    _initialized = true;

    final resolved = sink ?? await createLogSink();
    AppLog.configure(
      writer: LogWriter(sink: resolved),
      level: level,
    );

    _installErrorHandlers();
    LogLifecycleObserver.instance.install();

    // Not awaited: early records omit `userRef` instead of delaying the frame.
    unawaited(AppSession.instance.hydrate());

    AppLog.info(
      LogEvents.appStart,
      data: <String, Object?>{
        'version': config.appVersion,
        'platform': currentPlatform.name,
        'os': currentOS.name,
        'store': (currentStoreName ?? 'direct').toLowerCase().replaceAll(
          ' ',
          '-',
        ),
        'installSource': currentInstallSource.name,
      },
    );
  }

  /// Runs [body] in a zone whose uncaught errors become records.
  static void runGuarded(FutureOr<void> Function() body) {
    runZonedGuarded(
      () async {
        await body();
      },
      (error, stack) {
        AppLog.error(
          LogEvents.appErrorZone,
          message: 'Unhandled zone error',
          err: error,
          stack: stack,
          fatal: true,
        );
        unawaited(AppLog.flush());
      },
    );
  }

  static void _installErrorHandlers() {
    FlutterError.onError = (details) {
      AppLog.error(
        LogEvents.appErrorFlutter,
        message: 'Flutter framework error',
        err: details.exception,
        stack: details.stack,
      );
      unawaited(AppLog.flush());
      // Keeps the console behavior of a debug build.
      FlutterError.presentError(details);
    };

    // Returning true keeps the app alive after an unhandled platform error;
    // the record is `fatal`, so the export still shows it.
    if (kReleaseMode) {
      // A broken widget must leave a record instead of a red screen.
      ErrorWidget.builder = (details) {
        AppLog.error(
          LogEvents.uiError,
          message: 'widget build failed',
          err: details.exception,
          stack: details.stack,
        );
        return const SizedBox.shrink();
      };
    }

    PlatformDispatcher.instance.onError = (error, stack) {
      AppLog.error(
        LogEvents.appErrorPlatform,
        message: 'Unhandled platform error',
        err: error,
        stack: stack,
        fatal: true,
      );
      unawaited(AppLog.flush());
      return true;
    };
  }

  /// Allows another init in a test process.
  @visibleForTesting
  static void debugReset() {
    _initialized = false;
  }
}
