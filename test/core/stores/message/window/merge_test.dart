import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/message/message_model.dart';
import 'package:novyse/core/stores/message/window/merge.dart';

MessageModel _message(int id) => MessageModel(
  id: id,
  chatUUID: 'c1',
  userUUID: 'u1',
  createdAt: DateTime(2026, 1, 1, 10, id),
);

List<int> _ids(List<MessageModel> messages) =>
    messages.map((m) => int.parse(m.id.toString())).toList();

void main() {
  test('appendOlderPage appends and skips duplicate ids', () {
    final current = [_message(5), _message(4), _message(3)];
    final page = [_message(3), _message(2), _message(1)];

    final merged = appendOlderPage(current, page);

    expect(_ids(merged), [5, 4, 3, 2, 1]);
  });

  test('prependNewerPage prepends and skips duplicate ids', () {
    final current = [_message(4), _message(3)];
    final page = [_message(6), _message(5), _message(4), _message(5)];

    final merged = prependNewerPage(current, page);

    expect(_ids(merged), [6, 5, 4, 3]);
  });

  test('merge helpers accept empty pages and empty windows', () {
    expect(_ids(appendOlderPage([], [_message(2), _message(1)])), [2, 1]);
    expect(_ids(prependNewerPage([], [_message(2), _message(1)])), [2, 1]);
    expect(_ids(appendOlderPage([_message(1)], [])), [1]);
    expect(_ids(prependNewerPage([_message(1)], [])), [1]);
  });
}
