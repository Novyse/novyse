import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/playable_uri.dart';

void main() {
  group('isPlayableMediaUri', () {
    test('rejects null and empty values', () {
      expect(isPlayableMediaUri(null), isFalse);
      expect(isPlayableMediaUri(''), isFalse);
    });

    test('accepts remote, blob and data URIs', () {
      expect(isPlayableMediaUri('https://cdn.test/a.mp4'), isTrue);
      expect(isPlayableMediaUri('http://cdn.test/a.mp4'), isTrue);
      expect(isPlayableMediaUri('blob:https://app.test/abc'), isTrue);
      expect(isPlayableMediaUri('data:audio/mp3;base64,AAAA'), isTrue);
    });

    test('accepts local file URIs and absolute paths on native', () {
      expect(isPlayableMediaUri('file:///tmp/a.mp4'), isTrue);
      expect(isPlayableMediaUri('/tmp/a.mp4'), isTrue);
    });

    test('rejects relative paths and unknown schemes', () {
      expect(isPlayableMediaUri('downloads/a.mp4'), isFalse);
      expect(isPlayableMediaUri('ftp://cdn.test/a.mp4'), isFalse);
    });
  });

  group('resolveMediaUri', () {
    test('prefers the resolved URI', () {
      expect(
        resolveMediaUri('https://cdn.test/a.mp4', 'file:///tmp/b.mp4'),
        'https://cdn.test/a.mp4',
      );
    });

    test('falls back to a playable file reference', () {
      expect(resolveMediaUri(null, '/tmp/b.mp4'), '/tmp/b.mp4');
      expect(resolveMediaUri('', 'blob:https://app.test/x'), 'blob:https://app.test/x');
    });

    test('returns null when neither source is playable', () {
      expect(resolveMediaUri(null, 'downloads/b.mp4'), isNull);
      expect(resolveMediaUri(null, null), isNull);
    });
  });

  group('normalizeMediaUri', () {
    test('returns null for null and empty values', () {
      expect(normalizeMediaUri(null), isNull);
      expect(normalizeMediaUri(''), isNull);
    });

    test('passes remote, blob and data URIs through', () {
      expect(
        normalizeMediaUri('https://cdn.test/a.mp4'),
        'https://cdn.test/a.mp4',
      );
      expect(
        normalizeMediaUri('blob:https://app.test/x'),
        'blob:https://app.test/x',
      );
      expect(
        normalizeMediaUri('data:audio/mp3;base64,AAAA'),
        'data:audio/mp3;base64,AAAA',
      );
    });

    test('keeps file URIs on native platforms', () {
      expect(normalizeMediaUri('file:///tmp/a.mp4'), 'file:///tmp/a.mp4');
    });

    test('converts absolute Unix and Windows paths on native', () {
      expect(normalizeMediaUri('/tmp/a.mp4'), 'file:///tmp/a.mp4');
      expect(
        normalizeMediaUri(r'C:\Users\a\a.mp4'),
        r'file://C:\Users\a\a.mp4',
      );
      expect(
        normalizeMediaUri('D:/media/a.mp4'),
        'file://D:/media/a.mp4',
      );
    });

    test('rejects relative paths and unknown schemes', () {
      expect(normalizeMediaUri('downloads/a.mp4'), isNull);
      expect(normalizeMediaUri('ftp://cdn.test/a.mp4'), isNull);
    });
  });
}
