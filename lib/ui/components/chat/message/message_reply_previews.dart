import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';

/// Builds one [MessageReply] preview for each entry in
/// [MessageModel.replyTos] whose target message is loaded.
List<Widget> buildMessageReplyPreviews(
  BuildContext context, {
  required MessageModel message,
  required MessageModel? Function(String chatUUID, int subID, int messageID)?
  getMessage,
  required UserModel? Function(String uuid)? getUser,
  required void Function({
    required String chatUUID,
    required int subID,
    required int messageID,
    int? rangeStart,
    int? rangeEnd,
  })?
  onReplyTap,
}) {
  if (message.replyTos.isEmpty || getMessage == null) return [];

  final widgets = <Widget>[];
  for (final replyTo in message.replyTos) {
    if (replyTo is! Map) continue;
    final chatUUID = (replyTo['chatUUID'] ?? '').toString();
    final subID = _parseInt(replyTo['subID']);
    final messageID = _parseInt(replyTo['messageID']);
    final rangeStart = replyTo['rangeStart'] is num
        ? (replyTo['rangeStart'] as num).toInt()
        : null;
    final rangeEnd = replyTo['rangeEnd'] is num
        ? (replyTo['rangeEnd'] as num).toInt()
        : null;

    final replyMessage = getMessage(chatUUID, subID, messageID);
    if (replyMessage == null) continue;

    final replySender = getUser?.call(replyMessage.userUUID);
    final senderName = replySender?.name ?? context.l10n.chatUnknown;

    widgets.add(
      MessageReply(
        senderName: senderName,
        message: replyMessage,
        chatUUID: chatUUID,
        messageID: messageID,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
        onTap: () {
          onReplyTap?.call(
            chatUUID: chatUUID,
            subID: subID,
            messageID: messageID,
            rangeStart: rangeStart,
            rangeEnd: rangeEnd,
          );
        },
      ),
    );
  }
  return widgets;
}

int _parseInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '0') ?? 0;
}
