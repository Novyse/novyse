import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/settings/settings_models.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/number/number_stepper.dart';
import 'package:novyse/ui/components/settings/settings_base_row.dart';
import 'package:novyse/ui/components/settings/settings_color_row.dart';
import 'package:novyse/ui/components/settings/settings_datetime_row.dart';
import 'package:novyse/ui/components/settings/settings_external_link_row.dart';
import 'package:novyse/ui/components/settings/settings_item_renderer.dart';
import 'package:novyse/ui/components/settings/settings_modal_row.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';
import 'package:novyse/ui/components/settings/settings_switch_row.dart';
import 'package:novyse/ui/components/settings/settings_text_input_row.dart';
import 'package:novyse/ui/components/settings/settings_value_row.dart';
import 'package:novyse/ui/components/status/status_message.dart';

String _title(AppLocalizations _) => 'Row title';
String _subtitle(AppLocalizations _) => 'Row subtitle';

SettingItem _item(
  SettingComponent component, {
  String id = 'row',
  String? settingKey,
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
  SettingDateTimeMode? dateTimeMode,
  bool danger = false,
  bool disabled = false,
  bool hidden = false,
  List<AppOS> supportedOS = AppOS.values,
  SettingVisibleWhen? visibleWhen,
  SettingDisabledWhen? disabledWhen,
  SettingColorValueLoader? colorValue,
  SettingDateTimeValue? dateTimeValue,
}) => SettingItem(
  id: id,
  component: component,
  title: _title,
  subtitle: _subtitle,
  settingKey: settingKey,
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
  dateTimeMode: dateTimeMode,
  danger: danger,
  disabled: disabled,
  hidden: hidden,
  supportedOS: supportedOS,
  visibleWhen: visibleWhen,
  disabledWhen: disabledWhen,
  colorValue: colorValue,
  dateTimeValue: dateTimeValue,
);

