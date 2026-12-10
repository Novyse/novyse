import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';

void main() {
  group('CommsDevicesDefaults', () {
    test('resolveLiveKitDeviceId', () {
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId(null), isNull);
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId(''), isNull);
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId('default'), isNull);
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId('abc'), 'abc');
    });

    test('microphoneCaptureMatches', () {
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: null,
          requestedId: null,
        ),
        isTrue,
      );
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'a',
          requestedId: 'b',
        ),
        isFalse,
      );
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'a',
          requestedId: 'a',
          capturedId: 'a',
        ),
        isTrue,
      );
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'a',
          requestedId: 'a',
          capturedId: 'b',
        ),
        isFalse,
      );
    });

    test('defaultOptionLabel', () {
      expect(CommsDevicesDefaults.defaultOptionLabel(null), 'Default');
      expect(
        CommsDevicesDefaults.defaultOptionLabel('  Headset  '),
        'Default: Headset',
      );
    });

    test('collapseSystemDefault with no devices', () {
      final result = CommsDevicesDefaults.collapseSystemDefault(const []);
      expect(result.devices, isEmpty);
      expect(result.systemDefault.id, isNull);
    });

    test('collapseSystemDefault folds the default alias', () {
      const mic = CommsDevice(
        id: 'mic-1',
        label: 'Microphone',
        kind: CommsDeviceKind.audioInput,
        groupId: 'g1',
      );
      const alias = CommsDevice(
        id: 'default',
        label: 'Default - Microphone',
        kind: CommsDeviceKind.audioInput,
        groupId: 'g1',
      );
      final result = CommsDevicesDefaults.collapseSystemDefault([mic, alias]);
      expect(result.systemDefault.id, 'mic-1');
      expect(result.devices.map((d) => d.id), isNot(contains('mic-1')));
    });
  });
}
