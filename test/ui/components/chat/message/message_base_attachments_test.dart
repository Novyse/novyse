import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/message_audio.dart';
import 'package:novyse/ui/components/chat/message/message_base.dart';
import 'package:novyse/ui/components/chat/message/message_file.dart';
import 'package:novyse/ui/components/chat/message/message_gif.dart';
import 'package:novyse/ui/components/chat/message/message_image.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';
import 'package:novyse/ui/components/chat/message/message_timestamp.dart';
import 'package:novyse/ui/components/chat/message/message_video.dart';
import 'package:novyse/ui/components/chat/message/message_voice.dart';
import 'package:novyse/ui/components/chat/message/reactions/reaction_pill.dart';

class _StubSettingsController extends SettingsController {
  _StubSettingsController(this.preset);

  final Map<String, Object?> preset;

  @override
  Map<String, Object?> build() => Map<String, Object?>.of(preset);
}

class _FakeUserNotifier extends UserNotifier {
  _FakeUserNotifier(this.myUUID);

  final String myUUID;

  @override
  UserStoreState build() => UserStoreState(localUserUUID: myUUID);
}

Map<String, dynamic> _file(
  String name,
  String mime, {
  String? type,
  List<double>? waveform,
}) => {
  'uuid': 'id-$name',
  'name': name,
  'mimeType': mime,
  'size': 10,
  'type': ?type,
  'waveform': ?waveform,
};

MessageModel _message({
  String? content,
  List<Map<String, dynamic>> files = const [],
  List<dynamic> replyTos = const [],
  List<Map<String, dynamic>> reactions = const [],
  List<dynamic> reads = const [],
  String userUUID = 'u',
}) => MessageModel(
  id: 1,
  chatUUID: 'chat-1',
  userUUID: userUUID,
  createdAt: DateTime(2024),
  content: content,
  files: files,
  replyTos: replyTos,
  reactions: reactions,
  reads: reads,
);

Widget _host(MessageBase message, {Map<String, Object?> settings = const {}}) {
  return ProviderScope(
    overrides: [
      settingsControllerProvider.overrideWith(
        () => _StubSettingsController(settings),
      ),
      userStoreProvider.overrideWith(() => _FakeUserNotifier('me')),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: SingleChildScrollView(child: Center(child: message)),
      ),
    ),
  );
}

