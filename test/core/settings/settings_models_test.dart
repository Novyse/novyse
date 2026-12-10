import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_models.dart';
import 'package:novyse/core/utils/platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  group('settings models', () {
    test('SettingOption label and defaults', () {
      final opt = SettingOption('v', (l) => 'label');
      expect(opt.value, 'v');
      expect(opt.label(l10n), 'label');
      expect(opt.disabled, isFalse);
      expect(opt.hidden, isFalse);
    });

    test('SettingItem isSupportedOnCurrentOS uses currentOS', () {
      final item = SettingItem(
        id: 'i',
        component: SettingComponent.value,
        title: (l) => 't',
        subtitle: (l) => 's',
        supportedOS: [AppOS.linux],
      );
      expect(item.isSupportedOnCurrentOS, isTrue);
      expect(item.isEffectivelyDisabled, isFalse);
      expect(item.isVisible, isTrue);
    });

    test('SettingItem disabled when unsupported OS', () {
      final item = SettingItem(
        id: 'i',
        component: SettingComponent.value,
        title: (l) => 't',
        subtitle: (l) => 's',
        supportedOS: [AppOS.android],
        disabled: true,
      );
      expect(item.isSupportedOnCurrentOS, isFalse);
      expect(item.isEffectivelyDisabled, isTrue);
    });

    test('SettingColorValue defaults', () {
      const v = SettingColorValue();
      expect(v.angle, 90);
      expect(v.gradient, isNull);
      expect(v.previewText, isNull);
    });
  });
}
