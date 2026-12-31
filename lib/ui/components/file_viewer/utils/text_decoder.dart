import 'dart:convert';
import 'dart:typed_data';

/// Decodes the bytes of a text file, normalizing line endings to `\n`.
///
/// Handles UTF-8 (with or without BOM) and UTF-16 with BOM. Anything that is
/// not valid UTF-8 is read as Latin-1.
String decodeTextBytes(Uint8List bytes) =>
    _decode(bytes).replaceAll('\r\n', '\n').replaceAll('\r', '\n');

String _decode(Uint8List bytes) {
  if (bytes.length >= 2) {
    if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return _decodeUtf16(bytes, Endian.little);
    }
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return _decodeUtf16(bytes, Endian.big);
    }
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

String _decodeUtf16(Uint8List bytes, Endian endian) {
  final data = ByteData.sublistView(bytes);
  return String.fromCharCodes([
    for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian),
  ]);
}
