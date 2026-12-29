import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/pages/app/settings/active_devices_page.dart';
import 'package:novyse/pages/app/settings/api_keys_page.dart';
import 'package:novyse/pages/app/settings/oss_licenses_page.dart';
import 'package:novyse/pages/app/settings/password_page.dart';
import 'package:novyse/pages/app/settings/settings_catalog_page.dart';
import 'package:novyse/ui/components/settings/settings_item_renderer.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';
import 'package:novyse/ui/components/settings/settings_value_row.dart';
import 'package:novyse/ui/components/status/status_message.dart';

final l10n = lookupAppL10n(const Locale('en'));

SettingItem _item({
  String id = 'item',
  SettingComponent component = SettingComponent.staticText,
  String? key,
  Object? defaultValue,
  List<SettingOption>? options,
  String? actionId,
  String? customRendererId,
  String? targetPageId,
  bool disabled = false,
  List<AppOS> supportedOS = AppOS.values,
  SettingDisabledWhen? disabledWhen,
}) => SettingItem(
  id: id,
  component: component,
  settingKey: key,
  scope: key == null ? null : SettingScope.local,
  defaultValue: defaultValue,
  options: options,
  actionId: actionId,
  customRendererId: customRendererId,
  targetPageId: targetPageId,
  disabled: disabled,
  supportedOS: supportedOS,
  disabledWhen: disabledWhen,
  title: (_) => 'Row title',
  subtitle: (_) => 'Row subtitle',
);

Future<void> _pump(
  WidgetTester tester,
  SettingItem item, {
  Map<String, Object?> settings = const {},
  bool premium = false,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        for (final entry in settings.entries)
          settingValueProvider(entry.key).overrideWithValue(entry.value),
        isPremiumProvider.overrideWithValue(premium),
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
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('disabledWhen falls back to its default value', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.switchToggle,
        key: 'row.switch',
        disabledWhen: const SettingDisabledWhen('missing.gate', false),
      ),
    );

    expect(find.byType(Opacity), findsWidgets);
    expect(find.byType(IgnorePointer), findsWidgets);
  });

  testWidgets('a share bitrate above the free cap shows the premium error', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.stepper,
        key: CommsMediaConstraints.shareCustomBitrateKey,
        defaultValue: 9000,
      ),
      settings: {
        CommsMediaConstraints.shareCustomQualityKey:
            CommsMediaConstraints.video1080p,
        CommsMediaConstraints.shareCustomFpsKey: CommsMediaConstraints.fps60,
        CommsMediaConstraints.shareCustomBitrateKey: 9000,
      },
    );

    expect(find.byType(StatusMessage), findsOneWidget);
    expect(find.text(l10n.settingsItemBitratePremiumLimitError), findsOneWidget);
  });

  testWidgets('a share bitrate uses the default quality and fps', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.stepper,
        key: CommsMediaConstraints.shareCustomBitrateKey,
      ),
      settings: {CommsMediaConstraints.shareCustomBitrateKey: 9000},
    );

    expect(find.text(l10n.settingsItemBitratePremiumLimitError), findsOneWidget);
  });

  testWidgets('a video bitrate above the free cap shows the premium error', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.stepper,
        key: CommsMediaConstraints.videoBitrateKey,
      ),
      settings: {
        CommsMediaConstraints.videoQualityKey:
            CommsMediaConstraints.video1080p,
        CommsMediaConstraints.videoFramerateKey: CommsMediaConstraints.fps60,
        CommsMediaConstraints.videoBitrateKey: 9000,
      },
    );

    expect(find.byType(StatusMessage), findsOneWidget);
    expect(find.text(l10n.settingsItemBitratePremiumLimitError), findsOneWidget);
  });

  testWidgets('a video bitrate uses the default quality and fps', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.stepper,
        key: CommsMediaConstraints.videoBitrateKey,
      ),
      settings: {CommsMediaConstraints.videoBitrateKey: 9000},
    );

    expect(find.text(l10n.settingsItemBitratePremiumLimitError), findsOneWidget);
  });

  testWidgets('a premium user has no bitrate error', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.stepper,
        key: CommsMediaConstraints.videoBitrateKey,
      ),
      settings: {CommsMediaConstraints.videoBitrateKey: 9000},
      premium: true,
    );

    expect(find.byType(StatusMessage), findsNothing);
  });

  testWidgets('select and multi select rows open their sheets', (tester) async {
    final select = _item(
      component: SettingComponent.select,
      key: 'row.select',
      defaultValue: 'a',
      options: [SettingOption('a', (_) => 'Alpha')],
    );
    await _pump(tester, select);
    await tester.tap(find.byType(SettingsValueRow));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNWidgets(2));

    final multi = _item(
      component: SettingComponent.multiSelect,
      key: 'row.multi',
      defaultValue: 'a',
      options: [SettingOption('a', (_) => 'Alpha')],
    );
    await _pump(tester, multi);
    await tester.tap(find.byType(SettingsValueRow));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsWidgets);
  });

  testWidgets('slider and text rows open their sheets', (tester) async {
    final slider = _item(
      component: SettingComponent.slider,
      key: 'row.slider',
      defaultValue: 2,
    );
    await _pump(tester, slider);
    await tester.tap(find.byType(SettingsValueRow));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsWidgets);

    final text = _item(
      component: SettingComponent.textInput,
      key: 'row.text',
      defaultValue: 'hello',
    );
    await _pump(tester, text);
    await tester.tap(find.byType(SettingsValueRow));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('a password manager row pushes the password page', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.custom,
        customRendererId: 'passwordManager',
      ),
    );

    await tester.tap(find.byType(SettingsNavigationRow));
    await tester.pumpAndSettle();

    expect(find.byType(PasswordPage), findsOneWidget);
  });

  testWidgets('session and api key rows push their pages', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.custom,
        customRendererId: 'sessionAuditor',
      ),
    );
    await tester.tap(find.byType(SettingsNavigationRow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ActiveDevicesPage), findsOneWidget);

    await _pump(
      tester,
      _item(
        component: SettingComponent.custom,
        customRendererId: 'apiKeys',
      ),
    );
    await tester.tap(find.byType(SettingsNavigationRow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ApiKeysPage), findsOneWidget);
  });

  testWidgets('an unknown custom renderer opens the coming soon sheet', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.custom,
        customRendererId: 'unknownRenderer',
      ),
    );

    await tester.tap(find.byType(SettingsValueRow));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a direct action runs the settings action', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.action,
        actionId: 'openLicenses',
      ),
    );

    await tester.tap(find.byType(SettingsNavigationRow));
    await tester.pumpAndSettle();

    expect(find.byType(OssLicensesPage), findsOneWidget);
  });

  testWidgets('a navigation target pushes the settings group page', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.navigation,
        targetPageId: 'account/account_profile',
      ),
    );

    await tester.tap(find.byType(SettingsNavigationRow));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SettingsGroupPage), findsOneWidget);
  });
}
