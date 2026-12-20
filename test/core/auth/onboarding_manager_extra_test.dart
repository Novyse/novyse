import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/services/api_gateway.dart';

import '../../helpers/fake_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  tearDown(() {
    setApiGatewayForTesting(null);
  });

  test('checkInitialSession with no credentials reports anonymous', () async {
    final manager = OnboardingManager();

    expect(await manager.checkInitialSession(), isFalse);
    expect(manager.state, isFalse);
  });

  test('isInitialized follows the stored init flag', () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'userUUID': 'u1',
      'init_u1': 'false',
    });
    expect(await OnboardingManager().isInitialized(), isFalse);

    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'userUUID': 'u1',
      'init_u1': 'true',
    });
    expect(await OnboardingManager().isInitialized(), isTrue);
  });

  test('isLoggedIn accepts a stored session marker', () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'sessionId': 'session-1',
    });

    expect(await OnboardingManager().isLoggedIn(), isTrue);
  });

  test('checkHandleAvailability uses the global gateway', () async {
    setApiGatewayForTesting(FakeGateway.always(<String, Object?>{
      'available': true,
    }));
    final manager = OnboardingManager();

    final ok = await manager.checkHandleAvailability('ada');
    expect(ok.success, isTrue);
    expect(ok.available, isTrue);

    setApiGatewayForTesting(FakeGateway.offline());
    final failed = await manager.checkHandleAvailability('ada');
    expect(failed.success, isFalse);
    expect(failed.available, isNull);
  });
}
