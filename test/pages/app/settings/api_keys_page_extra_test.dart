import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/pages/app/settings/api_keys_page.dart';
import 'package:novyse/ui/components/huge_icon.dart';

final l10n = lookupAppL10n(const Locale('en'));

Map<String, dynamic> _key({
  String id = '1',
  String name = 'CI',
  bool active = true,
  bool withDates = true,
}) => {
  'id': id,
  'name': name,
  'active': active,
  if (withDates) 'createdAt': '2026-01-02T10:00:00.000Z',
  if (withDates) 'lastUsedAt': '2026-01-03T10:00:00.000Z',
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

Finder _statusCloseIcon() => find.byWidgetPredicate(
  (widget) =>
      widget is AppHugeIcon &&
      widget.icon == HugeIcons.strokeRoundedCancel01,
);

Future<void> _openCreateDialog(WidgetTester tester) async {
  await tester.tap(find.text(l10n.settingsApiKeysCreate));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a nested apiKey secret is extracted and shown', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => const <Map<String, dynamic>>[],
        createKey: (name) async => {
          'apiKey': {'token': 'nested-secret'},
        },
      ),
    );

    await _openCreateDialog(tester);
    await tester.enterText(find.byType(TextField), 'Deploy');
    await tester.tap(find.text(l10n.settingsApiKeyCreateConfirm));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('nested-secret'), findsOneWidget);

    await tester.tap(find.text(l10n.settingsApiKeyDone));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('nested-secret'), findsNothing);
  });

  testWidgets('a created key without a secret skips the secret dialog', (
    tester,
  ) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => const <Map<String, dynamic>>[],
        createKey: (_) async => null,
      ),
    );

    await _openCreateDialog(tester);
    await tester.enterText(find.byType(TextField), 'No secret');
    await tester.tap(find.text(l10n.settingsApiKeyCreateConfirm));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsApiKeysCreated), findsOneWidget);
    expect(find.text(l10n.settingsApiKeyCreatedTitle), findsNothing);

    await tester.tap(_statusCloseIcon());
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsApiKeysCreated), findsNothing);
  });

  testWidgets('a failing create shows the error and the close clears it', (
    tester,
  ) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => const <Map<String, dynamic>>[],
        createKey: (_) async => throw StateError('offline'),
      ),
    );

    await _openCreateDialog(tester);
    await tester.enterText(find.byType(TextField), 'Broken');
    await tester.tap(find.text(l10n.settingsApiKeyCreateConfirm));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsApiKeyCreateFailed), findsOneWidget);

    await tester.tap(_statusCloseIcon());
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsApiKeyCreateFailed), findsNothing);
  });

  testWidgets('the keyboard action submits the create dialog', (
    tester,
  ) async {
    String? created;
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => const <Map<String, dynamic>>[],
        createKey: (name) async {
          created = name;
          return null;
        },
      ),
    );

    await _openCreateDialog(tester);
    await tester.enterText(find.byType(TextField), 'Enter key');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(created, 'Enter key');
  });

  testWidgets('keys without dates use the unknown date label', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key(withDates: false)],
      ),
    );

    expect(find.textContaining(l10n.settingsApiKeyUnknownDate), findsOneWidget);
  });

  testWidgets('toggling a key reports a refused update', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key()],
        updateKeyActive: (id, active) async => false,
      ),
    );

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsApiKeyActivateFailed), findsOneWidget);
  });

  testWidgets('toggling a key sends the inverted active state', (
    tester,
  ) async {
    int? updatedId;
    bool? updatedActive;
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key()],
        updateKeyActive: (id, active) async {
          updatedId = id;
          updatedActive = active;
          return true;
        },
      ),
    );

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(updatedId, 1);
    expect(updatedActive, isFalse);
    expect(find.text(l10n.settingsApiKeyActivateFailed), findsNothing);
  });

  testWidgets('toggling a key reports a thrown update', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key()],
        updateKeyActive: (id, active) async => throw StateError('boom'),
      ),
    );

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsApiKeyActivateFailed), findsOneWidget);
  });

  testWidgets('revoking a key asks first and reports a refusal', (
    tester,
  ) async {
    int? revokedId;
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key()],
        revokeKey: (id) async {
          revokedId = id;
          return false;
        },
      ),
    );

    await tester.tap(find.byTooltip(l10n.settingsApiKeyRevoke));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsApiKeyRevokeTitle), findsOneWidget);

    await tester.tap(find.text(l10n.settingsApiKeyRevokeConfirm));
    await tester.pumpAndSettle();

    expect(revokedId, 1);
    expect(find.text(l10n.settingsApiKeyRevokeFailed), findsOneWidget);
  });

  testWidgets('revoking a key reports success', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key()],
        revokeKey: (id) async => true,
      ),
    );

    await tester.tap(find.byTooltip(l10n.settingsApiKeyRevoke));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsApiKeyRevokeConfirm));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsApiKeyRevoked), findsOneWidget);
  });

  testWidgets('revoking a key reports a thrown error', (tester) async {
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key()],
        revokeKey: (id) async => throw StateError('boom'),
      ),
    );

    await tester.tap(find.byTooltip(l10n.settingsApiKeyRevoke));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsApiKeyRevokeConfirm));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsApiKeyRevokeFailed), findsOneWidget);
  });

  testWidgets('cancelling the revoke confirmation does not call the revoker', (
    tester,
  ) async {
    var called = false;
    await _pump(
      tester,
      ApiKeysPage(
        loadKeys: () async => [_key()],
        revokeKey: (id) async {
          called = true;
          return true;
        },
      ),
    );

    await tester.tap(find.byTooltip(l10n.settingsApiKeyRevoke));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();

    expect(called, isFalse);
  });
}
