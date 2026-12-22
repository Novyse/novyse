import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/bootstrap/startup_tasks.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Values produced by the startup phases that must finish before the UI.
class AppBootstrapResult {
  const AppBootstrapResult({
    required this.preferences,
    required this.phaseMs,
  });

  final SharedPreferences preferences;
  final Map<String, int> phaseMs;
}

/// Contract used by the startup gate to observe the startup phases.
abstract interface class StartupBootstrap {
  Future<AppBootstrapResult> get ready;

  int get elapsedMs;

  Future<void> startDeferred();

  void logReady();
}

typedef StartupBootstrapStarter = StartupBootstrap Function(List<String> args);

/// Runs the startup work in two phases.
///
/// [AppBootstrap.start] runs the synchronous platform setup and starts the
/// critical phases immediately. [StartupGate] shows the splash while [ready]
/// is pending, builds the app when it completes, then calls [startDeferred]
/// after the first app frame.
class AppBootstrap implements StartupBootstrap {
  AppBootstrap._(this._args) : _totalWatch = Stopwatch()..start();

  final List<String> _args;
  final Stopwatch _totalWatch;
  final Map<String, int> _phaseMs = {};
  Future<AppBootstrapResult>? _ready;
  Future<void>? _deferred;

  static AppBootstrap start(List<String> args) {
    final bootstrap = AppBootstrap._(args);
    prepareStartup();
    bootstrap._ready = bootstrap._runCritical();
    return bootstrap;
  }

  /// Completes when the app can build its real UI.
  @override
  Future<AppBootstrapResult> get ready => _ready!;

  /// Starts the non-critical work after the first app frame. Idempotent.
  @override
  Future<void> startDeferred() => _deferred ??= _runDeferred();

  @override
  int get elapsedMs => _totalWatch.elapsedMilliseconds;

  Future<AppBootstrapResult> _runCritical() async {
    await _runPhase('logging', initLogging);

    late SharedPreferences preferences;
    await Future.wait<void>(
      [
        _runPhase(
          'preferences',
          () async {
            preferences = await initPreferences();
          },
          rethrowErrors: true,
        ),
        _runPhase('session', onboardingManager.checkInitialSession),
        _runPhase('dateFormatting', initDateFormatting),
        _runPhase('firebase', initFirebase),
        _runPhase(
          'desktopWindow',
          () => initDesktopWindow(startHidden: _args.contains('--hidden')),
        ),
        _runPhase('audioDirectory', initAudioDirectory),
      ],
      eagerError: true,
    );

    return AppBootstrapResult(
      preferences: preferences,
      phaseMs: Map<String, int>.unmodifiable(_phaseMs),
    );
  }

  Future<void> _runDeferred() async {
    await Future.wait<void>([
      _runPhase('audioBackground', initAudioBackground),
      _runPhase('desktopTray', initDesktopTray),
      _runPhase('updaterRecovery', recoverDesktopInstall),
      if (kIsWeb) _runPhase('webContextMenu', disableWebContextMenu),
    ]);
  }

  Future<void> _runPhase(
    String name,
    Future<void> Function() action, {
    bool rethrowErrors = false,
  }) async {
    final watch = Stopwatch()..start();
    try {
      await action();
    } catch (e, stack) {
      AppLog.warn(
        LogEvents.appStart,
        message: 'startup phase failed',
        data: <String, Object?>{'phase': name},
        err: e,
        stack: stack,
      );
      if (rethrowErrors) rethrow;
    } finally {
      _phaseMs[name] = watch.elapsedMilliseconds;
    }
  }

  /// Logs the total startup time after the first app frame.
  @override
  void logReady() {
    final data = <String, Object?>{'initMs': _totalWatch.elapsedMilliseconds};
    for (final entry in _phaseMs.entries) {
      data['${entry.key}Ms'] = entry.value;
    }
    AppLog.info(LogEvents.appReady, data: data);
  }
}
