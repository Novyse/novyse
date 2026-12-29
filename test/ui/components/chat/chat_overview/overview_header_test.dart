import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/chat_list_item.dart';
import 'package:novyse/ui/components/chat/chat_overview/overview_header.dart';

final l10n = lookupAppL10n(const Locale('en'));

ChatModel _chat({String type = 'DM', List<Map<String, dynamic>>? members}) =>
    ChatModel(
      uuid: 'chat-1',
      name: 'Chat',
      type: type,
      members:
          members ??
          [
            {'uuid': 'me'},
            {'uuid': 'other'},
          ],
    );

ResolvedChatMetadata _metadata({
  String name = 'Ada',
  bool isOnline = false,
  bool isSavedMessages = false,
  String? otherUserUUID = 'other',
}) => ResolvedChatMetadata(
  name: name,
  isOnline: isOnline,
  isSavedMessages: isSavedMessages,
  otherUserUUID: otherUserUUID,
  avatarSeed: otherUserUUID ?? 'seed',
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('OverviewHeaderBlock', () {
    testWidgets('an online DM shows its name and Online', (tester) async {
      await _pump(
        tester,
        OverviewHeaderBlock(
          chat: _chat(),
          metadata: _metadata(isOnline: true),
          isDM: true,
          localUserUUID: 'me',
          users: const {},
        ),
      );

      expect(find.text('Ada'), findsOneWidget);
      expect(find.text(l10n.online), findsOneWidget);
    });

    testWidgets('an offline DM shows Offline', (tester) async {
      await _pump(
        tester,
        OverviewHeaderBlock(
          chat: _chat(),
          metadata: _metadata(),
          isDM: true,
          localUserUUID: 'me',
          users: const {},
        ),
      );

      expect(find.text(l10n.offline), findsOneWidget);
    });

    testWidgets('saved messages have no subtitle', (tester) async {
      await _pump(
        tester,
        OverviewHeaderBlock(
          chat: _chat(),
          metadata: _metadata(name: 'Saved', isSavedMessages: true),
          isDM: true,
          localUserUUID: 'me',
          users: const {},
        ),
      );

      expect(find.text('Saved'), findsOneWidget);
      expect(find.text(l10n.online), findsNothing);
      expect(find.text(l10n.offline), findsNothing);
    });

    testWidgets('a group shows its member count', (tester) async {
      await _pump(
        tester,
        OverviewHeaderBlock(
          chat: _chat(
            type: 'GROUP',
            members: [
              {'uuid': 'me'},
              {'uuid': 'other'},
              {'uuid': 'third'},
            ],
          ),
          metadata: _metadata(name: 'Team'),
          isDM: false,
          localUserUUID: 'me',
          users: const {},
        ),
      );

      expect(find.text('Team'), findsOneWidget);
      expect(find.text(l10n.membersCount(3)), findsOneWidget);
    });
  });

  group('OverviewDmInfoCard', () {
    testWidgets('shows the handle and the biography', (tester) async {
      await _pump(
        tester,
        OverviewDmInfoCard(
          chat: _chat(),
          metadata: _metadata(),
          localUserUUID: 'me',
          users: const {
            'other': UserModel(
              uuid: 'other',
              name: 'Ada',
              handle: 'ada',
              biography: 'Mathematician',
            ),
          },
        ),
      );

      expect(find.text('@ada'), findsOneWidget);
      expect(find.text('Mathematician'), findsOneWidget);
    });

    testWidgets('missing details use the placeholders', (tester) async {
      await _pump(
        tester,
        OverviewDmInfoCard(
          chat: _chat(),
          metadata: _metadata(),
          localUserUUID: 'me',
          users: const {'other': UserModel(uuid: 'other', name: 'Ada')},
        ),
      );

      expect(find.text(l10n.overviewNotSpecified), findsOneWidget);
      expect(find.text(l10n.overviewNoDescription), findsOneWidget);
    });

    testWidgets('falls back to the members when no UUID resolved', (
      tester,
    ) async {
      await _pump(
        tester,
        OverviewDmInfoCard(
          chat: _chat(),
          metadata: _metadata(otherUserUUID: null),
          localUserUUID: 'me',
          users: const {
            'other': UserModel(uuid: 'other', name: 'Ada', handle: 'ada'),
          },
        ),
      );

      expect(find.text('@ada'), findsOneWidget);
    });

    testWidgets('saved messages without a user render nothing', (tester) async {
      await _pump(
        tester,
        OverviewDmInfoCard(
          chat: _chat(
            members: [
              {'uuid': 'me'},
            ],
          ),
          metadata: _metadata(isSavedMessages: true, otherUserUUID: null),
          localUserUUID: 'me',
          users: const {},
        ),
      );

      expect(find.text(l10n.overviewUsername), findsNothing);
    });
  });
}
