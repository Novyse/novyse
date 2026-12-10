import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/comms/audio/audio_filter.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/utils/platform.dart';

void main() {
  group('CommsMediaConstraints free-tier defaults', () {
    test('video defaults to max free-tier quality (1080p60)', () {
      expect(CommsMediaConstraints.defaultVideoQuality, '1080p');
      expect(CommsMediaConstraints.defaultVideoFramerate, '60');
    });

    test('screen share defaults to smooth 1080p60', () {
      expect(CommsMediaConstraints.defaultShareMode, 'smooth');
      final smooth = CommsMediaConstraints.resolveShareParamsFrom({
        'comms.shareQuality': 'smooth',
      });
      expect(smooth, CommsMediaConstraints.share1080p60);
      expect(
        CommsMediaConstraints.resolveShareMaxFrameRateFrom({
          'comms.shareQuality': 'smooth',
        }),
        60.0,
      );
    });
  });

  group('CommsMediaConstraints audio capture', () {
    test('microphone capture disables WebRTC software processing', () {
      final capture = CommsMediaConstraints.audioCapture(deviceId: 'mic-1');
      expect(capture.deviceId, 'mic-1');
      expect(capture.noiseSuppression, isFalse);
      expect(capture.echoCancellation, isFalse);
      // autoGainControl stays on by design: it evens the recorded volume
      // across far-end speakers and mics and is not an audio-quality filter.
      expect(capture.autoGainControl, isTrue);
      expect(capture.highPassFilter, isFalse);
      expect(capture.voiceIsolation, isFalse);
      expect(capture.typingNoiseDetection, isFalse);
    });

    test('echo cancellation follows the setting', () {
      expect(
        CommsMediaConstraints.audioCapture(deviceId: 'mic-1').echoCancellation,
        isFalse,
      );
      final cancelling = CommsMediaConstraints.audioCapture(
        deviceId: 'mic-1',
        echoCancellation: true,
      );
      expect(cancelling.echoCancellation, isTrue);
      expect(cancelling.noiseSuppression, isFalse);
    });

    test('voice publish encoding is maximum quality stereo', () {
      const publish = CommsMediaConstraints.maxQualityAudioPublish;
      expect(publish.encoding, AudioEncoding.presetMusicHighQualityStereo);
      expect(publish.dtx, isTrue);
    });
  });

  group('CommsMediaConstraints video clamping', () {
    test('low + high qualities and extended fps pass through', () {
      for (final q in ['240p', '360p', '480p', '720p', '1080p', '2k']) {
        expect(CommsMediaConstraints.resolveVideoQuality(q), q, reason: q);
      }
      expect(CommsMediaConstraints.resolveVideoFps('720p', '5'), 5);
      expect(CommsMediaConstraints.resolveVideoFps('720p', '15'), 15);
      expect(CommsMediaConstraints.resolveVideoFps('720p', '24'), 24);
      expect(CommsMediaConstraints.resolveVideoFps('1080p', '30'), 30);
      expect(CommsMediaConstraints.resolveVideoFps('1080p', '60'), 60);
      expect(CommsMediaConstraints.resolveVideoFps('1080p', '120'), 120);
      expect(
        CommsMediaConstraints.resolveVideoParams('1080p', '60'),
        CommsMediaConstraints.video1080p60,
      );
      // Low-quality preset carries matching dimensions + fps.
      final p360 = CommsMediaConstraints.resolveVideoParams('360p', '24');
      expect(p360.dimensions, VideoDimensionsPresets.h360_169);
      expect(p360.encoding?.maxFramerate, 24);
    });

    test('4K clamps to 2k and freeTierMaxBitrate is 4 Mbps', () {
      expect(CommsMediaConstraints.resolveVideoQuality('4k'), '2k');
      expect(CommsMediaConstraints.resolveVideoFps('4k', '60'), 60);
      expect(CommsMediaConstraints.freeTierMaxBitrate, 4000 * 1000);
      expect(CommsMediaConstraints.bitrateFor('1080p', 30), 4000 * 1000);
    });

    test('unknown stored values fall back to 1080p60', () {
      expect(CommsMediaConstraints.resolveVideoQuality('nope'), '1080p');
      expect(CommsMediaConstraints.resolveVideoFps('nope', 'nope'), 60);
    });

    test('camera options carry params + maxFrameRate', () {
      final opts = CommsMediaConstraints.cameraCapture(
        deviceId: 'cam-1',
        qualityId: '720p',
        fpsId: '60',
      );
      expect(opts.deviceId, 'cam-1');
      expect(opts.maxFrameRate, 60.0);
      expect(opts.params, CommsMediaConstraints.video720p60);
    });

    test('camera options carry custom bitrate when specified', () {
      final opts = CommsMediaConstraints.cameraCapture(
        deviceId: 'cam-1',
        qualityId: '1080p',
        fpsId: '60',
        maxBitrateKbps: 4500,
      );
      expect(opts.deviceId, 'cam-1');
      expect(opts.maxFrameRate, 60.0);
      expect(opts.params.encoding?.maxBitrate, 4500 * 1000);
      expect(opts.params.encoding?.maxFramerate, 60);

      final pub = CommsMediaConstraints.cameraPublishFrom({
        'comms.videoQuality': '1080p',
        'comms.videoFramerate': '60',
        'comms.videoBitrate': 5500,
      });
      expect(pub.videoEncoding?.maxBitrate, 5500 * 1000);
    });
  });

  group('CommsMediaConstraints screen share', () {
    test(
      'text is 1080p5 coding mode, smooth is 1080p60, gaming is 720p120',
      () {
        final text = CommsMediaConstraints.resolveShareParamsFrom({
          'comms.shareQuality': 'text',
        });
        expect(text, CommsMediaConstraints.share1080p5);
        expect(
          CommsMediaConstraints.resolveShareMaxFrameRateFrom({
            'comms.shareQuality': 'text',
          }),
          5.0,
        );
        final smooth = CommsMediaConstraints.resolveShareParamsFrom({
          'comms.shareQuality': 'smooth',
        });
        expect(smooth, CommsMediaConstraints.share1080p60);
        expect(
          CommsMediaConstraints.resolveShareMaxFrameRateFrom({
            'comms.shareQuality': 'smooth',
          }),
          60.0,
        );
        final gaming = CommsMediaConstraints.resolveShareParamsFrom({
          'comms.shareQuality': 'gaming',
        });
        expect(gaming, CommsMediaConstraints.share720p120);
        expect(
          CommsMediaConstraints.resolveShareMaxFrameRateFrom({
            'comms.shareQuality': 'gaming',
          }),
          120.0,
        );
      },
    );

    test('custom combines quality + fps from settings', () {
      final custom = CommsMediaConstraints.resolveShareParamsFrom({
        'comms.shareQuality': 'custom',
        'comms.shareCustomQuality': '480p',
        'comms.shareCustomFps': '15',
      });
      expect(custom.dimensions, const VideoDimensions(854, 480));
      expect(custom.encoding?.maxFramerate, 15);
      expect(
        CommsMediaConstraints.resolveShareMaxFrameRateFrom({
          'comms.shareQuality': 'custom',
          'comms.shareCustomFps': '120',
        }),
        120.0,
      );
    });

    test('custom clamps 4k to 2k, unknown mode falls back to smooth', () {
      final clamped = CommsMediaConstraints.resolveShareParamsFrom({
        'comms.shareQuality': 'custom',
        'comms.shareCustomQuality': '4k',
        'comms.shareCustomFps': '60',
      });
      expect(clamped.dimensions, VideoDimensionsPresets.h1440_169);
      expect(CommsMediaConstraints.resolveShareMode('nope'), 'smooth');
    });

    test('simulcast sub-layers cascade down to 240p with matching fps', () {
      // 480p -> medium 360p, low 240p
      final (med480, low480) = CommsMediaConstraints.simulcastSubLayersFor(
        '480p',
      );
      expect(med480, '360p');
      expect(low480, '240p');

      // 1080p -> medium 720p, low 480p
      final (med1080, low1080) = CommsMediaConstraints.simulcastSubLayersFor(
        '1080p',
      );
      expect(med1080, '720p');
      expect(low1080, '480p');

      // 2k -> medium 1080p, low 720p
      final (med2k, low2k) = CommsMediaConstraints.simulcastSubLayersFor('2k');
      expect(med2k, '1080p');
      expect(low2k, '720p');

      // shareSimulcastLayersFor propagates chosen fps to all sublayers
      final layers = CommsMediaConstraints.shareSimulcastLayersFor('1080p', 60);
      expect(layers.length, 2);
      expect(layers[0].dimensions, const VideoDimensions(854, 480)); // low
      expect(layers[0].encoding?.maxFramerate, 60);
      expect(layers[1].dimensions, VideoDimensionsPresets.h720_169); // med
      expect(layers[1].encoding?.maxFramerate, 60);

      // cameraSimulcastLayersFor propagates identically for webcam
      final camLayers = CommsMediaConstraints.cameraSimulcastLayersFor(
        '1080p',
        60,
      );
      expect(camLayers.length, 2);
      expect(camLayers[0].dimensions, const VideoDimensions(854, 480));
      expect(camLayers[0].encoding?.maxFramerate, 60);
      expect(camLayers[1].dimensions, VideoDimensionsPresets.h720_169);
      expect(camLayers[1].encoding?.maxFramerate, 60);

      // cameraPublishFrom sets VP8, 1080p60 top encoding, and 2 sub-layers
      final camPub = CommsMediaConstraints.cameraPublishFrom({
        'comms.videoQuality': '1080p',
        'comms.videoFramerate': '60',
      });
      expect(camPub.simulcast, isTrue);
      expect(camPub.videoCodec, 'vp8');
      expect(camPub.videoEncoding?.maxFramerate, 60);
      expect(camPub.videoSimulcastLayers.length, 2);
    });
  });

  group('Comms settings catalog wiring', () {
    SettingItem item(String key) => SettingsCatalog.findBySettingKey(key)!;

    test('the audio filters are on offer and off by default', () {
      for (final key in [
        AudioFilter.highPassKey,
        AudioFilter.expanderKey,
        AudioFilter.gateKey,
        AudioFilter.keystrokeKey,
        CommsMediaConstraints.echoCancellationKey,
      ]) {
        final entry = item(key);
        expect(entry.disabled, isFalse, reason: key);
        expect(entry.defaultValue, isFalse, reason: key);
        expect(entry.component, SettingComponent.switchToggle, reason: key);
      }
      // The parameters only appear once their stage is on.
      final gate = item(AudioFilter.gateThresholdKey);
      expect(gate.component, SettingComponent.stepper);
      expect(gate.disabled, isFalse);
      expect(gate.defaultValue, AudioFilter.gateDefaultDb);
      expect(gate.min, -60);
      expect(gate.max, 0);
      expect(gate.step, 1);
      expect(gate.visibleWhen?.settingKey, AudioFilter.gateKey);

      final amount = item(AudioFilter.expanderAmountKey);
      expect(amount.component, SettingComponent.stepper);
      expect(amount.defaultValue, AudioFilter.expanderDefaultAmount);
      expect(amount.step, 5);
      expect(amount.visibleWhen?.settingKey, AudioFilter.expanderKey);

      // The cutoff is the user's call, not a fixed 90 Hz.
      final cutoff = item(AudioFilter.highPassFrequencyKey);
      expect(cutoff.component, SettingComponent.stepper);
      expect(cutoff.defaultValue, AudioFilter.highPassDefaultHz);
      expect(cutoff.min, AudioFilter.highPassMinHz);
      expect(cutoff.max, AudioFilter.highPassMaxHz);
      expect(cutoff.visibleWhen?.settingKey, AudioFilter.highPassKey);
    });

    test('noise reduction defaults to RNNoise and offers every node', () {
      final node = item(AudioFilter.modeKey);
      expect(node.disabled, isFalse);
      // Everything starts off: the user chooses what to run.
      expect(node.defaultValue, 'off');
      expect(node.scope, SettingScope.local);
      expect(node.onOptionPicked, isNotNull);
      expect(node.options!.map((option) => option.value).toList(), [
        'off',
        'light',
        'strong',
        'heavy',
      ]);
      // Every mode explains what it costs: the user picks on quality and
      // resources, not on a name.
      for (final option in node.options!) {
        expect(option.description, isNotNull, reason: option.value);
      }
      final light = node.options![1];
      expect(light.disabled, isFalse);
      final heavy = node.options![3];
      expect(heavy.description, isNotNull);
      // DeepFilterNet is out of the shipped build: on desktop the slot stays
      // visible but non-selectable, elsewhere it is hidden. Where it is shown,
      // a link under the description opens the install sheet instead of
      // sending the user to a page.
      expect(heavy.disabled, isTrue);
      expect(heavy.hidden, !isDesktop);
      expect(heavy.url, isNull);
      expect(heavy.linkActionId, 'installDeepFilterNet');
      expect(heavy.linkLabel, isNotNull);
    });

    test('video offers low-to-high qualities + extended fps', () {
      final quality = item('comms.videoQuality');
      expect(quality.disabled, isFalse);
      expect(quality.options!.map((o) => o.value).toList(), [
        '480p',
        '720p',
        '1080p',
        '2k',
        '4k',
      ]);
      expect(quality.defaultValue, '1080p');
      expect(quality.onOptionPicked, isNotNull);
      // 4K is a paid-plan value: visible but not selectable on the free tier.
      final fourK = quality.options!.last;
      expect(fourK.value, '4k');
      expect(fourK.disabled, isTrue);

      final fps = item('comms.videoFramerate');
      expect(fps.disabled, isFalse);
      expect(fps.options!.map((o) => o.value).toList(), [
        '5',
        '15',
        '24',
        '30',
        '60',
        '120',
      ]);
      expect(fps.defaultValue, '60');
      expect(fps.onOptionPicked, isNotNull);

      final bitrate = item('comms.videoBitrate');
      expect(bitrate.disabled, isFalse);
      expect(bitrate.component, SettingComponent.stepper);
      expect(bitrate.onOptionPicked, isNotNull);

      // Virtual background stays WIP-disabled.
      expect(item('comms.virtualBackground').disabled, isTrue);
    });

    test('share mode offers smooth/text/gaming/custom + conditional rows', () {
      final share = item('comms.shareQuality');
      expect(share.disabled, isFalse);
      expect(share.defaultValue, 'smooth');
      expect(share.options!.map((o) => o.value).toList(), [
        'smooth',
        'text',
        'gaming',
        'custom',
      ]);
      expect(share.onOptionPicked, isNotNull);

      final customQuality = item('comms.shareCustomQuality');
      expect(customQuality.defaultValue, '1080p');
      expect(customQuality.options!.map((o) => o.value).toList(), [
        '480p',
        '720p',
        '1080p',
        '2k',
        '4k',
      ]);
      expect(customQuality.visibleWhen?.settingKey, 'comms.shareQuality');
      expect(customQuality.visibleWhen?.equals, 'custom');

      final customFps = item('comms.shareCustomFps');
      expect(customFps.defaultValue, '60');
      expect(customFps.options!.map((o) => o.value).toList(), [
        '5',
        '15',
        '24',
        '30',
        '60',
        '120',
      ]);
      expect(customFps.visibleWhen?.settingKey, 'comms.shareQuality');
      expect(customFps.visibleWhen?.equals, 'custom');

      final customBitrate = item('comms.shareCustomBitrate');
      expect(customBitrate.component, SettingComponent.stepper);
      expect(customBitrate.onOptionPicked, isNotNull);
      expect(customBitrate.visibleWhen?.settingKey, 'comms.shareQuality');
      expect(customBitrate.visibleWhen?.equals, 'custom');

      final hifi = item('comms.hifiAudioPassthrough');
      expect(hifi.disabled, isFalse);
      expect(hifi.defaultValue, isTrue);
    });
  });
}
