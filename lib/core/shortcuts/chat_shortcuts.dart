import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_action_methods.dart';
import 'package:novyse/core/router/chat_routes.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/shortcuts/shortcuts.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/utils/platform.dart';

/// Chat composer / chat-detail keyboard handling.
///
/// Key bindings come from [ShortcutsCatalog] (`ShortcutContextId.chat`);
/// this class only owns the domain side-effects.
abstract final class ChatKeyboardHandler {
  /// Inserts a newline character at the current selection or end of text,
  /// updating the controller and synchronizing with the chat draft store.
  static void insertNewline(
    TextEditingController controller,
    WidgetRef ref,
    String chatUUID,
  ) {
    final text = controller.text;
    final selection = controller.selection;
    if (selection.isValid &&
        selection.start >= 0 &&
        selection.end <= text.length) {
      final start = selection.start;
      final end = selection.end;
      final newText = text.replaceRange(start, end, '\n');
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: start + 1),
      );
    } else {
      final newText = '$text\n';
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    }
    ref.read(chatDraftProvider(chatUUID).notifier).setText(controller.text);
  }

  /// Evaluates and handles a [KeyEvent] in the chat input context.
  static KeyEventResult handleKeyEvent({
    required KeyEvent event,
    required WidgetRef ref,
    required BuildContext context,
    required String chatUUID,
    required int subID,
    required TextEditingController textController,
    FocusNode? focusNode,
    required VoidCallback onSendMessage,
  }) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }

    final isKeyDown = event is KeyDownEvent;
    final isKeyRepeat = event is KeyRepeatEvent;
    if (!isKeyDown && !isKeyRepeat) {
      return KeyEventResult.ignored;
    }

    if (ShortcutsCatalog.matches(event, ShortcutActionId.chatSend)) {
      final sendWithEnter =
          !isMobile &&
          (ref.read(settingValueProvider('chat.sendWithEnter')) as bool? ??
              true);

      if (sendWithEnter) {
        if (isKeyDown) {
          onSendMessage();
        }
        return KeyEventResult.handled;
      }
      insertNewline(textController, ref, chatUUID);
      return KeyEventResult.handled;
    }

    if (ShortcutsCatalog.matches(event, ShortcutActionId.chatNewline)) {
      insertNewline(textController, ref, chatUUID);
      return KeyEventResult.handled;
    }

    if (ShortcutsCatalog.matches(event, ShortcutActionId.chatEditOrReply)) {
      if (!isKeyDown || textController.text.isNotEmpty) {
        return KeyEventResult.ignored;
      }

      final draftState = ref.read(chatDraftProvider(chatUUID));
      if (draftState.editingMessage != null) {
        return KeyEventResult.ignored;
      }

      final messagesState = ref.read(
        chatMessagesProvider((chatUUID: chatUUID, subID: subID)),
      );
      final lastMessage = messagesState.messages
          .where((m) => !m.isSystem)
          .firstOrNull;
      if (lastMessage == null) {
        return KeyEventResult.ignored;
      }

      final localUserUUID = ref.read(
        userStoreProvider.select((s) => s.localUserUUID),
      );
      final isMine = lastMessage.userUUID == localUserUUID;

      final methods = MessageActionMethods(
        ref: ref,
        context: context,
        chatUUID: chatUUID,
        subID: subID,
      );

      if (isMine) {
        methods.edit(lastMessage);
        final content = lastMessage.content ?? '';
        if (textController.text != content) {
          textController.value = TextEditingValue(
            text: content,
            selection: TextSelection.collapsed(offset: content.length),
          );
        }
      } else {
        methods.reply(lastMessage);
      }

      focusNode?.requestFocus();
      return KeyEventResult.handled;
    }

    if (ShortcutsCatalog.matches(event, ShortcutActionId.chatCancel)) {
      if (!isKeyDown) {
        return KeyEventResult.ignored;
      }

      final draftState = ref.read(chatDraftProvider(chatUUID));
      if (draftState.editingMessage != null) {
        ref.read(chatDraftProvider(chatUUID).notifier).cancelEdit();
        textController.clear();
        return KeyEventResult.handled;
      }

      if (draftState.replyingTo.isNotEmpty) {
        ref.read(chatDraftProvider(chatUUID).notifier).clearReplies();
        return KeyEventResult.handled;
      }

      popOrChats(context);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }
}
