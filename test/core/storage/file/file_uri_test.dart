import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/file_uri.dart';

void main() {
  group('filePathFromUri', () {
    test('passes plain paths through untouched', () {
      expect(filePathFromUri('/tmp/a.png'), '/tmp/a.png');
      expect(filePathFromUri('downloads/a.png'), 'downloads/a.png');
    });

    test('decodes percent escapes in file URIs', () {
      expect(
        filePathFromUri('file:///tmp/my%20file.png'),
        '/tmp/my file.png',
      );
    });

    test('handles Windows drive URIs', () {
      expect(
        filePathFromUri('file:///C:/media/a.png'),
        endsWith('media/a.png'),
      );
    });
  });

  group('fileFromUri', () {
    test('returns a File for the resolved path', () {
      final file = fileFromUri('file:///tmp/a.png');

      expect(file, isA<File>());
      expect(file.path, '/tmp/a.png');
    });
  });
}
