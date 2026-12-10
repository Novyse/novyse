import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/app/settings/api_keys_page.dart';

final l10n = lookupAppL10n(const Locale('en'));

Map<String, dynamic> _key({
  String id = '1',
  String name = 'CI',
  bool active = true,
}) => {
  'id': id,
  'name': name,
  'active': active,
  'createdAt': '2026-01-02T10:00:00.000Z',
  'lastUsedAt': '2026-01-03T10:00:00.000Z',
};

Future<void> _pump(WidgetTester tester, ApiKeysPage page) async {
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
  testWidgets('an empty account shows the empty state', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(loadKeys: () async => const <Map<String, dynamic>>[]),
    );

    expect(find.text(l10n.settingsApiKeysEmpty), findsOneWidget);
    expect(find.text(l10n.settingsApiKeysEmptySubtitle), findsOneWidget);
  });

  testWidgets('the loaded keys are listed with their dates', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key(), _key(id: '2', name: 'Bot')],
      ),
    );

    expect(find.text('CI'), findsOneWidget);
    expect(find.text('Bot'), findsOneWidget);
    expect(find.textContaining(l10n.settingsApiKeyCreatedAt), findsNWidgets(2));
  });

  testWidgets('a broken loader shows the load error', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(loadKeys: () async => throw StateError('offline')),
    );

    expect(find.text(l10n.settingsApiKeysLoadFailed), findsOneWidget);
  });

  testWidgets('the create action opens the dialog and creates the key', (
    tester,
  ) async {
    String? created;
    var loads = 0;
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async {
          loads++;
          return const <Map<String, dynamic>>[];
        },
        createKey: (name) async {
          created = name;
          return {'apiKey': 'secret-value'};
        },
      ),
    );

    await tester.tap(find.text(l10n.settingsApiKeysCreate));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsApiKeyCreateDialogTitle), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  Deploy  ');
    await tester.tap(find.text(l10n.settingsApiKeyCreateConfirm));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(created, 'Deploy');
    expect(loads, greaterThanOrEqualTo(2));
    expect(find.text('secret-value'), findsOneWidget);

    await tester.tap(find.text(l10n.settingsApiKeyDone));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('secret-value'), findsNothing);
  });

  testWidgets('an empty name is refused without creating anything', (
    tester,
  ) async {
    var created = false;
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => const <Map<String, dynamic>>[],
        createKey: (_) async {
          created = true;
          return null;
        },
      ),
    );

    await tester.tap(find.text(l10n.settingsApiKeysCreate));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsApiKeyCreateConfirm));
    await tester.pumpAndSettle();

    expect(created, isFalse);
    expect(find.text(l10n.settingsApiKeyNameRequired), findsOneWidget);
  });
}
