import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:novyse/core/chat/message_format.dart';
import 'package:novyse/core/l10n/l10n.dart';

final l10n = lookupAppL10n(const Locale('en'));

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  group('gif urls', () {
    test('extracts, normalizes and deduplicates', () {
      const content =
          'look https://a.test/x.gif and http://b.test/y.GIF?w=1, plus '
          'https://a.test/x.gif';

      final urls = extractGifUrls(content);

      expect(urls, [
        'https://a.test/x.gif',
        'https://b.test/y.GIF?w=1',
      ]);
    });

    test('handles empty content', () {
      expect(extractGifUrls(null), isEmpty);
      expect(extractGifUrls(''), isEmpty);
      expect(extractGifUrls('no gif here'), isEmpty);
    });

    test('strips the urls and tidies the whitespace', () {
      expect(stripGifUrls(null), '');
      expect(stripGifUrls(''), '');
      expect(
        stripGifUrls('hello https://a.test/x.gif world'),
        'hello world',
      );
      expect(
        stripGifUrls('a\n\n\n\nhttps://a.test/x.gif\n\n\n\nb'),
        'a\n\nb',
      );
      expect(
        stripGifUrls('https://a.test/x.gif'),
        '',
      );
    });

    test('recognizes gif media urls only', () {
      expect(getGifMediaUrl(null), isNull);
      expect(getGifMediaUrl(''), isNull);
      expect(getGifMediaUrl('https://a.test/x.mp4'), isNull);
      expect(getGifMediaUrl('https://a.test/x.gif'), 'https://a.test/x.gif');
      expect(
        getGifMediaUrl('http://a.test/x.gif?size=2'),
        'https://a.test/x.gif?size=2',
      );
    });
  });

  group('formatMessage', () {
    test('formats system actions', () {
      String text(String action, {String content = 'u1'}) => formatMessage(
        {'type': 'system', 'system_action': action, 'content': content},
        l10n: l10n,
        localUserUUID: 'me',
        getUser: (uuid) =>
            uuid == 'u1' || uuid == 'me' ? {'name': 'Alice'} : null,
      )['content'] as String;

      expect(text('CHAT_CREATED'), l10n.msgFormatChatCreated);
      expect(text('USER_JOINED'), contains('Alice'));
      expect(text('USER_LEFT', content: 'me'), contains(l10n.chatYou));
      expect(
        text('USER_JOINED', content: 'ghost'),
        l10n.msgFormatUserJoined(l10n.user),
      );
      expect(text('NOPE'), l10n.msgFormatSystemMessage);
    });

    test('describes a single attachment', () {
      final formatted = formatMessage(
        {
          'type': 'message',
          'content': '',
          'files': [
            {
              'mimeType': 'image/png',
              'name': 'a.png',
              'duration': 10,
            },
          ],
        },
        l10n: l10n,
      );

      expect(formatted['content'], contains(l10n.msgFormatPhotoSingular));
      expect(formatted['content'], contains('📷'));
    });

    test('includes the duration for a single audio file', () {
      final formatted = formatMessage(
        {
          'type': 'message',
          'content': '   ',
          'files': [
            {'mimeType': 'audio/mpeg', 'name': 'a.mp3', 'duration': 125},
          ],
        },
        l10n: l10n,
      );

      expect(formatted['content'], contains('2:05'));
    });

    test('pluralizes files of the same category', () {
      final formatted = formatMessage(
        {
          'type': 'message',
          'content': '',
          'files': [
            {'mimeType': 'image/png', 'name': 'a.png'},
            {'mimeType': 'image/png', 'name': 'b.png'},
          ],
        },
        l10n: l10n,
      );

      expect(formatted['content'], startsWith('2'));
      expect(formatted['content'], contains(l10n.msgFormatPhotoPlural));
    });

    test('describes mixed media and mixed files', () {
      final media = formatMessage(
        {
          'type': 'message',
          'content': '',
          'files': [
            {'mimeType': 'image/png', 'name': 'a.png'},
            {'mimeType': 'video/mp4', 'name': 'b.mp4'},
          ],
        },
        l10n: l10n,
      );
      expect(media['content'], contains(l10n.msgFormatMedia));

      final files = formatMessage(
        {
          'type': 'message',
          'content': '',
          'files': [
            {'mimeType': 'image/png', 'name': 'a.png'},
            {'mimeType': 'application/pdf', 'name': 'b.pdf'},
          ],
        },
        l10n: l10n,
      );
      expect(files['content'], contains(l10n.msgFormatFiles));
    });

    test('describes gif only content', () {
      final single = formatMessage(
        {'type': 'message', 'content': 'https://a.test/x.gif'},
        l10n: l10n,
      );
      expect(single['content'], contains(l10n.msgFormatGifSingular));

      final multiple = formatMessage(
        {
          'type': 'message',
          'content': 'https://a.test/x.gif https://b.test/y.gif',
        },
        l10n: l10n,
      );
      expect(multiple['content'], startsWith('2 '));
      expect(multiple['content'], contains(l10n.msgFormatGifPlural));
    });

    test('keeps text that mixes a gif and words', () {
      const content = 'look at this https://a.test/x.gif please';
      final formatted = formatMessage(
        {'type': 'message', 'content': content},
        l10n: l10n,
      );

      expect(formatted['content'], content);
    });

    test('leaves plain text and unknown types alone', () {
      expect(
        formatMessage({'type': 'message', 'content': 'hello'}, l10n: l10n)['content'],
        'hello',
      );
      expect(
        formatMessage({'type': 'other', 'content': 'hello'}, l10n: l10n)['content'],
        'hello',
      );
      expect(formatMessage(null, l10n: l10n), isEmpty);
      expect(formatMessage(42, l10n: l10n), isEmpty);
    });

    test('ignores an empty file list', () {
      final formatted = formatMessage(
        {'type': 'message', 'content': '', 'files': <Object>[]},
        l10n: l10n,
      );

      expect(formatted['content'], '');
    });

    test('formats single and multiple files for every category', () {
      final cases = <(String, String, String, String, String)>[
        (
          'video/mp4',
          'clip.mp4',
          '📹',
          l10n.msgFormatVideoSingular,
          l10n.msgFormatVideoPlural,
        ),
        (
          'audio/aac',
          'novyse_vocal_1.m4a',
          '🎤',
          l10n.msgFormatVoiceSingular,
          l10n.msgFormatVoicePlural,
        ),
        (
          'application/pdf',
          'doc.pdf',
          '📄',
          l10n.msgFormatDocumentSingular,
          l10n.msgFormatDocumentPlural,
        ),
        (
          'application/json',
          'data.json',
          '💻',
          l10n.msgFormatCodeSingular,
          l10n.msgFormatCodePlural,
        ),
        (
          'application/zip',
          'bundle.zip',
          '🗄️',
          l10n.msgFormatArchiveSingular,
          l10n.msgFormatArchivePlural,
        ),
        (
          'application/octet-stream',
          'blob.bin',
          '📎',
          l10n.msgFormatFileSingular,
          l10n.msgFormatFilePlural,
        ),
      ];

      for (final (mime, name, emoji, singular, plural) in cases) {
        final file = {'mimeType': mime, 'name': name};
        expect(
          formatMessage(
            {
              'type': 'message',
              'content': '',
              'files': [file],
            },
            l10n: l10n,
          )['content'],
          '$emoji $singular',
        );
        expect(
          formatMessage(
            {
              'type': 'message',
              'content': '',
              'files': [file, file],
            },
            l10n: l10n,
          )['content'],
          '2 $emoji $plural',
        );
      }
    });
  });

  group('formatActivity', () {
    Map<String, dynamic> typing(String uuid, [String action = 'TYPING']) =>
        {'userUUID': uuid, 'action': action};

    test('returns empty when nobody is active', () {
      expect(formatActivity(const [], l10n: l10n), '');
      expect(
        formatActivity([typing('me')], l10n: l10n, localUserUUID: 'me'),
        '',
      );
      expect(formatActivity([{'userUUID': 'u1'}], l10n: l10n), '');
      expect(formatActivity([{'action': 'TYPING'}], l10n: l10n), '');
      expect(formatActivity(const ['nope'], l10n: l10n), '');
    });

    test('formats one, two and many participants', () {
      final users = {
        'u1': {'name': 'Alice'},
        'u2': {'name': 'Bob'},
        'u3': {'name': 'Cara'},
      };
      Map<String, dynamic>? getUser(String uuid) => users[uuid];

      expect(
        formatActivity([typing('u1')], l10n: l10n, getUser: getUser),
        l10n.msgFormatTypingOne('Alice'),
      );
      expect(
        formatActivity(
          [typing('u1'), typing('u2')],
          l10n: l10n,
          getUser: getUser,
        ),
        l10n.msgFormatTypingTwo('Alice', 'Bob'),
      );
      expect(
        formatActivity(
          [typing('u1'), typing('u2'), typing('u3')],
          l10n: l10n,
          getUser: getUser,
        ),
        l10n.msgFormatTypingOther('Alice', 'Bob', 1),
      );
    });

    test('uses the majority action', () {
      Map<String, dynamic>? getUser(String uuid) => {'name': uuid};
      final formatted = formatActivity(
        [
          typing('Alice'),
          typing('Bob'),
          typing('Cara', 'RECORDING_VOICE'),
        ],
        l10n: l10n,
        getUser: getUser,
      );

      expect(formatted, l10n.msgFormatTypingTwo('Alice', 'Bob'));
    });

    test('formats every specialized action', () {
      String one(String action) => formatActivity(
        [
          {'userUUID': 'Alice', 'action': action},
        ],
        l10n: l10n,
        getUser: (uuid) => {'name': uuid},
      );

      expect(one('RECORDING_VOICE'), l10n.msgFormatRecordingVoiceOne('Alice'));
      expect(one('RECORDING_VIDEO'), l10n.msgFormatRecordingVideoOne('Alice'));
      expect(one('UPLOADING_FILE'), l10n.msgFormatUploadingFileOne('Alice'));
      expect(one('OTHER'), l10n.msgFormatActiveOne('Alice'));
    });

    test('falls back to the generic user name', () {
      expect(
        formatActivity([typing('u1')], l10n: l10n),
        l10n.msgFormatTypingOne(l10n.user),
      );
    });

    test('formats two and many participants for every action', () {
      final users = ['Alice', 'Bob', 'Cara'];
      Map<String, dynamic>? getUser(String uuid) => {'name': uuid};
      String format(String action, int count) => formatActivity(
        [
          for (var i = 0; i < count; i++)
            {'userUUID': users[i], 'action': action},
        ],
        l10n: l10n,
        getUser: getUser,
      );

      expect(
        format('RECORDING_VOICE', 2),
        l10n.msgFormatRecordingVoiceTwo('Alice', 'Bob'),
      );
      expect(
        format('RECORDING_VOICE', 3),
        l10n.msgFormatRecordingVoiceOther('Alice', 'Bob', 1),
      );
      expect(
        format('RECORDING_VIDEO', 2),
        l10n.msgFormatRecordingVideoTwo('Alice', 'Bob'),
      );
      expect(
        format('RECORDING_VIDEO', 3),
        l10n.msgFormatRecordingVideoOther('Alice', 'Bob', 1),
      );
      expect(
        format('UPLOADING_FILE', 2),
        l10n.msgFormatUploadingFileTwo('Alice', 'Bob'),
      );
      expect(
        format('UPLOADING_FILE', 3),
        l10n.msgFormatUploadingFileOther('Alice', 'Bob', 1),
      );
      expect(format('OTHER', 2), l10n.msgFormatActiveTwo('Alice', 'Bob'));
      expect(
        format('OTHER', 3),
        l10n.msgFormatActiveOther('Alice', 'Bob', 1),
      );
    });
  });

  group('dates', () {
    test('formats the last seen buckets', () {
      final now = DateTime.now();

      expect(formatLastSeen(now, l10n: l10n), l10n.msgFormatJustNow);
      expect(
        formatLastSeen(
          now.subtract(const Duration(seconds: 30)),
          l10n: l10n,
        ),
        l10n.msgFormatSecondsAgo(30),
      );
      expect(
        formatLastSeen(now.subtract(const Duration(minutes: 5)), l10n: l10n),
        l10n.msgFormatMinutesAgo(5),
      );
      expect(
        formatLastSeen(now.subtract(const Duration(hours: 3)), l10n: l10n),
        l10n.msgFormatHoursAgo(3),
      );
      expect(
        formatLastSeen(now.subtract(const Duration(days: 1)), l10n: l10n),
        l10n.msgFormatYesterday,
      );
      expect(
        formatLastSeen(now.subtract(const Duration(days: 3)), l10n: l10n),
        l10n.msgFormatDaysAgo(3),
      );
      expect(
        formatLastSeen(now.subtract(const Duration(days: 30)), l10n: l10n),
        contains('/'),
      );
    });

    test('formats message timestamps by age', () {
      final now = DateTime.now();

      expect(formatMessageDateTime(now, l10n: l10n), matches(r'^\d\d:\d\d$'));

      final yesterday = formatMessageDateTime(
        now.subtract(const Duration(days: 1)),
        l10n: l10n,
      );
      expect(yesterday, contains(l10n.msgFormatYesterday));

      final older = formatMessageDateTime(
        DateTime(now.year - 2, 1, 5),
        l10n: l10n,
      );
      expect(older, contains(','));
      expect(older, contains(':'));

      final weekday = formatMessageDateTime(
        now.subtract(const Duration(days: 3)),
        l10n: l10n,
      );
      expect(weekday, matches(RegExp(r'^[A-Za-z]+ \d\d:\d\d$')));
    });

    test('parses ISO strings and epoch millis', () {
      final iso = DateTime.utc(2026, 1, 2, 3, 4);
      expect(formatDateTime(iso.toIso8601String()), isA<DateTime>());
      expect(
        formatDateTime(iso.millisecondsSinceEpoch),
        isA<DateTime>(),
      );
      expect(formatDateTime(null), isA<DateTime>());
    });
  });
}
