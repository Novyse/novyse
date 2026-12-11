import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/app_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the identifiers are lowercase hex of the expected length', () {
    final session = AppSession.forTesting();

    expect(RegExp(r'^[0-9a-f]{8}$').hasMatch(session.appSessionId), isTrue);
    expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(session.installId), isTrue);
  });

  test('two sessions do not share an identifier', () {
    expect(
      AppSession.forTesting().appSessionId,
      isNot(AppSession.forTesting().appSessionId),
    );
  });

  test('the identity block carries only the local identifiers', () {
    final session = AppSession.forTesting(appSessionId: 'abcd1234');

    expect(session.identity(), <String, Object?>{'appSessionId': 'abcd1234'});
  });

  test('the identity block adds the user pseudonym when available', () {
    final session = AppSession.forTesting(
      appSessionId: 'abcd1234',
      userRef: 'u_abcdef',
    );

    expect(session.identity(), <String, Object?>{
      'appSessionId': 'abcd1234',
      'userRef': 'u_abcdef',
    });
  });

  test('hydrate reuses the stored pseudonym', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppSession.userRefKey: 'u_abc123',
    });

    final session = AppSession.forTesting();
    await session.hydrate();

    expect(session.userRef, 'u_abc123');
  });

  test('hydrate creates and stores a pseudonym once', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final session = AppSession.forTesting();
    await session.hydrate();

    expect(session.userRef, matches(RegExp(r'^u_[0-9a-f]{6}$')));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppSession.userRefKey), session.userRef);
  });

  test('hydrate does not throw when the preferences are unavailable', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final session = AppSession.forTesting();
    await session.hydrate();
    await session.hydrate();

    expect(session.userRef, isNotNull);
  });
}
