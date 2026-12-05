import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';

import '../../helpers/fake_room.dart';

/// The screen-share and live-device mixes act on `CommsState.room` and on the
/// device notifier. Seeding the room with a [FakeRoom] covers the guards, the
/// bookkeeping and the audio-output re-routing without native WebRTC.
class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

class _StubDevices extends CommsDevicesNotifier {
  _StubDevices(this.onWrite);

  final void Function(String what, String id) onWrite;

  @override
  CommsDevicesState build() => const CommsDevicesState();

  @override
  Stream<void> get deviceChanges => const Stream<void>.empty();

  @override
  Future<void> refresh() async {}

  @override
  Future<bool> setAudioInput(String id) async {
    onWrite('input', id);
    return true;
  }

  @override
  Future<bool> setAudioOutput(String id) async {
    onWrite('output', id);
    return true;
  }

  @override
  Future<bool> setVideoInput(String id) async {
    onWrite('camera', id);
    return true;
  }
}

class _StubSettings extends SettingsController {
  _StubSettings(this.preset);

  final Map<String, Object?> preset;

  @override
  Map<String, Object?> build() => Map<String, Object?>.of(preset);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    state = <String, Object?>{...state, settingKey: value};
    return true;
  }
}

final l10n = lookupAppL10n(const Locale('en'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  final writes = <String, String>{};

  tearDown(() {
    container.dispose();
    writes.clear();
  });

  ProviderContainer seed(
    CommsState state, {
    Map<String, Object?> settings = const <String, Object?>{},
  }) {
    container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(() => _StubSettings(settings)),
        commsDevicesProvider.overrideWith(
          () => _StubDevices((what, id) => writes[what] = id),
        ),
        commsProvider.overrideWith(() => _Comms(state)),
      ],
    );
    return container;
  }

  CommsState read() => container.read(commsProvider);
  CommsNotifier notifier() => container.read(commsProvider.notifier);

  group('screen share guards', () {
    test('a share without a room never starts', () async {
      seed(const CommsState());

      expect(
        await notifier().startScreenShare(config: const ScreenShareConfig()),
        isNull,
      );
    });

    test('a share in a room without a local participant never starts', () async {
      seed(CommsState(room: FakeRoom()));

      expect(
        await notifier().startScreenShare(config: const ScreenShareConfig()),
        isNull,
      );
    });

    test('stopping without a room does not throw', () async {
      seed(const CommsState());

      await notifier().stopScreenShare();
      await notifier().stopScreenShare('TR_missing');

      expect(read().activeScreenShareTrackSids, isEmpty);
    });

    test('stopping a share with no local participant does not throw', () async {
      seed(CommsState(room: FakeRoom()));

      await notifier().stopScreenShare('TR_1');

      expect(read().activeScreenShareTrackSids, isEmpty);
    });

    test('switching the source needs a local participant', () async {
      seed(CommsState(room: FakeRoom()));

      expect(
        await notifier().switchScreenShareSource('TR_1', 'screen-2'),
        isFalse,
      );
    });

    test('toggling share audio needs a room', () async {
      seed(const CommsState());

      expect(await notifier().setScreenShareAudio('TR_1', true), isFalse);
    });

    test('a room without a local participant refuses the audio too', () async {
      seed(CommsState(room: FakeRoom()));

      expect(await notifier().setScreenShareAudio('TR_1', false), isFalse);
    });

    test('enabling the audio without a target is refused', () async {
      seed(CommsState(room: FakeRoom()));

      expect(await notifier().setScreenShareAudio('TR_1', true), isFalse);
    });
  });

  group('remote share bookkeeping', () {
    test('no room means no publication', () {
      seed(const CommsState());

      expect(notifier().findRemoteTrackPublication('TR_1'), isNull);
    });

    test('an empty room has no publication either', () {
      seed(CommsState(room: FakeRoom()));

      expect(notifier().findRemoteTrackPublication('TR_1'), isNull);
    });

    test('hiding and showing a share flips the flag', () async {
      seed(const CommsState());

      await notifier().setShareVideoHidden('TR_1', true);
      expect(read().isShareVideoHidden('TR_1'), isTrue);

      await notifier().setShareVideoHidden('TR_1', false);
      expect(read().isShareVideoHidden('TR_1'), isFalse);
    });

    test('hiding twice keeps the flag stable', () async {
      seed(const CommsState());

      await notifier().setShareVideoHidden('TR_1', true);
      await notifier().setShareVideoHidden('TR_1', true);

      expect(read().isShareVideoHidden('TR_1'), isTrue);
    });

    test('the remote quality is remembered for every level', () async {
      seed(const CommsState());

      await notifier().setRemoteScreenShareQuality('TR_1', 'low');
      expect(read().remoteScreenShareQualities['TR_1'], 'low');

      await notifier().setRemoteScreenShareQuality('TR_1', 'medium');
      expect(read().remoteScreenShareQualities['TR_1'], 'medium');

      await notifier().setRemoteScreenShareQuality('TR_1', 'auto');
      expect(read().remoteScreenShareQualities['TR_1'], 'auto');
    });
  });

  group('live devices', () {
    test('switching the microphone persists the choice', () async {
      seed(const CommsState());

      await notifier().setAudioInputDevice('mic-2');

      expect(writes['input'], 'mic-2');
    });

    test('switching the camera persists the choice', () async {
      seed(const CommsState());

      await notifier().setVideoInputDevice('cam-2');

      expect(writes['camera'], 'cam-2');
    });

    test('switching the output persists and re-routes', () async {
      seed(const CommsState());

      await notifier().setAudioOutputDevice('spk-2');

      expect(writes['output'], 'spk-2');
    });

    test('re-applying the output without a room is a no-op', () async {
      seed(const CommsState());

      await notifier().applySavedAudioOutput();

      expect(read().room, isNull);
    });

    test('video settings are skipped while the camera is off', () async {
      seed(CommsState(room: FakeRoom(), isVideoEnabled: false));

      await notifier().applyVideoSettingsLive();

      expect(read().isVideoEnabled, isFalse);
    });

    test('the camera cannot cycle without a room', () async {
      seed(const CommsState());

      expect(await notifier().switchCamera(), isNull);
    });
  });

  group('speaker mute', () {
    test('deafening remembers the microphone was on', () async {
      seed(const CommsState(isAudioEnabled: true, isAudioOutputEnabled: true));

      await notifier().toggleAudioOutput();

      expect(read().isAudioOutputEnabled, isFalse);
      expect(read().wasMicEnabledBeforeSpeakerMute, isTrue);
    });

    test('undeafening restores the previous microphone', () async {
      seed(
        const CommsState(
          isAudioOutputEnabled: false,
          wasMicEnabledBeforeSpeakerMute: true,
        ),
      );

      await notifier().toggleAudioOutput();

      expect(read().isAudioOutputEnabled, isTrue);
      expect(read().wasMicEnabledBeforeSpeakerMute, isNull);
    });

    test('a microphone that was already off stays off', () async {
      seed(
        const CommsState(
          isAudioOutputEnabled: false,
          isAudioEnabled: false,
          wasMicEnabledBeforeSpeakerMute: false,
        ),
      );

      await notifier().toggleAudioOutput();

      expect(read().isAudioOutputEnabled, isTrue);
      expect(read().wasMicEnabledBeforeSpeakerMute, isNull);
    });
  });
}
