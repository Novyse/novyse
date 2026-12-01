import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/file_utils.dart';

void main() {
  group('formatTime', () {
    test('returns 00:00 for null, zero and negative values', () {
      expect(formatTime(null), '00:00');
      expect(formatTime(0), '00:00');
      expect(formatTime(-5), '00:00');
    });

    test('formats minutes and seconds', () {
      expect(formatTime(5), '00:05');
      expect(formatTime(65), '01:05');
      expect(formatTime(3599), '59:59');
    });

    test('adds the hours segment past one hour', () {
      expect(formatTime(3600), '01:00:00');
      expect(formatTime(3725), '01:02:05');
    });

    test('truncates fractional seconds', () {
      expect(formatTime(9.9), '00:09');
    });
  });

  group('formatDuration', () {
    test('returns 0s for null, zero and negative values', () {
      expect(formatDuration(null), '0s');
      expect(formatDuration(0), '0s');
      expect(formatDuration(-1), '0s');
    });

    test('formats seconds, minutes and hours', () {
      expect(formatDuration(45), '45s');
      expect(formatDuration(80), '1m 20s');
      expect(formatDuration(60), '1m');
      expect(formatDuration(3600), '1h');
      expect(formatDuration(3660), '1h 1m');
      expect(formatDuration(5400), '1h 30m');
    });
  });

  group('formatFileSize', () {
    test('returns 0 B for null, zero and negative values', () {
      expect(formatFileSize(null), '0 B');
      expect(formatFileSize(0), '0 B');
      expect(formatFileSize(-10), '0 B');
    });

    test('formats bytes without scaling', () {
      expect(formatFileSize(1), '1.00 B');
      expect(formatFileSize(1023), '1023.00 B');
    });

    test('scales through KB, MB and GB', () {
      expect(formatFileSize(1024), '1.00 KB');
      expect(formatFileSize(1536), '1.50 KB');
      expect(formatFileSize(1024 * 1024), '1.00 MB');
      expect(formatFileSize(1024 * 1024 * 1024), '1.00 GB');
    });

    test('caps the unit at TB', () {
      expect(formatFileSize(1024 * 1024 * 1024 * 1024 * 1024), '1024.00 TB');
    });
  });

  group('calculateTotalSize', () {
    test('sums map sizes, including the fileSize alias', () {
      expect(
        calculateTotalSize([
          {'size': 10},
          {'fileSize': 20},
          {'other': 'ignored'},
        ]),
        30,
      );
    });

    test('sums numeric entries', () {
      expect(calculateTotalSize([1, 2, 3]), 6);
    });

    test('ignores unsupported entries', () {
      expect(calculateTotalSize(['10', null, {'size': '20'}]), 0);
    });

    test('returns zero for an empty list', () {
      expect(calculateTotalSize(const []), 0);
    });
  });
}
