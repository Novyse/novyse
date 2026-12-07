import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/ui/components/window/desktop_window_controller.dart';

part 'fixed_shortcuts.dart';
part 'user_shortcuts.dart';

// ---------------------------------------------------------------------------
// Model
// ---------------------------------------------------------------------------

enum ShortcutActionId {
  toggleMic,
  closeWindow,
  chatSend,
  chatNewline,
  chatEditOrReply,
  chatCancel,
  mediaPrevious,
  mediaNext,
  mediaClose,
}

/// Where a shortcut is active.
enum ShortcutKind {
  /// OS-wide via nativeapi (works even when Novyse is unfocused).
  system,

  /// App-wide Flutter shortcut while Novyse has focus.
  app,

  /// Only while a specific UI context is focused / open.
  context,
}

enum ShortcutContextId { chat, mediaViewer }

class ShortcutDefinition {
  const ShortcutDefinition({
    required this.id,
    required this.action,
    required this.accelerator,
    required this.description,
    required this.kind,
    this.context,
  }) : assert(
         kind != ShortcutKind.context || context != null,
         'context is required for ShortcutKind.context',
       );

  final String id;
  final ShortcutActionId action;
  final String accelerator;
  final String description;
  final ShortcutKind kind;
  final ShortcutContextId? context;
}

// ---------------------------------------------------------------------------
// Catalog helpers + accelerator parsing
// ---------------------------------------------------------------------------

abstract final class ShortcutsCatalog {
  static List<ShortcutDefinition>? _cache;

  static List<ShortcutDefinition> get all =>
      _cache ??= [...fixedShortcuts, ...userShortcutDefaults];

  @visibleForTesting
  static void debugResetCache() => _cache = null;

  static List<ShortcutDefinition> byKind(ShortcutKind kind) =>
      all.where((d) => d.kind == kind).toList(growable: false);

  static List<ShortcutDefinition> byContext(ShortcutContextId context) => all
      .where((d) => d.kind == ShortcutKind.context && d.context == context)
      .toList(growable: false);

  static ShortcutDefinition? byAction(ShortcutActionId action) {
    for (final definition in all) {
      if (definition.action == action) return definition;
    }
    return null;
  }

  static bool matches(KeyEvent event, ShortcutActionId action) {
    final definition = byAction(action);
    if (definition == null) return false;
    return _parse(definition.accelerator).matchesEvent(event);
  }

  static Map<ShortcutActivator, VoidCallback> appBindings({
    required Map<ShortcutActionId, VoidCallback> actions,
  }) => _bindingsFor(byKind(ShortcutKind.app), actions: actions);

  static Map<ShortcutActivator, VoidCallback> contextBindings(
    ShortcutContextId context, {
    required Map<ShortcutActionId, VoidCallback> actions,
  }) => _bindingsFor(byContext(context), actions: actions);

  static Map<ShortcutActivator, VoidCallback> _bindingsFor(
    Iterable<ShortcutDefinition> definitions, {
    required Map<ShortcutActionId, VoidCallback> actions,
  }) {
    final map = <ShortcutActivator, VoidCallback>{};
    for (final definition in definitions) {
      final callback = actions[definition.action];
      if (callback == null) continue;
      for (final activator in _parse(definition.accelerator).toActivators()) {
        map[activator] = callback;
      }
    }
    return map;
  }

  static String toNativeAccelerator(String accelerator) {
    final parsed = _parse(accelerator);
    final parts = <String>[];
    if (parsed.controlOrMeta || parsed.control) parts.add('Ctrl');
    if (parsed.shift) parts.add('Shift');
    if (parsed.alt) parts.add('Alt');
    if (parsed.meta && !parsed.controlOrMeta) parts.add('Meta');
    parts.add(_nativeKeyName(parsed.key));
    return parts.join('+');
  }

  static _ParsedAccelerator _parse(String accelerator) {
    final parts = accelerator
        .split('+')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      throw FormatException('Empty accelerator', accelerator);
    }

    var control = false;
    var shift = false;
    var alt = false;
    var meta = false;
    var controlOrMeta = false;
    LogicalKeyboardKey? key;

