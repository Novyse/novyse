import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/config/global.dart' as config;
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/update_required/update_required_page.dart';
import 'package:novyse/ui/components/button/app_button.dart';

Widget _app({String? minVersion}) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: UpdateRequiredPage(minVersion: minVersion),
);

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  testWidgets('shows the current and required versions', (tester) async {
    await tester.pumpWidget(_app(minVersion: '9.9.9'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.updateRequiredTitle), findsOneWidget);
    expect(find.text(l10n.updateRequiredSubtitle), findsOneWidget);
    expect(find.text(l10n.currentVersion(config.appVersion)), findsOneWidget);
    expect(find.text(l10n.requiredVersion('9.9.9')), findsOneWidget);
  });

  testWidgets('hides the required version when absent', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.textContaining('Required version'), findsNothing);
    expect(find.textContaining(config.appVersion), findsOneWidget);
  });

  testWidgets('renders a fallback action', (tester) async {
    await tester.pumpWidget(_app(minVersion: '9.9.9'));
    await tester.pumpAndSettle();

    expect(find.byType(AppButton), findsWidgets);
  });
}
