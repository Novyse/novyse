import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/shortcuts/shortcuts.dart';
import 'package:novyse/core/shortcuts/shortcuts_service.dart';

/// Wires catalog shortcuts into the app:
/// - [ShortcutKind.system] → [ShortcutsService] (nativeapi)
/// - [ShortcutKind.app] → [CallbackShortcuts] while Novyse has focus
class ShortcutsBinder extends ConsumerStatefulWidget {
  const ShortcutsBinder({
    super.key,
    required this.child,
    this.onCloseApp,
  });

  final Widget child;
  final VoidCallback? onCloseApp;

  @override
  ConsumerState<ShortcutsBinder> createState() => _ShortcutsBinderState();
}

class _ShortcutsBinderState extends ConsumerState<ShortcutsBinder> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        ShortcutsService.start(
          actions: {
            ShortcutActionId.toggleMic: () {
              unawaited(ref.read(commsProvider.notifier).toggleAudio());
            },
          },
        ),
      );
    });
  }

  @override
  void dispose() {
    unawaited(ShortcutsService.stop());
    super.dispose();
  }

  void _closeApp() {
    if (widget.onCloseApp != null) {
      widget.onCloseApp!();
    } else {
      AppShortcuts.closeApp(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: ShortcutsCatalog.appBindings(
        actions: {ShortcutActionId.closeWindow: _closeApp},
      ),
      child: Focus(autofocus: true, child: widget.child),
    );
  }
}
