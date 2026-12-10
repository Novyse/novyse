import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/notifications/fcm_service.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FcmService.debugSupported = true;
    FcmService.debugTokenReader = () async => 'auth-token';
  });

  tearDown(() {
    FcmService.debugSupported = null;
    FcmService.debugTokenReader = null;
    setApiGatewayForTesting(null);
  });

  group('FcmService', () {
    test('isSupported follows the forced flag', () {
      FcmService.debugSupported = true;
      expect(FcmService.instance.isSupported, isTrue);

      FcmService.debugSupported = false;
      expect(FcmService.instance.isSupported, isFalse);
    });

    test('a logged-out user never syncs the push token', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);
      FcmService.debugTokenReader = () async => null;

      expect(await FcmService.instance.saveToken('push-1'), isFalse);
      expect(gateway.http.requests, isEmpty);
    });

    test('an empty auth token never syncs the push token', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);
      FcmService.debugTokenReader = () async => '';

      expect(await FcmService.instance.saveToken('push-1'), isFalse);
      expect(gateway.http.requests, isEmpty);
    });

    test('an accepted token is sent and remembered', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);

      expect(await FcmService.instance.saveToken('push-1'), isTrue);

      final request = gateway.http.requests.single;
      expect(request.method, 'PATCH');
      expect(request.path, contains('push-token'));
      expect(request.json['pushToken'], 'push-1');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('fcm_push_token'), 'push-1');
    });

    test('a confirmed token is not sent twice', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);

      expect(await FcmService.instance.saveToken('push-1'), isTrue);
      expect(await FcmService.instance.saveToken('push-1'), isTrue);
      expect(gateway.http.requests, hasLength(1));
    });

    test('a different token is sent again', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);

      await FcmService.instance.saveToken('push-1');
      await FcmService.instance.saveToken('push-2');

      expect(gateway.http.requests, hasLength(2));
      expect(gateway.http.requests.last.json['pushToken'], 'push-2');
    });

    test('a rejected token is not remembered', () async {
      final gateway = FakeGateway.failure();
      setApiGatewayForTesting(gateway);

      expect(await FcmService.instance.saveToken('push-1'), isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('fcm_push_token'), isNull);
    });

    test('clearConfirmedToken makes the next sync send again', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);

      await FcmService.instance.saveToken('push-1');
      await FcmService.instance.clearConfirmedToken();
      await FcmService.instance.saveToken('push-1');

      expect(gateway.http.requests, hasLength(2));
    });

    test('unregister clears the confirmation and the server token', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);

      await FcmService.instance.saveToken('push-1');
      await FcmService.instance.unregister();

      expect(
        (await SharedPreferences.getInstance()).getString('fcm_push_token'),
        isNull,
      );
      expect(
        gateway.http.requests.any(
          (r) => r.method == 'DELETE' && r.path.contains('push-token'),
        ),
        isTrue,
      );
    });

    test('unregister on an unsupported platform only clears prefs', () async {
      final gateway = FakeGateway.always(<String, dynamic>{});
      setApiGatewayForTesting(gateway);
      await FcmService.instance.saveToken('push-1');
      final sent = gateway.http.requests.length;

      FcmService.debugSupported = false;
      await FcmService.instance.unregister();

      expect(gateway.http.requests, hasLength(sent));
      expect(
        (await SharedPreferences.getInstance()).getString('fcm_push_token'),
        isNull,
      );
    });

    test(
      'updateToken and requestPermission are no-ops when unsupported',
      () async {
        FcmService.debugSupported = false;

        await FcmService.instance.updateToken();
        await FcmService.instance.requestPermission();
      },
    );
  });
}
