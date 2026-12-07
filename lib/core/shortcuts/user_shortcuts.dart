part of 'shortcuts.dart';

/// Defaults for shortcuts the user may remap or disable later (via settings).
///
/// Edit this list to add new customizable shortcuts.
const List<ShortcutDefinition> userShortcutDefaults = [
  ShortcutDefinition(
    id: 'comms.toggleMic',
    action: ShortcutActionId.toggleMic,
    accelerator: 'Ctrl+F12',
    description: 'Toggle microphone mute',
    kind: ShortcutKind.system,
  ),
];
