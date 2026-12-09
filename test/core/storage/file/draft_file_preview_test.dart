import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/storage/file/draft_file_preview.dart';

final en = AppLocalizationsEn();

void main() {
  group('draftFileId', () {
    test('builds a stable namespaced id from chat and index', () {
      expect(draftFileId('chat-1', 0), 'draft:chat-1:0');
      expect(draftFileId('chat-1', 2), 'draft:chat-1:2');
    });
  });

  group('draftMessageFile category mapping', () {
    test('image mime maps to image', () {
      final msg = draftMessageFile(
        {'name': 'photo.png', 'size': 10, 'mimeType': 'image/png'},
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isImage, isTrue);
      expect(msg.isVideo, isFalse);
    });

    test('video mime maps to video', () {
      final msg = draftMessageFile(
        {'name': 'clip.mp4', 'size': 10, 'mimeType': 'video/mp4'},
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isVideo, isTrue);
      expect(msg.isImage, isFalse);
    });

    test('audio mime maps to audio', () {
      final msg = draftMessageFile(
        {'name': 'song.mp3', 'size': 10, 'mimeType': 'audio/mpeg'},
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isAudio, isTrue);
      expect(msg.isVoice, isFalse);
    });

    test('explicit VOICE type maps to voice', () {
      final msg = draftMessageFile(
        {
          'name': 'novyse_vocal_123.m4a',
          'size': 10,
          'mimeType': 'audio/aac',
          'type': 'VOICE',
        },
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isVoice, isTrue);
      expect(msg.isAudio, isFalse);
    });

    test('novyse_vocal_ prefix without explicit type maps to voice', () {
      final msg = draftMessageFile(
        {'name': 'novyse_vocal_123.webm', 'size': 10, 'mimeType': 'audio/webm'},
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isVoice, isTrue);
    });

    test('pdf maps to document (generic open path)', () {
      final msg = draftMessageFile(
        {'name': 'doc.pdf', 'size': 10, 'mimeType': 'application/pdf'},
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isDocument, isTrue);
      expect(msg.isImage, isFalse);
      expect(msg.isVideo, isFalse);
      expect(msg.isAudio, isFalse);
      expect(msg.isVoice, isFalse);
    });

    test('generic mime infers category from file name', () {
      final msg = draftMessageFile(
        {
          'name': 'photo.png',
          'size': 10,
          'mimeType': 'application/octet-stream',
        },
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isImage, isTrue);
    });

    test('unknown mime maps to other', () {
      final msg = draftMessageFile(
        {
          'name': 'blob.unknownext',
          'size': 10,
          'mimeType': 'application/x-foo',
        },
        chatUUID: 'chat-1',
        index: 0,
      );
      expect(msg.isOther, isTrue);
    });

    test('assigns a fallback uuid when missing', () {
      final msg = draftMessageFile(
        {'name': 'a.txt', 'size': 1, 'mimeType': 'text/plain'},
        chatUUID: 'chat-9',
        index: 3,
      );
      expect(msg.uuid, 'draft:chat-9:3');
    });
  });

  group('resolveDraftFileUri', () {
    test('passes remote URLs through', () async {
      final uri = await resolveDraftFileUri({
        'name': 'a.pdf',
        'uri': 'https://example.com/a.pdf',
        'mimeType': 'application/pdf',
      }, chatUUID: 'chat-1');
      expect(uri, 'https://example.com/a.pdf');
    });

    test('passes native absolute paths through', () async {
      final uri = await resolveDraftFileUri({
        'name': 'pic.png',
        'uri': '/tmp/pic.png',
        'mimeType': 'image/png',
      }, chatUUID: 'chat-1');
      expect(uri, '/tmp/pic.png');
    });

    test('returns null when nothing resolvable is present', () async {
      final uri = await resolveDraftFileUri({
        'name': 'doc.pdf',
        'size': 10,
        'mimeType': 'application/pdf',
      }, chatUUID: 'chat-1');
      expect(uri, isNull);
    });
  });

  group('toggleDraftAudioPlayback', () {
    test('returns false when the file cannot be resolved', () async {
      final ok = await toggleDraftAudioPlayback(
        chatUUID: 'chat-1',
        index: 0,
        file: {'name': 'song.mp3', 'size': 10, 'mimeType': 'audio/mpeg'},
      );
      expect(ok, isFalse);
    });
  });

  group('file metadata helpers', () {
    test('fall back on a non-map entry', () {
      expect(draftFileName('not a file'), 'File');
      expect(draftFileSize('not a file'), 0);
      expect(draftFileBytes('not a file'), isNull);
    });

    test('read the name and size of a draft map', () {
      expect(draftFileName({'name': 'photo.png'}), 'photo.png');
      expect(draftFileName({'fileName': 'clip.mp4'}), 'clip.mp4');
      expect(draftFileSize({'size': 42}), 42);
      expect(draftFileSize({'fileSize': '12'}), 0);
    });

    test('copy the bytes of a draft map into a Uint8List', () {
      final list = <int>[1, 2, 3];
      final bytes = draftFileBytes({'bytes': list});
      expect(bytes, isA<Uint8List>());
      expect(bytes, [1, 2, 3]);

      final typed = Uint8List.fromList([4, 5]);
      expect(draftFileBytes({'bytes': typed}), same(typed));
      expect(draftFileBytes({'name': 'a.pdf'}), isNull);
    });

    test('draftMessageFile keeps an existing uuid', () {
      final msg = draftMessageFile(
        {
          'uuid': 'server-uuid',
          'name': 'a.pdf',
          'size': 1,
          'mimeType': 'application/pdf',
        },
        chatUUID: 'chat-1',
        index: 0,
      );

      expect(msg.uuid, 'server-uuid');
    });

    test('draftMessageFile handles a non-map entry', () {
      final msg = draftMessageFile(null, chatUUID: 'chat-2', index: 4);

      expect(msg.uuid, 'draft:chat-2:4');
    });

    test('resolveDraftFileUri rejects a non-map entry', () async {
      expect(await resolveDraftFileUri('nope', chatUUID: 'chat-1'), isNull);
    });

    test('revoking blob urls of absent previews is a no-op', () {
      revokeDraftBlobForFile('chat-1', {'name': 'a.png', 'size': 1});
      revokeDraftBlobsForChat('chat-1');
    });
  });

  group('openDraftFileWithSystem', () {
    testWidgets('warns when the file cannot be resolved', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openDraftFileWithSystem(
                  context,
                  file: {'name': 'doc.pdf', 'size': 10},
                  chatUUID: 'chat-1',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();

      expect(find.text(en.previewFileUnavailable), findsOneWidget);
    });
  });

  group('openDraftMediaGallery', () {
    testWidgets('warns when the draft has no image or video', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openDraftMediaGallery(
                  context,
                  chatUUID: 'chat-1',
                  files: [
                    {
                      'name': 'doc.pdf',
                      'size': 10,
                      'mimeType': 'application/pdf',
                    },
                  ],
                  tappedIndex: 0,
                ),
                child: const Text('gallery'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('gallery'));
      await tester.pump();

      expect(find.text(en.previewFileUnavailable), findsOneWidget);
    });
  });
}
