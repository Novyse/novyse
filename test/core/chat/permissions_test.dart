import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/permissions.dart';

void main() {
  group('ChatPermissions', () {
    test('exposes each permission as a distinct bit', () {
      final all = [
        ChatPermissions.readMessage,
        ChatPermissions.sendMessage,
        ChatPermissions.attachFileMessage,
        ChatPermissions.addReactionMessage,
        ChatPermissions.pinMessage,
        ChatPermissions.connectVocal,
        ChatPermissions.speakVocal,
        ChatPermissions.videoVocal,
        ChatPermissions.screenshareVocal,
        ChatPermissions.useActivities,
        ChatPermissions.muteMemberVocal,
        ChatPermissions.deafenMemberVocal,
        ChatPermissions.disableVideoVocal,
        ChatPermissions.moveMemberVocal,
        ChatPermissions.deleteMessage,
        ChatPermissions.muteMember,
        ChatPermissions.kickMember,
        ChatPermissions.banMember,
        ChatPermissions.viewChatLog,
        ChatPermissions.manageInvite,
        ChatPermissions.manageSub,
        ChatPermissions.assignRole,
        ChatPermissions.manageRole,
        ChatPermissions.manageChat,
      ];

      expect(all.toSet().length, all.length);
      expect(
        all.reduce((a, b) => a | b),
        (BigInt.one << all.length) - BigInt.one,
      );
    });
  });

  group('hasPermission', () {
    test('returns false when the member has no roles', () {
      expect(hasPermission(const [], ChatPermissions.readMessage), isFalse);
    });

    test('ignores role entries that are not maps', () {
      expect(
        hasPermission(['admin', 42], ChatPermissions.readMessage),
        isFalse,
      );
    });

    test('accepts numeric, string and BigInt permission values', () {
      final asInt = [
        {'id': 1, 'permission': ChatPermissions.readMessage.toInt()},
      ];
      final asString = [
        {'id': 1, 'permission': ChatPermissions.readMessage.toString()},
      ];
      final asBigInt = [
        {'id': 1, 'permission': ChatPermissions.readMessage},
      ];

      expect(hasPermission(asInt, ChatPermissions.readMessage), isTrue);
      expect(hasPermission(asString, ChatPermissions.readMessage), isTrue);
      expect(hasPermission(asBigInt, ChatPermissions.readMessage), isTrue);
    });

    test('falls back to no permissions for unparsable values', () {
      expect(
        hasPermission([
          {'id': 1, 'permission': 'not-a-number'},
        ], ChatPermissions.readMessage),
        isFalse,
      );
    });

    test('unions the permissions of every role', () {
      final roles = [
        {'id': 1, 'permission': ChatPermissions.readMessage.toInt()},
        {'id': 2, 'permission': ChatPermissions.sendMessage.toInt()},
      ];

      expect(
        hasPermission(
          roles,
          ChatPermissions.readMessage | ChatPermissions.sendMessage,
        ),
        isTrue,
      );
    });

    test('requires the whole mask, not just one bit', () {
      final roles = [
        {'id': 1, 'permission': ChatPermissions.readMessage.toInt()},
      ];

      expect(
        hasPermission(
          roles,
          ChatPermissions.readMessage | ChatPermissions.sendMessage,
        ),
        isFalse,
      );
    });

    test('strips message write permissions on ANNOUNCE channels', () {
      final member = [
        {
          'id': DefaultRoles.user,
          'permission':
              (ChatPermissions.readMessage |
                      ChatPermissions.sendMessage |
                      ChatPermissions.attachFileMessage)
                  .toInt(),
        },
      ];

      expect(
        hasPermission(member, ChatPermissions.readMessage, 'ANNOUNCE'),
        isTrue,
      );
      expect(
        hasPermission(member, ChatPermissions.sendMessage, 'ANNOUNCE'),
        isFalse,
      );
      expect(
        hasPermission(member, ChatPermissions.attachFileMessage, 'ANNOUNCE'),
        isFalse,
      );
    });

    test('keeps message write permissions for admins on ANNOUNCE', () {
      final admin = [
        {
          'id': DefaultRoles.admin,
          'permission': ChatPermissions.sendMessage.toInt(),
        },
      ];

      expect(
        hasPermission(admin, ChatPermissions.sendMessage, 'ANNOUNCE'),
        isTrue,
      );
    });

    test('does not restrict unknown sub types', () {
      final member = [
        {
          'id': DefaultRoles.user,
          'permission': ChatPermissions.sendMessage.toInt(),
        },
      ];

      expect(hasPermission(member, ChatPermissions.sendMessage, 'TEXT'), isTrue);
    });
  });

  group('getEffectiveLevel', () {
    test('returns the highest level among the roles', () {
      final roles = [
        {'id': 1, 'level': 10},
        {'id': 2, 'level': 90},
        {'id': 3, 'level': 25},
      ];

      expect(getEffectiveLevel(roles), 90);
    });

    test('parses string levels and ignores malformed entries', () {
      final roles = [
        {'id': 1, 'level': '30'},
        {'id': 2, 'level': 'high'},
        'invalid',
      ];

      expect(getEffectiveLevel(roles), 30);
    });

    test('returns zero for an empty role list', () {
      expect(getEffectiveLevel(const []), 0);
    });
  });
}
