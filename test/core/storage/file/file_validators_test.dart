import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/file_validators.dart';

Map<String, dynamic> _file({
  String name = 'a.png',
  int size = 1024,
  String mimeType = 'image/png',
}) => {'name': name, 'size': size, 'mimeType': mimeType};

void main() {
  group('validateFiles', () {
    test('accepts valid files', () {
      final result = validateFiles([_file(), _file(name: 'b.png')]);

      expect(result.hasErrors, isFalse);
      expect(result.globalError, isNull);
      expect(result.invalidFilesData, isEmpty);
    });

    test('rejects too many files with a global error', () {
      final result = validateFiles(
        List.generate(3, (i) => _file(name: '$i.png')),
        maxFiles: 2,
      );

      expect(result.hasErrors, isTrue);
      expect(result.globalError, 'Too many files. Maximum allowed: 2');
      expect(result.invalidFilesData.single.index, 0);
      expect(
        result.invalidFilesData.single.errors,
        contains('Too many files. Maximum allowed: 2'),
      );
    });

    test('rejects a total size above the limit', () {
      final result = validateFiles(
        [_file(size: 60), _file(size: 60)],
        maxTotalSize: 100,
      );

      expect(result.hasErrors, isTrue);
      expect(result.globalError, contains('Total file size too large'));
      expect(result.globalError, contains('100.00 B'));
    });

    test('rejects a file above the single size limit', () {
      final result = validateFiles([_file(size: 2048)], maxSingleSize: 1024);

      expect(result.hasErrors, isTrue);
      expect(result.invalidFilesData.single.index, 0);
      expect(
        result.invalidFilesData.single.errors.single,
        'File size exceeds maximum allowed size of 1.00 KB',
      );
    });

    test('rejects empty files', () {
      final result = validateFiles([
        {'name': 'empty.txt', 'size': 0, 'mimeType': 'text/plain'},
      ]);

      expect(
        result.invalidFilesData.single.errors,
        contains('File size is 0. Please select a valid file.'),
      );
    });

    test('accepts the fileSize alias', () {
      final result = validateFiles(
        [
          {'name': 'big.bin', 'fileSize': 4096, 'mimeType': 'image/png'},
        ],
        maxSingleSize: 1024,
      );

      expect(result.invalidFilesData, hasLength(1));
    });

    test('enforces the image type filter', () {
      final result = validateFiles([
        _file(),
        _file(name: 'doc.pdf', mimeType: 'application/pdf'),
      ], fileType: 'image');

      expect(result.hasErrors, isTrue);
      expect(result.invalidFilesData.single.index, 1);
      expect(
        result.invalidFilesData.single.errors.single,
        'File type not allowed. Allowed types: image',
      );
    });

    test('enforces the video and audio type filters', () {
      expect(
        validateFiles([
          _file(mimeType: 'audio/mpeg'),
        ], fileType: 'video').hasErrors,
        isTrue,
      );
      expect(
        validateFiles([
          _file(mimeType: 'audio/mpeg'),
        ], fileType: 'audio').hasErrors,
        isFalse,
      );
    });

    test('matches the filter case-insensitively and accepts All', () {
      expect(
        validateFiles([_file()], fileType: 'IMAGE').hasErrors,
        isFalse,
      );
      expect(
        validateFiles([
          _file(mimeType: 'application/pdf'),
        ], fileType: 'All').hasErrors,
        isFalse,
      );
    });

    test('treats non-map entries as empty files', () {
      final result = validateFiles(['not-a-file']);

      expect(result.hasErrors, isTrue);
      expect(
        result.invalidFilesData.single.errors,
        contains('File size is 0. Please select a valid file.'),
      );
    });

    test('attaches the global error to existing invalid entries', () {
      final result = validateFiles([
        {'name': 'empty.txt', 'size': 0, 'mimeType': 'text/plain'},
      ], maxFiles: 0);

      expect(result.globalError, isNotNull);
      expect(result.invalidFilesData.single.errors, hasLength(2));
      expect(
        result.invalidFilesData.single.errors,
        contains('Too many files. Maximum allowed: 0'),
      );
    });

    test('has no entries when nothing was submitted', () {
      final result = validateFiles(const []);

      expect(result.hasErrors, isFalse);
      expect(result.invalidFilesData, isEmpty);
    });
  });

  group('InvalidFileData', () {
    test('serializes to a map', () {
      final data = InvalidFileData(index: 2, errors: ['a', 'b']);

      expect(data.toMap(), {
        'index': 2,
        'errors': ['a', 'b'],
      });
    });
  });
}
