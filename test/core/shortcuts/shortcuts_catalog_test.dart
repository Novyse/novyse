import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/shortcuts/shortcuts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  KeyDownEvent down(LogicalKeyboardKey key, [PhysicalKeyboardKey? physical]) =>
      KeyDownEvent(
        timeStamp: Duration.zero,
        logicalKey: key,
        physicalKey: physical ?? PhysicalKeyboardKey.keyA,
      );

  group('catalog', () {
    test('lists the fixed and user defaults, cached', () {
      final first = ShortcutsCatalog.all;
      final second = ShortcutsCatalog.all;

      expect(first, hasLength(9));
      expect(identical(first, second), isTrue);
      expect(first.map((d) => d.id).toSet(), hasLength(9));

      ShortcutsCatalog.debugResetCache();
      final fresh = ShortcutsCatalog.all;
      expect(identical(fresh, first), isFalse);
      expect(fresh.map((d) => d.id), first.map((d) => d.id));
    });

    test('filters by kind', () {
      final system = ShortcutsCatalog.byKind(ShortcutKind.system);
      final app = ShortcutsCatalog.byKind(ShortcutKind.app);
      final context = ShortcutsCatalog.byKind(ShortcutKind.context);

      expect(system.map((d) => d.id), ['comms.toggleMic']);
      expect(app.map((d) => d.id), ['window.close']);
      expect(context, hasLength(7));
      expect(system.length + app.length + context.length, 9);
    });

    test('filters by context', () {
      final chat = ShortcutsCatalog.byContext(ShortcutContextId.chat);
      final media = ShortcutsCatalog.byContext(ShortcutContextId.mediaViewer);

      expect(chat.map((d) => d.id), [
        'chat.send',
        'chat.newline',
        'chat.editOrReply',
        'chat.cancel',
      ]);
      expect(media.map((d) => d.id), [
        'media.previous',
        'media.next',
        'media.close',
      ]);
      expect(chat.every((d) => d.kind == ShortcutKind.context), isTrue);
    });

    test('finds every action exactly once', () {
      for (final action in ShortcutActionId.values) {
        final definition = ShortcutsCatalog.byAction(action);

        expect(definition, isNotNull, reason: 'missing $action');
        expect(definition!.action, action);
      }
    });
  });

  group('bindings', () {
    test('maps an app accelerator to both platform variants', () {
      var calls = 0;
      final bindings = ShortcutsCatalog.appBindings(
        actions: {
          ShortcutActionId.closeWindow: () => calls++,
        },
      );

      expect(bindings, hasLength(2));
      expect(bindings.values.every((cb) => cb == bindings.values.first), isTrue);
      for (final callback in bindings.values) {
        callback();
      }
      expect(calls, 2);
    });

    test('maps only the requested actions', () {
      final bindings = ShortcutsCatalog.contextBindings(
        ShortcutContextId.chat,
        actions: {
          ShortcutActionId.chatSend: () {},
          ShortcutActionId.chatCancel: () {},
        },
      );

      expect(bindings, hasLength(2));
      final keys = bindings.keys.cast<SingleActivator>().map((a) => a.trigger);
      expect(keys.toSet(), {
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.escape,
      });
    });

    test('returns an empty map without callbacks', () {
      expect(
        ShortcutsCatalog.contextBindings(
          ShortcutContextId.mediaViewer,
          actions: const {},
        ),
        isEmpty,
      );
      expect(
        ShortcutsCatalog.appBindings(actions: const {}),
        isEmpty,
      );
    });
  });

  group('toNativeAccelerator', () {
    test('formats the catalog accelerators', () {
      expect(ShortcutsCatalog.toNativeAccelerator('CtrlOrMeta+W'), 'Ctrl+W');
      expect(ShortcutsCatalog.toNativeAccelerator('Shift+Enter'), 'Shift+Enter');
      expect(ShortcutsCatalog.toNativeAccelerator('ArrowUp'), 'Up');
      expect(ShortcutsCatalog.toNativeAccelerator('ArrowLeft'), 'Left');
      expect(ShortcutsCatalog.toNativeAccelerator('ArrowRight'), 'Right');
      expect(ShortcutsCatalog.toNativeAccelerator('Escape'), 'Escape');
      expect(ShortcutsCatalog.toNativeAccelerator('Ctrl+F12'), 'Ctrl+F12');
    });

    test('normalises aliases and keeps modifier order', () {
      expect(ShortcutsCatalog.toNativeAccelerator('primary+shift+a'), 'Ctrl+Shift+A');
      expect(ShortcutsCatalog.toNativeAccelerator('Alt+Option+A'), 'Alt+A');
      expect(ShortcutsCatalog.toNativeAccelerator('Meta+K'), 'Meta+K');
      expect(ShortcutsCatalog.toNativeAccelerator('cmdorctrl+space'), 'Ctrl+Space');
      expect(ShortcutsCatalog.toNativeAccelerator('Tab'), 'Tab');
      expect(ShortcutsCatalog.toNativeAccelerator('F5'), 'F5');
    });

    test('rejects malformed accelerators', () {
      expect(
        () => ShortcutsCatalog.toNativeAccelerator(''),
        throwsFormatException,
      );
      expect(
        () => ShortcutsCatalog.toNativeAccelerator('Ctrl+Banana'),
        throwsFormatException,
      );
      expect(
        () => ShortcutsCatalog.toNativeAccelerator('Ctrl+Shift'),
        throwsFormatException,
      );
    });
  });

  group('matches', () {
    test('ignores key up events', () {
      const event = KeyUpEvent(
        timeStamp: Duration.zero,
        logicalKey: LogicalKeyboardKey.enter,
        physicalKey: PhysicalKeyboardKey.enter,
      );

      expect(ShortcutsCatalog.matches(event, ShortcutActionId.chatSend), isFalse);
    });

    test('matches a bare key with no modifiers', () {
      expect(
        ShortcutsCatalog.matches(down(LogicalKeyboardKey.enter), ShortcutActionId.chatSend),
        isTrue,
      );
      expect(
        ShortcutsCatalog.matches(down(LogicalKeyboardKey.escape), ShortcutActionId.chatCancel),
        isTrue,
      );
      expect(
        ShortcutsCatalog.matches(down(LogicalKeyboardKey.arrowUp), ShortcutActionId.chatEditOrReply),
        isTrue,
      );
    });

    test('accepts the numpad enter for the same action', () {
      expect(
        ShortcutsCatalog.matches(
          down(LogicalKeyboardKey.numpadEnter, PhysicalKeyboardKey.numpadEnter),
          ShortcutActionId.chatSend,
        ),
        isTrue,
      );
    });

    test('rejects a different key', () {
      expect(
        ShortcutsCatalog.matches(down(LogicalKeyboardKey.keyQ), ShortcutActionId.chatSend),
        isFalse,
      );
      expect(
        ShortcutsCatalog.matches(down(LogicalKeyboardKey.arrowDown), ShortcutActionId.chatEditOrReply),
        isFalse,
      );
    });

    test('rejects a modified shortcut without its modifier', () {
      expect(
        ShortcutsCatalog.matches(
          down(LogicalKeyboardKey.keyW, PhysicalKeyboardKey.keyW),
          ShortcutActionId.closeWindow,
        ),
        isFalse,
      );
      expect(
        ShortcutsCatalog.matches(
          down(LogicalKeyboardKey.f12, PhysicalKeyboardKey.f12),
          ShortcutActionId.toggleMic,
        ),
        isFalse,
      );
    });
  });
}
