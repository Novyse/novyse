import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';

void main() {
  group('ScreenShareConfig', () {
    test('fromSettings reads persisted values', () {
      final cfg = ScreenShareConfig.fromSettings({
        CommsMediaConstraints.shareModeKey: 'custom',
        CommsMediaConstraints.shareCustomQualityKey: '720p',
        CommsMediaConstraints.shareCustomFpsKey: '30',
        CommsMediaConstraints.shareCustomBitrateKey: '2500',
      });
      expect(cfg.mode, 'custom');
      expect(cfg.customQuality, '720p');
      expect(cfg.customFps, '30');
      expect(cfg.maxBitrateKbps, 2500);
    });

    test('copyWith updates fields', () {
      const cfg = ScreenShareConfig();
      final next = cfg.copyWith(mode: 'text', simulcast: true, showCursor: false);
      expect(next.mode, 'text');
      expect(next.simulcast, isTrue);
      expect(next.showCursor, isFalse);
    });

    test('resolveEffectiveQuality and resolveMaxFrameRate for custom', () {
      const cfg = ScreenShareConfig(
        mode: 'custom',
        customQuality: '1080p',
        customFps: '60',
      );
      expect(cfg.resolveEffectiveQuality(), CommsMediaConstraints.video1080p);
      expect(cfg.resolveMaxFrameRate(), 60.0);
    });

    test('resolveParams uses maxBitrateKbps when set', () {
      const cfg = ScreenShareConfig(
        mode: 'smooth',
        maxBitrateKbps: 3000,
      );
      final params = cfg.resolveParams();
      expect(params.encoding!.maxBitrate, 3000 * 1000);
    });

    test('captureOptions and publishOptions build without error', () {
      const cfg = ScreenShareConfig(mode: 'custom', simulcast: true);
      final capture = cfg.captureOptions(
        sourceId: 'src',
        captureScreenAudio: false,
      );
      expect(capture.params, isNotNull);
      final publish = cfg.publishOptions();
      expect(publish.videoCodec, 'h264');
    });

    test('equality', () {
      const a = ScreenShareConfig(mode: 'smooth');
      const b = ScreenShareConfig(mode: 'smooth');
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });
  });
}
