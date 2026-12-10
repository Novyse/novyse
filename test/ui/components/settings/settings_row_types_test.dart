import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/settings/settings_base_row.dart';
import 'package:novyse/ui/components/settings/settings_external_link_row.dart';
import 'package:novyse/ui/components/settings/settings_modal_row.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';
import 'package:novyse/ui/components/settings/settings_section.dart';
import 'package:novyse/ui/components/settings/settings_switch_row.dart';
import 'package:novyse/ui/components/settings/settings_value_row.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: SizedBox(width: 400, child: child))),
);

void main() {
  group('SettingsSwitchRow', () {
    testWidgets('toggles the whole row', (tester) async {
      bool? next;
      await tester.pumpWidget(
        host(
          SettingsSwitchRow(
            title: 'Notifications',
            subtitle: 'Push and sounds',
            value: false,
            onChanged: (value) => next = value,
          ),
        ),
      );

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Push and sounds'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

      await tester.tap(find.text('Notifications'));

      expect(next, isTrue);
    });

    testWidgets('renders a disabled switch without onChanged', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsSwitchRow(
            title: 'Locked',
            value: true,
            onChanged: null,
          ),
        ),
      );

      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
      // No InkWell from the row: the base row stays inert.
      expect(find.byType(InkWell), findsNothing);
    });
  });

  group('SettingsValueRow', () {
    testWidgets('shows the value text', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsValueRow(title: 'Version', valueText: '1.2.3'),
        ),
      );

      expect(find.text('1.2.3'), findsOneWidget);
    });

    testWidgets('hides an empty value and forwards taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          SettingsValueRow(
            title: 'Channel',
            valueText: '',
            onTap: () => taps++,
          ),
        ),
      );

      expect(find.text('Channel'), findsOneWidget);
      final texts = tester.widgetList<Text>(find.byType(Text));
      expect(texts.any((t) => t.data == ''), isFalse);

      await tester.tap(find.text('Channel'));
      expect(taps, 1);
    });
  });

  group('SettingsNavigationRow', () {
    testWidgets('shows the arrow only when tappable', (tester) async {
      await tester.pumpWidget(
        host(const SettingsNavigationRow(title: 'Inert')),
      );

      expect(find.byType(AppHugeIcon), findsNothing);

      var taps = 0;
      await tester.pumpWidget(
        host(
          SettingsNavigationRow(title: 'Open', onTap: () => taps++),
        ),
      );

      expect(find.byType(AppHugeIcon), findsOneWidget);
      await tester.tap(find.text('Open'));
      expect(taps, 1);
    });

    testWidgets('shows trailing text even without onTap', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsNavigationRow(title: 'Sessions', trailingText: '3'),
        ),
      );

      expect(find.text('3'), findsOneWidget);
      expect(find.byType(AppHugeIcon), findsNothing);
    });

    testWidgets('shows text and arrow together', (tester) async {
      await tester.pumpWidget(
        host(
          SettingsNavigationRow(
            title: 'Sessions',
            trailingText: '3',
            onTap: () {},
          ),
        ),
      );

      expect(find.text('3'), findsOneWidget);
      expect(find.byType(AppHugeIcon), findsOneWidget);
    });
  });

  group('SettingsModalRow', () {
    testWidgets('hides the trailing icon when inert', (tester) async {
      await tester.pumpWidget(
        host(const SettingsModalRow(title: 'Sheet')),
      );

      expect(find.byType(AppHugeIcon), findsNothing);
    });

    testWidgets('opens on tap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(SettingsModalRow(title: 'Sheet', onTap: () => taps++)),
      );

      expect(find.byType(AppHugeIcon), findsOneWidget);
      await tester.tap(find.text('Sheet'));
      expect(taps, 1);
    });
  });

  group('SettingsExternalLinkRow', () {
    testWidgets('shows the external icon when a URL is set', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsExternalLinkRow(
            title: 'Website',
            url: 'https://example.com',
          ),
        ),
      );

      expect(find.byType(AppHugeIcon), findsOneWidget);
    });

    testWidgets('prefers onTap over the URL', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          SettingsExternalLinkRow(
            title: 'Website',
            url: 'https://example.com',
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('Website'));
      expect(taps, 1);
    });

    testWidgets('stays inert without a URL or onTap', (tester) async {
      await tester.pumpWidget(
        host(const SettingsExternalLinkRow(title: 'Nothing')),
      );

      expect(find.byType(AppHugeIcon), findsNothing);
      expect(find.byType(InkWell), findsNothing);
    });

    test('openExternalUrl reports a failure instead of throwing', () async {
      // No url_launcher platform implementation in the VM: the helper must
      // swallow the plugin error.
      expect(await openExternalUrl('https://example.com'), isFalse);
    });
  });

  group('SettingsBaseRow', () {
    testWidgets('renders an icon, title, subtitle and error', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsBaseRow(
            icon: HugeIcons.strokeRoundedSettings01,
            title: 'Title',
            subtitle: 'Subtitle',
            errorText: 'Broken',
          ),
        ),
      );

      expect(find.byType(AppHugeIcon), findsOneWidget);
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Subtitle'), findsOneWidget);
      expect(find.text('Broken'), findsOneWidget);
    });

    testWidgets('prefers subtitleWidget over the plain subtitle', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsBaseRow(
            title: 'Title',
            subtitle: 'Ignored',
            subtitleWidget: Text('Widget'),
          ),
        ),
      );

      expect(find.text('Widget'), findsOneWidget);
      expect(find.text('Ignored'), findsNothing);
    });

    testWidgets('renders a custom leading widget instead of the icon', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsBaseRow(
            icon: HugeIcons.strokeRoundedSettings01,
            leading: Icon(Icons.person),
            title: 'Title',
          ),
        ),
      );

      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(find.byType(AppHugeIcon), findsNothing);
    });

    testWidgets('dims the row but keeps the tap target', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          SettingsBaseRow(
            title: 'Dimmed',
            dimmed: true,
            onTap: () => taps++,
            trailing: const Text('Value'),
          ),
        ),
      );

      expect(find.byType(Opacity), findsWidgets);
      await tester.tap(find.text('Dimmed'));
      expect(taps, 1);
    });

    testWidgets('danger paints with the error color', (tester) async {
      await tester.pumpWidget(
        host(const SettingsBaseRow(title: 'Delete', danger: true)),
      );

      final context = tester.element(find.text('Delete'));
      final color = Theme.of(context).colorScheme.error;
      expect(tester.widget<Text>(find.text('Delete')).style?.color, color);
    });

    testWidgets('SettingsClearButton forwards its tap and tooltip', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          SettingsClearButton(onPressed: () => taps++, tooltip: 'Clear'),
        ),
      );

      expect(find.byTooltip('Clear'), findsOneWidget);
      await tester.tap(find.byType(IconButton));
      expect(taps, 1);
    });
  });

  group('SettingsSection', () {
    testWidgets('prints the title and one divider between rows', (tester) async {
      await tester.pumpWidget(
        host(
          const SettingsSection(
            title: 'Account',
            children: [Text('One'), Text('Two'), Text('Three')],
          ),
        ),
      );

      expect(find.text('Account'), findsOneWidget);
      expect(find.byType(Divider), findsNWidgets(2));
    });

    testWidgets('omits the heading when empty and needs no divider for one row', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(const SettingsSection(children: [Text('Only')])),
      );

      expect(find.byType(Divider), findsNothing);
      expect(find.text('Only'), findsOneWidget);
    });
  });
}
