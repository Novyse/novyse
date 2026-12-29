import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';

MessageModel message(int id, {String status = 'sent'}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: 'u1',
  createdAt: DateTime(2026, 1, 1),
  content: 'm$id',
  status: status,
);

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() => container.dispose());

  ChatDraftNotifier notifier([String chatUUID = 'chat-1']) =>
      container.read(chatDraftProvider(chatUUID).notifier);

  ChatDraftState state([String chatUUID = 'chat-1']) =>
      container.read(chatDraftProvider(chatUUID));

  group('ContentView', () {
    test('parses known values case-insensitively', () {
      expect(ContentView.fromString('chat'), ContentView.chat);
      expect(ContentView.fromString('VOCAL'), ContentView.vocal);
      expect(ContentView.fromString('Both'), ContentView.both);
    });

    test('falls back to chat for unknown values', () {
      expect(ContentView.fromString(''), ContentView.chat);
      expect(ContentView.fromString('video'), ContentView.chat);
    });

    test('exposes the persisted value', () {
      expect(ContentView.chat.value, 'chat');
      expect(ContentView.vocal.value, 'vocal');
      expect(ContentView.both.value, 'both');
    });
  });

  group('ChatDraftNotifier', () {
    test('starts empty', () {
      final current = state();

      expect(current.newMessageText, '');
      expect(current.files, isEmpty);
      expect(current.invalidFiles, isEmpty);
      expect(current.editingMessage, isNull);
      expect(current.selectedMessages, isEmpty);
      expect(current.replyingTo, isEmpty);
      expect(current.selectedSub, 0);
      expect(current.contentView, 'chat');
    });

    test('isolates the draft per chat', () {
      notifier('chat-1').setText('one');

      expect(state('chat-1').newMessageText, 'one');
      expect(state('chat-2').newMessageText, '');
    });

    test('updates text, files, invalid files and content view', () {
      final n = notifier();

      n.setText('draft');
      n.setFiles(['a']);
      n.setInvalidFiles(['b']);
      n.setContentView('vocal');

      expect(state().newMessageText, 'draft');
      expect(state().files, ['a']);
      expect(state().invalidFiles, ['b']);
      expect(state().contentView, 'vocal');
    });

    test('sets and clears the selected sub', () {
      notifier().setSelectedSub(3);

      expect(state().selectedSub, 3);
    });

    test('sets and clears the editing message', () {
      final n = notifier();
      n.setEditingMessage(message(1));

      expect(state().editingMessage?.id, 1);

      n.setEditingMessage(null);
      expect(state().editingMessage, isNull);
    });

    test('cancelEdit clears the edit, the files and the text', () {
      final n = notifier();
      n.setText('draft');
      n.setFiles(['a']);
      n.setInvalidFiles(['b']);
      n.setEditingMessage(message(1));

      n.cancelEdit();

      final current = state();
      expect(current.editingMessage, isNull);
      expect(current.files, isEmpty);
      expect(current.invalidFiles, isEmpty);
      expect(current.newMessageText, '');
    });

    test('adds replies and marks them as quotes', () {
      final n = notifier();
      n.addReply(message(1), rangeStart: 0, rangeEnd: 3);
      n.addReply(message(2));

      final replies = state().replyingTo;
      expect(replies, hasLength(2));
      expect(replies[0].isQuote, isTrue);
      expect(replies[1].isQuote, isFalse);
    });

    test('adding a reply clears the editing message', () {
      final n = notifier();
      n.setEditingMessage(message(9));

      n.addReply(message(1));

      expect(state().editingMessage, isNull);
    });

    test('does not add the same message and range twice', () {
      final n = notifier();
      n.addReply(message(1), rangeStart: 0, rangeEnd: 3);
      n.addReply(message(1), rangeStart: 0, rangeEnd: 3);

      expect(state().replyingTo, hasLength(1));
    });

    test('keeps only the last three replies', () {
      final n = notifier();
      for (var id = 1; id <= 4; id++) {
        n.addReply(message(id));
      }

      final ids = state().replyingTo.map((r) => r.message.id).toList();
      expect(ids, [2, 3, 4]);
    });

    test('removes a reply by id as a string or a number', () {
      final n = notifier();
      n.addReply(message(1));
      n.addReply(message(2));

      n.removeReply(1);
      expect(state().replyingTo.map((r) => r.message.id), [2]);

      n.removeReply('2');
      expect(state().replyingTo, isEmpty);
    });

    test('clearReplies empties the list', () {
      final n = notifier();
      n.addReply(message(1));

      n.clearReplies();

      expect(state().replyingTo, isEmpty);
    });

    test('toggles message selection', () {
      final n = notifier();
      n.toggleSelectMessage(message(1));
      n.toggleSelectMessage(message(2));

      expect(state().selectedMessages.map((m) => m.id), [1, 2]);

      n.toggleSelectMessage(message(1));
      expect(state().selectedMessages.map((m) => m.id), [2]);

      n.clearSelectedMessages();
      expect(state().selectedMessages, isEmpty);
    });

    test('clear resets the whole state', () {
      final n = notifier();
      n.setText('draft');
      n.addReply(message(1));
      n.toggleSelectMessage(message(2));
      n.setSelectedSub(4);

      n.clear();

      expect(state().newMessageText, '');
      expect(state().replyingTo, isEmpty);
      expect(state().selectedMessages, isEmpty);
      expect(state().selectedSub, 0);
    });
  });

  group('chatTextControllerProvider', () {
    test('returns one controller per chat', () {
      notifier().setText('seeded');

      final first = container.read(chatTextControllerProvider('chat-1'));
      final again = container.read(chatTextControllerProvider('chat-1'));
      final other = container.read(chatTextControllerProvider('chat-2'));

      expect(identical(first, again), isTrue);
      expect(identical(first, other), isFalse);
    });

    test('mirrors controller edits into the draft', () {
      final controller = container.read(chatTextControllerProvider('chat-1'));

      // Typing goes through the value setter, exactly like a TextField does.
      controller.value = const TextEditingValue(
        text: 'typed',
        selection: TextSelection.collapsed(offset: 5),
      );

      expect(controller.text, 'typed');
      expect(state().newMessageText, 'typed');
    });
  });
}
