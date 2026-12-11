import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local, non-personal identifiers for one run.
class AppSession {
  AppSession._({String? appSessionId, String? installId, String? userRef})
    : appSessionId = appSessionId ?? randomHex(8),
      installId = installId ?? randomHex(16) {
    _userRef = userRef;
  }

  /// An instance that does not read the stored preferences, for the tests.
  @visibleForTesting
  AppSession.forTesting({
    String? appSessionId,
    String? installId,
    String? userRef,
  }) : this._(
         appSessionId: appSessionId,
         installId: installId,
         userRef: userRef,
       );

  /// The app instance; tests replace it through [debugOverride].
  static AppSession instance = AppSession._();

  /// A test-only replacement, so a test never leaks its identity into another.
  @visibleForTesting
  static AppSession? debugOverride;

  static const String userRefKey = 'log_user_ref';

  static final RegExp _userRefPattern = RegExp(r'^u_[0-9a-f]{6,16}$');

  /// Identifier of this run, lowercase hex.
  final String appSessionId;

  /// Pseudonymous identifier of this installation, lowercase hex.
  final String installId;

  String? _userRef;
  Future<void>? _hydrating;

  /// The pseudonym of the current user, or `null` until [hydrate] completed.
  String? get userRef => _userRef;

  /// Reads (or creates once) the user pseudonym from the preferences.
  ///
  /// Never throws: a record written before this completes omits `userRef`.
  Future<void> hydrate() {
    final running = _hydrating;
    if (running != null) return running;

    final task = _hydrate();
    _hydrating = task;
    return task;
  }

  Future<void> _hydrate() async {
    if (_userRef != null) return;

    var reference = 'u_${randomHex(6)}';

    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 3),
      );
      final stored = prefs.getString(userRefKey);
      if (stored != null && _userRefPattern.hasMatch(stored)) {
        reference = stored;
      } else {
        await prefs.setString(userRefKey, reference);
      }
    } catch (_) {
      // Preferences unavailable: the per-run reference is still valid.
    }

    _userRef = reference;
  }

  /// Local identity block: run session and pseudonymous user.
  /// The authentication session ID is deliberately absent.
  Map<String, Object?> identity() {
    return <String, Object?>{
      'appSessionId': appSessionId,
      'userRef': ?_userRef,
    };
  }

  /// A lowercase hex string of [length] characters from a secure source.
  static String randomHex(int length) {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }
}
