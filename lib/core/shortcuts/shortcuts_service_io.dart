import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:nativeapi/nativeapi.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/shortcuts/shortcuts.dart';
import 'package:novyse/core/utils/platform.dart';

/// Registers [ShortcutKind.system] shortcuts via nativeapi.
abstract final class ShortcutsService {
  static final Map<int, ShortcutDefinition> _byNativeId = {};
  static final List<Shortcut> _handles = [];
  static int? _listenerId;
  static Map<ShortcutActionId, VoidCallback> _actions = {};
  static bool _started = false;

  static bool get isSupported {
    if (kIsWeb || !isDesktop) return false;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    } catch (_) {}
    try {
      return ShortcutManager.instance.isSupported();
    } catch (e) {
      AppLog.warn(LogEvents.uiAction, message: 'shortcut support check failed', err: e);
      return false;
    }
  }

  static Future<void> start({
    required Map<ShortcutActionId, VoidCallback> actions,
  }) async {
    _actions = Map.unmodifiable(actions);
    if (_started) return;
    if (!isSupported) return;

    try {
      const manager = ShortcutManager.instance;
      for (final definition in ShortcutsCatalog.byKind(ShortcutKind.system)) {
        _register(definition);
      }
      if (_handles.isNotEmpty) {
        _listenerId = manager.addListener(_onShortcutEvent);
      }
      _started = true;
    } catch (e) {
      AppLog.error(LogEvents.uiAction, message: 'shortcuts start failed', err: e);
      await stop();
    }
  }

  static Future<void> stop() async {
    _actions = {};
    try {
      for (final handle in _handles) {
        try {
          ShortcutManager.instance.unregisterWithId(handle.id);
          handle.dispose();
        } catch (e) {
          AppLog.warn(LogEvents.uiAction, message: 'shortcut unregister failed', err: e);
        }
      }
    } finally {
      _handles.clear();
      _byNativeId.clear();
      _removeListener();
      _started = false;
    }
  }

  static void _register(ShortcutDefinition definition) {
    const manager = ShortcutManager.instance;
    final accelerator = ShortcutsCatalog.toNativeAccelerator(
      definition.accelerator,
    );
    final handle = manager.registerWithOptions(
      ShortcutOptions(
        accelerator: accelerator,
        description: definition.description,
        scope: ShortcutScope.global,
        enabled: true,
      ),
    );
    if (handle == null) {
      AppLog.warn(LogEvents.uiAction, message: 'shortcut register failed', data: <String, Object?>{'action': definition.id});
      return;
    }
    _handles.add(handle);
    _byNativeId[handle.id] = definition;
    AppLog.debug(LogEvents.uiAction, message: 'shortcut registered', data: <String, Object?>{'action': definition.id});
  }

  static void _removeListener() {
    final id = _listenerId;
    if (id == null) return;
    try {
      ShortcutManager.instance.removeListener(id);
    } catch (e) {
      AppLog.warn(LogEvents.uiAction, message: 'shortcut listener remove failed', err: e);
    }
    _listenerId = null;
  }

  static Future<void> _onShortcutEvent(ShortcutEvent event) async {
    if (event is! ShortcutActivatedEvent) return;
    final definition = _byNativeId[event.shortcutId];
    if (definition == null) return;
    final callback = _actions[definition.action];
    if (callback == null) {
      AppLog.warn(LogEvents.uiAction, message: 'shortcut without handler', data: <String, Object?>{'action': definition.action});
      return;
    }
    try {
      callback();
    } catch (e) {
      AppLog.error(LogEvents.uiAction, message: 'shortcut action failed', data: <String, Object?>{'action': definition.action}, err: e);
    }
  }
}
