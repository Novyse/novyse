import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/realtime/reconnect.dart';

void main() {
  late int opens;
  late List<bool> forcedRefresh;
  late int invalidSessions;
  late ReconnectScheduler scheduler;

  setUp(() {
    opens = 0;
    forcedRefresh = <bool>[];
    invalidSessions = 0;
    scheduler = ReconnectScheduler(
      onOpen: ({bool forceRefreshToken = false}) async {
        opens++;
        forcedRefresh.add(forceRefreshToken);
      },
      onSessionInvalid: () => invalidSessions++,
    );
  });

  tearDown(() => scheduler.reset());

  testWidgets('reconnects after a server shutdown with backoff', (
    tester,
  ) async {
    scheduler.afterServerShutdown();
    expect(opens, 0);

    await tester.pump(const Duration(milliseconds: 500));
    expect(opens, 1);
  });

  testWidgets('schedules only one shutdown reconnect at a time', (
    tester,
  ) async {
    scheduler.afterServerShutdown();
    scheduler.afterServerShutdown();

    await tester.pump(const Duration(milliseconds: 500));
    expect(opens, 1);
  });

  testWidgets('a pending shutdown retry is dropped by beforeOpening', (
    tester,
  ) async {
    scheduler.afterServerShutdown();
    scheduler.beforeOpening();

    await tester.pump(const Duration(seconds: 1));
    expect(opens, 0);
  });

  testWidgets('retries an auth failure with a fresh token', (tester) async {
    scheduler.afterAuthFailure('AUTH_INVALID_TOKEN');

    await tester.pump(const Duration(seconds: 1));
    expect(opens, 1);
    expect(forcedRefresh, [true]);
  });

  testWidgets('a new auth failure replaces the pending retry', (
    tester,
  ) async {
    scheduler.afterAuthFailure('AUTH_INVALID_TOKEN');
    await tester.pump(const Duration(milliseconds: 500));
    scheduler.afterAuthFailure('AUTH_INVALID_TOKEN');

    await tester.pump(const Duration(seconds: 1));
    expect(opens, 0);

    await tester.pump(const Duration(seconds: 1));
    expect(opens, 1);
  });

  testWidgets('invalidates the session once the auth budget is exhausted', (
    tester,
  ) async {
    for (var i = 0; i < 4; i++) {
      scheduler.afterAuthFailure('AUTH_INVALID_TOKEN');
    }
    expect(invalidSessions, 0);

    scheduler.afterAuthFailure('AUTH_INVALID_TOKEN');

    expect(invalidSessions, 1);
    expect(opens, 0);
  });

  testWidgets('reset clears the attempt counters', (tester) async {
    scheduler.afterAuthFailure('AUTH_INVALID_TOKEN');
    scheduler.reset();

    for (var i = 0; i < 4; i++) {
      scheduler.afterAuthFailure('AUTH_INVALID_TOKEN');
    }
    expect(invalidSessions, 0);

    scheduler.reset();
  });
}
