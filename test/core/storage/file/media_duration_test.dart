import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/media_duration.dart';

/// The decoder is replaced with [MediaDuration.debugDurationReader], so the
/// resolution path runs without a native player.
void main() {
  tearDown(() => MediaDuration.debugDurationReader = null);

  group('MediaDuration.read', () {
    test('returns null for a non-media file', () async {
      expect(
        await MediaDuration.read(name: 'photo.png', mimeType: 'image/png'),
        isNull,
      );
      expect(
        await MediaDuration.read(
          name: 'notes.txt',
          mimeType: 'text/plain',
          uri: 'https://cdn.test/notes.txt',
        ),
        isNull,
      );
    });

    test('returns null when nothing points to a file', () async {
      expect(await MediaDuration.read(name: 'voice.ogg'), isNull);
      expect(
        await MediaDuration.read(name: 'voice.ogg', bytes: Uint8List(0)),
        isNull,
      );
    });

    test('reads the duration of a playable remote file', () async {
      String? decoded;
      MediaDuration.debugDurationReader = (source) async {
        decoded = source;
        return 7;
      };

      final seconds = await MediaDuration.read(
        uri: 'https://cdn.test/clip.mp4',
        name: 'clip.mp4',
        mimeType: 'video/mp4',
      );

      expect(seconds, 7);
      expect(decoded, 'https://cdn.test/clip.mp4');
    });

    test('returns null when the decoder finds no duration', () async {
      MediaDuration.debugDurationReader = (_) async => null;

      expect(
        await MediaDuration.read(
          uri: 'https://cdn.test/clip.mp4',
          name: 'clip.mp4',
        ),
        isNull,
      );
    });

    test('never calls the decoder for a non-media file', () async {
      var calls = 0;
      MediaDuration.debugDurationReader = (_) async {
        calls++;
        return 3;
      };

      expect(
        await MediaDuration.read(
          uri: 'https://cdn.test/photo.png',
          name: 'photo.png',
          mimeType: 'image/png',
        ),
        isNull,
      );
      expect(calls, 0);
    });
  });
}
