import 'dart:async';

import 'app_session.dart';

/// Correlation identifier for one operation, from the client to the logs.
class CorrelationId {
  const CorrelationId._();

  /// HTTP header that carries the identifier to the services.
  static const String header = 'X-Correlation-ID';

  static final Object _zoneKey = Object();

  /// The identifier of the running scope, or `null` outside a scope.
  static String? get current {
    final value = Zone.current[_zoneKey];
    return value is String && value.isNotEmpty ? value : null;
  }

  /// Generates a lowercase hex identifier.
  static String newId() => AppSession.randomHex(32);

  /// Runs [body] with [id], or a new identifier, as the current correlation.
  static R run<R>(R Function() body, {String? id}) {
    return runZoned<R>(
      body,
      zoneValues: <Object?, Object?>{_zoneKey: id ?? newId()},
    );
  }
}
