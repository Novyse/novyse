import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_quick_action.dart';
import 'package:novyse/core/chat/permissions.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';

MessageModel _message({
  String userUUID = 'me',
  String type = 'message',
  String status = 'sent',
  int subID = 0,
}) => MessageModel(
  id: 1,
  chatUUID: 'chat-1',
  subID: subID,
  userUUID: userUUID,
  createdAt: DateTime.utc(2026, 1, 1),
  type: type,
  status: status,
);

ChatModel _groupChat() => ChatModel(
  uuid: 'chat-1',
  name: 'Group',
  type: 'GROUP',
  members: [
    {
      'uuid': 'me',
      'roleIDs': [DefaultRoles.admin],
    },
    {
      'uuid': 'other',
      'roleIDs': [DefaultRoles.user],
    },
  ],
  roles: [
    {
      'id': DefaultRoles.admin,
      'level': 50,
      'permission': (ChatPermissions.sendMessage |
              ChatPermissions.deleteMessage)
          .toString(),
    },
    {
      'id': DefaultRoles.user,
      'level': 10,
      'permission': ChatPermissions.sendMessage.toString(),
    },
  ],
);

void main() {
  group('normalize', () {
    test('keeps every supported action', () {
      for (final action in [
        MessageQuickAction.none,
        MessageQuickAction.reply,
        MessageQuickAction.edit,
        MessageQuickAction.delete,
      ]) {
        expect(MessageQuickAction.normalize(action, 'fallback'), action);
      }
    });

    test('falls back for unknown, missing and non-string values', () {
      expect(MessageQuickAction.normalize(null, 'reply'), 'reply');
      expect(MessageQuickAction.normalize('pin', 'reply'), 'reply');
      expect(MessageQuickAction.normalize(3, 'reply'), 'reply');
    });
  });

  group('resolve', () {
    test('defaults to reply and edit', () {
      expect(MessageQuickAction.resolve(null, null), ['reply', 'edit']);
    });

    test('drops a duplicate secondary action', () {
      expect(
        MessageQuickAction.resolve(
          MessageQuickAction.reply,
          MessageQuickAction.reply,
        ),
        [MessageQuickAction.reply],
      );
    });

    test('drops disabled slots', () {
      expect(
        MessageQuickAction.resolve(
          MessageQuickAction.none,
          MessageQuickAction.delete,
        ),
        [MessageQuickAction.delete],
      );
      expect(
        MessageQuickAction.resolve(MessageQuickAction.none, 'nope'),
        [MessageQuickAction.edit],
      );
    });
  });

  group('options', () {
    test('disables the action already used by the other slot', () {
      final options = MessageQuickAction.options(other: MessageQuickAction.edit);

      expect(options.map((o) => o.value), [
        MessageQuickAction.none,
        MessageQuickAction.reply,
        MessageQuickAction.edit,
        MessageQuickAction.delete,
      ]);
      expect(
        options
            .firstWhere((o) => o.value == MessageQuickAction.edit)
            .disabled,
        isTrue,
      );
      expect(
        options
            .firstWhere((o) => o.value == MessageQuickAction.reply)
            .disabled,
        isFalse,
      );
    });

    test('enables every action when the other slot is none', () {
      final options = MessageQuickAction.options(
        other: MessageQuickAction.none,
      );

      expect(options.every((o) => !o.disabled), isTrue);
    });
  });

  group('iconFor', () {
    test('returns an icon for the actionable entries', () {
      expect(
        MessageQuickAction.iconFor(MessageQuickAction.reply),
        isNotEmpty,
      );
      expect(MessageQuickAction.iconFor(MessageQuickAction.edit), isNotEmpty);
      expect(
        MessageQuickAction.iconFor(MessageQuickAction.delete),
        isNotEmpty,
      );
    });

    test('returns no icon for none and unknown actions', () {
      expect(MessageQuickAction.iconFor(MessageQuickAction.none), isEmpty);
      expect(MessageQuickAction.iconFor('unknown'), isEmpty);
    });
  });

  group('isAllowed', () {
    final chat = _groupChat();

    test('never allows actions on system or pending messages', () {
      final system = _message(type: 'system');
      final pending = _message(status: 'PENDING_SEND');

      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.reply,
          message: system,
          chat: chat,
          localUserUUID: 'me',
        ),
        isFalse,
      );
      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.delete,
          message: pending,
          chat: chat,
          localUserUUID: 'me',
        ),
        isFalse,
      );
    });

    test('allows reply when the user may send in the sub', () {
      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.reply,
          message: _message(userUUID: 'other'),
          chat: chat,
          localUserUUID: 'me',
        ),
        isTrue,
      );
    });

    test('only allows edit on own messages', () {
      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.edit,
          message: _message(userUUID: 'me'),
          chat: chat,
          localUserUUID: 'me',
        ),
        isTrue,
      );
      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.edit,
          message: _message(userUUID: 'other'),
          chat: chat,
          localUserUUID: 'me',
        ),
        isFalse,
      );
    });

    test('allows delete on own and lower-level messages', () {
      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.delete,
          message: _message(userUUID: 'me'),
          chat: chat,
          localUserUUID: 'me',
        ),
        isTrue,
      );
      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.delete,
          message: _message(userUUID: 'other'),
          chat: chat,
          localUserUUID: 'me',
        ),
        isTrue,
      );
    });

    test('denies unmanageable and unknown actions', () {
      expect(
        MessageQuickAction.isAllowed(
          action: 'pin',
          message: _message(),
          chat: chat,
          localUserUUID: 'me',
        ),
        isFalse,
      );
      expect(
        MessageQuickAction.isAllowed(
          action: MessageQuickAction.delete,
          message: _message(userUUID: 'other'),
          chat: chat,
          localUserUUID: 'other',
        ),
        isTrue,
      );
    });
  });
}
