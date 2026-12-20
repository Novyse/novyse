import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/settings/settings_models.dart';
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
  SettingComponent component = SettingComponent.select,
  String? key,
  Object? defaultValue,
  List<SettingOption>? options,
  SettingOptionsLoader? loader,
  SettingOptionPicked? onPicked,
  double? min,
  double? max,
}) => SettingItem(
  id: 'item',
  component: component,
  settingKey: key,
  scope: key == null ? null : SettingScope.local,
  defaultValue: defaultValue,
  options: options,
  min: min,
  max: max,
  optionsLoader: loader,
  onOptionPicked: onPicked,
  title: (_) => 'Sheet title',
  subtitle: (_) => '',
);

Future<_FakeSettings> _open(
  WidgetTester tester,
  void Function(BuildContext context, WidgetRef ref) open,
) async {
  final settings = _FakeSettings({
    'test.multi': 'a,c',
    'test.num': 30,
    'test.text': 'hello',
  });
  final container = ProviderContainer(
    overrides: [settingsControllerProvider.overrideWith(() => settings)],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(_app(container, open));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return settings;
}

void main() {
  testWidgets('multi-select starts from the stored csv and persists the set', (
    tester,
  ) async {
    final item = _item(
      component: SettingComponent.multiSelect,
      key: 'test.multi',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption('b', (_) => 'Beta'),
        SettingOption('c', (_) => 'Charlie'),
        SettingOption('d', (_) => 'Hidden', hidden: true),
      ],
    );

    final settings = await _open(
      tester,
      (context, ref) => showSettingsMultiSelectSheet(
        context: context,
        ref: ref,
        item: item,
      ),
    );

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Hidden'), findsNothing);
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value, isTrue);

    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsCommonDone));
    await tester.pumpAndSettle();

    expect(settings.writes['test.multi'], 'c,b');
    expect(find.text('Sheet title'), findsNothing);
  });

  testWidgets('a lazy select shows a spinner, then the loaded options', (
    tester,
  ) async {
    final item = _item(
      component: SettingComponent.select,
      key: 'test.multi',
      loader: (ref) async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return [SettingOption('x', (_) => 'Xray')];
      },
    );

    final settings = _FakeSettings({'test.multi': 'a,c'});
    final container = ProviderContainer(
      overrides: [settingsControllerProvider.overrideWith(() => settings)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _app(
        container,
        (context, ref) =>
            showSettingsSelectSheet(context: context, ref: ref, item: item),
      ),
    );
    await tester.tap(find.text('open'));
    // Only the sheet frame: the loader has not resolved yet.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 5));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpAndSettle();

    expect(find.text('Xray'), findsOneWidget);
    await tester.tap(find.text('Xray'));
    await tester.pumpAndSettle();

    expect(settings.writes['test.multi'], 'x');
    expect(find.text('Sheet title'), findsNothing);
  });

  testWidgets('the slider writes the released value', (tester) async {
    final item = _item(
      component: SettingComponent.slider,
      key: 'test.num',
      min: 0,
      max: 100,
    );

    final settings = await _open(
      tester,
      (context, ref) =>
          showSettingsSliderSheet(context: context, ref: ref, item: item),
    );

    expect(find.text('30'), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(settings.writes['test.num'], isNotNull);
    expect(settings.writes['test.num'], isA<num>());

    await tester.tap(find.text(l10n.settingsCommonDone));
    await tester.pumpAndSettle();
    expect(find.text('Sheet title'), findsNothing);
  });

  testWidgets('a slider without a key still opens and closes', (tester) async {
    final item = _item(component: SettingComponent.slider, min: 0, max: 10);

    final settings = await _open(
      tester,
      (context, ref) =>
          showSettingsSliderSheet(context: context, ref: ref, item: item),
    );

    // Midpoint of the range when nothing is stored.
    expect(find.text('5'), findsOneWidget);
    await tester.tap(find.text(l10n.settingsCommonDone));
    await tester.pumpAndSettle();

    expect(settings.writes, isEmpty);
    expect(find.text('Sheet title'), findsNothing);
  });

  testWidgets('the text sheet saves the edited value', (tester) async {
    final item = _item(
      component: SettingComponent.textInput,
      key: 'test.text',
    );

    final settings = await _open(
      tester,
      (context, ref) =>
          showSettingsTextSheet(context: context, ref: ref, item: item),
    );

    final field = find.byType(TextField).last;
    expect(tester.widget<TextField>(field).controller?.text, 'hello');

    await tester.enterText(field, 'world');
    await tester.tap(find.text(l10n.settingsCommonSave));
    await tester.pumpAndSettle();

    expect(settings.writes['test.text'], 'world');
    expect(find.text('Sheet title'), findsNothing);
  });

  testWidgets('a keyless text sheet closes without writing', (tester) async {
    final item = _item(component: SettingComponent.textInput);

    final settings = await _open(
      tester,
      (context, ref) =>
          showSettingsTextSheet(context: context, ref: ref, item: item),
    );

    await tester.enterText(find.byType(TextField).last, 'nothing');
    await tester.tap(find.text(l10n.settingsCommonSave));
    await tester.pumpAndSettle();

    expect(settings.writes, isEmpty);
    expect(find.text('Sheet title'), findsNothing);
  });

  testWidgets('a select option with only a url shows the link label', (
    tester,
  ) async {
    final item = _item(
      key: 'test.key',
      defaultValue: 'a',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption(
          'b',
          (_) => 'Guide',
          url: 'https://example.com/guide',
        ),
      ],
    );

    await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    final link = find.text('https://example.com/guide');
    expect(link, findsOneWidget);

    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a keyless lazy select still picks its option', (tester) async {
    String? picked;
    final item = _item(
      key: null,
      defaultValue: 'x',
      loader: (_) async => [SettingOption('x', (_) => 'Xray')],
      onPicked: (_, value) async => picked = value,
    );

    final settings = await _open(
      tester,
      (context, ref) =>
          showSettingsSelectSheet(context: context, ref: ref, item: item),
    );

    await tester.tap(find.text('Xray'));
    await tester.pumpAndSettle();

    expect(picked, 'x');
    expect(settings.writes, isEmpty);
    expect(find.text('Sheet title'), findsNothing);
  });

  testWidgets('a keyless multi select starts from its default and writes nothing', (
    tester,
  ) async {
    final item = _item(
      component: SettingComponent.multiSelect,
      key: null,
      defaultValue: 'a',
      options: [
        SettingOption('a', (_) => 'Alpha'),
        SettingOption('b', (_) => 'Beta'),
      ],
    );

    final settings = await _open(
      tester,
      (context, ref) => showSettingsMultiSelectSheet(
        context: context,
        ref: ref,
        item: item,
      ),
    );

    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value,
      isTrue,
    );
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsCommonDone));
    await tester.pumpAndSettle();

    expect(settings.writes, isEmpty);
    expect(find.text('Sheet title'), findsNothing);
  });
}
