import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/status/status_message_type.dart';
import 'package:novyse/core/stores/status/status_store.dart';

final l10n = lookupAppL10n(const Locale('en'));

StatusItem _item(
  String id, {
  StatusSource source = StatusSource.general,
  StatusMessageType type = StatusMessageType.info,
  Duration? timeout,
}) => StatusItem(
  id: id,
  source: source,
  type: type,
  title: 'Title',
  content: const ['Body'],
  closable: true,
  timeout: timeout,
);

void main() {
  late ProviderContainer container;
  late StatusNotifier notifier;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    notifier = container.read(statusProvider.notifier);
  });

  StatusState state() => container.read(statusProvider);

  test('starts empty', () {
    expect(state().activeStatuses, isEmpty);
    expect(state().primaryStatus, isNull);
    expect(container.read(activeStatusProvider), isNull);
  });

  test('shows and updates an item by id', () {
    notifier.showStatus(_item('a'));
    expect(state().activeStatuses, hasLength(1));

    notifier.showStatus(_item('a', type: StatusMessageType.danger));
    expect(state().activeStatuses['a']?.type, StatusMessageType.danger);
    expect(state().activeStatuses, hasLength(1));
  });

  test('primary status prefers the higher priority source', () {
    notifier.showStatus(_item('general'));
    notifier.showStatus(_item('network', source: StatusSource.network));

    expect(state().primaryStatus?.id, 'network');
    expect(container.read(activeStatusProvider)?.id, 'network');
  });

  test('same-priority items pick the newest', () {
    notifier.showStatus(
      StatusItem(
        id: 'old',
        source: StatusSource.general,
        type: StatusMessageType.info,
        createdAt: DateTime(2026, 1, 1),
      ),
    );
    notifier.showStatus(
      StatusItem(
        id: 'new',
        source: StatusSource.general,
        type: StatusMessageType.info,
        createdAt: DateTime(2026, 1, 2),
      ),
    );

    expect(state().primaryStatus?.id, 'new');
  });

  test('dismiss removes the item and ignores unknown ids', () {
    notifier.showStatus(_item('a'));

    notifier.dismissStatus('missing');
    expect(state().activeStatuses, hasLength(1));

    notifier.dismissStatus('a');
    expect(state().activeStatuses, isEmpty);
  });

  test('a timeout dismisses the item', () async {
    notifier.showStatus(
      _item('a', timeout: const Duration(milliseconds: 10)),
    );
    expect(state().activeStatuses, hasLength(1));

    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(state().activeStatuses, isEmpty);
  });

  test('a non-positive timeout does not schedule anything', () async {
    notifier.showStatus(_item('a', timeout: Duration.zero));

    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(state().activeStatuses, hasLength(1));
  });

  test('replacing an item cancels the previous timer', () async {
    notifier.showStatus(
      _item('a', timeout: const Duration(milliseconds: 20)),
    );
    notifier.showStatus(
      _item('a', timeout: const Duration(milliseconds: 500)),
    );

    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(state().activeStatuses, hasLength(1));
  });

  test('updateProgress ignores unknown items and patches the known one', () {
    notifier.updateProgress('missing', progress: 0.5);

    notifier.showStatus(_item('a'));
    notifier.updateProgress('a', progress: 0.5, message: 'Half');

    final item = state().activeStatuses['a']!;
    expect(item.progress, 0.5);
    expect(item.content, ['Half']);
  });

  test('updateProgress accepts a localized builder', () {
    notifier.showStatus(_item('a'));

    notifier.updateProgress(
      'a',
      messageBuilder: (_) => 'Built',
    );

    expect(
      state().activeStatuses['a']!.contentBuilders!.single(l10n),
      'Built',
    );
  });

  test('updateProgress without a message keeps the builders', () {
    notifier.showStatus(
      StatusItem(
        id: 'a',
        source: StatusSource.general,
        type: StatusMessageType.info,
        contentBuilders: [(_) => 'Old'],
      ),
    );

    notifier.updateProgress('a', progress: 0.25);

    final item = state().activeStatuses['a']!;
    expect(item.contentBuilders!.single(l10n), 'Old');
    expect(item.progress, 0.25);
  });

  test('clearSource drops only the matching source', () {
    notifier.showStatus(_item('a', source: StatusSource.network));
    notifier.showStatus(_item('b', source: StatusSource.general));

    notifier.clearSource(StatusSource.network);

    expect(state().activeStatuses.keys, ['b']);
  });

  test('clearAll empties every status', () {
    notifier.showStatus(_item('a'));
    notifier.showStatus(_item('b'));

    notifier.clearAll();

    expect(state().activeStatuses, isEmpty);
  });

  test('setOffline shows and clears the network banner', () {
    notifier.setOffline(true);
    final item = state().activeStatuses['network_offline']!;
    expect(item.source, StatusSource.network);
    expect(item.titleBuilder!(l10n), l10n.networkOfflineTitle);

    notifier.setOffline(false);
    expect(state().activeStatuses, isEmpty);
  });

  test('setSocketStatus covers connected, connecting and disconnected', () {
    notifier.setSocketStatus(isConnected: false, isConnecting: true);
    var item = state().activeStatuses['socket_status']!;
    expect(item.type, StatusMessageType.warning);
    expect(item.titleBuilder!(l10n), l10n.socketConnectingTitle);
    expect(
      item.contentBuilders!.single(l10n),
      l10n.socketConnectingMessage,
    );

    notifier.setSocketStatus(isConnected: false);
    item = state().activeStatuses['socket_status']!;
    expect(item.titleBuilder!(l10n), l10n.socketDisconnectedTitle);

    notifier.setSocketStatus(
      isConnected: false,
      message: 'custom',
      messageBuilder: (_) => 'built',
    );
    item = state().activeStatuses['socket_status']!;
    expect(item.content, ['custom']);
    expect(item.contentBuilders!.single(l10n), 'built');

    notifier.setSocketStatus(isConnected: true);
    expect(state().activeStatuses, isEmpty);
  });

  test('setApiError builds a retryable status', () {
    var retried = false;
    notifier.setApiError(
      'boom',
      onRetry: () => retried = true,
    );

    final item = state().activeStatuses.values.single;
    expect(item.source, StatusSource.apiGateway);
    expect(item.titleBuilder!(l10n), l10n.apiErrorTitle);
    expect(item.content, ['boom']);
    expect(item.actionLabelBuilder!(l10n), l10n.retry);

    item.onAction!();
    expect(retried, isTrue);
  });

  test('setApiError honours custom titles and builders', () {
    notifier.setApiError(
      'boom',
      title: 'Custom',
      messageBuilder: (_) => 'built',
    );

    final first = state().activeStatuses.values.single;
    expect(first.title, 'Custom');
    expect(first.contentBuilders!.single(l10n), 'built');

    notifier.setApiError('again');
    expect(state().activeStatuses, hasLength(2));
  });

  test('setSyncProgress shows a progress item', () {
    notifier.setSyncProgress(
      title: 'Sync',
      message: 'Step',
      progress: 0.4,
      id: 'custom',
    );

    final item = state().activeStatuses['custom']!;
    expect(item.source, StatusSource.initSync);
    expect(item.title, 'Sync');
    expect(item.content, ['Step']);
    expect(item.progress, 0.4);

    notifier.setSyncProgress(messageBuilder: (_) => 'built', progress: 0.6);
    expect(
      state().activeStatuses['sync_status']!.contentBuilders!.single(l10n),
      'built',
    );
  });

  test('setSyncError builds the countdown and the retry', () {
    var retried = false;
    notifier.setSyncError(
      'failed',
      errorBuilder: (_) => 'localized',
      retryCountdown: 5,
      onRetry: () => retried = true,
    );

    final item = state().activeStatuses['sync_status']!;
    expect(item.type, StatusMessageType.danger);
    expect(item.titleBuilder!(l10n), l10n.syncErrorTitle);
    expect(item.contentBuilders, hasLength(2));
    expect(item.contentBuilders!.last(l10n), l10n.syncRetryCountdown(5));
    expect(item.actionLabelBuilder!(l10n), l10n.retry);
    item.onAction!();
    expect(retried, isTrue);

    notifier.setSyncError('plain');
    final plain = state().activeStatuses['sync_status']!;
    expect(plain.content, ['plain']);
    expect(plain.contentBuilders, isNull);
    expect(plain.actionLabelBuilder, isNull);
  });

  test('StatusItem.copyWith keeps the untouched fields', () {
    final item = _item('a');

    final copy = item.copyWith(progress: 0.5);

    expect(copy.id, 'a');
    expect(copy.title, 'Title');
    expect(copy.content, ['Body']);
    expect(copy.closable, isTrue);
    expect(copy.progress, 0.5);
  });

  test('disposing the container cancels the timers', () async {
    final local = ProviderContainer();
    local.read(statusProvider.notifier).showStatus(
      _item('a', timeout: const Duration(milliseconds: 5)),
    );

    local.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    // The disposed container no longer exposes the provider.
    expect(() => local.read(statusProvider), throwsStateError);
  });
}
