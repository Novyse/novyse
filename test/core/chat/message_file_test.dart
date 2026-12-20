import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_file.dart';

void main() {
  group('MessageFile', () {
    test('fromMap parses waveform numbers', () {
      final file = MessageFile.fromMap({
        'uuid': 'u1',
        'name': 'voice.m4a',
        'mimeType': 'audio/mp4',
        'size': 12,
        'waveform': [0, 1, 0.25],
      });

      expect(file.waveform, [0.0, 1.0, 0.25]);
    });

    test('toMap serializes every optional field', () {
      const file = MessageFile(
        uuid: 'u1',
        name: 'clip.mp4',
        mimeType: 'video/mp4',
        size: 42,
        ref: 'ref-key',
        uri: 'file:///tmp/clip.mp4',
        width: 1920,
        height: 1080,
        duration: 7,
        waveform: [0.5, 1.0],
      );

      expect(file.toMap(), {
        'uuid': 'u1',
        'name': 'clip.mp4',
        'mimeType': 'video/mp4',
        'size': 42,
        'ref': 'ref-key',
        'uri': 'file:///tmp/clip.mp4',
        'width': 1920,
        'height': 1080,
        'duration': 7,
        'waveform': [0.5, 1.0],
      });
    });

    test('toMap omits absent optional fields', () {
      const file = MessageFile(
        uuid: 'u2',
        name: 'notes.txt',
        mimeType: 'text/plain',
        size: 3,
      );

      expect(file.toMap(), {
        'uuid': 'u2',
        'name': 'notes.txt',
        'mimeType': 'text/plain',
        'size': 3,
      });
    });

    test('detects code and archive categories', () {
      const code = MessageFile(
        uuid: 'c',
        name: 'main.dart',
        mimeType: 'text/javascript',
        size: 1,
      );
      const archive = MessageFile(
        uuid: 'a',
        name: 'bundle.zip',
        mimeType: 'application/zip',
        size: 1,
      );

      expect(code.isCode, isTrue);
      expect(code.isArchive, isFalse);
      expect(archive.isArchive, isTrue);
      expect(archive.isCode, isFalse);
    });
  });
}