    for (final part in parts) {
      final lower = part.toLowerCase();
      switch (lower) {
        case 'ctrl':
        case 'control':
          control = true;
        case 'shift':
          shift = true;
        case 'alt':
        case 'option':
          alt = true;
        case 'meta':
        case 'cmd':
        case 'command':
        case 'win':
        case 'super':
          meta = true;
        case 'ctrlormeta':
        case 'controlormeta':
        case 'cmdorctrl':
        case 'primary':
          controlOrMeta = true;
        default:
          key = _letterKey(lower) ?? _namedKeys[lower];
          if (key == null) {
            throw FormatException('Unknown key "$part"', accelerator);
          }
      }
    }

    if (key == null) {
      throw FormatException('Missing key in accelerator', accelerator);
    }

    return _ParsedAccelerator(
      key: key,
      control: control,
      shift: shift,
      alt: alt,
      meta: meta,
      controlOrMeta: controlOrMeta,
    );
  }

  static String _nativeKeyName(LogicalKeyboardKey key) {
    final label = key.keyLabel;
    if (label.length == 1 && RegExp(r'[A-Za-z]').hasMatch(label)) {
      return label.toUpperCase();
    }
    if (key == LogicalKeyboardKey.enter) return 'Enter';
    if (key == LogicalKeyboardKey.escape) return 'Escape';
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    if (key == LogicalKeyboardKey.arrowUp) return 'Up';
    if (key == LogicalKeyboardKey.arrowDown) return 'Down';
    if (key == LogicalKeyboardKey.arrowLeft) return 'Left';
    if (key == LogicalKeyboardKey.arrowRight) return 'Right';
    final f = RegExp(r'^F(\d{1,2})$').firstMatch(label);
    if (f != null) return 'F${f.group(1)}';
    return label;
  }

  static LogicalKeyboardKey? _letterKey(String lower) => switch (lower) {
    'a' => LogicalKeyboardKey.keyA,
    'b' => LogicalKeyboardKey.keyB,
    'c' => LogicalKeyboardKey.keyC,
    'd' => LogicalKeyboardKey.keyD,
    'e' => LogicalKeyboardKey.keyE,
    'f' => LogicalKeyboardKey.keyF,
    'g' => LogicalKeyboardKey.keyG,
    'h' => LogicalKeyboardKey.keyH,
    'i' => LogicalKeyboardKey.keyI,
    'j' => LogicalKeyboardKey.keyJ,
    'k' => LogicalKeyboardKey.keyK,
    'l' => LogicalKeyboardKey.keyL,
    'm' => LogicalKeyboardKey.keyM,
    'n' => LogicalKeyboardKey.keyN,
    'o' => LogicalKeyboardKey.keyO,
    'p' => LogicalKeyboardKey.keyP,
    'q' => LogicalKeyboardKey.keyQ,
    'r' => LogicalKeyboardKey.keyR,
    's' => LogicalKeyboardKey.keyS,
    't' => LogicalKeyboardKey.keyT,
    'u' => LogicalKeyboardKey.keyU,
    'v' => LogicalKeyboardKey.keyV,
    'w' => LogicalKeyboardKey.keyW,
    'x' => LogicalKeyboardKey.keyX,
    'y' => LogicalKeyboardKey.keyY,
    'z' => LogicalKeyboardKey.keyZ,
    _ => null,
  };

  static final Map<String, LogicalKeyboardKey> _namedKeys = {
    'enter': LogicalKeyboardKey.enter,
    'return': LogicalKeyboardKey.enter,
    'escape': LogicalKeyboardKey.escape,
    'esc': LogicalKeyboardKey.escape,
    'space': LogicalKeyboardKey.space,
    'tab': LogicalKeyboardKey.tab,
    'backspace': LogicalKeyboardKey.backspace,
    'delete': LogicalKeyboardKey.delete,
    'arrowup': LogicalKeyboardKey.arrowUp,
    'up': LogicalKeyboardKey.arrowUp,
    'arrowdown': LogicalKeyboardKey.arrowDown,
    'down': LogicalKeyboardKey.arrowDown,
    'arrowleft': LogicalKeyboardKey.arrowLeft,
    'left': LogicalKeyboardKey.arrowLeft,
    'arrowright': LogicalKeyboardKey.arrowRight,
    'right': LogicalKeyboardKey.arrowRight,
    'f1': LogicalKeyboardKey.f1,
    'f2': LogicalKeyboardKey.f2,
    'f3': LogicalKeyboardKey.f3,
    'f4': LogicalKeyboardKey.f4,
    'f5': LogicalKeyboardKey.f5,
    'f6': LogicalKeyboardKey.f6,
    'f7': LogicalKeyboardKey.f7,
    'f8': LogicalKeyboardKey.f8,
    'f9': LogicalKeyboardKey.f9,
    'f10': LogicalKeyboardKey.f10,
    'f11': LogicalKeyboardKey.f11,
    'f12': LogicalKeyboardKey.f12,
    'f13': LogicalKeyboardKey.f13,
    'f14': LogicalKeyboardKey.f14,
    'f15': LogicalKeyboardKey.f15,
    'f16': LogicalKeyboardKey.f16,
    'f17': LogicalKeyboardKey.f17,
    'f18': LogicalKeyboardKey.f18,
    'f19': LogicalKeyboardKey.f19,
    'f20': LogicalKeyboardKey.f20,
    'f21': LogicalKeyboardKey.f21,
    'f22': LogicalKeyboardKey.f22,
    'f23': LogicalKeyboardKey.f23,
    'f24': LogicalKeyboardKey.f24,
  };
}

