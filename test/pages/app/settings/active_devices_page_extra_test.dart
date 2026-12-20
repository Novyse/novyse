import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/app/settings/active_devices_page.dart';

final l10n = lookupAppL10n(const Locale('en'));

Map<String, dynamic> _session({
  String id = '1',
  String userAgent = 'Pixel 8',
  bool isCurrent = false,
}) => {
  'id': id,
  'userAgent': userAgent,
  'platform': 'Android',
  'ipAddress': '10.0.0.1',
  'createdAt': '2026-01-02T10:00:00.000Z',
  'lastActiveAt': '2026-01-03T10:00:00.000Z',
  'isCurrent': isCurrent,
};

Future<void> _pump(WidgetTester tester, ActiveDevicesPage page) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _confirmRevokeOther(WidgetTester tester) async {
  await tester.tap(find.text(l10n.settingsRevokeOtherDevices));
  await tester.pumpAndSettle();
  await tester.tap(find.text(l10n.settingsRevokeOtherDevicesConfirm));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a refused revoke shows the error and can be dismissed', (
    tester,
  ) async {
    await _pump(
      tester,
      ActiveDevicesPage(
        sessionLoader: () async => [_session()],
        revokeOtherSessions: () async => false,
      ),
    );

    await _confirmRevokeOther(tester);

    expect(find.text(l10n.settingsDevicesRevokeFailed), findsOneWidget);

    await tester.tap(find.text(l10n.settingsDismiss));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsDevicesRevokeFailed), findsNothing);
  });

  testWidgets('a throwing revoke shows the error', (tester) async {
    await _pump(
      tester,
      ActiveDevicesPage(
        sessionLoader: () async => [_session()],
        revokeOtherSessions: () async => throw StateError('offline'),
      ),
    );

    await _confirmRevokeOther(tester);

    expect(find.text(l10n.settingsDevicesRevokeFailed), findsOneWidget);
  });

  testWidgets('missing session details fall back to unknown', (tester) async {
    await _pump(
      tester,
      ActiveDevicesPage(
        sessionLoader: () async => [
          {
            'id': 'not-a-number',
            'userAgent': '   ',
            'isCurrent': false,
          },
        ],
      ),
    );

    expect(find.textContaining(l10n.settingsDeviceUnknown), findsWidgets);

    await tester.tap(find.byTooltip(l10n.settingsRevokeDevice));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
