import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/ui/components/file_viewer/utils/text_decoder.dart';

void main() {
  String decode(List<int> bytes) => decodeTextBytes(Uint8List.fromList(bytes));

  test('decodes UTF-8 with and without BOM', () {
    expect(decode(utf8.encode('perché 👋')), 'perché 👋');
    expect(decode([0xEF, 0xBB, 0xBF, ...utf8.encode('ciao')]), 'ciao');
  });

  test('decodes UTF-16 in both byte orders', () {
    expect(decode([0xFF, 0xFE, 0x68, 0x00, 0xE9, 0x00]), 'hé');
    expect(decode([0xFE, 0xFF, 0x00, 0x68, 0x00, 0xE9]), 'hé');
  });

  test('falls back to Latin-1 when the bytes are not valid UTF-8', () {
    expect(decode(latin1.encode('perché no')), 'perché no');
  });

  test('normalizes line endings', () {
    expect(decode(utf8.encode('a\r\nb\rc\nd')), 'a\nb\nc\nd');
  });

  test('decodes an empty file', () {
    expect(decode([]), '');
  });
}
