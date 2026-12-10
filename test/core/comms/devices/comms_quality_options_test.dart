import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_quality_options.dart';
import 'package:novyse/core/l10n/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  group('CommsQualityOptions', () {
    test('videoQualityOptions lists every video quality', () {
      final opts = CommsQualityOptions.videoQualityOptions();
      expect(opts, hasLength(CommsQualityOptions.videoQualities.length));
    });

    test('fpsOptions lists every fps value', () {
      final opts = CommsQualityOptions.fpsOptions();
      expect(opts, hasLength(CommsQualityOptions.fpsValues.length));
    });

    test('shareModeOptions lists every share mode', () {
      final opts = CommsQualityOptions.shareModeOptions();
      expect(opts, hasLength(CommsQualityOptions.shareModes.length));
    });

    test('shareCustomQualityOptions lists every custom quality', () {
      final opts = CommsQualityOptions.shareCustomQualityOptions();
      expect(opts, hasLength(CommsQualityOptions.shareCustomQualities.length));
    });

    test('labels are non-empty for every id', () {
      for (final id in CommsQualityOptions.videoQualities) {
        expect(CommsQualityOptions.qualityLabel(l10n, id), isNotEmpty);
      }
      for (final id in CommsQualityOptions.fpsValues) {
        expect(CommsQualityOptions.fpsLabel(l10n, id), isNotEmpty);
      }
      for (final id in CommsQualityOptions.shareModes) {
        expect(CommsQualityOptions.shareModeLabel(l10n, id), isNotEmpty);
      }
    });

    test('labels fall back to the id for unknown values', () {
      expect(CommsQualityOptions.qualityLabel(l10n, 'nope'), 'nope');
      expect(CommsQualityOptions.fpsLabel(l10n, 'nope'), 'nope');
    });
  });
}
