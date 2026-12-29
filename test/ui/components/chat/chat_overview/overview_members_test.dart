import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/chat_overview/overview_members.dart';

final en = AppLocalizationsEn();

ChatModel chat({
  List<Map<String, dynamic>> members = const [],
  List<Map<String, dynamic>> roles = const [],
}) => ChatModel(uuid: 'chat-1', name: 'Team', members: members, roles: roles);

Future<void> pumpMembers(
  WidgetTester tester, {
  required ChatModel chat,
  Map<String, UserModel> users = const {},
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: OverviewMembersList(chat: chat, users: users),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('an empty room shows the empty state', (tester) async {
    await pumpMembers(
      tester,
      chat: chat(),
      users: {'alice': const UserModel(uuid: 'alice', name: 'Alice')},
    );

    expect(find.text(en.overviewNoMembers), findsOneWidget);
    expect(find.byType(OverviewMemberRow), findsNothing);
  });

  testWidgets('a single member has no trailing divider', (tester) async {
    await pumpMembers(
      tester,
      chat: chat(
        members: [
          {'uuid': 'alice', 'joinedAt': '2026-01-02T10:00:00.000Z'},
        ],
      ),
      users: {
        'alice': const UserModel(
          uuid: 'alice',
          name: 'Alice',
          surname: 'Wong',
          status: 'ONLINE',
        ),
      },
    );

    expect(find.byType(OverviewMemberRow), findsOneWidget);
    expect(find.text('Alice Wong'), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('members are separated and their roles are shown', (
    tester,
  ) async {
    await pumpMembers(
      tester,
      chat: chat(
        members: [
          {
            'uuid': 'alice',
            'roleIDs': [1],
          },
          {'userUUID': 'bob', 'status': 'ONLINE'},
        ],
        roles: [
          {'id': 1, 'name': 'Admin'},
        ],
      ),
      users: {
        'alice': const UserModel(uuid: 'alice', name: 'Alice'),
        'bob': const UserModel(uuid: 'bob', name: 'Bob'),
      },
    );

    expect(find.byType(OverviewMemberRow), findsNWidgets(2));
    expect(find.byType(Divider), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets('a member without a cached user falls back to the room data', (
    tester,
  ) async {
    await pumpMembers(
      tester,
      chat: chat(
        members: [
          {'uuid': 'ghost', 'name': 'Ghost User'},
          {'uuid': 'nameless'},
        ],
      ),
    );

    expect(find.text('Ghost User'), findsOneWidget);
    expect(find.text(en.chatUnknown), findsOneWidget);
  });

  testWidgets('tapping a member opens the profile dialog', (tester) async {
    await pumpMembers(
      tester,
      chat: chat(
        members: [
          {
            'uuid': 'alice',
            'handle': 'alice',
            'biography': 'Ada fan',
            'joinedAt': '2026-01-02T10:00:00.000Z',
          },
        ],
      ),
      users: {
        'alice': const UserModel(uuid: 'alice', name: 'Alice', handle: 'alice'),
      },
    );

    await tester.tap(find.byType(OverviewMemberRow));
    await tester.pumpAndSettle();

    expect(find.text('@alice'), findsOneWidget);
    expect(find.text(en.cancel), findsOneWidget);
  });
}
