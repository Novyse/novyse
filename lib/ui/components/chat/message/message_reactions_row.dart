import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_action_methods.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/reactions/reaction_pill.dart';

/// Reaction pills under a message bubble.
class MessageReactionsRow extends ConsumerWidget {
  const MessageReactionsRow({
    super.key,
    required this.message,
    this.alignment = WrapAlignment.start,
    this.getUser,
  });

  final MessageModel message;
  final WrapAlignment alignment;
  final UserModel? Function(String uuid)? getUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (message.reactions.isEmpty) return const SizedBox.shrink();

    final methods = MessageActionMethods(
      ref: ref,
      context: context,
      chatUUID: message.chatUUID,
      subID: message.subID,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        alignment: alignment,
        spacing: 4,
        runSpacing: 4,
        children: message.reactions.whereType<Map>().map((r) {
          final emoji = (r['emoji'] as String?) ?? '';
          final userUUIDs = ((r['userUUIDs'] as List?) ?? [])
              .map((u) => u.toString())
              .toList();

          return ReactionPill(
            emoji: emoji,
            userUUIDs: userUUIDs,
            getUser: getUser,
            onTap: () {
              methods.toggleReaction(message, emoji);
            },
          );
        }).toList(),
      ),
    );
  }
}
