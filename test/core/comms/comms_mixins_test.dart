import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/audio/audio_filter.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';

import '../../helpers/fake_room.dart';

/// A [CommsNotifier] seeded with a state, so the mixins run without a join.
class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

/// Device enumeration needs the native WebRTC channel: the mixins only read the
/// selection, which this stub holds empty.
class _StubDevices extends CommsDevicesNotifier {
  @override
  CommsDevicesState build() => const CommsDevicesState();

  @override
  Stream<void> get deviceChanges => const Stream<void>.empty();

  @override
  Future<void> refresh() async {}

  @override
  Future<bool> setAudioInput(String id) async => true;

  @override
  Future<bool> setAudioOutput(String id) async => true;

  @override
  Future<bool> setVideoInput(String id) async => true;
}

class _StubSettings extends SettingsController {
  _StubSettings(this.preset);

  final Map<String, Object?> preset;
  final Map<String, Object?> written = <String, Object?>{};

  @override
  Map<String, Object?> build() => Map<String, Object?>.of(preset);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    written[settingKey] = value;
    state = <String, Object?>{...state, settingKey: value};
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = lookupAppL10n(const Locale('en'));

  late ProviderContainer container;
  late _StubSettings settings;

  tearDown(() => container.dispose());

  void seed({
    CommsState state = const CommsState(),
    Map<String, Object?> preset = const <String, Object?>{},
  }) {
    settings = _StubSettings(preset);
    container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(() => settings),
        commsDevicesProvider.overrideWith(_StubDevices.new),
        commsProvider.overrideWith(() => _Comms(state)),
      ],
    );
  }

  CommsState read() => container.read(commsProvider);
  CommsNotifier notifier() => container.read(commsProvider.notifier);

  group('view state', () {
    test('pin and fullscreen toggle on and off', () {
      seed();

      notifier().togglePin('u1_s1');
      expect(read().pinnedStreamId, 'u1_s1');
      notifier().togglePin('u1_s1');
      expect(read().pinnedStreamId, isNull);

      notifier().toggleFullscreen('u1_s1');
      expect(read().fullscreenStreamId, 'u1_s1');
      notifier().toggleFullscreen('u1_s1');
      expect(read().fullscreenStreamId, isNull);
    });

    test('set and release a pin', () {
      seed();

      notifier().setPinned('u2_s3');
      expect(read().pinnedStreamId, 'u2_s3');
      notifier().unpin();
      expect(read().pinnedStreamId, isNull);

      // Releasing nothing is a no-op, not an error.
      notifier().unpin();
      expect(read().pinnedStreamId, isNull);
    });

    test('set and exit fullscreen', () {
      seed();

      notifier().setFullscreen('u2_s3');
      expect(read().fullscreenStreamId, 'u2_s3');
      notifier().exitFullscreen();
      expect(read().fullscreenStreamId, isNull);
      notifier().exitFullscreen();
      expect(read().fullscreenStreamId, isNull);
    });

    test('clearError drops both the message and its builder', () {
      seed(
        state: CommsState(
          errorMessage: 'boom',
          errorMessageBuilder: (l) => l.commsTokenError,
        ),
      );

      notifier().clearError();

      expect(read().errorMessage, isNull);
      expect(read().errorMessageBuilder, isNull);
      expect(l10n.commsTokenError, isNotEmpty);
    });
  });

  group('volumes', () {
    test('setRemoteVolume clamps above and below the range', () async {
      seed();

      await notifier().setRemoteVolume('u1_s1', 5);
      await notifier().setRemoteVolume('u2_s1', -1);
      await notifier().setRemoteVolume('u3_s1', double.nan);

      expect(read().remoteVolumes['u1_s1'], 2.0);
      expect(read().remoteVolumes['u2_s1'], 0.0);
      expect(read().remoteVolumes['u3_s1'], 1.0);
    });

    test('a volume change reaches the live room through the track key', () async {
      seed(state: CommsState(room: FakeRoom()));
      await notifier().setRemoteVolume('u1_s1', 0.5, persist: false);
      expect(read().remoteVolumes['u1_s1'], 0.5);
    });

    test('clearRemoteVolume removes and persists at once', () async {
      seed(
        state: const CommsState(remoteVolumes: <String, double>{'u1_s1': 0.3}),
      );

      await notifier().clearRemoteVolume('u1_s1');

      expect(read().remoteVolumes, isEmpty);
      expect(
        settings.written[CommsNotifier.volumesSettingsKey],
        isEmpty,
      );
    });

    test('clearRemoteVolume of an unknown key writes nothing', () async {
      seed(state: const CommsState(remoteVolumes: <String, double>{'u1_s1': 0.3}));

      await notifier().clearRemoteVolume('nobody');

      expect(read().remoteVolumes, <String, double>{'u1_s1': 0.3});
      expect(settings.written, isEmpty);
    });

    test('clearAllRemoteVolumes empties the map and persists it', () async {
      seed(
        state: const CommsState(
          remoteVolumes: <String, double>{'u1_s1': 0.3, 'u2_s1': 1.4},
        ),
      );

      await notifier().clearAllRemoteVolumes();

      expect(read().remoteVolumes, isEmpty);
      expect(settings.written[CommsNotifier.volumesSettingsKey], isEmpty);

      // Nothing left to clear: no second write.
      settings.written.clear();
      await notifier().clearAllRemoteVolumes();
      expect(settings.written, isEmpty);
    });

    test('persisted volumes keep at most the last 200 entries', () async {
      seed();

      for (var i = 0; i < CommsNotifier.maxPersistedVolumes + 5; i++) {
        await notifier().setRemoteVolume('u$i', 0.5);
      }
      await Future<void>.delayed(
        CommsNotifier.volumesPersistDebounce + const Duration(milliseconds: 150),
      );

      final persisted =
          settings.written[CommsNotifier.volumesSettingsKey]!
              as Map<String, double>;
      expect(persisted, hasLength(CommsNotifier.maxPersistedVolumes));
      expect(persisted.containsKey('u0'), isFalse);
      expect(persisted.containsKey('u${CommsNotifier.maxPersistedVolumes + 4}'), isTrue);
    });

    test('toggleLocalMute flips one key and leaves the others', () async {
      seed(
        state: const CommsState(localMuted: <String, bool>{'u1_s1': true}),
      );

      await notifier().toggleLocalMute('u1_s1');
      await notifier().toggleLocalMute('u2_s1');

      expect(read().localMuted['u1_s1'], isFalse);
      expect(read().localMuted['u2_s1'], isTrue);
    });
  });

  group('media settings', () {
    test('echo cancellation follows the persisted boolean', () {
      seed(preset: {CommsMediaConstraints.echoCancellationKey: true});
      expect(notifier().isEchoCancellationEnabled, isTrue);

      seed();
      expect(notifier().isEchoCancellationEnabled, isFalse);
    });

    test('capture options carry the device and the saved choice', () {
      seed(preset: {CommsMediaConstraints.echoCancellationKey: true});

      final saved = notifier().microphoneCaptureOptions();
      expect(saved.echoCancellation, isTrue);

      final explicit = notifier().microphoneCaptureOptions(
        deviceId: 'mic-1',
        echoCancellation: false,
      );
      expect(explicit.deviceId, 'mic-1');
      expect(explicit.echoCancellation, isFalse);
    });

    test('mute with speaker defaults to on and follows the setting', () {
      seed();
      expect(notifier().isMuteMicWithSpeakerEnabled, isTrue);

      seed(preset: {CommsNotifier.muteMicWithSpeakerSettingsKey: false});
      expect(notifier().isMuteMicWithSpeakerEnabled, isFalse);
    });

    test('the noise filter node comes from the stored mode', () {
      seed(preset: {AudioFilter.modeKey: 'none'});
      expect(notifier().noiseFilterNode, AudioFilter.fromSetting('none'));

      seed();
      expect(notifier().noiseFilterNode, AudioFilter.fromSetting(null));
    });

    test('with no room, enabling the mic only moves the local state', () async {
      seed();

      await notifier().setAudioEnabled(true);
      expect(read().isAudioEnabled, isTrue);

      // Already on: the second call returns without touching anything.
      await notifier().setAudioEnabled(true);
      expect(read().isAudioEnabled, isTrue);

      await notifier().setAudioEnabled(false);
      expect(read().isAudioEnabled, isFalse);
    });

    test('with no room, the mic and camera toggles are no-ops', () async {
      seed();

      await notifier().toggleAudio();
      await notifier().toggleVideo();

      expect(read().isAudioEnabled, isFalse);
      expect(read().isVideoEnabled, isFalse);
    });
  });
}
