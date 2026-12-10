import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/auth/use_qr_code.dart';

/// Serves the two QR endpoints from a script instead of the auth SDK.
class _FakeQrApi implements QrCodeApi {
  final List<QrCodeResult> sessions = <QrCodeResult>[];
  QrCodeResult Function(String token)? onStatus;
  bool throwOnSession = false;

  int sessionCalls = 0;
  final List<String> polled = <String>[];

  @override
  Future<QrCodeResult> newSession() async {
    sessionCalls++;
    if (throwOnSession) throw StateError('network down');
    if (sessions.isEmpty) {
      return const QrCodeResult(success: false, error: 'no session');
    }
    return sessions.length == 1 ? sessions.single : sessions.removeAt(0);
  }

  @override
  Future<QrCodeResult> status(String token) async {
    polled.add(token);
    return onStatus?.call(token) ??
        const QrCodeResult(success: true, data: {'status': 'PENDING'});
  }
}

void main() {
  group('QrCodeController', () {
    test('formatTime formats seconds into M:SS correctly', () {
      expect(QrCodeController.formatTime(120), '2:00');
      expect(QrCodeController.formatTime(119), '1:59');
      expect(QrCodeController.formatTime(65), '1:05');
      expect(QrCodeController.formatTime(9), '0:09');
      expect(QrCodeController.formatTime(0), '0:00');
    });

    test('initial state defaults correctly', () {
      final controller = QrCodeController();
      expect(controller.state.qrToken, isNull);
      expect(controller.state.remainingTime, 0);
      expect(controller.state.isLoading, isFalse);
      expect(controller.state.error, isNull);
      controller.dispose();
    });

    test('copyWith updates state correctly', () {
      const state = QrCodeState(
        qrToken: 'test-token',
        remainingTime: 60,
        isLoading: false,
      );

      final updated = state.copyWith(remainingTime: 59);
      expect(updated.qrToken, 'test-token');
      expect(updated.remainingTime, 59);
      expect(updated.isLoading, isFalse);

      final cleared = updated.copyWith(clearToken: true);
      expect(cleared.qrToken, isNull);
      expect(cleared.remainingTime, 59);
    });
  });

  group('QrCodeController session', () {
    testWidgets('a session with a millisecond expiry starts the countdown', (
      tester,
    ) async {
      final api = _FakeQrApi();
      api.sessions.add(
        QrCodeResult(
          success: true,
          data: {
            'token': 'qr-token',
            'expiresAt': DateTime.now().millisecondsSinceEpoch + 120 * 1000,
          },
        ),
      );
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();

      expect(controller.state.qrToken, 'qr-token');
      expect(controller.state.isLoading, isFalse);
      expect(controller.state.error, isNull);
      expect(controller.state.remainingTime, closeTo(120, 2));
    });

    testWidgets('a session with a second expiry is counted in seconds', (
      tester,
    ) async {
      final api = _FakeQrApi();
      api.sessions.add(
        QrCodeResult(
          success: true,
          data: {
            'token': 'qr-token',
            'expiresAt': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 90,
          },
        ),
      );
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();

      expect(controller.state.remainingTime, closeTo(90, 2));
    });

    testWidgets('a plain duration expiry is used as it is', (tester) async {
      final api = _FakeQrApi();
      api.sessions.add(
        const QrCodeResult(
          success: true,
          data: {'token': 'qr-token', 'expiresAt': 45.9},
        ),
      );
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();

      expect(controller.state.remainingTime, 45);
    });

    testWidgets('the countdown ticks and refreshes an expired token', (
      tester,
    ) async {
      final api = _FakeQrApi();
      api.sessions.addAll([
        const QrCodeResult(
          success: true,
          data: {'token': 'old', 'expiresAt': 2},
        ),
        const QrCodeResult(
          success: true,
          data: {'token': 'new', 'expiresAt': 60},
        ),
      ]);
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();
      expect(controller.state.remainingTime, 2);

      await tester.pump(const Duration(seconds: 1));
      expect(controller.state.remainingTime, 1);

      await tester.pump(const Duration(seconds: 1));
      expect(api.sessionCalls, 2);
      expect(controller.state.qrToken, 'new');
      expect(controller.state.remainingTime, 60);
    });

    testWidgets('a failed session shows the error and stops loading', (
      tester,
    ) async {
      final api = _FakeQrApi();
      api.sessions.add(
        const QrCodeResult(success: false, error: 'Too many sessions'),
      );
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();

      expect(controller.state.isLoading, isFalse);
      expect(controller.state.error, 'Too many sessions');
      expect(controller.state.qrToken, isNull);
    });

    testWidgets('a successful session without data is an error', (
      tester,
    ) async {
      final api = _FakeQrApi();
      api.sessions.add(const QrCodeResult(success: true));
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();

      expect(controller.state.error, 'Failed to generate QR token');
    });

    testWidgets('a throwing session reports the failure', (tester) async {
      final api = _FakeQrApi()..throwOnSession = true;
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();

      expect(controller.state.isLoading, isFalse);
      expect(controller.state.error, contains('network down'));
    });

    testWidgets('an authorized poll hands the session to the caller', (
      tester,
    ) async {
      final api = _FakeQrApi();
      api.sessions.add(
        const QrCodeResult(
          success: true,
          data: {'token': 'qr-token', 'expiresAt': 60},
        ),
      );
      api.onStatus = (_) => const QrCodeResult(
        success: true,
        data: {'status': 'AUTHORIZED', 'token': 'session-token'},
      );
      Map<String, dynamic>? authorized;
      final controller = QrCodeController(
        api: api,
        onAuthorized: (data) => authorized = data,
      );
      addTearDown(controller.dispose);

      await controller.fetchQrToken();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(api.polled, ['qr-token']);
      expect(authorized?['token'], 'session-token');

      final polls = api.polled.length;
      await tester.pump(const Duration(seconds: 6));
      expect(api.polled, hasLength(polls));
    });

    testWidgets('a rejected poll fetches a new token', (tester) async {
      final api = _FakeQrApi();
      api.sessions.addAll([
        const QrCodeResult(
          success: true,
          data: {'token': 'old', 'expiresAt': 60},
        ),
        const QrCodeResult(
          success: true,
          data: {'token': 'new', 'expiresAt': 60},
        ),
      ]);
      api.onStatus = (_) =>
          const QrCodeResult(success: false, error: 'expired');
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(api.sessionCalls, 2);
      expect(controller.state.qrToken, 'new');
    });

    testWidgets('a throwing poll keeps the current token', (tester) async {
      final api = _FakeQrApi();
      api.sessions.add(
        const QrCodeResult(
          success: true,
          data: {'token': 'qr-token', 'expiresAt': 60},
        ),
      );
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      await controller.fetchQrToken();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(controller.state.qrToken, 'qr-token');
      expect(controller.state.isLoading, isFalse);
    });

    testWidgets('init starts a session', (tester) async {
      final api = _FakeQrApi();
      api.sessions.add(
        const QrCodeResult(
          success: true,
          data: {'token': 'qr-token', 'expiresAt': 60},
        ),
      );
      final controller = QrCodeController(api: api);
      addTearDown(controller.dispose);

      controller.init();
      await tester.pump();

      expect(controller.state.qrToken, 'qr-token');
    });

    testWidgets('a disposed controller drops the answer', (tester) async {
      final api = _FakeQrApi();
      final controller = QrCodeController(api: api);

      final pending = controller.fetchQrToken();
      controller.dispose();
      await pending;

      expect(controller.state.qrToken, isNull);
    });
  });
}
