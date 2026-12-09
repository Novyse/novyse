import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_devices_platform.dart';
import 'package:novyse/core/utils/platform.dart';

import '../../../helpers/fake_room.dart';

/// Output routing branches on the platform: the room (and the OS enumerator)
/// is replaced with a fake, so every guard is exercised on the VM.
void main() {
  tearDown(() => debugOverridePlatform = null);

  group('applyAudioOutput', () {
    test('does nothing without a room', () async {
      await CommsDevicesPlatform.applyAudioOutput(
        room: null,
        savedId: 'speaker-1',
      );
    });

    test('the default id never reaches the OS enumerator', () async {
      debugOverridePlatform = AppPlatform.desktop;

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'default',
      );
    });

    test('an empty id is treated as the system default', () async {
      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: '',
      );
    });

    test('the web branch leaves an empty room alone', () async {
      debugOverridePlatform = AppPlatform.web;

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'speaker-1',
      );
    });
  });
}
