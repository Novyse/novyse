import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_actions_service.dart';
import 'package:novyse/core/chat/message_share_service.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/status/status_message_type.dart';
import 'package:novyse/core/stores/status/status_store.dart';

/// Adds all selected messages as replies and clears the selection.
void replyToSelectedMessages(
  WidgetRef ref,
  String chatUUID,
  List<MessageModel> selectedMessages,
) {
  final draft = ref.read(chatDraftProvider(chatUUID).notifier);
  for (final m in selectedMessages) {
    draft.addReply(m);
  }
  draft.clearSelectedMessages();
}

/// Shares the selected messages and clears the selection.
void shareSelectedMessages(
  BuildContext context,
  WidgetRef ref,
  String chatUUID,
  List<MessageModel> selectedMessages,
) {
  final toShare = List<MessageModel>.from(selectedMessages);
  ref.read(chatDraftProvider(chatUUID).notifier).clearSelectedMessages();
  MessageShareService.shareMessages(context, ref, toShare);
}

/// Deletes the selected messages one by one, shows an error status when
/// nothing could be deleted, and clears the selection.
Future<void> deleteSelectedMessages(
  WidgetRef ref,
  String chatUUID,
  List<MessageModel> selectedMessages,
) async {
  final actions = ref.read(messageActionsServiceProvider);
  var deleted = 0;
  for (final m in selectedMessages) {
    final ok = await actions.delete(
      chatUUID: chatUUID,
      subID: m.subID,
      messageID: m.id.toString(),
    );
    if (ok) deleted++;
  }
  if (deleted == 0 && selectedMessages.isNotEmpty) {
    ref
        .read(statusProvider.notifier)
        .showStatus(
          StatusItem(
            id: 'bulk_delete_failed',
            source: StatusSource.general,
            type: StatusMessageType.danger,
            titleBuilder: (l10n) => l10n.statusError,
            contentBuilders: [(l10n) => l10n.messageActionFailed],
            closable: true,
            timeout: const Duration(seconds: 4),
          ),
        );
  }
  ref.read(chatDraftProvider(chatUUID).notifier).clearSelectedMessages();
}
