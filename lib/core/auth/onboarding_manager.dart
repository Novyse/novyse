import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:novyse_auth/novyse_auth.dart' show NovyseAuth;

import '../chat/queue/queue_manager.dart';
import '../logging/correlation.dart';
import '../logging/log.dart';
import '../logging/log_events.dart';
import '../notifications/fcm_service.dart';
import '../services/api_gateway.dart';
import '../services/auth.dart' as auth_service;
import '../storage/database/database.dart';
import '../storage/file/file_storage.dart';

/// Onboarding and session lifecycle manager.
/// Extends [StateNotifier<bool>] to be the single source of truth for auth state (true = logged in).
class OnboardingManager extends StateNotifier<bool> {
  OnboardingManager([super.state = false]);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  NovyseAuth get _auth => auth_service.auth;

  /// Check saved credentials on app startup and initialize state.
  /// Opens the per-user database/file storage so the cached account
  /// is available immediately.
  Future<bool> checkInitialSession() async {
    final watch = Stopwatch()..start();
    final loggedIn = await isLoggedIn();
    state = loggedIn;
    if (loggedIn) {
      final userUUID = await getUserUUID();
      if (userUUID == null || userUUID.isEmpty) {
        AppLog.warn(
          LogEvents.authSessionStart,
          message: 'session without user',
          data: <String, Object?>{
            'state': 'incomplete',
            'durationMs': watch.elapsedMilliseconds,
          },
        );
        state = false;
        return false;
      }
      FileStorage.instance.setCurrentUser(userUUID);
      await AppDatabase.instance.openForUser(userUUID);
    }
    AppLog.info(
      LogEvents.authSessionStart,
      message: loggedIn ? 'session restored' : 'no session',
      data: <String, Object?>{
        'state': loggedIn ? 'authenticated' : 'anonymous',
        'durationMs': watch.elapsedMilliseconds,
      },
    );
    return loggedIn;
  }

  /// Check if the user is currently logged in based on session tokens.
  Future<bool> isLoggedIn() async {
    try {
      final token = await _auth.token.get();
      if (token != null && token.isNotEmpty) return true;

      final sessionId = await _storage.read(key: 'sessionId');
      final userUUID = await _storage.read(key: 'userUUID');
      return sessionId != null || userUUID != null;
    } catch (e) {
      AppLog.warn(
        LogEvents.authSessionStart,
        message: 'isLoggedIn check failed',
        err: e,
      );
      return false;
    }
  }

  /// Retrieve the current user's UUID from local storage.
  Future<String?> getUserUUID() async {
    try {
      return await _storage.read(key: 'userUUID');
    } catch (e) {
      AppLog.warn(
        LogEvents.authSessionStart,
        message: 'userUUID read failed',
        err: e,
      );
      return null;
    }
  }

  /// Check whether the initial account sync has been completed.
  Future<bool> isInitialized() async {
    final userUUID = await getUserUUID();
    if (userUUID == null) return false;
    final initVal = await _storage.read(key: 'init_$userUUID');
    return initVal == 'true';
  }

  /// Store session identifiers and mark user as logged in.
  /// The per-user database is opened by the sync flow with the same uuid.
  Future<void> setLogin({
    required String userUUID,
    String? sessionID,
    String? sessionId,
  }) async {
    await _storage.write(key: 'userUUID', value: userUUID);
    await _storage.write(key: 'init_$userUUID', value: 'false');
    if (sessionID != null) {
      await _storage.write(key: 'sessionID', value: sessionID);
    }
    final resolvedSessionId = sessionId ?? sessionID;
    if (resolvedSessionId != null) {
      await _storage.write(key: 'sessionId', value: resolvedSessionId);
    }
    state = true;
    await FcmService.instance.clearConfirmedToken();
    FileStorage.instance.setCurrentUser(userUUID);
  }

  bool _isLoggingOut = false;

