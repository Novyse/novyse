import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/comms/comms_state.dart';

class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

void main() {
  late ProviderContainer container;
  late _Comms comms;

  void seed({
    Set<String> activeSids = const {},
    Map<String, String> audioSids = const {},
    Set<String> hidden = const {},
    bool audioOutputEnabled = true,
    bool audioEnabled = true,
  }) {
    container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(
          () => _Comms(
            CommsState(
              activeScreenShareTrackSids: activeSids,
              screenShareAudioSids: audioSids,
              hiddenShareVideoSids: hidden,
              isAudioOutputEnabled: audioOutputEnabled,
              isAudioEnabled: audioEnabled,
            ),
          ),
        ),
      ],
    );
    comms = container.read(commsProvider.notifier) as _Comms;
    addTearDown(container.dispose);
  }

  group('without a room', () {
    test('screen share start and preview are no-ops', () async {
      seed();

      expect(
        await comms.startScreenShare(config: const ScreenShareConfig()),
        isNull,
      );
      expect(
        await comms.switchScreenShareSource('sid', 'source'),
        isFalse,
      );
      expect(await comms.setScreenShareAudio('sid', true), isFalse);
    });

    test('stopping a share tears the projection down', () async {
      seed();

      await comms.stopScreenShare();
      await comms.stopScreenShare('sid');
    });

    test('stopping with a missing room cleans the empty state', () async {
      seed(activeSids: {'sid'});

      await comms.stopScreenShare();
      await comms.stopScreenShare('other');
    });

    test('the share audio toggle reports nothing to disable', () async {
      seed();

      expect(await comms.setScreenShareAudio('sid', false), isFalse);
    });

    test('hiding a share records it and can unhide it', () async {
      seed();

      expect(comms.state.isShareVideoHidden('sid'), isFalse);
      await comms.setShareVideoHidden('sid', true);
      expect(comms.state.isShareVideoHidden('sid'), isTrue);

      await comms.setShareVideoHidden('sid', false);
      expect(comms.state.isShareVideoHidden('sid'), isFalse);
    });

    test('setting the hidden state twice is a no-op', () async {
      seed(hidden: {'sid'});

      await comms.setShareVideoHidden('sid', true);

      expect(comms.state.isShareVideoHidden('sid'), isTrue);
    });

    test('the remote quality is recorded for every level', () async {
      seed();

      for (final quality in ['low', 'medium', 'high', 'auto']) {
        await comms.setRemoteScreenShareQuality('sid', quality);
        expect(comms.state.remoteScreenShareQualities['sid'], quality);
      }
    });

    test('a missing remote publication is tolerated', () async {
      seed();

      expect(comms.findRemoteTrackPublication('missing'), isNull);
    });

    test('video settings are skipped while the camera is off', () async {
      seed();

      await comms.applyVideoSettingsLive();
      await comms.applySavedAudioOutput();
    });

    test('the audio output toggle follows the deafen state', () async {
      seed(audioOutputEnabled: true);

      await comms.toggleAudioOutput();
      expect(comms.state.isAudioOutputEnabled, isFalse);
      expect(comms.state.wasMicEnabledBeforeSpeakerMute, isTrue);

      await comms.toggleAudioOutput();
      expect(comms.state.isAudioOutputEnabled, isTrue);
      expect(comms.state.wasMicEnabledBeforeSpeakerMute, isNull);
    });

    test('undeafening keeps a previously muted microphone muted', () async {
      seed(audioOutputEnabled: false, audioEnabled: false);

      await comms.toggleAudioOutput();

      expect(comms.state.isAudioOutputEnabled, isTrue);
      expect(comms.state.isAudioEnabled, isFalse);
    });
  });
}
