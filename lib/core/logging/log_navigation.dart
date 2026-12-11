import 'package:flutter/widgets.dart';

import 'log.dart';
import 'log_events.dart';

/// Records navigation between named routes.
class LogNavigatorObserver extends NavigatorObserver {
  LogNavigatorObserver();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _log('push', route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _log('pop', route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _log('replace', newRoute, oldRoute);
  }

  void _log(String action, Route<dynamic>? route, Route<dynamic>? previous) {
    final name = route?.settings.name;
    if (name == null || name.isEmpty) return;

    AppLog.info(
      LogEvents.uiNavigate,
      message: 'ui.navigate.$action',
      data: <String, Object?>{
        'action': 'navigate.$action',
        'route': name,
        'fromRoute': ?previous?.settings.name,
      },
    );
  }
}
