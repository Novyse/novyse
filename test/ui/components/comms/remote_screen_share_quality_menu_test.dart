import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/comms/remote_screen_share_quality_menu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  group('formatResolution', () {
    test('maps the standard heights', () {
      expect(RemoteQualityOption.formatResolution(2160), '4K (2160p)');
      expect(RemoteQualityOption.formatResolution(1440), '2K (1440p)');
      expect(RemoteQualityOption.formatResolution(1080), '1080p');
      expect(RemoteQualityOption.formatResolution(720), '720p');
      expect(RemoteQualityOption.formatResolution(480), '480p');
      expect(RemoteQualityOption.formatResolution(360), '360p');
      expect(RemoteQualityOption.formatResolution(240), '240p');
    });

    test('tolerates the codec rounding', () {
      expect(RemoteQualityOption.formatResolution(2150), '4K (2160p)');
      expect(RemoteQualityOption.formatResolution(1430), '2K (1440p)');
      expect(RemoteQualityOption.formatResolution(1070), '1080p');
      expect(RemoteQualityOption.formatResolution(710), '720p');
      expect(RemoteQualityOption.formatResolution(470), '480p');
      expect(RemoteQualityOption.formatResolution(350), '360p');
      expect(RemoteQualityOption.formatResolution(239), '240p');
    });

    test('rounds an odd height up or keeps it', () {
      expect(RemoteQualityOption.formatResolution(1000), '1000p');
      expect(RemoteQualityOption.formatResolution(0), '1080p');
      expect(RemoteQualityOption.formatResolution(-4), '1080p');
    });
  });

  test('canChooseQuality defaults to true', () {
    expect(RemoteQualityOption.canChooseQuality(null), isTrue);
    expect(RemoteQualityOption.canChooseQuality(true), isTrue);
    expect(RemoteQualityOption.canChooseQuality(false), isFalse);
  });

  test('resolveOptions without a publication falls back to the cascade', () {
    final options = RemoteQualityOption.resolveOptions(pub: null, l10n: l10n);

    expect(options.first.id, 'auto');
    expect(options.map((o) => o.label), containsAll(['1080p', '720p', '480p']));
    expect(options.skip(1).every((o) => o.height != null), isTrue);
  });
}
