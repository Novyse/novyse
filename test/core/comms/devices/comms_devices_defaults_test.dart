import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';

CommsDevice _device(
  String id,
  String label, {
  CommsDeviceKind kind = CommsDeviceKind.audioInput,
  String? groupId,
}) => CommsDevice(id: id, label: label, kind: kind, groupId: groupId);

void main() {
  group('resolveLiveKitDeviceId', () {
    test('maps the pseudo id and empty values to null', () {
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId(null), isNull);
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId(''), isNull);
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId('default'), isNull);
    });

    test('keeps a concrete device id', () {
      expect(CommsDevicesDefaults.resolveLiveKitDeviceId('mic-1'), 'mic-1');
    });
  });

  group('microphoneCaptureMatches', () {
    test('requires the track to be opened on the wanted device', () {
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'mic-1',
          requestedId: 'mic-1',
          capturedId: null,
        ),
        isTrue,
      );
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'mic-1',
          requestedId: 'mic-2',
          capturedId: 'mic-1',
        ),
        isFalse,
      );
    });

    test('detects a browser that captured another device', () {
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'mic-1',
          requestedId: 'mic-1',
          capturedId: 'mic-2',
        ),
        isFalse,
      );
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'mic-1',
          requestedId: 'mic-1',
          capturedId: 'mic-1',
        ),
        isTrue,
      );
    });

    test('does not restart while the capture device is unknown', () {
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: 'mic-1',
          requestedId: 'mic-1',
          capturedId: null,
        ),
        isTrue,
      );
    });

    test('the system default has no device to compare', () {
      expect(
        CommsDevicesDefaults.microphoneCaptureMatches(
          target: null,
          requestedId: null,
          capturedId: 'mic-2',
        ),
        isTrue,
      );
    });
  });

  group('defaultOptionLabel', () {
    test('renders the plain default when the name is unknown', () {
      expect(CommsDevicesDefaults.defaultOptionLabel(null), 'Default');
      expect(CommsDevicesDefaults.defaultOptionLabel('  '), 'Default');
    });

    test('appends the system default name', () {
      expect(
        CommsDevicesDefaults.defaultOptionLabel('Headset'),
        'Default: Headset',
      );
    });
  });

  group('collapseSystemDefault', () {
    test('drops pseudo devices and folds the alias into the default', () {
      final result = CommsDevicesDefaults.collapseSystemDefault([
        _device('default', 'Default', groupId: 'g1'),
        _device('mic-1', 'Headset', groupId: 'g1'),
        _device('mic-2', 'Desk mic', groupId: 'g2'),
      ]);

      expect(result.devices.map((d) => d.id), ['mic-2']);
      expect(result.systemDefault.id, 'mic-1');
      expect(result.systemDefault.label, 'Headset');
    });

    test('also drops the communications pseudo device', () {
      final result = CommsDevicesDefaults.collapseSystemDefault([
        _device('communications', 'Communications'),
        _device('mic-1', 'Mic'),
      ]);

      expect(result.devices.map((d) => d.id), ['mic-1']);
      expect(result.systemDefault.id, isNull);
    });

    test('matches the OS default by label', () {
      final result = CommsDevicesDefaults.collapseSystemDefault(
        [_device('mic-1', 'Headset'), _device('mic-2', 'Desk mic')],
        osDefaultLabel: 'desk mic',
      );

      expect(result.devices.map((d) => d.id), ['mic-1']);
      expect(result.systemDefault.id, 'mic-2');
      expect(result.systemDefault.label, 'Desk mic');
    });

    test('matches the OS default by device id', () {
      final result = CommsDevicesDefaults.collapseSystemDefault(
        [_device('mic-1', 'Headset'), _device('mic-2', 'Desk mic')],
        osDefaultId: 'mic-2',
      );

      expect(result.devices.map((d) => d.id), ['mic-1']);
      expect(result.systemDefault.id, 'mic-2');
    });

    test('maps a virtual role entry to its physical device', () {
      final result = CommsDevicesDefaults.collapseSystemDefault([
        _device('role-1', 'Default - Headset'),
        _device('mic-1', 'Headset'),
      ]);

      expect(result.devices.map((d) => d.id), isEmpty);
      expect(result.systemDefault.id, 'mic-1');
      expect(result.systemDefault.label, 'Headset');
    });

    test('keeps the raw label when there is no separator', () {
      final result = CommsDevicesDefaults.collapseSystemDefault(
        [_device('mic-1', 'Headset')],
        osDefaultId: 'mic-1',
      );

      expect(result.systemDefault.label, 'Headset');
    });

    test('reports no default when nothing matches', () {
      final result = CommsDevicesDefaults.collapseSystemDefault([
        _device('mic-1', 'Headset'),
      ]);

      expect(result.devices.map((d) => d.id), ['mic-1']);
      expect(result.systemDefault.id, isNull);
      expect(result.systemDefault.label, isNull);
    });
  });

  group('CommsDevice', () {
    test('flags the default pseudo id', () {
      expect(
        _device(CommsDevicesDefaults.kDefaultId, 'Default').isSystemDefault,
        isTrue,
      );
      expect(_device('mic-1', 'Mic').isSystemDefault, isFalse);
    });

    test('equality keys on id and kind only', () {
      expect(_device('mic-1', 'A'), _device('mic-1', 'B'));
      expect(
        _device('mic-1', 'A') ==
            _device('mic-1', 'A', kind: CommsDeviceKind.videoInput),
        isFalse,
      );
      expect(_device('mic-1', 'A').hashCode, _device('mic-1', 'B').hashCode);
    });
  });
}
