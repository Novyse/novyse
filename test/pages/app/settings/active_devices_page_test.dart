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

void main() {
  testWidgets('no sessions shows the empty state', (tester) async {
    await _pump(
      tester,
      ActiveDevicesPage(
        sessionLoader: () async => const <Map<String, dynamic>>[],
      ),
    );

    expect(find.text(l10n.settingsDevicesEmpty), findsOneWidget);
  });

  testWidgets('the sessions are listed with their details', (tester) async {
    await _pump(
      tester,
      ActiveDevicesPage(
        sessionLoader: () async => [
          _session(),
          _session(id: '2', userAgent: 'MacBook', isCurrent: true),
        ],
      ),
    );

    expect(find.text('Pixel 8'), findsOneWidget);
    expect(find.text('MacBook'), findsOneWidget);
    expect(find.textContaining(l10n.settingsDeviceIp), findsNWidgets(2));
    expect(find.text(l10n.settingsDeviceCurrent), findsOneWidget);
  });

  testWidgets('a broken loader shows the load error', (tester) async {
    await _pump(
      tester,
      ActiveDevicesPage(sessionLoader: () async => throw StateError('offline')),
    );

    expect(find.text(l10n.settingsDevicesLoadFailed), findsOneWidget);
  });

  testWidgets('revoking the other devices asks first and reports success', (
    tester,
  ) async {
    var revoked = false;
    await _pump(
      tester,
      ActiveDevicesPage(
        sessionLoader: () async => [_session()],
        revokeOtherSessions: () async {
          revoked = true;
          return true;
        },
      ),
    );

    await tester.tap(find.text(l10n.settingsRevokeOtherDevices));
    await tester.pumpAndSettle();

    expect(
      find.text(l10n.settingsRevokeOtherDevicesConfirmTitle),
      findsOneWidget,
    );

    await tester.tap(find.text(l10n.settingsRevokeOtherDevicesConfirm));
    await tester.pumpAndSettle();

    expect(revoked, isTrue);
    expect(find.text(l10n.settingsOtherDevicesRevoked), findsOneWidget);
  });

  testWidgets('a refused confirmation never revokes', (tester) async {
    var revoked = false;
    await _pump(
      tester,
      ActiveDevicesPage(
        sessionLoader: () async => [_session()],
        revokeOtherSessions: () async {
          revoked = true;
          return true;
        },
      ),
    );

    await tester.tap(find.text(l10n.settingsRevokeOtherDevices));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();

    expect(revoked, isFalse);
  });
}