  /// Clear session markers and drop the open database handle.
  Future<void> logout() {
    if (_isLoggingOut) return Future<void>.value();
    return CorrelationId.run(() async {
      _isLoggingOut = true;
      final userUUID = await getUserUUID();
      await _auth.logout();
      if (userUUID != null) {
        await _storage.delete(key: 'init_$userUUID');
        await _storage.delete(key: 'localUserEventID_$userUUID');
      }
      await _storage.delete(key: 'userUUID');
      await _storage.delete(key: 'sessionID');
      await _storage.delete(key: 'sessionId');
      QueueManager.instance.dispose();
      await AppDatabase.instance.close();
      FileStorage.instance.setCurrentUser(null);
      state = false;
      _isLoggingOut = false;
    });
  }

  /// Verify availability of a handle/username via API Gateway.
  Future<({bool success, bool? available})> checkHandleAvailability(
    String handle,
  ) async {
    try {
      return await apiGateway.check.handle(handle);
    } catch (e) {
      AppLog.warn(
        LogEvents.authSessionStart,
        message: 'handle check failed',
        data: <String, Object?>{'action': 'handle.check'},
        err: e,
      );
      return (success: false, available: null);
    }
  }

  /// Sign in with credentials and required Cloudflare Turnstile token.
  /// Sets internal logged in state only if API call succeeds.
  Future<({bool success, String? error, Map<String, dynamic>? data})> login({
    required String username,
    required String password,
    required String captchaToken,
  }) {
    return CorrelationId.run(() async {
      AppLog.info(
        LogEvents.authSessionStart,
        message: 'login started',
        data: <String, Object?>{'action': 'login'},
      );
      try {
        final res = await _auth.signin.signIn(
          username.trim().toLowerCase(),
          password,
          captchaToken,
        );

        if (res.success) {
          final data = res.data;
          if (data != null) {
            await setLogin(
              userUUID: data['userUUID'] as String,
              sessionID: data['sessionID']?.toString(),
              sessionId: data['session_id']?.toString(),
            );
          } else {
            state = true;
          }
          return (success: true, error: null, data: data);
        } else {
          AppLog.warn(
            LogEvents.authSessionStart,
            message: 'login failed',
            data: <String, Object?>{'action': 'login', 'state': 'failed'},
          );
          return (
            success: false,
            error: res.error ?? 'Incorrect username or password',
            data: null,
          );
        }
      } catch (e) {
        AppLog.warn(
          LogEvents.authSessionStart,
          message: 'login failed',
          data: <String, Object?>{'action': 'login', 'state': 'failed'},
          err: e,
        );
        return (success: false, error: e.toString(), data: null);
      }
    });
  }

  /// Register new user with required Cloudflare Turnstile token and legal consent.
  Future<({bool success, String? error, Map<String, dynamic>? data})> signup({
    required String username,
    required String password,
    required String name,
    required String captchaToken,
    required bool acceptLegal,
    required bool isOver16,
  }) {
    return CorrelationId.run(() async {
      AppLog.info(
        LogEvents.authSessionStart,
        message: 'signup started',
        data: <String, Object?>{'action': 'signup'},
      );
      try {
        final res = await _auth.signup.signUp(
          username.trim().toLowerCase(),
          password,
          name.trim(),
          <String, dynamic>{
            'privacy': acceptLegal,
            'tos': acceptLegal,
            'isOver16': isOver16,
          },
          captchaToken,
        );

        if (res.success) {
          return (success: true, error: null, data: res.data);
        } else {
          AppLog.warn(
            LogEvents.authSessionStart,
            message: 'signup failed',
            data: <String, Object?>{'action': 'signup', 'state': 'failed'},
          );
          return (
            success: false,
            error: res.error ?? 'Signup failed. Please try again.',
            data: null,
          );
        }
      } catch (e) {
        AppLog.warn(
          LogEvents.authSessionStart,
          message: 'signup failed',
          data: <String, Object?>{'action': 'signup', 'state': 'failed'},
          err: e,
        );
        return (success: false, error: e.toString(), data: null);
      }
    });
  }
}

/// Global [OnboardingManager] singleton.
final onboardingManager = OnboardingManager();

/// Global [authProvider] directly driven by [onboardingManager].
final authProvider = StateNotifierProvider<OnboardingManager, bool>(
  (ref) => onboardingManager,
);
