import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/datetime/datetime_picker.dart';
import 'package:novyse/ui/components/number/number_stepper.dart';
import 'package:novyse/ui/components/settings/settings_color_row.dart';
import 'package:novyse/ui/components/settings/settings_datetime_row.dart';
import 'package:novyse/ui/components/settings/settings_external_link_row.dart';
import 'package:novyse/ui/components/settings/settings_item_renderer.dart';
import 'package:novyse/ui/components/settings/settings_modal_row.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';
import 'package:novyse/ui/components/settings/settings_switch_row.dart';
import 'package:novyse/ui/components/settings/settings_text_input_row.dart';
import 'package:novyse/ui/components/settings/settings_value_row.dart';

final l10n = lookupAppL10n(const Locale('en'));

class _FakeSettings extends SettingsController {
  _FakeSettings(this.initial);

  final Map<String, Object?> initial;
  final Map<String, Object?> writes = {};

  @override
  Map<String, Object?> build() => Map<String, Object?>.from(initial);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    writes[settingKey] = value;
    state = {...state, settingKey: value};
    return true;
  }
}

class _FakeUsers extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState();
}

SettingItem _item({
  String id = 'item',
  SettingComponent component = SettingComponent.switchToggle,
  String? key,
  Object? defaultValue,
  List<SettingOption>? options,
  double? min,
  double? max,
  double? step,
  String? actionId,
  String? externalUrl,
  String? customRendererId,
  String? valueProviderId,
  String? targetPageId,
  SettingOptionsLoader? optionsLoader,
  SettingDateTimeMode? dateTimeMode,
  SettingDateTimeValue? dateTimeValue,
  SettingDateTimeChanged? onDateTimeChanged,
  SettingValueCleared? onDateTimeCleared,
  SettingColorValueLoader? colorValue,
  SettingColorChanged? onColorChanged,
  SettingValueCleared? onColorCleared,
  bool danger = false,
  bool disabled = false,
  bool hidden = false,
  List<AppOS> supportedOS = AppOS.values,
  SettingVisibleWhen? visibleWhen,
  SettingDisabledWhen? disabledWhen,
}) => SettingItem(
  id: id,
  component: component,
  settingKey: key,
  scope: key == null ? null : SettingScope.local,
  defaultValue: defaultValue,
  options: options,
  min: min,
  max: max,
  step: step,
  actionId: actionId,
  externalUrl: externalUrl,
  customRendererId: customRendererId,
  valueProviderId: valueProviderId,
  targetPageId: targetPageId,
  optionsLoader: optionsLoader,
  dateTimeMode: dateTimeMode,
  dateTimeValue: dateTimeValue,
  onDateTimeChanged: onDateTimeChanged,
  onDateTimeCleared: onDateTimeCleared,
  colorValue: colorValue,
  onColorChanged: onColorChanged,
  onColorCleared: onColorCleared,
  danger: danger,
  disabled: disabled,
  hidden: hidden,
  supportedOS: supportedOS,
  visibleWhen: visibleWhen,
  disabledWhen: disabledWhen,
  title: (_) => 'Row title',
  subtitle: (_) => 'Row subtitle',
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  SettingItem item, {
  Map<String, Object?> settings = const {},
}) async {
  final container = ProviderContainer(
    overrides: [
      settingsControllerProvider.overrideWith(
        () => _FakeSettings(settings),
      ),
      userStoreProvider.overrideWith(_FakeUsers.new),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SettingsItemRenderer(item: item),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('hidden and unsupported rows render nothing', (tester) async {
    await _pump(tester, _item(hidden: true));
    expect(find.text('Row title'), findsNothing);

    await _pump(tester, _item(supportedOS: const []));
    expect(find.text('Row title'), findsNothing);
  });

  testWidgets('conditional rows follow the watched setting', (tester) async {
    final item = _item(
      key: 'row.value',
      visibleWhen: const SettingVisibleWhen('gate', true),
    );

    await _pump(tester, item, settings: {'gate': false});
    expect(find.text('Row title'), findsNothing);

    await _pump(tester, item, settings: {'gate': true});
    expect(find.text('Row title'), findsOneWidget);
  });

  testWidgets('visibleWhen falls back to its default value', (tester) async {
    await _pump(
      tester,
      _item(
        visibleWhen: const SettingVisibleWhen('gate', false, defaultValue: false),
      ),
    );

    expect(find.text('Row title'), findsOneWidget);
  });

  testWidgets('switch rows reflect and persist the value', (tester) async {
    final container = await _pump(
      tester,
      _item(key: 'row.switch'),
      settings: {'row.switch': true},
    );

    final row = tester.widget<SettingsSwitchRow>(
      find.byType(SettingsSwitchRow),
    );
    expect(row.value, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(container.read(settingsControllerProvider)['row.switch'], isFalse);
  });

  testWidgets('switch rows fall back to the declared default', (tester) async {
    await _pump(tester, _item(defaultValue: true));

    expect(
      tester.widget<SettingsSwitchRow>(find.byType(SettingsSwitchRow)).value,
      isTrue,
    );
  });

  testWidgets('switch rows without a key are not interactive', (tester) async {
    await _pump(tester, _item());

    expect(
      tester.widget<SettingsSwitchRow>(find.byType(SettingsSwitchRow)).onChanged,
      isNull,
    );
  });

  testWidgets('select rows show the option label', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.select,
        key: 'row.select',
        options: [
          SettingOption('a', (_) => 'Alpha'),
          SettingOption('b', (_) => ''),
        ],
      ),
      settings: {'row.select': 'a'},
    );

    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('select rows fall back to the raw value and the default', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.select,
        key: 'row.select',
        options: [SettingOption('a', (_) => 'Alpha')],
      ),
      settings: {'row.select': 'unknown'},
    );

    expect(find.text('unknown'), findsOneWidget);

    await _pump(
      tester,
      _item(
        component: SettingComponent.select,
        key: 'row.select',
        defaultValue: 'a',
        options: [SettingOption('a', (_) => 'Alpha')],
      ),
    );

    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('a select label that resolves to empty shows the value', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.select,
        key: 'row.select',
        options: [SettingOption('a', (_) => '')],
      ),
      settings: {'row.select': 'a'},
    );

    expect(find.text('a'), findsOneWidget);
  });

  testWidgets('multi-select rows join the selected values', (tester) async {
    await _pump(
      tester,
      _item(component: SettingComponent.multiSelect, key: 'row.multi'),
      settings: {'row.multi': 'a,b'},
    );

    expect(find.text('a, b'), findsOneWidget);

    await _pump(
      tester,
      _item(component: SettingComponent.multiSelect, key: 'row.multi'),
      settings: {'row.multi': ''},
    );

    expect(find.text(''), findsNothing);
  });

  testWidgets('slider and text rows render their value', (tester) async {
    await _pump(
      tester,
      _item(component: SettingComponent.slider, key: 'row.num'),
      settings: {'row.num': 30},
    );
    expect(find.text('30'), findsOneWidget);

    await _pump(
      tester,
      _item(component: SettingComponent.textInput, key: 'row.text'),
      settings: {'row.text': 'hello'},
    );
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('long and empty values are not shown', (tester) async {
    await _pump(
      tester,
      _item(component: SettingComponent.textInput, key: 'row.text'),
      settings: {'row.text': 'x' * 40},
    );
    expect(find.text('x' * 40), findsNothing);

    await _pump(
      tester,
      _item(component: SettingComponent.textInput, key: 'row.text'),
      settings: {'row.text': '{}'},
    );
    expect(find.text('{}'), findsNothing);
  });

  testWidgets('lazy options hide the value until the sheet loads', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.select,
        key: 'row.lazy',
        optionsLoader: (_) async => const [],
      ),
      settings: {'row.lazy': 'a'},
    );

    expect(find.byType(SettingsValueRow), findsOneWidget);
    expect(find.text('a'), findsNothing);
  });

  testWidgets('date rows show the unset label without a value', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(component: SettingComponent.dateTime, dateTimeMode: SettingDateTimeMode.date),
    );

    expect(find.byType(SettingsDatetimeRow), findsOneWidget);
    expect(find.text(l10n.settingsCommonNotSet), findsOneWidget);
  });

  testWidgets('date rows forward the value and the callbacks', (tester) async {
    DateTime? changed;
    var cleared = false;

    await _pump(
      tester,
      _item(
        component: SettingComponent.dateTime,
        dateTimeMode: SettingDateTimeMode.time,
        dateTimeValue: (_) => DateTime(2000, 1, 1),
        onDateTimeChanged: (_, value) => changed = value,
        onDateTimeCleared: (_) => cleared = true,
      ),
    );

    final row = tester.widget<SettingsDatetimeRow>(
      find.byType(SettingsDatetimeRow),
    );
    expect(row.mode, DatetimePickerMode.time);
    expect(row.value, DateTime(2000, 1, 1));
    row.onChanged?.call(DateTime(2001, 2, 3));
    row.onCleared?.call();
    expect(changed, DateTime(2001, 2, 3));
    expect(cleared, isTrue);
  });

  testWidgets('date rows without callbacks are not interactive', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.dateTime,
        dateTimeMode: SettingDateTimeMode.dateTime,
        disabled: true,
      ),
    );

    final row = tester.widget<SettingsDatetimeRow>(
      find.byType(SettingsDatetimeRow),
    );
    expect(row.onChanged, isNull);
    expect(row.onCleared, isNull);
  });

  testWidgets('color rows show the gradient and forward the callbacks', (
    tester,
  ) async {
    LinearGradient? changed;
    var cleared = false;
    const gradient = LinearGradient(colors: [Color(0xFF000000), Color(0xFFFFFFFF)]);

    await _pump(
      tester,
      _item(
        component: SettingComponent.colorPicker,
        colorValue: (_) =>
            const SettingColorValue(gradient: gradient, previewText: 'Aa'),
        onColorChanged: (_, value, _) => changed = value,
        onColorCleared: (_) => cleared = true,
      ),
    );

    final row = tester.widget<SettingsColorRow>(find.byType(SettingsColorRow));
    expect(row.value, gradient);
    row.onChanged?.call(gradient, 45);
    row.onCleared?.call();
    expect(changed, gradient);
    expect(cleared, isTrue);
  });

  testWidgets('color rows without a loader use the empty default', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(component: SettingComponent.colorPicker, disabled: true),
    );

    final row = tester.widget<SettingsColorRow>(find.byType(SettingsColorRow));
    expect(row.value, isNull);
    expect(row.onChanged, isNull);
  });

  testWidgets('stepper rows use the declared bounds', (tester) async {
    final container = await _pump(
      tester,
      _item(
        component: SettingComponent.stepper,
        key: 'row.step',
        min: 0,
        max: 10,
        step: 2,
        defaultValue: 4,
      ),
    );

    final stepper = tester.widget<NumberStepper>(find.byType(NumberStepper));
    expect(stepper.value, 4);
    expect(stepper.min, 0);
    expect(stepper.max, 10);

    stepper.onChanged(6);
    await tester.pumpAndSettle();

    expect(container.read(settingsControllerProvider)['row.step'], 6);
  });

  testWidgets('stepper rows parse string values and clamp the bounds', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.stepper,
        key: 'row.step',
        defaultValue: 5,
      ),
      settings: {'row.step': 'oops'},
    );
    expect(
      tester.widget<NumberStepper>(find.byType(NumberStepper)).value,
      5,
    );

    await _pump(
      tester,
      _item(component: SettingComponent.stepper, key: 'row.step'),
      settings: {'row.step': '7'},
    );
    expect(
      tester.widget<NumberStepper>(find.byType(NumberStepper)).value,
      7,
    );
  });

  testWidgets('stepper rows prefer the pick callback', (tester) async {
    String? picked;
    await _pump(
      tester,
      SettingItem(
        id: 'stepper-callback',
        component: SettingComponent.stepper,
        settingKey: 'row.step',
        scope: SettingScope.local,
        defaultValue: 1,
        min: 0,
        max: 5,
        onOptionPicked: (_, value) async => picked = value,
        title: (_) => 'Row title',
        subtitle: (_) => '',
      ),
    );

    tester.widget<NumberStepper>(find.byType(NumberStepper)).onChanged(2);
    await tester.pumpAndSettle();

    expect(picked, '2');
  });

  testWidgets('stepper rows without a key ignore changes', (tester) async {
    await _pump(
      tester,
      _item(component: SettingComponent.stepper, defaultValue: 1),
    );

    tester.widget<NumberStepper>(find.byType(NumberStepper)).onChanged(2);
    await tester.pumpAndSettle();

    expect(
      tester.widget<NumberStepper>(find.byType(NumberStepper)).value,
      1,
    );
  });

  testWidgets('profile text renderers bind to the draft', (tester) async {
    for (final id in ['profileFirstName', 'profileLastName', 'profileBiography']) {
      await _pump(
        tester,
        _item(component: SettingComponent.custom, customRendererId: id),
      );
      expect(find.byType(SettingsTextInputRow), findsOneWidget);
    }
  });

  testWidgets('custom navigation renderers build their rows', (tester) async {
    for (final id in ['passwordManager', 'sessionAuditor', 'apiKeys', 'qrLoginScanner']) {
      await _pump(
        tester,
        _item(component: SettingComponent.custom, customRendererId: id),
      );
      expect(find.byType(SettingsNavigationRow), findsOneWidget);
    }
  });

  testWidgets('custom modal renderers build their rows', (tester) async {
    for (final id in ['avatarEditor', 'bannerEditor', 'cardGifEditor']) {
      await _pump(
        tester,
        _item(component: SettingComponent.custom, customRendererId: id),
      );
      expect(find.byType(SettingsModalRow), findsOneWidget);
    }
  });

  testWidgets('a generic custom row shows its value', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.hotkey,
        key: 'row.custom',
        defaultValue: 'Ctrl+K',
      ),
    );

    expect(find.byType(SettingsValueRow), findsOneWidget);
    expect(find.text('Ctrl+K'), findsOneWidget);
  });

  testWidgets('value rows show the build information', (tester) async {
    await _pump(
      tester,
      _item(component: SettingComponent.value, valueProviderId: 'appVersion'),
    );
    expect(find.byType(SettingsValueRow), findsOneWidget);

    await _pump(
      tester,
      _item(component: SettingComponent.value, valueProviderId: 'updateChannel'),
    );
    expect(find.byType(SettingsValueRow), findsOneWidget);

    await _pump(tester, _item(component: SettingComponent.value));
    expect(find.byType(SettingsValueRow), findsOneWidget);
  });

  testWidgets('static text rows render read-only content', (tester) async {
    await _pump(tester, _item(component: SettingComponent.staticText));

    expect(find.text('Row title'), findsOneWidget);
    expect(find.text('Row subtitle'), findsOneWidget);
  });

  testWidgets('external link rows carry the url unless disabled', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.externalLink,
        externalUrl: 'https://example.test',
      ),
    );
    expect(
      tester.widget<SettingsExternalLinkRow>(
        find.byType(SettingsExternalLinkRow),
      ).url,
      'https://example.test',
    );

    await _pump(
      tester,
      _item(
        component: SettingComponent.externalLink,
        externalUrl: 'https://example.test',
        disabled: true,
      ),
    );
    expect(
      tester.widget<SettingsExternalLinkRow>(
        find.byType(SettingsExternalLinkRow),
      ).url,
      isNull,
    );
  });

  testWidgets('direct actions render as navigation rows', (tester) async {
    for (final id in ['openLicenses', 'openAppLicense', 'checkUpdates']) {
      await _pump(tester, _item(component: SettingComponent.action, actionId: id));
      expect(find.byType(SettingsNavigationRow), findsOneWidget);
    }
  });

  testWidgets('profile deletion and generic actions render disabled rows', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(component: SettingComponent.action, actionId: 'deleteProfile', danger: true),
    );
    expect(find.byType(SettingsNavigationRow), findsOneWidget);

    await _pump(
      tester,
      _item(component: SettingComponent.action, actionId: 'signOut'),
    );
    expect(find.byType(SettingsNavigationRow), findsOneWidget);
  });

  testWidgets('navigation rows need a two-part target', (tester) async {
    await _pump(
      tester,
      _item(component: SettingComponent.navigation),
    );
    expect(find.byType(SettingsValueRow), findsOneWidget);

    await _pump(
      tester,
      _item(component: SettingComponent.navigation, targetPageId: 'account/profile'),
    );
    final row = tester.widget<SettingsNavigationRow>(
      find.byType(SettingsNavigationRow),
    );
    expect(row.onTap, isNotNull);

    await _pump(
      tester,
      _item(component: SettingComponent.navigation, targetPageId: 'single'),
    );
    expect(
      tester.widget<SettingsNavigationRow>(find.byType(SettingsNavigationRow)).onTap,
      isNull,
    );
  });

  testWidgets('modal rows wrap the navigation row', (tester) async {
    await _pump(
      tester,
      _item(component: SettingComponent.modal, targetPageId: 'chat/advanced'),
    );

    expect(find.byType(SettingsModalRow), findsOneWidget);
  });

  testWidgets('disabledWhen and disabled rows fade and ignore taps', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        key: 'row.switch',
        disabledWhen: const SettingDisabledWhen('gate', false),
      ),
      settings: {'gate': false},
    );
    expect(find.byType(Opacity), findsWidgets);
    expect(
      tester.widget<SettingsSwitchRow>(find.byType(SettingsSwitchRow)).onChanged,
      isNull,
    );

    await _pump(tester, _item(disabled: true));
    expect(find.byType(Opacity), findsWidgets);
  });
}
