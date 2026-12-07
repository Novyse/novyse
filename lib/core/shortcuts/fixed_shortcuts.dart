part of 'shortcuts.dart';

/// Always-on bindings the user cannot disable or remap.
///
/// Edit this list to add/change fixed shortcuts.
const List<ShortcutDefinition> fixedShortcuts = [
  // --- App (Novyse focused) ---
  ShortcutDefinition(
    id: 'window.close',
    action: ShortcutActionId.closeWindow,
    accelerator: 'CtrlOrMeta+W',
    description: 'Close window or hide to tray',
    kind: ShortcutKind.app,
  ),

  // --- Chat ---
  ShortcutDefinition(
    id: 'chat.send',
    action: ShortcutActionId.chatSend,
    accelerator: 'Enter',
    description: 'Send message (or newline if send-with-enter is off)',
    kind: ShortcutKind.context,
    context: ShortcutContextId.chat,
  ),
  ShortcutDefinition(
    id: 'chat.newline',
    action: ShortcutActionId.chatNewline,
    accelerator: 'Shift+Enter',
    description: 'Insert newline in message composer',
    kind: ShortcutKind.context,
    context: ShortcutContextId.chat,
  ),
  ShortcutDefinition(
    id: 'chat.editOrReply',
    action: ShortcutActionId.chatEditOrReply,
    accelerator: 'ArrowUp',
    description: 'Edit last own message or reply to last message',
    kind: ShortcutKind.context,
    context: ShortcutContextId.chat,
  ),
  ShortcutDefinition(
    id: 'chat.cancel',
    action: ShortcutActionId.chatCancel,
    accelerator: 'Escape',
    description: 'Cancel edit/reply or leave chat',
    kind: ShortcutKind.context,
    context: ShortcutContextId.chat,
  ),

  // --- Media viewer ---
  ShortcutDefinition(
    id: 'media.previous',
    action: ShortcutActionId.mediaPrevious,
    accelerator: 'ArrowLeft',
    description: 'Previous media item',
    kind: ShortcutKind.context,
    context: ShortcutContextId.mediaViewer,
  ),
  ShortcutDefinition(
    id: 'media.next',
    action: ShortcutActionId.mediaNext,
    accelerator: 'ArrowRight',
    description: 'Next media item',
    kind: ShortcutKind.context,
    context: ShortcutContextId.mediaViewer,
  ),
  ShortcutDefinition(
    id: 'media.close',
    action: ShortcutActionId.mediaClose,
    accelerator: 'Escape',
    description: 'Close media viewer',
    kind: ShortcutKind.context,
    context: ShortcutContextId.mediaViewer,
  ),
];
