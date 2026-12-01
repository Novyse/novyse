import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/queue/queue_media.dart';

void main() {
  group('normalizeQueueFiles', () {
    test('returns an empty list for null', () {
      expect(normalizeQueueFiles(null), isEmpty);
    });

    test('copies every map into a mutable string-keyed map', () {
      final files = normalizeQueueFiles([
        {'name': 'a.png', 'size': 10},
      ]);

      expect(files.single, {'name': 'a.png', 'size': 10});
      files.single['name'] = 'b.png';
      expect(files.single['name'], 'b.png');
    });

    test('replaces non-map entries with empty maps', () {
      final files = normalizeQueueFiles(['nope', 3, null]);

      expect(files, hasLength(3));
      expect(files.every((f) => f.isEmpty), isTrue);
    });
  });

  group('enrichLocalMediaMetadata', () {
    test('leaves an empty attachment list untouched', () async {
      final files = <Map<String, dynamic>>[];

      await enrichLocalMediaMetadata(files);

      expect(files, isEmpty);
    });

    test('skips attachments without a local source', () async {
      final files = [
        {'name': 'a.png', 'mimeType': 'image/png'},
      ];

      await enrichLocalMediaMetadata(files);

      expect(files.single.containsKey('duration'), isFalse);
      expect(files.single.containsKey('waveform'), isFalse);
    });

    test('skips non-media attachments', () async {
      final files = [
        {'name': 'notes.txt', 'mimeType': 'text/plain', 'uri': '/tmp/a.txt'},
      ];

      await enrichLocalMediaMetadata(files);

      expect(files.single.containsKey('duration'), isFalse);
      expect(files.single.containsKey('waveform'), isFalse);
    });

    test('honours onlyNewUploads for already uploaded attachments', () async {
      final files = [
        {
          'uuid': 'file-1',
          'name': 'voice.m4a',
          'mimeType': 'audio/mp4',
          'uri': '/tmp/voice.m4a',
        },
      ];

      await enrichLocalMediaMetadata(files, onlyNewUploads: true);

      expect(files.single.containsKey('duration'), isFalse);
      expect(files.single.containsKey('waveform'), isFalse);
    });

    test('leaves existing metadata alone', () async {
      final files = [
        {
          'name': 'voice.m4a',
          'mimeType': 'audio/mp4',
          'uri': '/tmp/voice.m4a',
          'duration': 12,
          'waveform': [0.1, 0.2],
        },
      ];

      await enrichLocalMediaMetadata(files);

      expect(files.single['duration'], 12);
      expect(files.single['waveform'], [0.1, 0.2]);
    });
  });
}
