import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/settings/settings_sheets.dart';

final l10n = lookupAppL10n(const Locale('en'));

class _FakeSettings extends SettingsController {
  _FakeSettings(this.initial);

  final Map<String, Object?> initial;
  final writes = <String, Object?>{};

  @override
  Map<String, Object?> build() => Map<String, Object?>.from(initial);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    writes[settingKey] = value;
    state = {...state, settingKey: value};
    return true;
  }
}

class _Harness {
  _Harness(this.container, this.settings);

  final ProviderContainer container;
  final _FakeSettings settings;
}

Widget _app(
  ProviderContainer container,
  void Function(BuildContext context, WidgetRef ref) open,
) => UncontrolledProviderScope(
  container: container,
  child: MaterialApp(
    localizationsDelegates: localizationsDelegates,
    supportedLocales: supportedLocales,
    locale: const Locale('en'),
    home: Consumer(
      builder: (context, ref, _) => Scaffold(
        body: Builder(
          builder: (inner) => TextButton(
            onPressed: () => open(inner, ref),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ),
);

SettingItem _item({
  String id = 'item',
  SettingComponent component = SettingComponent.select,
  String? key,
  Object? defaultValue,
  List<SettingOption>? options,
  double? min,
  double? max,
  String? actionId,
  bool danger = false,
  SettingOptionsLoader? loader,
  SettingOptionPicked? onPicked,
}) => SettingItem(
  id: id,
  component: component,
  settingKey: key,
  scope: key == null ? null : SettingScope.local,
  defaultValue: defaultValue,
  options: options,
  min: min,
  max: max,
  actionId: actionId,
  danger: danger,
  optionsLoader: loader,
  onOptionPicked: onPicked,
  title: (_) => 'Sheet title',
  subtitle: (_) => '',
);

Future<_Harness> _pump(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      settingsControllerProvider.overrideWith(
        () => _FakeSettings({
          'test.key': 'a',
          'test.multi': 'a,c',
          'test.num': 30,
          'test.text': 'hello',
        }),
      ),
    ],
  );
  addTearDown(container.dispose);
  return _Harness(
    container,
    container.read(settingsControllerProvider.notifier) as _FakeSettings,
  );
}

Future<_Harness> _open(
  WidgetTester tester,
  void Function(BuildContext context, WidgetRef ref) open,
) async {
  final harness = await _pump(tester);
  await tester.pumpWidget(_app(harness.container, open));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return harness;
}

void main() {
  testWidgets('select sheet lists options and persists the pick', (
    tester,
  ) async {
    final item = _item(
      key: 'test.key',
      defaultValue: 'a',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption('b', (_) => 'Beta'),
      ],
    );

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('Sheet title'), findsOneWidget);
    expect(find.text(l10n.settingsCommonSelectOption), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);

    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();

    expect(harness.settings.writes['test.key'], 'b');
    expect(find.text('Beta'), findsNothing);
  });

  testWidgets('the select sheet reads its options from the catalog', (
    tester,
  ) async {
    // A stale item: the options it carries are not the ones in the catalog.
    final stale = _item(
      key: 'comms.noiseFilter',
      defaultValue: 'off',
      options: [SettingOption('off', (_) => 'Off')],
    );

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: stale),
    );

    // Installing the DeepFilterNet pack rewrites `heavy` while this sheet is
    // open: the options come from the catalog, not from the captured item.
    expect(find.text('RNNoise'), findsOneWidget);
    expect(find.text('DeepFilterNet'), findsOneWidget);

    harness.container.read(settingsCatalogRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();

    expect(find.text('DeepFilterNet'), findsOneWidget);
  });

  testWidgets('an option link opens the DeepFilterNet sheet', (tester) async {
    final item = _item(
      key: 'test.key',
      defaultValue: 'a',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption(
          'heavy',
          (_) => 'DeepFilterNet',
          description: (_) => 'Not available',
          disabled: true,
          linkActionId: 'installDeepFilterNet',
          linkLabel: (_) => 'Download DeepFilterNet',
        ),
      ],
    );

    await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('Not available'), findsOneWidget);

    await tester.tap(find.text('Download DeepFilterNet'));
    await tester.pumpAndSettle();

    // A second sheet of the app, not a browser.
    expect(find.text(l10n.settingsDeepFilterNetManual), findsOneWidget);
    expect(find.text(l10n.settingsDeepFilterNetDownload), findsOneWidget);
  });

  testWidgets('select sheet prefers the callback when given', (tester) async {
    String? picked;
    final item = _item(
      key: 'test.key',
      options: [SettingOption('x', (_) => 'Xray')],
      onPicked: (_, value) async => picked = value,
    );

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    await tester.tap(find.text('Xray'));
    await tester.pumpAndSettle();

    expect(picked, 'x');
    expect(harness.settings.writes, isEmpty);
  });

  testWidgets('select sheet without a key falls back to the label', (
    tester,
  ) async {
    final item = _item(
      defaultValue: 'a',
      options: [
        SettingOption('a', (_) => ''),
        SettingOption('b', (_) => 'Bee'),
      ],
    );

    await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('a'), findsOneWidget);
    expect(find.text('Bee'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a disabled option with a guide shows the link', (tester) async {
    final item = _item(
      key: 'test.key',
      defaultValue: 'a',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption(
          'heavy',
          (_) => 'Heavy',
          description: (_) => 'Not available, see the installation guide',
          url: 'https://example.com/guide',
          disabled: true,
        ),
      ],
    );

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('Heavy'), findsOneWidget);
    final link = find.widgetWithText(
      TextButton,
      'Not available, see the installation guide',
    );
    expect(link, findsOneWidget);
    expect(tester.widget<TextButton>(link).onPressed, isNotNull);

    // The guide takes the description slot: it must sit right under the title,
    // not after the row's 15px bottom padding.
    final gap =
        tester
            .getRect(find.text('Not available, see the installation guide'))
            .top -
        tester.getRect(find.text('Heavy')).bottom;
    expect(gap, lessThanOrEqualTo(4));

    // The row itself stays non-selectable, the guide is its only action.
    await tester.tap(find.text('Heavy'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(harness.settings.writes, isEmpty);
  });

  testWidgets('select sheet leaves hidden options out', (tester) async {
    final item = _item(
      key: 'test.key',
      defaultValue: 'a',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption('b', (_) => 'Beta', hidden: true),
      ],
    );

    await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
  });

  testWidgets('lazy select loads its options on open', (tester) async {
    final item = _item(
      key: 'test.key',
      loader: (_) async => [SettingOption('lazy', (_) => 'Lazy option')],
    );

    await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('Lazy option'), findsOneWidget);

    await tester.tap(find.text('Lazy option'));
    await tester.pumpAndSettle();
    expect(find.text('Lazy option'), findsNothing);
  });

  testWidgets('lazy select failure leaves an empty sheet', (tester) async {
    final item = _item(
      key: 'test.key',
      loader: (_) async => throw StateError('offline'),
    );

    await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('Sheet title'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('multi select starts from the stored value', (tester) async {
    final item = _item(
      component: SettingComponent.multiSelect,
      key: 'test.multi',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption('b', (_) => 'Beta'),
        SettingOption('c', (_) => 'Gamma'),
      ],
    );

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsMultiSelectSheet(context: context, ref: ref, item: item),
    );

    final boxes = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    expect(boxes.map((box) => box.value), [true, false, true]);

    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.settingsCommonDone));
    await tester.pumpAndSettle();

    final written = (harness.settings.writes['test.multi'] as String).split(
      ',',
    );
    expect(written.toSet(), {'b', 'c'});
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets('slider sheet shows and persists the value', (tester) async {
    final item = _item(
      component: SettingComponent.slider,
      key: 'test.num',
      min: 0,
      max: 100,
    );

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsSliderSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('30'), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(80, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsCommonDone));
    await tester.pumpAndSettle();

    expect(harness.settings.writes['test.num'], greaterThan(30));
  });

  testWidgets('slider sheet falls back to the middle of the range', (
    tester,
  ) async {
    final item = _item(
      component: SettingComponent.slider,
      key: 'test.unknown',
      min: 10,
      max: 20,
    );

    await _open(
      tester,
      (context, ref) =>
          showSettingsSliderSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('15'), findsOneWidget);
  });

  testWidgets('text sheet saves the edited text', (tester) async {
    final item = _item(component: SettingComponent.textInput, key: 'test.text');

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsTextSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('hello'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'world');
    await tester.tap(find.text(l10n.settingsCommonSave));
    await tester.pumpAndSettle();

    expect(harness.settings.writes['test.text'], 'world');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('text sheet submits from the keyboard', (tester) async {
    final item = _item(component: SettingComponent.textInput, key: 'test.text');

    final harness = await _open(
      tester,
      (context, ref) =>
          showSettingsTextSheet(context: context, ref: ref, item: item),
    );

    await tester.enterText(find.byType(TextField), 'typed');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(harness.settings.writes['test.text'], 'typed');
  });

  testWidgets('coming soon sheet acknowledges the tap', (tester) async {
    final item = _item(component: SettingComponent.hotkey);

    await _open(
      tester,
      (context, ref) =>
          showSettingsComingSoonSheet(context: context, item: item),
    );

    expect(find.text(l10n.settingsCommonComingSoonTitle), findsOneWidget);
    expect(
      find.textContaining(l10n.settingsCommonComingSoonMessage),
      findsOneWidget,
    );

    await tester.tap(find.text(l10n.settingsCommonDone));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsCommonComingSoonTitle), findsNothing);
  });

  testWidgets('confirm sheet returns false on cancel', (tester) async {
    final item = _item(component: SettingComponent.action);

    var result = true;
    await _open(tester, (context, ref) {
      showSettingsConfirmSheet(
        context: context,
        ref: ref,
        item: item,
      ).then((value) => result = value);
    });

    await tester.tap(find.text(l10n.settingsCommonCancel));
    await tester.pumpAndSettle();

    expect(result, isFalse);
  });

  testWidgets('delete profile sheet needs the exact handle', (tester) async {
    final container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(() => _FakeSettings({})),
        localUserProvider.overrideWithValue(
          const UserModel(uuid: 'u1', name: 'Ada', handle: 'ada'),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _app(
        container,
        (context, ref) => showDeleteProfileSheet(context: context, ref: ref),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.deleteProfileConfirmTitle), findsOneWidget);
    expect(
      find.text(l10n.deleteProfileConfirmInstruction('ada')),
      findsOneWidget,
    );

    final delete = find.widgetWithText(AppButton, l10n.delete);
    expect(tester.widget<AppButton>(delete).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'ada');
    await tester.pump();
    expect(tester.widget<AppButton>(delete).onPressed, isNotNull);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.pump();
    expect(tester.widget<AppButton>(delete).onPressed, isNull);

    await tester.tap(find.widgetWithText(AppButton, l10n.settingsCommonCancel));
    await tester.pumpAndSettle();
    expect(find.text(l10n.deleteProfileConfirmTitle), findsNothing);
  });

  testWidgets('confirm sheet returns true and closes without an action', (
    tester,
  ) async {
    final item = _item(component: SettingComponent.action, danger: true);

    var result = false;
    await _open(tester, (context, ref) {
      showSettingsConfirmSheet(
        context: context,
        ref: ref,
        item: item,
      ).then((value) => result = value);
    });

    await tester.tap(find.text(l10n.settingsCommonConfirm));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(find.text(l10n.settingsCommonConfirm), findsNothing);
  });
}
