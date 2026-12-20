import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_sink_api.dart';

void main() {
  group('MemoryLogSink', () {
    test('keeps at most capacity lines and reports unmodifiable reads', () async {
      final sink = MemoryLogSink(capacity: 2);
      await sink.write(<String>['one', 'two']);
      await sink.write(<String>['three']);

      final lines = await sink.read();
      expect(lines, <String>['two', 'three']);
      expect(() => lines.add('four'), throwsUnsupportedError);
      await sink.close();
    });

    test('counts UTF-8 bytes including line endings', () async {
      final sink = MemoryLogSink();
      expect(await sink.sizeBytes(), 0);
      await sink.write(<String>['abc', 'è']);
      expect(await sink.sizeBytes(), 4 + 3);
    });
  });
}
