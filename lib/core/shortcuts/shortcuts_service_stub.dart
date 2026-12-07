import 'package:flutter/foundation.dart';
import 'package:novyse/core/shortcuts/shortcuts.dart';

/// No-op system shortcut registration on web / unsupported targets.
abstract final class ShortcutsService {
  static bool get isSupported => false;

  static Future<void> start({
    required Map<ShortcutActionId, VoidCallback> actions,
  }) async {}

  static Future<void> stop() async {}
}
