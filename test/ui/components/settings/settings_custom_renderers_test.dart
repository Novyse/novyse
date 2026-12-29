import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/config/global.dart' as config;
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/settings/settings_item_renderer.dart';
import 'package:novyse/ui/components/settings/settings_modal_row.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';
import 'package:novyse/ui/components/settings/settings_text_input_row.dart';
import 'package:novyse/ui/components/settings/settings_value_row.dart';

class _FakeSettings extends SettingsController {
  _FakeSettings(this.initial);

  final Map<String, Object?> initial;

  @override
  Map<String, Object?> build() => Map<String, Object?>.from(initial);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    state = {...state, settingKey: value};
    return true;
  }
}

class _FakeUsers extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState();
}

SettingItem _item({
  SettingComponent component = SettingComponent.custom,
  String? customRendererId,
  String? valueProviderId,
  String? targetPageId,
  bool disabled = false,
}) => SettingItem(
  id: 'item',
  component: component,
  customRendererId: customRendererId,
  valueProviderId: valueProviderId,
  targetPageId: targetPageId,
  disabled: disabled,
  title: (_) => 'Row title',
  subtitle: (_) => 'Row subtitle',
);

Future<void> _pump(WidgetTester tester, SettingItem item) async {
  final container = ProviderContainer(
    overrides: [
      settingsControllerProvider.overrideWith(() => _FakeSettings(const {})),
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
  await tester.pump();
}

void main() {
  group('profile text renderers', () {
    testWidgets('the biography field is a multi-line input', (tester) async {
      await _pump(tester, _item(customRendererId: 'profileBiography'));

      final row = tester.widget<SettingsTextInputRow>(
        find.byType(SettingsTextInputRow),
      );
      expect(row.title, 'Row title');
      expect(row.minLines, 1);
      expect(row.maxLines, 10);
    });

    testWidgets('the first name field is a single-line input', (tester) async {
      await _pump(tester, _item(customRendererId: 'profileFirstName'));

      final row = tester.widget<SettingsTextInputRow>(
        find.byType(SettingsTextInputRow),
      );
      expect(row.maxLines, 1);
      expect(row.textCapitalization, TextCapitalization.words);
    });

    testWidgets('the last name field is a single-line input', (tester) async {
      await _pump(tester, _item(customRendererId: 'profileLastName'));

      expect(find.byType(SettingsTextInputRow), findsOneWidget);
    });
  });

  group('navigation renderers', () {
    for (final renderer in const [
      'passwordManager',
      'sessionAuditor',
      'apiKeys',
      'qrLoginScanner',
    ]) {
      testWidgets('$renderer is a navigation row', (tester) async {
        await _pump(tester, _item(customRendererId: renderer));

        expect(find.byType(SettingsNavigationRow), findsOneWidget);
        expect(find.text('Row title'), findsOneWidget);
      });
    }
  });

  group('modal renderers', () {
    for (final renderer in const [
      'avatarEditor',
      'bannerEditor',
      'cardGifEditor',
    ]) {
      testWidgets('$renderer is a modal row', (tester) async {
        await _pump(tester, _item(customRendererId: renderer));

        expect(find.byType(SettingsModalRow), findsOneWidget);
      });
    }
  });

  testWidgets('a disabled custom row falls back to a value row', (
    tester,
  ) async {
    await _pump(
      tester,
      _item(customRendererId: 'passwordManager', disabled: true),
    );

    expect(find.byType(SettingsNavigationRow), findsNothing);
    expect(find.byType(SettingsValueRow), findsOneWidget);
  });

  testWidgets('the version value comes from the app config', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.value,
        valueProviderId: 'appVersion',
      ),
    );

    expect(find.text(config.appVersion), findsOneWidget);
  });

  testWidgets('the update channel follows the config too', (tester) async {
    await _pump(
      tester,
      _item(
        component: SettingComponent.value,
        valueProviderId: 'updateChannel',
      ),
    );

    expect(find.text(config.updateChannel), findsOneWidget);
  });

  testWidgets('a static text row shows title and subtitle', (tester) async {
    await _pump(tester, _item(component: SettingComponent.staticText));

    expect(find.text('Row title'), findsOneWidget);
    expect(find.text('Row subtitle'), findsOneWidget);
  });

  testWidgets('a navigation row without a target is a plain value row', (
    tester,
  ) async {
    await _pump(tester, _item(component: SettingComponent.navigation));

    expect(find.byType(SettingsValueRow), findsOneWidget);
  });
}
