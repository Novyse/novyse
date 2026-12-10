import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_bitrate_options.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';

void main() {
  group('CommsBitrateOptions', () {
    test('roundToStep rounds to the nearest step', () {
      expect(CommsBitrateOptions.roundToStep(0), 0);
      expect(CommsBitrateOptions.roundToStep(249), 0);
      expect(CommsBitrateOptions.roundToStep(250), 500);
      expect(CommsBitrateOptions.roundToStep(1200), 1000);
    });

    test('rangeFor returns a valid range with min < max', () {
      final range = CommsBitrateOptions.rangeFor(60);
      expect(range.minKbps, lessThan(range.maxKbps));
      expect(range.defaultKbps, greaterThanOrEqualTo(range.minKbps));
      expect(range.defaultKbps, lessThanOrEqualTo(range.maxKbps));
    });

    test('rangeFor widens for high fps', () {
      final low = CommsBitrateOptions.rangeFor(30);
      final high = CommsBitrateOptions.rangeFor(120);
      expect(high.maxKbps, greaterThan(low.maxKbps));
    });

    test('validate reports belowMin and aboveMax', () {
      final range = CommsBitrateOptions.rangeFor(60);
      expect(
        CommsBitrateOptions.validate(kbps: range.minKbps - 500, fps: 60, isPremium: true),
        CommsBitrateError.belowMin,
      );
      expect(
        CommsBitrateOptions.validate(kbps: range.maxKbps + 500, fps: 60, isPremium: true),
        CommsBitrateError.aboveMax,
      );
      expect(
        CommsBitrateOptions.validate(kbps: range.defaultKbps, fps: 60, isPremium: true),
        CommsBitrateError.none,
      );
    });

    test('validate reports premiumLimit only for free users above the cap', () {
      // Find a value inside the range but above the free cap.
      final range = CommsBitrateOptions.rangeFor(60);
      const kbps = CommsBitrateOptions.freeTierMaxKbps + CommsBitrateOptions.stepKbps;
      if (kbps <= range.maxKbps) {
        expect(
          CommsBitrateOptions.validate(kbps: kbps, fps: 60, isPremium: false),
          CommsBitrateError.premiumLimit,
        );
        expect(
          CommsBitrateOptions.validate(kbps: kbps, fps: 60, isPremium: true),
          CommsBitrateError.none,
        );
      }
    });

    test('CommsBitrateRange equality', () {
      const a = CommsBitrateRange(minKbps: 1, maxKbps: 2);
      const b = CommsBitrateRange(minKbps: 1, maxKbps: 2);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a.toString(), contains('default'));
    });

    test('rangeFor handles every quality id', () {
      for (final q in [
        CommsMediaConstraints.video240p,
        CommsMediaConstraints.video360p,
        CommsMediaConstraints.video480p,
        CommsMediaConstraints.video720p,
        CommsMediaConstraints.video1080p,
        CommsMediaConstraints.video2k,
        CommsMediaConstraints.video4k,
      ]) {
        final r = CommsBitrateOptions.rangeFor(60, quality: q);
        expect(r.minKbps, lessThan(r.maxKbps));
      }
    });
  });
}
