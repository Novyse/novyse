import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';
import 'package:novyse/ui/components/chat/message/message_placeholder_bar.dart';
import 'package:novyse/ui/components/chat/message/reactions/reaction_pill.dart';

UserModel user(String uuid, String name) => UserModel(uuid: uuid, name: name);

Widget host({
  required Widget child,
  String localUserUUID = '',
  Map<String, UserModel> users = const {},
}) {
  return ProviderScope(
    overrides: [
      userStoreProvider.overrideWith(
        () => _SeededUserNotifier(
          UserStoreState(users: users, localUserUUID: localUserUUID),
        ),
      ),
    ],
    child: MaterialApp(home: Scaffold(body: Center(child: child))),
  );
}

class _SeededUserNotifier extends UserNotifier {
  _SeededUserNotifier(this._seed);

  final UserStoreState _seed;

  @override
  UserStoreState build() => _seed;
}

void main() {
  group('ReactionPill', () {
    testWidgets('renders the emoji and the count', (tester) async {
      await tester.pumpWidget(
        host(
          child: ReactionPill(
            emoji: '👍',
            userUUIDs: const ['u1', 'u2', 'u3'],
            onTap: () {},
            getUser: (uuid) => user(uuid, uuid),
          ),
        ),
      );

      expect(find.text('👍'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      // At most two overlapping avatars.
      expect(find.byType(Avatar), findsNWidgets(2));
    });

    testWidgets('hides the avatars and the count without reactions', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          child: ReactionPill(
            emoji: '❤️',
            userUUIDs: const [],
            onTap: () {},
          ),
        ),
      );

      expect(find.text('❤️'), findsOneWidget);
      expect(find.byType(Avatar), findsNothing);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('forwards taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          child: ReactionPill(
            emoji: '👍',
            userUUIDs: const ['u1'],
            onTap: () => taps++,
            getUser: (uuid) => user(uuid, uuid),
          ),
        ),
      );

      await tester.tap(find.text('👍'));
      expect(taps, 1);
    });

    testWidgets('reads the local user from the store and highlights it', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          localUserUUID: 'me',
          users: {'me': user('me', 'Me'), 'u2': user('u2', 'Two')},
          child: ReactionPill(
            emoji: '👍',
            userUUIDs: const ['me', 'u2'],
            onTap: () {},
          ),
        ),
      );

      final context = tester.element(find.text('👍'));
      final scheme = Theme.of(context).colorScheme;
      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(InkWell),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration! as BoxDecoration;

      expect(decoration.color, scheme.primary.withValues(alpha: 0.18));
      expect(decoration.border, isNotNull);
    });

    testWidgets('falls back to the neutral surface when not reacted', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          localUserUUID: 'me',
          child: ReactionPill(
            emoji: '👍',
            userUUIDs: const ['u2'],
            onTap: () {},
            getUser: (uuid) => user(uuid, uuid),
          ),
        ),
      );

      final context = tester.element(find.text('👍'));
      final scheme = Theme.of(context).colorScheme;
      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(InkWell),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration! as BoxDecoration;

      expect(
        decoration.color,
        scheme.surfaceContainerHighest.withValues(alpha: 0.85),
      );
    });
  });

  group('MessagePlaceholderBar', () {
    testWidgets('renders the neutral skeleton line', (tester) async {
      await tester.pumpWidget(
        host(child: const MessagePlaceholderBar()),
      );

      final size = tester.getSize(find.byType(MessagePlaceholderBar));
      expect(size, const Size(34, 8));

      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(MessagePlaceholderBar),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration! as BoxDecoration;
      final context = tester.element(find.byType(MessagePlaceholderBar));
      expect(
        decoration.color,
        Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.16),
      );
    });
  });
}
