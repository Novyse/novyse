import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/message_window_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(setUpMessageWindowTestsAll);
  setUp(setUpMessageWindowTests);
  tearDown(tearDownMessageWindowTests);

  test(
    '10k messages: jump loads only the surrounding window and pages',
    () async {
      final rows = [
        for (var i = 1; i <= 10000; i++) raw(i, content: 'message $i'),
      ];
      expect(await db.message.addMultiple(rows), isTrue);

      final c = container();
      final n = notifier(c);
      await n.init();
      expect(ids(state(c)), [10000, 9999, 9998]);
      expect(state(c).hasMore, isTrue);
      expect(state(c).hasNewer, isFalse);

      expect(await n.jumpTo(8000), isTrue);
      expect(ids(state(c)), [8001, 8000, 7999, 7998]);
      expect(state(c).anchorId, 8000);
      expect(state(c).hasMore, isTrue);
      expect(state(c).hasNewer, isTrue);

      await n.loadOlder(limit: 50);
      expect(ids(state(c)).take(4), [8001, 8000, 7999, 7998]);
      expect(ids(state(c)), hasLength(54));

      await n.loadNewer(limit: 50);
      expect(ids(state(c)).first, 8051);
      expect(ids(state(c)), hasLength(104));
      expect(state(c).hasNewer, isTrue);

      await n.jumpToLatest();
      expect(ids(state(c)), [10000, 9999, 9998]);
      expect(state(c).hasNewer, isFalse);
    },
  );
}
