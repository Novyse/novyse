import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_format.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/message_reactions_row.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';

/// Centered pill row for system messages (join, leave, chat created, ...).
class MessageSystemRow extends ConsumerWidget {
  const MessageSystemRow({
    super.key,
    required this.message,
    this.getUser,
    this.onOpenContextMenu,
  });

  final MessageModel message;
  final UserModel? Function(String uuid)? getUser;
  final void Function(Offset position, String? selectedText)?
  onOpenContextMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localUserUUID = ref.watch(
      userStoreProvider.select((s) => s.localUserUUID),
    );
    final text = getSystemMessageText(
      {
        'system_action': message.systemAction,
        'content': message.content ?? '',
      },
      l10n: context.l10n,
      localUserUUID: localUserUUID,
      getUser: (uuid) {
        final user = getUser?.call(uuid);
        if (user == null) return null;
        return {'name': user.name};
      },
    );

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          MessageSystem(
            type: 'system',
            data: text,
            onOpenContextMenu: (pos) {
              onOpenContextMenu?.call(pos, null);
            },
          ),
          if (message.reactions.isNotEmpty)
            MessageReactionsRow(
              message: message,
              alignment: WrapAlignment.center,
              getUser: getUser,
            ),
        ],
      ),
    );
  }
}
