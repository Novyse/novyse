import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/auth/session_cleanup.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/router/router.dart';
import 'package:novyse/core/services/auth.dart';

/// Sets up global event listeners for navigation and critical app state changes.
/// Equivalent to `SetupGlobalEventReceiver` in the React/TypeScript codebase.
class GlobalEventReceiver extends ConsumerStatefulWidget {
  final Widget child;

  const GlobalEventReceiver({super.key, required this.child});

  @override
  ConsumerState<GlobalEventReceiver> createState() =>
      _GlobalEventReceiverState();
}

class _GlobalEventReceiverState extends ConsumerState<GlobalEventReceiver> {
  final List<StreamSubscription> _subscriptions = [];

  /// Guards against logout loops when multiple invalidSession events fire in quick succession.
  bool _handlingInvalidSession = false;
  DateTime? _lastInvalidSessionAt;
  static const _invalidSessionDebounce = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    _setupListeners();
  }

  void _setupListeners() {
    final bus = ref.read(eventBusProvider);

    // Bind auth invalid session callback to global event bus
    initAuth(bus);

    // invalidSession event
    _subscriptions.add(
      bus.on<InvalidSessionEvent>().listen((event) async {
        final now = DateTime.now();
        if (_handlingInvalidSession) {
          AppLog.debug(LogEvents.authSessionEnd, message: 'invalid session ignored: logout in progress');
          return;
        }
        if (_lastInvalidSessionAt != null &&
            now.difference(_lastInvalidSessionAt!) < _invalidSessionDebounce) {
          AppLog.debug(LogEvents.authSessionEnd, message: 'invalid session ignored: debounced duplicate');
          return;
        }
        // Already logged out
        if (!ref.read(authProvider)) {
          AppLog.debug(LogEvents.authSessionEnd, message: 'invalid session ignored: already logged out');
          return;
        }
        _handlingInvalidSession = true;
        _lastInvalidSessionAt = now;
        AppLog.warn(LogEvents.authSessionEnd, message: 'session invalid, logging out', data: <String, Object?>{'msg': event.reason});
        try {
          await performLogout(ref);
        } catch (_) {}
        _handlingInvalidSession = false;
        if (mounted) {
          ref.read(routerProvider).go('/welcome');
        }
      }),
    );

    // clientUpdateRequired event
    _subscriptions.add(
      bus.on<ClientUpdateRequiredEvent>().listen((event) {
        AppLog.info(LogEvents.updater, message: 'client update required', data: <String, Object?>{'status': 426, 'version': event.minVersion});
        final query = event.minVersion != null
            ? '?minVersion=${Uri.encodeComponent(event.minVersion!)}'
            : '';
        ref.read(routerProvider).go('/updateRequired$query');
      }),
    );
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
