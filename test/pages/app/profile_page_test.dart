import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/pages/app/profile_page.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';
import 'package:novyse/ui/components/badge/badges.dart';
import 'package:novyse/ui/components/badge/user_badge.dart';
import 'package:novyse/ui/components/huge_icon.dart';

void main() {
  testWidgets('ProfilePage renders user details and opens QR modal', (
    tester,
  ) async {
    const mockUser = UserModel(
      uuid: 'user-123',
      name: 'Mario',
      surname: 'Rossi',
      handle: 'mariorossi',
      email: 'mario@example.com',
      biography: 'Software developer',
      region: 'Lombardia',
      country: 'Italy',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [localUserProvider.overrideWithValue(mockUser)],
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: [Locale('en')],
          home: ProfilePage(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify user information actually rendered by the page
    // (name, handle, biography card and country row; email and region
    // are intentionally not shown by the current design).
    expect(find.text('Mario Rossi'), findsOneWidget);
    expect(find.text('@mariorossi'), findsOneWidget);
    expect(find.text('Software developer'), findsOneWidget);
    expect(find.text('Italy'), findsOneWidget);
    expect(find.text('mario@example.com'), findsNothing);
    expect(find.text('Edit profile'), findsOneWidget);

    // Tap the QR button and verify the profile QR modal opens.
    final qrButton = find.byWidgetPredicate(
      (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedQrCode,
    );
    expect(qrButton, findsOneWidget);
    await tester.tap(qrButton);
    await tester.pumpAndSettle();
    expect(find.text('@MARIOROSSI'), findsOneWidget);
  });

  testWidgets('ProfilePage shows the badges and a stable avatar color', (
    tester,
  ) async {
    const mockUser = UserModel(
      uuid: 'user-123',
      name: 'Mario',
      birthday: '2000-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localUserProvider.overrideWithValue(mockUser),
          userBadgesProvider.overrideWith(
            (ref, uuid) async => const [
              UserBadge(
                id: 'founder',
                name: 'Founder',
                color: BadgeColor(type: BadgeColorType.solid, value: '#10B981'),
              ),
            ],
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: [Locale('en')],
          home: ProfilePage(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Founder'), findsOneWidget);
    expect(find.text('01/01/2000'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Founder')).dy,
      lessThan(tester.getTopLeft(find.text('01/01/2000')).dy),
    );
    expect(tester.widget<Avatar>(find.byType(Avatar)).seedKey, 'user-123');
  });
}