Future<void> _pump(WidgetTester tester, MessageBase message) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(message));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  group('MessageBase attachments', () {
    testWidgets('renders a single image as a full-width tile', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(files: [_file('photo.png', 'image/png')]),
        ),
      );

      expect(find.byType(MessageImage), findsOneWidget);
      expect(
        tester.widget<MessageImage>(find.byType(MessageImage)).isSingle,
        isTrue,
      );
    });

    testWidgets('renders two images in a grid', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            files: [_file('a.png', 'image/png'), _file('b.png', 'image/png')],
          ),
        ),
      );

      expect(find.byType(MessageImage), findsNWidgets(2));
      for (final image in tester.widgetList<MessageImage>(
        find.byType(MessageImage),
      )) {
        expect(image.isSingle, isFalse);
      }
    });

    testWidgets('keeps every image in a four-image grid', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            files: [
              _file('a.png', 'image/png'),
              _file('b.png', 'image/png'),
              _file('c.png', 'image/png'),
              _file('d.png', 'image/png'),
            ],
          ),
        ),
      );

      expect(find.byType(MessageImage), findsNWidgets(4));
    });

    testWidgets('renders a single standalone video', (tester) async {
      await _pump(
        tester,
        MessageBase(message: _message(files: [_file('clip.mp4', 'video/mp4')])),
      );

      expect(find.byType(MessageVideo), findsOneWidget);
      expect(
        tester.widget<MessageVideo>(find.byType(MessageVideo)).isSingle,
        isTrue,
      );
    });

    testWidgets('groups one image and one video in the grid once', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            files: [
              _file('a.png', 'image/png'),
              _file('clip.mp4', 'video/mp4'),
            ],
          ),
        ),
      );

      expect(find.byType(MessageImage), findsOneWidget);
      expect(find.byType(MessageVideo), findsOneWidget);
    });

    testWidgets('does not duplicate the video with two images', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            files: [
              _file('a.png', 'image/png'),
              _file('b.png', 'image/png'),
              _file('clip.mp4', 'video/mp4'),
            ],
          ),
        ),
      );

      expect(find.byType(MessageImage), findsNWidgets(2));
      expect(find.byType(MessageVideo), findsOneWidget);
    });

    testWidgets('renders three images and three videos without dropping any', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            files: [
              _file('a.png', 'image/png'),
              _file('b.png', 'image/png'),
              _file('c.png', 'image/png'),
              _file('1.mp4', 'video/mp4'),
              _file('2.mp4', 'video/mp4'),
              _file('3.mp4', 'video/mp4'),
            ],
          ),
        ),
      );

      expect(find.byType(MessageImage), findsNWidgets(3));
      expect(find.byType(MessageVideo), findsNWidgets(3));
    });

    testWidgets('renders audio attachments as audio bars', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(files: [_file('song.mp3', 'audio/mpeg')]),
        ),
      );

      expect(find.byType(MessageAudio), findsOneWidget);
      expect(find.byType(MessageVoice), findsNothing);
    });

    testWidgets('renders explicit VOICE attachments with waveform', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            files: [
              _file(
                'note.m4a',
                'audio/aac',
                type: 'VOICE',
                waveform: [0.1, 0.8, 0.4],
              ),
            ],
          ),
        ),
      );

      expect(find.byType(MessageVoice), findsOneWidget);
      expect(find.byType(MessageAudio), findsNothing);
    });

    testWidgets('renders documents as file rows', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(files: [_file('report.pdf', 'application/pdf')]),
        ),
      );

      expect(find.byType(MessageFileAttachment), findsOneWidget);
    });

    testWidgets('renders a message without attachments cleanly', (
      tester,
    ) async {
      await _pump(tester, MessageBase(message: _message(content: 'plain')));

      expect(find.text('plain'), findsOneWidget);
      expect(find.byType(MessageImage), findsNothing);
      expect(find.byType(MessageVideo), findsNothing);
      expect(find.byType(MessageAudio), findsNothing);
      expect(find.byType(MessageVoice), findsNothing);
      expect(find.byType(MessageFileAttachment), findsNothing);
    });

    testWidgets('a malformed attachment does not break the bubble', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'still here',
            files: [
              {'uuid': 'x1'},
            ],
          ),
        ),
      );

      expect(find.text('still here'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('MessageBase reactions', () {
    testWidgets('renders one pill per reaction', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'hi',
            reactions: [
              {
                'emoji': '👍',
                'userUUIDs': ['me'],
              },
              {
                'emoji': '🔥',
                'userUUIDs': ['u1', 'u2'],
              },
            ],
          ),
        ),
      );

      expect(find.byType(ReactionPill), findsNWidgets(2));
    });

    testWidgets('shows no pills without reactions', (tester) async {
      await _pump(tester, MessageBase(message: _message(content: 'hi')));

      expect(find.byType(ReactionPill), findsNothing);
    });

    testWidgets('tapping a reaction pill toggles it without throwing', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'hi',
            reactions: [
              {
                'emoji': '👍',
                'userUUIDs': ['me'],
              },
            ],
          ),
        ),
      );

      await tester.tap(find.byType(ReactionPill));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('MessageBase content paths', () {
    testWidgets('renders GIF urls as gif attachments', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'look https://media.giphy.com/media/abc/giphy.gif',
          ),
        ),
      );

      expect(find.byType(MessageGif), findsOneWidget);
    });

    testWidgets('resolves a joined user name for system messages', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          message: MessageModel(
            id: 9,
            chatUUID: 'chat-1',
            userUUID: 'u',
            createdAt: DateTime(2024),
            type: 'system',
            systemAction: 'USER_JOINED',
            content: 'u2',
          ),
          getUser: (uuid) => UserModel(uuid: uuid, name: 'Ada'),
        ),
      );

      expect(find.textContaining('Ada'), findsOneWidget);
      expect(find.textContaining('joined'), findsOneWidget);
    });

    testWidgets('wires taps, long presses and the context menu', (
      tester,
    ) async {
      var tapped = 0;
      var longPressed = 0;
      Offset? menuPosition;

      await _pump(
        tester,
        MessageBase(
          message: _message(content: 'tap me'),
          onTap: () => tapped++,
          onLongPress: () => longPressed++,
          onOpenContextMenu: (position, selectedText) {
            menuPosition = position;
          },
        ),
      );

      final ink = tester.widget<InkWell>(
        find
            .descendant(
              of: find.byType(MessageBase),
              matching: find.byType(InkWell),
            )
            .first,
      );

      ink.onTapDown!(TapDownDetails(globalPosition: const Offset(10, 12)));
      ink.onTap!();
      await tester.pump();
      expect(tapped, 1);

      ink.onTapDown!(TapDownDetails(globalPosition: const Offset(14, 18)));
      ink.onLongPress!();
      await tester.pump();
      expect(longPressed, 1);

      ink.onSecondaryTapDown!(
        TapDownDetails(globalPosition: const Offset(21, 22)),
      );
      ink.onSecondaryTap!();
      await tester.pump();
      expect(menuPosition, const Offset(21, 22));
    });
  });

  group('MessageBase replies', () {
    final replyMessage = _message(content: 'hello world', userUUID: 'u2');

    testWidgets('renders a resolved reply with sender and quote', (
      tester,
    ) async {
      String? tapped;
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'answer',
            replyTos: [
              {
                'chatUUID': 'chat-1',
                'subID': 0,
                'messageID': 2,
                'rangeStart': 0,
                'rangeEnd': 5,
              },
            ],
          ),
          getMessage: (chatUUID, subID, messageID) => replyMessage,
          getUser: (uuid) => UserModel(uuid: uuid, name: 'Ada'),
          onReplyTap:
              ({
                required chatUUID,
                required subID,
                required messageID,
                rangeStart,
                rangeEnd,
              }) {
                tapped = '$chatUUID/$subID/$messageID/$rangeStart/$rangeEnd';
              },
        ),
      );

      expect(find.byType(MessageReply), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);

      await tester.tap(find.byType(MessageReply));
      await tester.pump();
      expect(tapped, 'chat-1/0/2/0/5');
    });

    testWidgets('skips an unresolved reply', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'answer',
            replyTos: [
              {'chatUUID': 'chat-1', 'subID': 0, 'messageID': 99},
            ],
          ),
          getMessage: (chatUUID, subID, messageID) => null,
        ),
      );

      expect(find.byType(MessageReply), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('resolves a reply outside the window with lookupMessage', (
      tester,
    ) async {
      String? tapped;
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'answer',
            replyTos: [
              {
                'chatUUID': 'chat-1',
                'subID': 0,
                'messageID': 2,
                'rangeStart': 0,
                'rangeEnd': 5,
              },
            ],
          ),
          getMessage: (chatUUID, subID, messageID) => null,
          lookupMessage: (chatUUID, subID, messageID) async =>
              messageID == 2 ? replyMessage : null,
          getUser: (uuid) => UserModel(uuid: uuid, name: 'Ada'),
          onReplyTap:
              ({
                required chatUUID,
                required subID,
                required messageID,
                rangeStart,
                rangeEnd,
              }) {
                tapped = '$chatUUID/$subID/$messageID/$rangeStart/$rangeEnd';
              },
        ),
      );
      await tester.pump();

      expect(find.byType(MessageReply), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);

      await tester.tap(find.byType(MessageReply));
      await tester.pump();
      expect(tapped, 'chat-1/0/2/0/5');
    });

    testWidgets('skips reply previews without a resolver', (tester) async {
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'answer',
            replyTos: [
              {'chatUUID': 'chat-1', 'subID': 0, 'messageID': 2},
            ],
          ),
        ),
      );

      expect(find.byType(MessageReply), findsNothing);
    });

    testWidgets('parses string reply coordinates and resolves them', (
      tester,
    ) async {
      String? tapped;
      await _pump(
        tester,
        MessageBase(
          message: _message(
            content: 'answer',
            replyTos: [
              {
                'chatUUID': 'chat-1',
                'subID': '0',
                'messageID': '2',
                'rangeStart': 0,
                'rangeEnd': 5,
              },
            ],
          ),
          getMessage: (chatUUID, subID, messageID) => replyMessage,
          onReplyTap:
              ({
                required chatUUID,
                required subID,
                required messageID,
                rangeStart,
                rangeEnd,
              }) {
                tapped = '$chatUUID/$subID/$messageID/$rangeStart/$rangeEnd';
              },
        ),
      );

      expect(find.byType(MessageReply), findsOneWidget);
      await tester.tap(find.byType(MessageReply));
      await tester.pump();
      expect(tapped, 'chat-1/0/2/0/5');
    });
  });

  group('MessageBase read receipts', () {
    testWidgets('marks a sender message as read from map receipts', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          isSender: true,
          message: _message(
            content: 'sent',
            userUUID: 'me',
            reads: [
              {'userUUID': 'u2'},
            ],
          ),
        ),
      );

      expect(
        tester
            .widget<MessageTimestamp>(find.byType(MessageTimestamp))
            .hasBeenRead,
        isTrue,
      );
    });

    testWidgets('marks a sender message as read from string receipts', (
      tester,
    ) async {
      await _pump(
        tester,
        MessageBase(
          isSender: true,
          message: _message(content: 'sent', userUUID: 'me', reads: ['u2']),
        ),
      );

      expect(
        tester
            .widget<MessageTimestamp>(find.byType(MessageTimestamp))
            .hasBeenRead,
        isTrue,
      );
    });
  });
}
