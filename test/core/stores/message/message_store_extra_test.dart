import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/stores/message/message_store.dart';

typedef _Key = ({String chatUUID, int subID});

const _key = (chatUUID: 'c1', subID: 0);

ProviderContainer _container() {
  final c = ProviderContainer();
  addTearDown(c.dispose);
  return c;
}

MessageListNotifier _notifier(ProviderContainer c, [_Key key = _key]) =>
    c.read(chatMessagesProvider(key).notifier);

List<MessageModel> _messages(ProviderContainer c, [_Key key = _key]) =>
    c.read(chatMessagesProvider(key)).messages;

MessageModel? _byId(ProviderContainer c, String id, [_Key key = _key]) {
  for (final m in _messages(c, key)) {
    if (m.id.toString() == id) return m;
  }
  return null;
}

Map<String, dynamic> _raw(
  Object id, {
  String chatUUID = 'c1',
  int subID = 0,
  String userUUID = 'other',
  String? content,
  List<dynamic> files = const [],
  String? tempId,
}) => {
  'id': id,
  'chatUUID': chatUUID,
  'subID': subID,
  'userUUID': userUUID,
  'content': content ?? 'message $id',
  'created_at': '2026-01-01T10:00:00.000Z',
  'files': files,
  'tempId': ?tempId,
};