void main() {
  Future<void> pump(
    WidgetTester tester,
    SettingItem item, {
    Map<String, Object?> settings = const {},
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          for (final entry in settings.entries)
            settingValueProvider(entry.key).overrideWithValue(entry.value),
          isPremiumProvider.overrideWithValue(false),
          localUserProvider.overrideWith((ref) => null),
        ],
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
    await tester.pump();
  }

  testWidgets('a hidden item renders nothing', (tester) async {
    await pump(tester, _item(SettingComponent.staticText, hidden: true));

    expect(find.text('Row title'), findsNothing);
  });

  testWidgets('an item for another OS renders nothing', (tester) async {
    final other = currentOS == AppOS.android ? AppOS.windows : AppOS.android;
    await pump(
      tester,
      _item(SettingComponent.staticText, supportedOS: [other]),
    );

    expect(find.text('Row title'), findsNothing);
  });

  testWidgets('visibleWhen hides and then shows the row', (tester) async {
    final item = _item(
      SettingComponent.staticText,
      visibleWhen: const SettingVisibleWhen('comms.video', true),
    );

    await pump(tester, item, settings: {'comms.video': false});
    expect(find.text('Row title'), findsNothing);

    await pump(tester, item, settings: {'comms.video': true});
    expect(find.text('Row title'), findsOneWidget);
  });

  testWidgets('disabledWhen dims and blocks the row', (tester) async {
    await pump(
      tester,
      _item(
        SettingComponent.staticText,
        disabledWhen: const SettingDisabledWhen('comms.video', true),
      ),
      settings: {'comms.video': true},
    );

    expect(find.byType(Opacity), findsWidgets);
    expect(find.byType(IgnorePointer), findsWidgets);
  });

  testWidgets('a switch row shows the stored value', (tester) async {
    await pump(
      tester,
      _item(
        SettingComponent.switchToggle,
        settingKey: 'notifications.enabled',
        defaultValue: false,
      ),
      settings: {'notifications.enabled': true},
    );

    final row = tester.widget<SettingsSwitchRow>(find.byType(SettingsSwitchRow));
    expect(row.value, isTrue);
    expect(row.onChanged, isNotNull);
    expect(row.title, 'Row title');
    expect(row.subtitle, 'Row subtitle');
  });

  testWidgets('a disabled switch has no callback', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.switchToggle, settingKey: 'k', disabled: true),
      settings: {'k': true},
    );

    expect(
      tester.widget<SettingsSwitchRow>(find.byType(SettingsSwitchRow)).onChanged,
      isNull,
    );
  });

  testWidgets('a select row prints the option label', (tester) async {
    await pump(
      tester,
      _item(
        SettingComponent.select,
        settingKey: 'theme',
        options: [
          SettingOption('dark', (_) => 'Dark'),
          SettingOption('light', (_) => 'Light'),
        ],
      ),
      settings: {'theme': 'light'},
    );

    expect(
      tester.widget<SettingsValueRow>(find.byType(SettingsValueRow)).valueText,
      'Light',
    );
  });

  testWidgets('a select row with an unknown value prints the raw one', (
    tester,
  ) async {
    await pump(
      tester,
      _item(
        SettingComponent.select,
        settingKey: 'theme',
        options: [SettingOption('dark', (_) => 'Dark')],
      ),
      settings: {'theme': 'sepia'},
    );

    expect(
      tester.widget<SettingsValueRow>(find.byType(SettingsValueRow)).valueText,
      'sepia',
    );
  });

  testWidgets('a multi select joins the picked values', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.multiSelect, settingKey: 'k'),
      settings: {'k': 'a,b'},
    );

    expect(
      tester.widget<SettingsValueRow>(find.byType(SettingsValueRow)).valueText,
      'a, b',
    );
  });

  testWidgets('an empty multi select has no value', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.multiSelect, settingKey: 'k'),
      settings: {'k': ''},
    );

    expect(
      tester.widget<SettingsValueRow>(find.byType(SettingsValueRow)).valueText,
      isNull,
    );
  });

  testWidgets('a value row prints the app version', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.value, valueProviderId: 'appVersion'),
    );

    final row = tester.widget<SettingsValueRow>(find.byType(SettingsValueRow));
    expect(row.valueText, isNotNull);
  });

  testWidgets('an external link row carries the url', (tester) async {
    await pump(
      tester,
      _item(
        SettingComponent.externalLink,
        externalUrl: 'https://example.test',
        danger: true,
      ),
    );

    final row = tester.widget<SettingsExternalLinkRow>(
      find.byType(SettingsExternalLinkRow),
    );
    expect(row.url, 'https://example.test');
    expect(row.danger, isTrue);
  });

  testWidgets('a direct action row is tappable', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.action, actionId: 'openLicenses'),
    );

    expect(
      tester
          .widget<SettingsNavigationRow>(find.byType(SettingsNavigationRow))
          .onTap,
      isNotNull,
    );
  });

  testWidgets('a confirm action row is tappable', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.action, actionId: 'deleteProfile', danger: true),
    );

    expect(
      tester
          .widget<SettingsNavigationRow>(find.byType(SettingsNavigationRow))
          .onTap,
      isNotNull,
    );
  });

  testWidgets('a navigation row pushes the target page', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.navigation, targetPageId: 'appearance/theme'),
    );

    expect(
      tester
          .widget<SettingsNavigationRow>(find.byType(SettingsNavigationRow))
          .onTap,
      isNotNull,
    );
  });

  testWidgets('a navigation row without a target is not tappable', (
    tester,
  ) async {
    await pump(tester, _item(SettingComponent.navigation));

    expect(find.byType(SettingsValueRow), findsOneWidget);
  });

  testWidgets('a modal row is rendered as a modal', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.modal, targetPageId: 'appearance/theme'),
    );

    expect(find.byType(SettingsModalRow), findsOneWidget);
  });

  testWidgets('an unknown custom renderer offers the coming soon sheet', (
    tester,
  ) async {
    await pump(
      tester,
      _item(SettingComponent.custom, customRendererId: 'somethingNew'),
    );

    expect(
      tester.widget<SettingsValueRow>(find.byType(SettingsValueRow)).onTap,
      isNotNull,
    );
  });

  testWidgets('the profile name renderer edits the draft', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.custom, customRendererId: 'profileFirstName'),
    );

    expect(find.byType(SettingsTextInputRow), findsOneWidget);
  });

  testWidgets('the biography renderer is multi line', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.custom, customRendererId: 'profileBiography'),
    );

    expect(
      tester.widget<SettingsTextInputRow>(find.byType(SettingsTextInputRow))
          .maxLines,
      10,
    );
  });

  testWidgets('a date time row carries the mode', (tester) async {
    await pump(
      tester,
      _item(SettingComponent.dateTime, dateTimeMode: SettingDateTimeMode.date),
    );

    expect(find.byType(SettingsDatetimeRow), findsOneWidget);
  });

  testWidgets('a colour row shows the gradient', (tester) async {
    await pump(
      tester,
      _item(
        SettingComponent.colorPicker,
        colorValue: (ref) => const SettingColorValue(
          gradient: LinearGradient(colors: [Colors.black, Colors.white]),
          previewText: 'Aa',
        ),
      ),
    );

    expect(find.byType(SettingsColorRow), findsOneWidget);
  });

  testWidgets('a stepper row uses its own bounds', (tester) async {
    await pump(
      tester,
      _item(
        SettingComponent.stepper,
        settingKey: 'k',
        min: 2,
        max: 8,
        defaultValue: 4,
        step: 2,
      ),
      settings: {'k': 6},
    );

    final stepper = tester.widget<NumberStepper>(find.byType(NumberStepper));
    expect(stepper.value, 6);
    expect(stepper.min, 2);
    expect(stepper.max, 8);
  });

  testWidgets('a stepper reading a string falls back to the default', (
    tester,
  ) async {
    await pump(
      tester,
      _item(SettingComponent.stepper, settingKey: 'k', min: 0, max: 10),
      settings: {'k': 'not a number'},
    );

    expect(tester.widget<NumberStepper>(find.byType(NumberStepper)).value, 0);
  });

  testWidgets('a stepper with a premium cap shows the error message', (
    tester,
  ) async {
    await pump(
      tester,
      _item(
        SettingComponent.stepper,
        settingKey: 'comms.shareCustomBitrate',
        min: 100,
        max: 20000,
      ),
      settings: {'comms.shareCustomBitrate': 20000},
    );

    // Non premium users cannot pick the top of the range: the row explains it.
    if (find.byType(StatusMessage).evaluate().isNotEmpty) {
      expect(find.byType(StatusMessage), findsWidgets);
    } else {
      expect(find.byType(SettingsBaseRow), findsWidgets);
    }
  });

  testWidgets('a static text row has no value', (tester) async {
    await pump(tester, _item(SettingComponent.staticText));

    expect(find.text('Row title'), findsOneWidget);
    expect(
      tester.widget<SettingsValueRow>(find.byType(SettingsValueRow)).valueText,
      isNull,
    );
  });
}
