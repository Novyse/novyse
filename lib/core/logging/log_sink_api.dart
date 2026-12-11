import 'dart:convert';

/// Where already-redacted lines are stored.
abstract class LogSink {
  /// Appends [lines], each one a complete record without the newline.
  Future<void> write(Iterable<String> lines);

  /// Every readable line, oldest first. A truncated last line is skipped.
  Future<List<String>> read();

  /// The bytes currently stored, used by the export manifest.
  Future<int> sizeBytes();

  /// Closes the underlying resource; further writes are not expected.
  Future<void> close();
}

/// Bounded in-memory sink: the web build and the file-sink fallback.
class MemoryLogSink implements LogSink {
  MemoryLogSink({this.capacity = 2000});

  /// Maximum number of retained lines.
  final int capacity;

  final List<String> _lines = <String>[];

  @override
  Future<void> write(Iterable<String> lines) async {
    for (final line in lines) {
      if (_lines.length >= capacity) _lines.removeAt(0);
      _lines.add(line);
    }
  }

  @override
  Future<List<String>> read() async => List<String>.unmodifiable(_lines);

  @override
  Future<int> sizeBytes() async {
    var total = 0;
    for (final line in _lines) {
      total += utf8.encode(line).length + 1;
    }
    return total;
  }

  @override
  Future<void> close() async {}
}