void main() {
  group('MessageModel', () {
    test('flags pending and system messages', () {
      final pending = MessageModel.fromMap({
        'id': 1,
        'chatUUID': 'c1',
        'userUUID': 'u',
        'status': 'PENDING_SEND',
        'type': 'system',
      });

      expect(pending.isPending, isTrue);
      expect(pending.isSystem, isTrue);
      expect(pending.toMap()['system_action'], isNull);
    });

    test('fromMap parses sender, sub id and files', () {
      final message = MessageModel.fromMap({
        'messageID': 4,
        'chatUUID': 'c1',
        'subID': '2',
        'senderUUID': 'u1',
        'createdAt': '2026-01-02T00:00:00.000Z',
        'content': 'hi',
        'files': [
          {'uuid': 'f1'},
        ],
        'reactions': [
          {'emoji': 'x'},
        ],
        'replyTos': [
          {'id': 1},
        ],
      });

      expect(message.id, 4);
      expect(message.subID, 2);
      expect(message.userUUID, 'u1');
      expect(message.files, hasLength(1));
      expect(message.reactions, hasLength(1));
      expect(message.replyTos, hasLength(1));
    });
  });

  group('onNewMessage', () {
    test('prepends new messages and replaces by id', () {
      final c = _container();
      final notifier = _notifier(c);

      notifier.onNewMessage(_raw(1));
      notifier.onNewMessage(_raw(2));
      expect(_messages(c).map((m) => m.id), [2, 1]);

      notifier.onNewMessage(_raw(1, content: 'edited'));
      expect(_messages(c).map((m) => m.id), [2, 1]);
      expect(_byId(c, '1')?.content, 'edited');
    });

    test('replaces a pending message by temp id', () {
      final c = _container();
      final notifier = _notifier(c);

      notifier.onNewMessage(
        _raw('tmp-1', tempId: 'tmp-1', content: 'pending'),
      );
      notifier.onNewMessage(_raw(3, tempId: 'tmp-1', content: 'sent'));

      expect(_messages(c), hasLength(1));
      expect(_byId(c, '3')?.content, 'sent');
    });

  });

  group('attachments', () {
    test('patches only the matching attachment', () {
      final c = _container();
      final notifier = _notifier(c)
        ..onNewMessage(
          _raw(
            1,
            files: [
              {'uuid': 'f1'},
              {'uuid': 'f2'},
            ],
          ),
        );

      notifier.onFileDownloaded(
        const FileDownloadedEvent(
          fileUUID: 'f1',
          uri: 'file:///tmp/f1',
          waveform: [0.5],
          duration: 9,
        ),
      );

      final files = _byId(c, '1')!.files;
      expect(files[0]['uri'], 'file:///tmp/f1');
      expect(files[0]['waveform'], [0.5]);
      expect(files[0]['duration'], 9);
      expect(files[1]['uri'], isNull);
    });

    test('ignores empty ids, empty lists and zero metadata', () {
      final c = _container();
      final notifier = _notifier(c)..onNewMessage(_raw(1));

      notifier.onFileDownloaded(
        const FileDownloadedEvent(fileUUID: '', uri: 'x'),
      );
      notifier.onFileDownloaded(
        const FileDownloadedEvent(fileUUID: 'f1', uri: 'x'),
      );
      notifier.onFileDownloaded(
        const FileDownloadedEvent(fileUUID: 'f1', uri: '', duration: 0),
      );

      expect(_byId(c, '1')!.files, isEmpty);
    });
  });

  test('onMessageFailed flags the matching temp message', () {
    final c = _container();
    final notifier = _notifier(c)
      ..onNewMessage(_raw('tmp-2', tempId: 'tmp-2'));

    notifier.onMessageFailed('tmp-2', 'offline');

    expect(_messages(c).single.status, 'failed');
  });

  group('onMessageUpdate', () {
    test('delete removes the message', () {
      final c = _container();
      final notifier = _notifier(c)
        ..onNewMessage(_raw(1))
        ..onNewMessage(_raw(2));

      notifier.onMessageUpdate('1', 'delete', {});

      expect(_messages(c).map((m) => m.id), [2]);
    });

    test('edit replaces the content and can replace the files', () {
      final c = _container();
      final notifier = _notifier(c)
        ..onNewMessage(
          _raw(
            1,
            files: [
              {'uuid': 'old'},
            ],
          ),
        );

      notifier.onMessageUpdate('1', 'edit', {'text': 'new'});
      expect(_byId(c, '1')?.content, 'new');
      expect(_byId(c, '1')?.edited, isTrue);
      expect(_byId(c, '1')?.files.single['uuid'], 'old');

      notifier.onMessageUpdate('1', 'edit', {
        'content': 'newer',
        'files': [
          {'uuid': 'fresh'},
          'nope',
        ],
      });
      expect(_byId(c, '1')?.content, 'newer');
      expect(_byId(c, '1')?.files.single['uuid'], 'fresh');
    });

    test('pin add and remove toggle the flag', () {
      final c = _container();
      final notifier = _notifier(c)..onNewMessage(_raw(1));

      notifier.onMessageUpdate('1', 'pin_add', {});
      expect(_byId(c, '1')?.pinned, isTrue);

      notifier.onMessageUpdate('1', 'pin_remove', {});
      expect(_byId(c, '1')?.pinned, isFalse);
    });

    test('favorite add and remove toggle the flag', () {
      final c = _container();
      final notifier = _notifier(c)..onNewMessage(_raw(1));

      notifier.onMessageUpdate('1', 'favorite_add', {});
      expect(_byId(c, '1')?.favorited, isTrue);

      notifier.onMessageUpdate('1', 'favorite_remove', {});
      expect(_byId(c, '1')?.favorited, isFalse);
    });

    test('reactions accumulate per emoji and per user', () {
      final c = _container();
      final notifier = _notifier(c)..onNewMessage(_raw(1));

      notifier.onMessageUpdate('1', 'reaction_add', {
        'reaction': '👍',
        'userUUID': 'a',
        'at': 't1',
      });
      notifier.onMessageUpdate('1', 'reaction_add', {
        'reaction': '👍',
        'userUUID': 'b',
      });
      notifier.onMessageUpdate('1', 'reaction_add', {
        'reaction': '👍',
        'userUUID': 'b',
      });
      notifier.onMessageUpdate('1', 'reaction_add', {
        'reaction': '🔥',
        'userUUID': 'a',
      });

      final reactions = _byId(c, '1')!.reactions;
      expect(reactions, hasLength(2));
      expect(reactions.first['userUUIDs'], ['a', 'b']);
    });

    test('invalid reactions are ignored', () {
      final c = _container();
      final notifier = _notifier(c)..onNewMessage(_raw(1));

      notifier.onMessageUpdate('1', 'reaction_add', {'reaction': '👍'});
      notifier.onMessageUpdate('1', 'reaction_remove', {'userUUID': 'a'});

      expect(_byId(c, '1')!.reactions, isEmpty);
    });

    test('removing a reaction drops the user and then the emoji', () {
      final c = _container();
      final notifier = _notifier(c)
        ..onNewMessage(
          _raw(
            1,
            files: const [],
          ),
        );

      notifier.onMessageUpdate('1', 'reaction_add', {
        'reaction': '👍',
        'userUUID': 'a',
      });
      notifier.onMessageUpdate('1', 'reaction_add', {
        'reaction': '👍',
        'userUUID': 'b',
      });

      notifier.onMessageUpdate('1', 'reaction_remove', {
        'reaction': '👍',
        'userUUID': 'a',
      });
      expect(_byId(c, '1')!.reactions.single['userUUIDs'], ['b']);

      notifier.onMessageUpdate('1', 'reaction_remove', {
        'reaction': '👍',
        'userUUID': 'b',
      });
      expect(_byId(c, '1')!.reactions, isEmpty);

      // Removing an unknown emoji is a no-op.
      notifier.onMessageUpdate('1', 'reaction_remove', {
        'reaction': '🔥',
        'userUUID': 'a',
      });
      expect(_byId(c, '1')!.reactions, isEmpty);
    });

    test('read receipts mark every older message', () {
      final c = _container();
      final notifier = _notifier(c)
        ..onNewMessage(_raw(1, userUUID: 'other'))
        ..onNewMessage(_raw(2, userUUID: 'other'))
        ..onNewMessage(_raw(3, userUUID: 'other'));

      notifier.onMessageUpdate('2', 'read', {
        'userUUID': 'reader',
        'readAt': '2026-02-02T00:00:00.000Z',
      });

      expect(_byId(c, '1')?.reads, hasLength(1));
      expect(_byId(c, '2')?.reads, hasLength(1));
      expect(_byId(c, '3')?.reads, isEmpty);

      // A repeated receipt does not duplicate the read.
      notifier.onMessageUpdate('2', 'read', {'userUUID': 'reader'});
      expect(_byId(c, '2')?.reads, hasLength(1));

      // A reader never marks their own message.
      notifier.onMessageUpdate('3', 'read', {'userUUID': 'other'});
      expect(_byId(c, '3')?.reads, isEmpty);
    });

    test('read receipts need a reader and a numeric target', () {
      final c = _container();
      final notifier = _notifier(c)..onNewMessage(_raw(1));

      notifier.onMessageUpdate('1', 'read', {'userUUID': '  '});

      expect(_byId(c, '1')?.reads, isEmpty);

      // A non-numeric target still records the read on the loaded messages.
      notifier.onMessageUpdate('abc', 'read', {'userUUID': 'reader'});
      expect(_byId(c, '1')?.reads, hasLength(1));
    });

    test('unknown actions are ignored', () {
      final c = _container();
      final notifier = _notifier(c)..onNewMessage(_raw(1));

      notifier.onMessageUpdate('1', 'something', {});

      expect(_messages(c), hasLength(1));
    });
  });

  test('clear resets the list', () {
    final c = _container();
    _notifier(c)
      ..onNewMessage(_raw(1))
      ..clear();

    expect(_messages(c), isEmpty);
  });

  test('the family keeps separate state per sub channel', () {
    final c = _container();
    const other = (chatUUID: 'c1', subID: 9);

    _notifier(c).onNewMessage(_raw(1));
    _notifier(c, other).onNewMessage(_raw(2, subID: 9));

    expect(_messages(c), hasLength(1));
    expect(_messages(c, other), hasLength(1));
    expect(_messages(c, other).single.id, 2);
  });
}
