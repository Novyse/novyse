import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_loading.dart';

void main() {
  test('MessageCursor compares by createdAt and id', () {
    const a = MessageCursor(createdAt: '2026-01-01T10:00:00.000Z', id: 1);
    const b = MessageCursor(createdAt: '2026-01-01T10:00:00.000Z', id: 1);
    const otherId = MessageCursor(createdAt: '2026-01-01T10:00:00.000Z', id: 2);
    const otherTime = MessageCursor(
      createdAt: '2026-01-01T10:01:00.000Z',
      id: 1,
    );

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(otherId));
    expect(a, isNot(otherTime));
    expect(a.toString(), contains('2026-01-01T10:00:00.000Z'));
    expect(a.toString(), contains('1'));
  });

  test('MessagePage.empty has no messages or edges', () {
    expect(MessagePage.empty.messages, isEmpty);
    expect(MessagePage.empty.olderCursor, isNull);
    expect(MessagePage.empty.newerCursor, isNull);
    expect(MessagePage.empty.hasOlder, isFalse);
    expect(MessagePage.empty.hasNewer, isFalse);
  });

  test('MessageLoadingConfig exposes defaults and can be overridden', () {
    const defaults = MessageLoadingConfig();
    expect(defaults.pageSize, 50);
    expect(defaults.aroundBefore, 20);
    expect(defaults.aroundAfter, 4);
    expect(defaults.prefetchPixels, 400.0);
    expect(defaults.nearBottomPixels, 80.0);
    expect(defaults.scrollToBottomThreshold, 1.0);
    expect(defaults.readDebounce, const Duration(milliseconds: 400));
    expect(defaults.highlightDuration, const Duration(seconds: 2));
    expect(defaults.jumpScrollDuration, const Duration(milliseconds: 300));
    expect(defaults.bottomScrollDuration, const Duration(milliseconds: 200));
    expect(defaults.searchDebounce, const Duration(milliseconds: 250));

    final plain = ProviderContainer();
    addTearDown(plain.dispose);
    expect(plain.read(messageLoadingConfigProvider).pageSize, 50);

    final custom = ProviderContainer(
      overrides: [
        messageLoadingConfigProvider.overrideWithValue(
          const MessageLoadingConfig(pageSize: 10),
        ),
      ],
    );
    addTearDown(custom.dispose);
    expect(custom.read(messageLoadingConfigProvider).pageSize, 10);
  });
}
