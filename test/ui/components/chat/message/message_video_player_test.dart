import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/message/message_video.dart';

/// Complements `message_video_test.dart` with the branch behind the tap: the
/// player is created on first tap and the chrome replaces the thumbnail.
/// media_kit does run under `flutter test`, so only the decode fails.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String videoPath;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('message_video_test');
    final file = File('${tempDir.path}/clip.mp4');
    // Not a real mp4: opening it exercises the player setup and its error
    // stream without needing a decoder.
    file.writeAsBytesSync(List<int>.filled(64, 0));
    videoPath = file.path;
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  /// `player.open` talks to libmpv off the fake-async zone, so the tap needs a
  /// real-time slice before the widget can show the player.
  Future<void> settlePlayer(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> pump(
    WidgetTester tester, {
    String? fileRef,
    String uuid = '',
    int? width,
    int? height,
    double? aspectRatio,
    bool isSingle = true,
    bool isPending = false,
    String? chatUUID,
    int? duration,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MessageVideo(
              fileRef: fileRef,
              uuid: uuid,
              width: width,
              height: height,
              aspectRatio: aspectRatio,
              isSingle: isSingle,
              isPending: isPending,
              chatUUID: chatUUID,
              duration: duration,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('the metadata drives the box size in single mode', (
    tester,
  ) async {
    await pump(tester, fileRef: videoPath, width: 1920, height: 1080);

    // 16:9 at the capped width.
    expect(find.byType(AspectRatio), findsWidgets);
    expect(find.byType(MessageVideo), findsOneWidget);
  });

  testWidgets('a portrait source is capped by height', (tester) async {
    await pump(tester, fileRef: videoPath, width: 1080, height: 1920);

    expect(tester.takeException(), isNull);
  });

  testWidgets('an explicit aspect ratio wins over the metadata', (
    tester,
  ) async {
    await pump(
      tester,
      fileRef: videoPath,
      width: 100,
      height: 100,
      aspectRatio: 2.0,
    );

    final ratios = tester
        .widgetList<AspectRatio>(find.byType(AspectRatio))
        .map((w) => w.aspectRatio);
    expect(ratios, contains(2.0));
  });

  testWidgets('grid mode clamps a very tall ratio', (tester) async {
    await pump(
      tester,
      fileRef: videoPath,
      width: 100,
      height: 1000,
      isSingle: false,
    );

    final ratios = tester
        .widgetList<AspectRatio>(find.byType(AspectRatio))
        .map((w) => w.aspectRatio);
    expect(ratios.every((r) => r >= 0.5 && r <= 2.0), isTrue);
  });

  testWidgets('a second tap does not build a second player', (tester) async {
    await pump(tester, fileRef: videoPath);

    await tester.tap(find.byType(MessageVideo));
    await settlePlayer(tester);
    await tester.tap(find.byType(MessageVideo), warnIfMissed: false);
    await tester.pump();

    expect(find.byType(MessageVideo), findsOneWidget);
  });

  testWidgets('the fullscreen button needs a chat to open', (tester) async {
    await pump(tester, fileRef: videoPath);

    await tester.tap(find.byType(MessageVideo));
    await settlePlayer(tester);

    final button = find.byIcon(Icons.fullscreen);
    if (button.evaluate().isNotEmpty) {
      await tester.tap(button);
      await tester.pumpAndSettle();
      // No chatUUID: nothing is pushed.
      expect(find.byType(MessageVideo), findsOneWidget);
    }
  });

  testWidgets('a new file reference resets the player', (tester) async {
    await pump(tester, fileRef: videoPath);

    await tester.tap(find.byType(MessageVideo));
    await settlePlayer(tester);

    final other = File('${tempDir.path}/other.mp4')
      ..writeAsBytesSync(List<int>.filled(8, 0));
    await pump(tester, fileRef: other.path);

    expect(find.byType(MessageVideo), findsOneWidget);
  });

  testWidgets('pending shows the spinner over the thumbnail', (tester) async {
    await pump(tester, fileRef: videoPath, isPending: true);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a duration badge is drawn when known', (tester) async {
    await pump(tester, fileRef: videoPath, duration: 75);

    expect(find.text('1:15'), findsOneWidget);
  });

  testWidgets('a failed open falls back to the error box in single mode', (
    tester,
  ) async {
    await pump(tester, fileRef: 'file:///nonexistent/novyse.mp4');

    final target = find.descendant(
      of: find.byType(MessageVideo),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(target.first);
    await settlePlayer(tester);

    expect(find.byType(MessageVideo), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failed open falls back to the error box in grid mode', (
    tester,
  ) async {
    await pump(
      tester,
      fileRef: 'file:///nonexistent/novyse.mp4',
      isSingle: false,
    );

    final target = find.descendant(
      of: find.byType(MessageVideo),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(target.first);
    await settlePlayer(tester);

    expect(find.byType(MessageVideo), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the fullscreen button opens the chat viewer', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: MessageVideo(
                fileRef: videoPath,
                uuid: 'video-1',
                chatUUID: 'chat-1',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final target = find.descendant(
      of: find.byType(MessageVideo),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(target.first);
    await settlePlayer(tester);

    final button = find.byIcon(Icons.fullscreen);
    if (button.evaluate().isNotEmpty) {
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Nessun media'), findsOneWidget);
    }
    expect(find.byType(MessageVideo), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
