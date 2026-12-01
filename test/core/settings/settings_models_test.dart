import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/settings/settings_models.dart';
import 'package:novyse/core/utils/platform.dart';

SettingItem _item({
  bool disabled = false,
  bool hidden = false,
  List<AppOS>? supportedOS,
}) => SettingItem(
  id: 'item',
  component: SettingComponent.value,
  title: (_) => 'Title',
  subtitle: (_) => 'Subtitle',
  disabled: disabled,
  hidden: hidden,
  supportedOS: supportedOS ?? AppOS.values,
);

void main() {
  group('SettingItem OS support', () {
    test('is supported when the current OS is in the list', () {
      expect(_item(supportedOS: [currentOS]).isSupportedOnCurrentOS, isTrue);
    });

    test('is unsupported when the OS is missing from the list', () {
      final otherOS = AppOS.values.where((os) => os != currentOS).toList();

      expect(_item(supportedOS: otherOS).isSupportedOnCurrentOS, isFalse);
      expect(_item(supportedOS: const []).isSupportedOnCurrentOS, isFalse);
    });

    test('is effectively disabled when unsupported', () {
      final otherOS = AppOS.values.where((os) => os != currentOS).toList();

      expect(_item(supportedOS: otherOS).isEffectivelyDisabled, isTrue);
    });

    test('is effectively disabled when flagged disabled', () {
      expect(_item(disabled: true).isEffectivelyDisabled, isTrue);
      expect(_item().isEffectivelyDisabled, isFalse);
    });

    test('is visible unless hidden', () {
      expect(_item().isVisible, isTrue);
      expect(_item(hidden: true).isVisible, isFalse);
    });
  });

  group('SettingOption', () {
    test('is enabled by default', () {
      final option = SettingOption('a', (_) => 'A');

      expect(option.value, 'a');
      expect(option.disabled, isFalse);
    });

    test('can be declared disabled', () {
      expect(SettingOption('a', (_) => 'A', disabled: true).disabled, isTrue);
    });
  });

  group('conditional settings', () {
    test('carry their comparison values', () {
      const visible = SettingVisibleWhen('a.b', 'on', defaultValue: 'off');
      const disabled = SettingDisabledWhen('c.d', 2);

      expect(visible.settingKey, 'a.b');
      expect(visible.equals, 'on');
      expect(visible.defaultValue, 'off');
      expect(disabled.settingKey, 'c.d');
      expect(disabled.equals, 2);
      expect(disabled.defaultValue, isNull);
    });
  });
}
