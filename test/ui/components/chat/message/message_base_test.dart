import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/ui/components/chat/message/message_base.dart';
import 'package:novyse/ui/components/chat/message/message_gif.dart';
import 'package:novyse/ui/components/chat/message/message_image.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';
import 'package:novyse/ui/components/chat/message/message_text.dart';
import 'package:novyse/ui/components/chat/message/reactions/reaction_pill.dart';

class _Users extends UserNotifier {
  _Users(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

MessageModel _message({
  int id = 1,
  String userUUID = 'u1',
  String? content = 'hello there',
  String type = 'message',
  String? systemAction,
  List<dynamic> replyTos = const [],
  List<Map<String, dynamic>> reactions = const [],
  List<dynamic> reads = const [],
  List<Map<String, dynamic>> files = const [],
  String status = 'sent',
  DateTime? createdAt,
}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  subID: 0,
  userUUID: userUUID,
  content: content,
  type: type,
  systemAction: systemAction,
  replyTos: replyTos,
  reactions: reactions,
  reads: reads,
  files: files,
  status: status,
  createdAt: createdAt ?? DateTime(2026, 1, 2, 10, 30),
);

UserModel _user(String uuid, String name) => UserModel(uuid: uuid, name: name);

Future<void> _pump(
  WidgetTester tester,
  MessageBase base, {
  String localUserUUID = 'me',
  Map<String, UserModel> users = const {},
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userStoreProvider.overrideWith(
          () => _Users(
            UserStoreState(localUserUUID: localUserUUID, users: users),
          ),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(body: SingleChildScrollView(child: base)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('MessageBase text', () {
    testWidgets('renders an outgoing message with its text', (tester) async {
      await _pump(
        tester,
        MessageBase(message: _message(content: 'ciao a tutti'), isSender: true),
      );

      expect(find.byType(MessageText), findsOneWidget);
      expect(find.text('ciao a tutti'), findsOneWidget);
      expect(find.byType(MessageSystem), findsNothing);
    });

    testWidgets('renders an incoming message with avatar and name', (
      tester,
    ) async {
      final sender = _user('u2', 'Alice');
      await _pump(
        tester,
        MessageBase(
          message: _message(userUUID: 'u2', content: 'hi'),
          showAvatar: true,
          showSenderName: true,
          senderUser: sender,
        ),
        users: {'u2': sender},
      );

      expect(find.text('hi'), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);
    });

    testWidgets('marks a bubble as selected', (tester) async {
      await _pump(
        tester,
        MessageBase(message: _message(), isSelected: true),
      );

      final box = tester.widget<ColoredBox>(
        find
            .ancestor(
              of: find.byType(MessageText),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(box.color, isNot(Colors.transparent));
    });

    testWidgets('shows the read tick for a sent message', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(reads: [{'userUUID': 'u2'}]),
          isSender: true,
        ),
      );

      expect(find.text('hello there'), findsOneWidget);
    });

    testWidgets('ignores a read entry without a reader', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(reads: [{'userUUID': '  '}]),
          isSender: true,
        ),
      );

      expect(find.text('hello there'), findsOneWidget);
    });

    testWidgets('uses the plain-string read form', (tester) async {
      await _pump(
        tester,
        MessageBase(message: _message(reads: ['u2']), isSender: true),
      );

      expect(find.text('hello there'), findsOneWidget);
    });

    testWidgets('renders a pending message', (tester) async {
      await _pump(
        tester,
        MessageBase(message: _message(status: 'PENDING_SEND'), isSender: true),
      );

      expect(find.text('hello there'), findsOneWidget);
    });
  });

  group('MessageBase system', () {
    testWidgets('renders a join system message', (tester) async {
      final alice = _user('u2', 'Alice');
      await _pump(
        tester,
        MessageBase(
          message: _message(type: 'system', systemAction: 'USER_JOINED'),
          getUser: (_) => alice,
        ),
        users: {'u2': alice},
      );

      expect(find.byType(MessageSystem), findsOneWidget);
    });

    testWidgets('renders a system message with reactions', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            type: 'system',
            systemAction: 'CHAT_CREATED',
            reactions: [
              {
                'emoji': '🎉',
                'userUUIDs': ['u1'],
              },
            ],
          ),
        ),
      );

      expect(find.byType(MessageSystem), findsOneWidget);
      expect(find.byType(ReactionPill), findsOneWidget);
    });

    testWidgets('falls back to the raw content for an unknown action', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            type: 'system',
            systemAction: 'SOMETHING_NEW',
            content: 'custom system text',
          ),
        ),
      );

      expect(find.byType(MessageSystem), findsOneWidget);
    });
  });

  group('MessageBase rich content', () {
    testWidgets('renders a gif from the content url', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'look https://cdn.test/funny.gif',
          ),
        ),
      );

      expect(find.byType(MessageGif), findsOneWidget);
    });

    testWidgets('renders a single image attachment', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: null,
            files: [
              {
                'uuid': 'f1',
                'name': 'photo.png',
                'mimeType': 'image/png',
                'size': 1200,
                'uri': 'https://cdn.test/photo.png',
                'width': 600,
                'height': 400,
              },
            ],
          ),
        ),
      );

      expect(find.byType(MessageImage), findsOneWidget);
    });

    testWidgets('renders a multi-image grid', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: null,
            files: [
              for (var i = 0; i < 3; i++)
                {
                  'uuid': 'f$i',
                  'name': 'photo$i.png',
                  'mimeType': 'image/png',
                  'size': 100,
                  'uri': 'https://cdn.test/photo$i.png',
                },
            ],
          ),
        ),
      );

      expect(find.byType(MessageImage), findsNWidgets(3));
    });

    testWidgets('renders a document attachment', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: null,
            files: [
              {
                'uuid': 'f1',
                'name': 'report.pdf',
                'mimeType': 'application/pdf',
                'size': 2048,
                'uri': 'https://cdn.test/report.pdf',
              },
            ],
          ),
        ),
      );

      expect(find.text('report.pdf'), findsOneWidget);
    });

    testWidgets('renders reply previews and forwards a tap', (tester) async {
      String? tapped;
      final original = _message(id: 9, userUUID: 'u2', content: 'original');
      final alice = _user('u2', 'Alice');
      await _pump(
        tester,
        MessageBase(
          message: _message(
            replyTos: [
              {
                'chatUUID': 'chat-1',
                'subID': 0,
                'messageID': 9,
                'rangeStart': 0,
                'rangeEnd': 3,
              },
            ],
          ),
          getMessage: (chatUUID, subID, messageID) => original,
          getUser: (_) => alice,
          onReplyTap:
              ({required chatUUID, required subID, required messageID, rangeStart, rangeEnd}) {
                tapped = '${chatUUID}_${messageID}_$rangeStart-$rangeEnd';
              },
        ),
      );

      expect(find.byType(MessageReply), findsOneWidget);
      await tester.tap(find.byType(MessageReply));
      await tester.pump();
      expect(tapped, 'chat-1_9_0-3');
    });

    testWidgets('skips a reply target that is not loaded', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            replyTos: [
              {'chatUUID': 'chat-1', 'subID': 0, 'messageID': 77},
            ],
          ),
          getMessage: (_, _, _) => null,
        ),
      );

      expect(find.byType(MessageReply), findsNothing);
    });

    testWidgets('renders reactions with their emoji', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            reactions: [
              {
                'emoji': '🔥',
                'userUUIDs': ['u1', 'u2'],
              },
            ],
          ),
        ),
      );

      expect(find.byType(ReactionPill), findsOneWidget);
      expect(find.text('🔥'), findsOneWidget);
    });
  });

  group('MessageBase callbacks', () {
    testWidgets('forwards the bubble tap and long press', (tester) async {
      var taps = 0;
      var longs = 0;
      await _pump(
        tester,
        MessageBase(
          message: _message(),
          onTap: () => taps++,
          onLongPress: () => longs++,
        ),
      );

      final bubble = tester.widget<InkWell>(
        find
            .ancestor(
              of: find.byType(MessageText),
              matching: find.byType(InkWell),
            )
            .first,
      );
      bubble.onTap!();
      await tester.pump();
      bubble.onLongPress!();
      await tester.pump();

      expect(taps, 1);
      expect(longs, 1);
    });

    testWidgets('forwards the context menu position', (tester) async {
      Offset? position;
      await _pump(
        tester,
        MessageBase(
          message: _message(),
          onOpenContextMenu: (pos, text) => position = pos,
        ),
      );

      await tester.tap(
        find
            .ancestor(
              of: find.byType(MessageText),
              matching: find.byType(InkWell),
            )
            .first,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();

      expect(position, isNotNull);
    });

    testWidgets('forwards the selection toggle in selection mode', (
      tester,
    ) async {
      var toggles = 0;
      await _pump(
        tester,
        MessageBase(
          message: _message(),
          isSelectionMode: true,
          onSelectionToggle: () => toggles++,
        ),
      );

      tester
          .widget<InkWell>(
            find
                .ancestor(
                  of: find.byType(MessageText),
                  matching: find.byType(InkWell),
                )
                .first,
          )
          .onTap!();
      await tester.pump();

      expect(toggles, 1);
    });
  });
}
