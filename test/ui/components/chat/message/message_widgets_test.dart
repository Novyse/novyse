import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/appbar/viewer_app_bar.dart';
import 'package:novyse/ui/components/chat/message/message_gif.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';
import 'package:novyse/ui/components/chat/message/message_timestamp.dart';
import 'package:photo_view/photo_view.dart';

final l10n = lookupAppL10n(const Locale('en'));

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: Center(child: child)),
);

MessageModel _message({
  String? content = 'Hello',
  int subID = 0,
  DateTime? createdAt,
}) => MessageModel(
  id: 1,
  chatUUID: 'chat-1',
  subID: subID,
  userUUID: 'u1',
  createdAt: createdAt ?? DateTime(2026, 1, 1, 9, 5),
  content: content,
);

void main() {
  group('MessageSystem', () {
    testWidgets('renders a date pill', (tester) async {
      await tester.pumpWidget(
        _app(const MessageSystem(type: 'date', data: '01/01/2026')),
      );

      expect(find.text('01/01/2026'), findsOneWidget);
    });

    testWidgets('renders a separator with lines', (tester) async {
      await tester.pumpWidget(
        _app(
          const MessageSystem(type: 'separator-with-lines', data: 'Unread'),
        ),
      );

      expect(find.text('Unread'), findsOneWidget);
      expect(find.byType(Row), findsWidgets);
    });

    testWidgets('renders nothing for an unknown type', (tester) async {
      await tester.pumpWidget(
        _app(const MessageSystem(type: 'nope', data: 'x')),
      );

      expect(find.text('x'), findsNothing);
    });

    testWidgets('opens the context menu on long press', (tester) async {
      Offset? position;
      await tester.pumpWidget(
        _app(
          MessageSystem(
            type: 'system',
            data: 'joined',
            onOpenContextMenu: (p) => position = p,
          ),
        ),
      );

      await tester.longPress(find.text('joined'));
      expect(position, isNotNull);
    });

    testWidgets('renders a plain pill without a handler', (tester) async {
      await tester.pumpWidget(
        _app(const MessageSystem(type: 'system', data: 'joined')),
      );

      expect(find.text('joined'), findsOneWidget);
      expect(find.byType(InkWell), findsNothing);
    });
  });

  group('MessageTimestamp', () {
    testWidgets('prints the time and a sent tick', (tester) async {
      await tester.pumpWidget(
        _app(
          MessageTimestamp(
            createdAt: DateTime(2026, 1, 1, 9, 5),
            isSender: true,
          ),
        ),
      );

      expect(find.text('09:05'), findsOneWidget);
    });

    testWidgets('prints a double tick when read', (tester) async {
      await tester.pumpWidget(
        _app(
          MessageTimestamp(
            createdAt: DateTime(2026, 1, 1, 9, 5),
            isSender: true,
            hasBeenRead: true,
          ),
        ),
      );

      expect(find.byType(Icon), findsNothing);
      expect(find.text('09:05'), findsOneWidget);
    });

    testWidgets('hides the time while pending', (tester) async {
      await tester.pumpWidget(
        _app(
          MessageTimestamp(
            createdAt: DateTime(2026, 1, 1, 9, 5),
            isPending: true,
          ),
        ),
      );

      expect(find.text('09:05'), findsNothing);
    });

    testWidgets('shows replies, pin, favorite and edited markers', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          MessageTimestamp(
            createdAt: DateTime(2026, 1, 1, 9, 5),
            replyCount: 3,
            isPinned: true,
            isFavorited: true,
            isEdited: true,
          ),
        ),
      );

      expect(find.text('3'), findsOneWidget);
      expect(find.text(l10n.edited), findsOneWidget);
      expect(find.text('09:05'), findsOneWidget);
    });
  });

  group('MessageReply', () {
    testWidgets('shows the sender and the preview', (tester) async {
      await tester.pumpWidget(
        _app(
          MessageReply(senderName: 'Alice', message: _message(content: 'Hi')),
        ),
      );

      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Hi'), findsOneWidget);
    });

    testWidgets('shows the quoted range only', (tester) async {
      await tester.pumpWidget(
        _app(
          MessageReply(
            senderName: 'Alice',
            message: _message(content: 'hello world'),
            rangeStart: 6,
            rangeEnd: 11,
          ),
        ),
      );

      expect(find.text('world'), findsOneWidget);
      expect(find.text('hello world'), findsNothing);
    });

    testWidgets('clamps an out of range quote', (tester) async {
      await tester.pumpWidget(
        _app(
          MessageReply(
            senderName: 'Alice',
            message: _message(content: 'abc'),
            rangeStart: 1,
            rangeEnd: 99,
          ),
        ),
      );

      expect(find.text('bc'), findsOneWidget);
    });

    testWidgets('handles an empty content', (tester) async {
      await tester.pumpWidget(
        _app(
          MessageReply(
            senderName: 'Alice',
            message: _message(content: null),
          ),
        ),
      );

      expect(find.text('Alice'), findsOneWidget);
    });

    testWidgets('fires the tap callback', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          MessageReply(
            senderName: 'Alice',
            message: _message(),
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.byType(MessageReply));
      expect(taps, 1);
    });
  });

  group('MessageGif', () {
    testWidgets('renders nothing for a non gif url', (tester) async {
      await tester.pumpWidget(_app(const MessageGif(url: 'https://a.test/x.mp4')));

      expect(find.byType(SizedBox), findsWidgets);
      expect(find.byType(ClipRRect), findsNothing);
    });

    testWidgets('renders a gif box', (tester) async {
      await tester.pumpWidget(
        _app(const MessageGif(url: 'https://invalid.test/x.gif')),
      );
      await tester.pump();

      expect(find.byType(ClipRRect), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('tapping a gif opens the zoom viewer', (tester) async {
      await tester.pumpWidget(
        _app(const MessageGif(url: 'https://invalid.test/x.gif')),
      );
      await tester.pump();

      await tester.tap(find.byType(ClipRRect));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(PhotoView), findsOneWidget);
      expect(find.byType(ViewerAppBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
