import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/share/incoming_share_store.dart';

void main() {
  group('IncomingShareState', () {
    test('is empty by default', () {
      const state = IncomingShareState();

      expect(state.isEmpty, isTrue);
      expect(state.isNotEmpty, isFalse);
    });

    test('treats whitespace-only text as empty', () {
      const state = IncomingShareState(text: '   \n');

      expect(state.isEmpty, isTrue);
    });

    test('is not empty with text or files', () {
      expect(const IncomingShareState(text: 'hello').isNotEmpty, isTrue);
      expect(
        const IncomingShareState(
          files: [
            IncomingShareFile(
              name: 'a.png',
              path: '/tmp/a.png',
              size: 10,
              mimeType: 'image/png',
            ),
          ],
        ).isNotEmpty,
        isTrue,
      );
    });
  });

  group('IncomingShareFile', () {
    test('maps to the draft-bar format', () {
      const file = IncomingShareFile(
        name: 'a.png',
        path: '/tmp/a.png',
        size: 10,
        mimeType: 'image/png',
      );

      expect(file.toDraftMap(), {
        'name': 'a.png',
        'path': '/tmp/a.png',
        'uri': '/tmp/a.png',
        'size': 10,
        'mimeType': 'image/png',
      });
    });
  });

  group('IncomingShareNotifier', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
    });

    test('stores and clears a pending share', () {
      const file = IncomingShareFile(
        name: 'a.png',
        path: '/tmp/a.png',
        size: 10,
        mimeType: 'image/png',
      );

      container
          .read(incomingShareProvider.notifier)
          .setPending(text: 'look', files: const [file]);

      final state = container.read(incomingShareProvider);
      expect(state.text, 'look');
      expect(state.files.single, same(file));

      container.read(incomingShareProvider.notifier).clear();

      expect(container.read(incomingShareProvider).isEmpty, isTrue);
    });

    test('resets files when only text is provided', () {
      container
          .read(incomingShareProvider.notifier)
          .setPending(
            files: const [
              IncomingShareFile(
                name: 'a',
                path: '/a',
                size: 1,
                mimeType: 'image/png',
              ),
            ],
          );

      container.read(incomingShareProvider.notifier).setPending(text: 'hi');

      final state = container.read(incomingShareProvider);
      expect(state.text, 'hi');
      expect(state.files, isEmpty);
    });
  });
}
