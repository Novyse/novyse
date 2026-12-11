import 'dart:async';

import 'package:flutter/widgets.dart';

import 'log.dart';
import 'log_events.dart';

/// Records app pause, resume and detach.
class LogLifecycleObserver with WidgetsBindingObserver {
  LogLifecycleObserver._();

  static final LogLifecycleObserver instance = LogLifecycleObserver._();

  DateTime? _backgroundAt;
  bool _installed = false;

  /// Registers the observer once.
  void install() {
    if (_installed) return;
    _installed = true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        final since = _backgroundAt;
        _backgroundAt = null;
        final backgroundMs = since == null
            ? null
            : DateTime.now().difference(since).inMilliseconds;
        AppLog.info(
          LogEvents.appResume,
          message: 'app resumed',
          data: <String, Object?>{
            'state': state.name,
            'backgroundMs': ?backgroundMs,
          },
        );
      case AppLifecycleState.paused:
        _backgroundAt = DateTime.now();
        AppLog.info(
          LogEvents.appPause,
          message: 'app paused',
          data: <String, Object?>{'state': state.name},
        );
      case AppLifecycleState.detached:
        AppLog.info(
          LogEvents.appDetach,
          message: 'app detached',
          data: <String, Object?>{'state': state.name},
        );
        unawaited(AppLog.flush());
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        // Transient: no diagnostic value and very high frequency.
        return;
    }
  }
}