class _ParsedAccelerator {
  const _ParsedAccelerator({
    required this.key,
    required this.control,
    required this.shift,
    required this.alt,
    required this.meta,
    required this.controlOrMeta,
  });

  final LogicalKeyboardKey key;
  final bool control;
  final bool shift;
  final bool alt;
  final bool meta;
  final bool controlOrMeta;

  List<SingleActivator> toActivators() {
    if (controlOrMeta) {
      return [
        SingleActivator(key, control: true, shift: shift, alt: alt),
        SingleActivator(key, meta: true, shift: shift, alt: alt),
      ];
    }
    return [
      SingleActivator(
        key,
        control: control,
        shift: shift,
        meta: meta,
        alt: alt,
      ),
    ];
  }

  bool matchesEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    if (!_keyMatches(event.logicalKey)) return false;

    final hw = HardwareKeyboard.instance;
    if (hw.isShiftPressed != shift) return false;
    if (hw.isAltPressed != alt) return false;
    if (controlOrMeta) return hw.isControlPressed || hw.isMetaPressed;
    if (hw.isControlPressed != control) return false;
    if (hw.isMetaPressed != meta) return false;
    return true;
  }

  bool _keyMatches(LogicalKeyboardKey logicalKey) {
    if (logicalKey == key) return true;
    return key == LogicalKeyboardKey.enter &&
        logicalKey == LogicalKeyboardKey.numpadEnter;
  }
}

// ---------------------------------------------------------------------------
// Shared actions
// ---------------------------------------------------------------------------

abstract final class AppShortcuts {
  @visibleForTesting
  static VoidCallback? debugOnCloseApp;

  static void closeApp(WidgetRef ref) {
    if (debugOnCloseApp != null) {
      debugOnCloseApp!();
      return;
    }

    final closeToTray =
        ref.read(settingValueProvider('system.closeToTray')) as bool? ??
        DesktopWindowController.closeToTray;
    DesktopWindowController.closeToTray = closeToTray;
    DesktopWindowController.close(hideToTray: closeToTray);

    if (!DesktopWindowController.isCustomChromeEnabled) {
      SystemNavigator.pop();
    }
  }

  static void closeWithContainer(ProviderContainer container) {
    if (debugOnCloseApp != null) {
      debugOnCloseApp!();
      return;
    }

    final closeToTray =
        container.read(settingValueProvider('system.closeToTray')) as bool? ??
        DesktopWindowController.closeToTray;
    DesktopWindowController.closeToTray = closeToTray;
    DesktopWindowController.close(hideToTray: closeToTray);

    if (!DesktopWindowController.isCustomChromeEnabled) {
      SystemNavigator.pop();
    }
  }
}
