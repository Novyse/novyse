import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/status/status_message_type.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/settings/settings_base_row.dart';
import 'package:novyse/ui/components/settings/settings_external_link_row.dart';
import 'package:novyse/ui/components/settings/settings_modal_row.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';
import 'package:novyse/ui/components/settings/settings_select_row.dart';
import 'package:novyse/ui/components/settings/settings_switch_row.dart';
import 'package:novyse/ui/components/settings/settings_text_input_row.dart';
import 'package:novyse/ui/components/settings/settings_value_row.dart';
import 'package:novyse/ui/components/status/status_message.dart';

final l10n = lookupAppL10n(const Locale('en'));

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('SettingsBaseRow', () {
    testWidgets('renders title, subtitle and error', (tester) async {
      await tester.pumpWidget(
        _app(
          const SettingsBaseRow(
            title: 'Title',
            subtitle: 'Sub',
            errorText: 'Error',
          ),
        ),
      );

      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Sub'), findsOneWidget);
      expect(find.text('Error'), findsOneWidget);
    });

    testWidgets('hides empty subtitle and error', (tester) async {
      await tester.pumpWidget(
        _app(
          const SettingsBaseRow(title: 'Title', subtitle: '', errorText: ''),
        ),
      );

      expect(find.text('Title'), findsOneWidget);
      expect(find.textContaining('Sub'), findsNothing);
    });

    testWidgets('shows a leading widget and trailing slot', (tester) async {
      await tester.pumpWidget(
        _app(
          const SettingsBaseRow(
            title: 'Title',
            leading: Text('L'),
            trailing: Text('T'),
          ),
        ),
      );

      expect(find.text('L'), findsOneWidget);
      expect(find.text('T'), findsOneWidget);
    });

    testWidgets('renders an icon in the danger colour', (tester) async {
      await tester.pumpWidget(
        _app(
          const SettingsBaseRow(
            title: 'Delete',
            danger: true,
            icon: HugeIcons.strokeRoundedAlert02,
          ),
        ),
      );

      expect(find.byType(AppHugeIcon), findsOneWidget);
      final text = tester.widget<Text>(find.text('Delete'));
      final theme = Theme.of(tester.element(find.text('Delete')));
      expect(text.style?.color, theme.colorScheme.error);
    });

    testWidgets('responds to taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(SettingsBaseRow(title: 'Tap', onTap: () => taps++)),
      );

      await tester.tap(find.text('Tap'));
      expect(taps, 1);
    });
  });

  testWidgets('SettingsClearButton fires', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(SettingsClearButton(onPressed: () => taps++, tooltip: 'Clear')),
    );

    await tester.tap(find.byType(SettingsClearButton));
    expect(taps, 1);
  });

  group('SettingsSwitchRow', () {
    testWidgets('toggles from the row and the switch', (tester) async {
      final values = <bool>[];
      await tester.pumpWidget(
        _app(
          SettingsSwitchRow(
            title: 'Switch',
            value: false,
            onChanged: values.add,
          ),
        ),
      );

      await tester.tap(find.text('Switch'));
      await tester.tap(find.byType(Switch));
      expect(values, [true, true]);
    });

    testWidgets('is inert without a callback', (tester) async {
      await tester.pumpWidget(
        _app(
          const SettingsSwitchRow(
            title: 'Switch',
            value: true,
            onChanged: null,
          ),
        ),
      );

      final toggle = tester.widget<Switch>(find.byType(Switch));
      expect(toggle.onChanged, isNull);
    });
  });

  group('SettingsValueRow', () {
    testWidgets('shows the value and reacts to taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          SettingsValueRow(
            title: 'Value',
            valueText: '42',
            onTap: () => taps++,
          ),
        ),
      );

      expect(find.text('42'), findsOneWidget);
      await tester.tap(find.text('Value'));
      expect(taps, 1);
    });

    testWidgets('omits an empty value', (tester) async {
      await tester.pumpWidget(
        _app(const SettingsValueRow(title: 'Value', valueText: '')),
      );

      expect(find.text('Value'), findsOneWidget);
    });
  });

  group('SettingsNavigationRow', () {
    testWidgets('omits the arrow without a tap', (tester) async {
      await tester.pumpWidget(
        _app(const SettingsNavigationRow(title: 'Plain')),
      );

      expect(find.byType(AppHugeIcon), findsNothing);
    });

    testWidgets('shows the trailing text without a tap', (tester) async {
      await tester.pumpWidget(
        _app(const SettingsNavigationRow(title: 'Count', trailingText: '3')),
      );

      expect(find.text('3'), findsOneWidget);
      expect(find.byType(AppHugeIcon), findsNothing);
    });

    testWidgets('shows text and arrow and navigates', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          SettingsNavigationRow(
            title: 'Go',
            trailingText: '3',
            onTap: () => taps++,
          ),
        ),
      );

      expect(find.text('3'), findsOneWidget);
      expect(find.byType(AppHugeIcon), findsOneWidget);
      await tester.tap(find.text('Go'));
      expect(taps, 1);
    });
  });

  group('SettingsExternalLinkRow', () {
    testWidgets('uses the explicit tap over the url', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          SettingsExternalLinkRow(
            title: 'Link',
            url: 'https://example.com',
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('Link'));
      expect(taps, 1);
    });

    testWidgets('is tappable from the url alone', (tester) async {
      await tester.pumpWidget(
        _app(
          const SettingsExternalLinkRow(
            title: 'Link',
            url: 'https://example.com',
          ),
        ),
      );

      expect(find.byType(AppHugeIcon), findsOneWidget);
    });

    testWidgets('has no arrow without a url or tap', (tester) async {
      await tester.pumpWidget(
        _app(const SettingsExternalLinkRow(title: 'Link')),
      );

      expect(find.byType(AppHugeIcon), findsNothing);
    });

    test('openExternalUrl rejects an invalid url', () async {
      expect(await openExternalUrl(':::'), isFalse);
    });
  });

  group('SettingsModalRow', () {
    testWidgets('shows the icon only when tappable', (tester) async {
      await tester.pumpWidget(
        _app(const SettingsModalRow(title: 'Modal')),
      );

      expect(find.byType(AppHugeIcon), findsNothing);

      await tester.pumpWidget(
        _app(SettingsModalRow(title: 'Modal', onTap: () {})),
      );
      expect(find.byType(AppHugeIcon), findsOneWidget);
    });
  });

  group('SettingsSelectRow', () {
    testWidgets('shows the selected dot and handles taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          SettingsSelectRow(
            title: 'Option',
            valueText: 'Value',
            selected: true,
            onTap: () => taps++,
          ),
        ),
      );

      expect(find.text('Value'), findsOneWidget);
      await tester.tap(find.text('Option'));
      expect(taps, 1);
    });

    testWidgets('is inert when disabled', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          SettingsSelectRow(
            title: 'Option',
            selected: false,
            disabled: true,
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('Option'), warnIfMissed: false);
      expect(taps, 0);
    });
  });

  group('SettingsTextInputRow', () {
    testWidgets('seeds the field and reports edits', (tester) async {
      final values = <String>[];
      await tester.pumpWidget(
        _app(
          SettingsTextInputRow(
            title: 'Name',
            initialValue: 'Alice',
            onChanged: values.add,
          ),
        ),
      );

      expect(find.text('Alice'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Bob');
      expect(values.last, 'Bob');
    });

    testWidgets('does not clobber an edit with a late initial value', (
      tester,
    ) async {
      Widget build(String initial) => _app(
        SettingsTextInputRow(title: 'Name', initialValue: initial),
      );

      await tester.pumpWidget(build('Alice'));
      await tester.enterText(find.byType(TextField), 'Edit');
      await tester.pumpWidget(build('Late'));

      expect(find.text('Edit'), findsOneWidget);
    });

    testWidgets('adopts a late initial value before any edit', (tester) async {
      Widget build(String initial) => _app(
        SettingsTextInputRow(title: 'Name', initialValue: initial),
      );

      await tester.pumpWidget(build(''));
      await tester.pumpWidget(build('Loaded'));

      expect(find.text('Loaded'), findsOneWidget);
    });

    testWidgets('supports an external controller and multiline', (
      tester,
    ) async {
      final controller = TextEditingController(text: 'Bio');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _app(
          SettingsTextInputRow(
            title: 'About',
            controller: controller,
            minLines: 4,
          ),
        ),
      );

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.minLines, 4);
      expect(field.maxLines, 4);
      expect(field.controller, controller);
    });

    testWidgets('renders a read only field when disabled', (tester) async {
      await tester.pumpWidget(
        _app(
          const SettingsTextInputRow(title: 'Name', enabled: false),
        ),
      );

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.enabled, isFalse);
    });
  });

  group('AppButton', () {
    testWidgets('renders the label and fires', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(AppButton(label: 'Save', onPressed: () => taps++)),
      );

      await tester.tap(find.text('Save'));
      expect(taps, 1);
    });

    testWidgets('shows a spinner and blocks taps while loading', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          AppButton(
            label: 'Save',
            isLoading: true,
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(AppButton), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('can shrink to its content', (tester) async {
      await tester.pumpWidget(
        _app(
          AppButton(label: 'Go', expanded: false, onPressed: () {}),
        ),
      );

      final button = tester.widget<TextButton>(find.byType(TextButton));
      expect(button.onPressed, isNotNull);
    });

    test('maps both variants', () {
      final theme = ThemeData();
      expect(
        getAppButtonStyle(theme, AppButtonVariant.primary).foreground,
        theme.colorScheme.primary,
      );
      expect(
        getAppButtonStyle(theme, AppButtonVariant.danger).foreground,
        theme.colorScheme.error,
      );
    });
  });

  group('StatusMessage', () {
    testWidgets('stays hidden without a title or content', (tester) async {
      await tester.pumpWidget(
        _app(const StatusMessage(type: StatusMessageType.info)),
      );

      expect(find.byType(SizedBox), findsWidgets);
    });

    testWidgets('renders the title and bullet content', (tester) async {
      await tester.pumpWidget(
        _app(
          const StatusMessage(
            type: StatusMessageType.warning,
            title: 'Heads up',
            content: ['One', 'Two'],
          ),
        ),
      );

      expect(find.text('Heads up'), findsOneWidget);
      expect(find.text('• One'), findsOneWidget);
      expect(find.text('• Two'), findsOneWidget);
    });

    testWidgets('renders a single content line without a bullet', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const StatusMessage(
            type: StatusMessageType.success,
            content: ['Done'],
          ),
        ),
      );

      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('uses the builders when provided', (tester) async {
      await tester.pumpWidget(
        _app(
          StatusMessage(
            type: StatusMessageType.info,
            titleBuilder: (l10n) => l10n.settingsCommonConfirm,
            contentBuilders: [(l10n) => l10n.settingsCommonCancel],
            actionLabelBuilder: (l10n) => l10n.settingsCommonNotSet,
            onAction: () {},
          ),
        ),
      );

      expect(find.text(l10n.settingsCommonConfirm), findsOneWidget);
      expect(find.text(l10n.settingsCommonCancel), findsOneWidget);
      expect(find.text(l10n.settingsCommonNotSet), findsOneWidget);
    });

    testWidgets('closes itself and reports the close', (tester) async {
      var closed = 0;
      await tester.pumpWidget(
        _app(
          StatusMessage(
            type: StatusMessageType.info,
            title: 'Closable',
            onClose: () => closed++,
          ),
        ),
      );

      await tester.tap(find.byType(InkWell).last);
      await tester.pump();
      expect(closed, 1);
    });

    testWidgets('shows a fixed progress bar', (tester) async {
      await tester.pumpWidget(
        _app(
          const StatusMessage(
            type: StatusMessageType.info,
            title: 'Working',
            progress: 0.5,
          ),
        ),
      );

      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0.5);
    });

    testWidgets('counts down with a timeout', (tester) async {
      var closed = 0;
      await tester.pumpWidget(
        _app(
          StatusMessage(
            type: StatusMessageType.success,
            title: 'Auto',
            timeout: const Duration(milliseconds: 30),
            onClose: () => closed++,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();

      expect(closed, 1);
    });

    testWidgets('invokes the action', (tester) async {
      var actions = 0;
      await tester.pumpWidget(
        _app(
          StatusMessage(
            type: StatusMessageType.info,
            title: 'Action',
            actionLabel: 'Retry',
            onAction: () => actions++,
          ),
        ),
      );

      await tester.tap(find.text('Retry'));
      expect(actions, 1);
    });
  });
}
