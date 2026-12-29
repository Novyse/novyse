import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/notifications/notification_manager.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/services/realtime_service.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/settings/settings_sync.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/app/network_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/status/status_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

/// Event type constants matching backend definitions.
abstract class SyncChatEventType {
  static const messageEdited = 'MESSAGE_EDITED';
  static const reactionAdded = 'REACTION_ADDED';
  static const reactionRemoved = 'REACTION_REMOVED';
  static const messageDeleted = 'MESSAGE_DELETED';
  static const messagePinned = 'MESSAGE_PINNED';
  static const messageUnpinned = 'MESSAGE_UNPINNED';
  static const subCreated = 'SUB_CREATED';
  static const subRenamed = 'SUB_RENAMED';
  static const subDeleted = 'SUB_DELETED';
  static const memberJoined = 'MEMBER_JOINED';
  static const memberLeft = 'MEMBER_LEFT';
  static const chatRenamed = 'CHAT_RENAMED';
  static const chatPictureChanged = 'CHAT_PICTURE_CHANGED';
  static const messageRead = 'MESSAGE_READ';
}

abstract class SyncUserProfileEventType {
  static const bioChanged = 'BIO_CHANGED';
  static const pictureChanged = 'PICTURE_CHANGED';
  static const bannerChanged = 'BANNER_CHANGED';
  static const nameChanged = 'NAME_CHANGED';
  static const surnameChanged = 'SURNAME_CHANGED';
  static const birthdayChanged = 'BIRTHDAY_CHANGED';
  static const colorChanged = 'COLOR_CHANGED';
  static const handleChanged = 'HANDLE_CHANGED';
}

abstract class SyncUserEventType {
  static const chatPinned = 'CHAT_PINNED';
  static const chatUnpinned = 'CHAT_UNPINNED';
  static const messageFavorited = 'MESSAGE_FAVORITED';
  static const messageUnfavorited = 'MESSAGE_UNFAVORITED';
  static const settingUpdated = 'SETTING_UPDATED';
}

/// Orchestrates full account initialization and delta synchronization.
class SyncService {
  final Ref _ref;
  final FlutterSecureStorage _storage;

  bool _isSyncing = false;
  Timer? _retryTimer;
  int _retryCountdown = 0;

  SyncService(this._ref, [FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  bool get isSyncing => _isSyncing;

  /// Synchronous auth guard: true when the user is logged out.
  /// Reads the in-memory auth state (no async token fetch) so a pending
  /// retry never fires an authenticated request after logout.
  bool get _isLoggedOut => !_ref.read(authProvider);

  /// Public hook to stop a pending retry loop (e.g. on logout).
  void cancelRetry() => _cancelRetry();

  /// UUID of the account being synced
  String get _uuid => _db.currentUserUUID as String;

  Gateway get _gateway => apiGateway;
  AppDatabase get _db => _ref.read(databaseProvider);
  StatusNotifier get _status => _ref.read(statusProvider.notifier);
  NetworkNotifier get _network => _ref.read(networkProvider.notifier);
  SocketService get _socket => _ref.read(socketServiceProvider);
  GlobalEventEmitter get _emitter => _ref.read(globalEventEmitterProvider);

  /// Checks whether initialization is needed and runs either full init or delta sync.
  Future<bool> ensureInitialized() async {
    if (_isSyncing) {
      AppLog.debug(
        LogEvents.netSyncStart,
        message: 'sync skipped: already in progress',
      );
      return false;
    }
    // Never sync when logged out (e.g. after an InvalidSession logout
    // while a retry timer is still pending).
    if (_isLoggedOut) {
      _cancelRetry();
      return false;
    }

    try {
      if (!_db.isOpen) {
        await _db.initialize(
          userUUID: await _storage.read(key: 'userUUID') as String,
        );
      }

      final initVal = await _storage.read(key: 'init_$_uuid');
      if (initVal == 'true') {
        AppLog.debug(LogEvents.netSyncStart, message: 'sync mode: delta');
        return await updateDatabase();
      } else {
        AppLog.debug(LogEvents.netSyncStart, message: 'sync mode: full');
        return await initializeDatabase();
      }
    } catch (e) {
      AppLog.error(
        LogEvents.netSyncError,
        message: 'sync check failed',
        err: e,
      );
      return false;
    }
  }

  /// Full initialization (/user/initialize).
  Future<bool> initializeDatabase() async {
    if (_isSyncing) return false;
    if (_isLoggedOut) {
      _cancelRetry();
      return false;
    }
    _isSyncing = true;
    _cancelRetry();
    final watch = Stopwatch()..start();
    AppLog.info(LogEvents.netSyncStart, message: 'full sync start');

    try {
      _status.setSyncProgress(
        titleBuilder: (l10n) => l10n.syncInitTitle,
        messageBuilder: (l10n) => l10n.syncInitMessage,
        progress: 0.15,
      );

      final res = await _gateway.user.initialize();
      if (res['success'] != true) {
        throw Exception('API /user/initialize returned failure');
      }

      final local = res['local'] as Map<String, dynamic>? ?? {};
      final users = (res['users'] as List<dynamic>?) ?? [];
      final chats = (res['chats'] as List<dynamic>?) ?? [];
      final messages = (res['messages'] as List<dynamic>?) ?? [];

      _status.setSyncProgress(
        titleBuilder: (l10n) => l10n.syncProgressTitle,
        messageBuilder: (l10n) =>
            l10n.syncProgressMessage(chats.length, messages.length),
        progress: 0.45,
      );

      // Re-initialize SQLite database
      await _db.clear();
      await _db.initialize(userUUID: _uuid);

      // 1. Local user info
      final localUser = local['user'];
      if (localUser is Map<String, dynamic>) {
        await _db.user.add(localUser);
        final eventId = localUser['eventID'] ?? localUser['eventId'] ?? 0;
        await _storage.write(
          key: 'localUserEventID_$_uuid',
          value: eventId.toString(),
        );
      }

      // 2. Pinned chats
      final pinnedChats = local['pinnedChats'];
      if (pinnedChats is List) {
        for (final item in pinnedChats) {
          if (item is Map) {
            final chatUUID = item['chatUUID']?.toString() ?? '';
            final pos = (item['position'] as num?)?.toInt() ?? 0;
            if (chatUUID.isNotEmpty) {
              await _db.chat.pin.add(chatUUID, pos);
            }
          }
        }
      }

      // 3. Synchronized settings snapshot (from /user/initialize).
      final settingsSnapshot = local['settings'];
      if (settingsSnapshot is Map) {
        await SettingsSync.applyRemoteValues(
          Map<String, Object?>.from(settingsSnapshot),
        );
      }

      // 3b. Favorite messages (user-scoped, from /user/initialize)
      final favoriteMessages = local['favoriteMessages'];
      if (favoriteMessages is List && favoriteMessages.isNotEmpty) {
        await _db.message.favorite.addMultiple(favoriteMessages);
      }

      // 4. Batch users & chats
      if (users.isNotEmpty) {
        await _db.user.addMultiple(users);
      }
      if (chats.isNotEmpty) {
        await _db.chat.addMultiple(chats);
      }

      _status.setSyncProgress(
        titleBuilder: (l10n) => l10n.syncMessagesTitle,
        messageBuilder: (l10n) => l10n.syncMessagesMessage,
        progress: 0.75,
      );

      // 5. Batch messages
      if (messages.isNotEmpty) {
        await _db.message.addMultiple(messages);
      }

      _status.setSyncProgress(
        titleBuilder: (l10n) => l10n.syncCacheTitle,
        messageBuilder: (l10n) => l10n.syncCacheMessage,
        progress: 0.90,
      );

      // 6. Mark initialized and synced
      await _storage.write(key: 'init_$_uuid', value: 'true');
      _network.setSynced(true);

      // 7. Hydrate in-memory stores (loads local cache & fetches presence).
      await _ref.read(userStoreProvider.notifier).init();
      await _ref.read(chatListProvider.notifier).init();

      _status.dismissStatus('sync_status');

      // Open realtime socket
      await _socket.open();

      // Sync FCM token once session + network are ready. Logout clears the
      // last-confirmed token ([FcmService.unregister]), so after a login
      // this always re-sends it.
      try {
        await NotificationManager.instance.syncPushToken();
      } catch (e) {
        AppLog.warn(
          LogEvents.netSyncError,
          message: 'push token sync failed',
          data: <String, Object?>{'step': 'pushToken'},
          err: e,
        );
      }

      AppLog.info(
        LogEvents.netSyncEnd,
        message: 'full sync end',
        data: <String, Object?>{
          'mode': 'full',
          'count': users.length + chats.length + messages.length,
          'state': 'ok',
          'durationMs': watch.elapsedMilliseconds,
        },
      );

      _isSyncing = false;
      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.netSyncError,
        message: 'full sync failed',
        data: <String, Object?>{
          'mode': 'full',
          'durationMs': watch.elapsedMilliseconds,
        },
        err: e,
      );
      _network.setSynced(false);
      _isSyncing = false;
      if (_isLoggedOut) {
        _cancelRetry();
        return false;
      }
      _status.setSyncError(
        'Initialization failed',
        errorBuilder: (l10n) => l10n.syncErrorInitMessage,
        onRetry: () => initializeDatabase(),
      );
      return false;
    }
  }

  /// Incremental delta sync (/user/update).
  Future<bool> updateDatabase() async {
    if (_isSyncing) return false;
    if (_isLoggedOut) {
      _cancelRetry();
      return false;
    }
    _isSyncing = true;
    _cancelRetry();
    final watch = Stopwatch()..start();
    AppLog.info(LogEvents.netSyncStart, message: 'delta sync start');

    try {
      // Paint the cached chat list from the previous run before waiting on the network
      await _ref.read(userStoreProvider.notifier).init(fetchPresence: false);
      await _ref.read(chatListProvider.notifier).init();

      final userEventId =
          int.tryParse(
            await _storage.read(key: 'localUserEventID_$_uuid') ?? '0',
          ) ??
          0;
      final gatewayLocal = {'eventID': userEventId};

      final allEvents = await _db.user.update.getAllEventsIDs();
      final gatewayChats =
          (allEvents['chats'] as List<dynamic>?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          <Map<String, dynamic>>[];
      final gatewayUsers =
          (allEvents['users'] as List<dynamic>?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          <Map<String, dynamic>>[];

      final res = await _gateway.user.update(
        gatewayLocal,
        gatewayChats,
        gatewayUsers,
      );

      if (res['success'] != true) {
        throw Exception('API /user/update returned failure');
      }

      final users = res['users'];
      final chats = res['chats'];
      final messages = (res['messages'] as List<dynamic>?) ?? [];
      final local = res['local'] as List<dynamic>? ?? [];

      // Bulk inserts below do not emit bus events, so they are tracked to know
      // whether the stores loaded at the start of this sync need a re-read.
      var wroteRows = false;

      // 1. New chats
      if (chats is Map &&
          chats['new'] is List &&
          (chats['new'] as List).isNotEmpty) {
        await _db.chat.addMultiple(chats['new'] as List);
        wroteRows = true;
      }

      // 2. New users
      if (users is Map &&
          users['new'] is List &&
          (users['new'] as List).isNotEmpty) {
        await _db.user.addMultiple(users['new'] as List);
        wroteRows = true;
      }

      // 3. New messages
      if (messages.isNotEmpty) {
        await _db.message.addMultiple(messages);
        wroteRows = true;
      }

      // 4. Chat events
      if (chats is Map && chats['events'] is List) {
        for (final event in chats['events']) {
          if (event is! Map) continue;
          final type = event['type']?.toString();
          final chatUUID = event['chatUUID']?.toString() ?? '';
          final payload = event['payload'] is Map
              ? Map<String, dynamic>.from(event['payload'] as Map)
              : <String, dynamic>{};
          final eventId = (event['id'] as num?)?.toInt() ?? 0;
          final messageId = payload['messageID']?.toString() ?? '';
          final subId = (payload['subID'] as num?)?.toInt() ?? 0;

          switch (type) {
            case SyncChatEventType.messageEdited:
              await _emitter.message.update(
                chatUUID,
                subId,
                messageId,
                'edit',
                eventId,
                payload,
              );
              break;
            case SyncChatEventType.reactionAdded:
              final reactionPayload = Map<String, dynamic>.from(payload);
              reactionPayload['reactedAt'] = event['createdAt'];
              reactionPayload['userUUID'] = event['userUUID'];
              await _emitter.message.update(
                chatUUID,
                subId,
                messageId,
                'reaction_add',
                eventId,
                reactionPayload,
              );
              break;
            case SyncChatEventType.reactionRemoved:
              final reactionPayload = Map<String, dynamic>.from(payload);
              reactionPayload['userUUID'] = event['userUUID'];
              await _emitter.message.update(
                chatUUID,
                subId,
                messageId,
                'reaction_remove',
                eventId,
                reactionPayload,
              );
              break;
            case SyncChatEventType.messageDeleted:
              await _emitter.message.update(
                chatUUID,
                subId,
                messageId,
                'delete',
                eventId,
                payload,
              );
              break;
            case SyncChatEventType.messagePinned:
              final pinPayload = Map<String, dynamic>.from(payload);
              pinPayload['pinnedAt'] = event['createdAt'];
              pinPayload['userUUID'] = event['userUUID'];
              await _emitter.message.update(
                chatUUID,
                subId,
                messageId,
                'pin_add',
                eventId,
                pinPayload,
              );
              break;
            case SyncChatEventType.messageUnpinned:
              await _emitter.message.update(
                chatUUID,
                subId,
                messageId,
                'pin_remove',
                eventId,
                payload,
              );
              break;
            case SyncChatEventType.chatRenamed:
              await _emitter.chat.update(chatUUID, 'rename', eventId, {
                'name': payload['name'],
              });
              break;
            case SyncChatEventType.chatPictureChanged:
              await _emitter.chat.update(chatUUID, 'picture', eventId, {
                'pictureUUID': payload['pictureUUID'],
              });
              break;
            case SyncChatEventType.subCreated:
              await _emitter.chat.update(chatUUID, 'sub_create', eventId, {
                'sub': {
                  'id': payload['subID'],
                  'name': payload['name'],
                  'type': payload['type'],
                  'created_at': event['createdAt'],
                },
              });
              break;
            case SyncChatEventType.subRenamed:
              await _emitter.chat.update(chatUUID, 'sub_rename', eventId, {
                'sub': {'id': payload['subID'], 'name': payload['name']},
              });
              break;
            case SyncChatEventType.subDeleted:
              await _emitter.chat.update(chatUUID, 'sub_delete', eventId, {
                'subID': payload['subID'],
              });
              break;
            case SyncChatEventType.memberJoined:
              await _emitter.chat.member.join(chatUUID, {
                'uuid': event['userUUID'],
              }, eventId);
              break;
            case SyncChatEventType.memberLeft:
              await _emitter.chat.member.leave(chatUUID, {
                'uuid': event['userUUID'],
              });
              break;
            case SyncChatEventType.messageRead:
              await _emitter.message.update(
                chatUUID,
                subId,
                messageId,
                'read',
                eventId,
                {'userUUID': event['userUUID'], 'readAt': event['createdAt']},
              );
              break;
          }
        }
      }

      // 5. User profile events
      if (users is Map && users['events'] is List) {
        for (final event in users['events']) {
          if (event is! Map) continue;
          final userUUID = event['userUUID']?.toString() ?? '';
          final eventId = (event['id'] as num?)?.toInt() ?? 0;
          final payload = event['payload'] is Map
              ? Map<String, dynamic>.from(event['payload'] as Map)
              : <String, dynamic>{};
          payload['userUUID'] = userUUID;

          await _emitter.user.profile.update(payload, eventId);
        }
      }

      // 6. Local user events (chat pins + favorite messages)
      var maxLocalEventID = userEventId;
      for (final event in local) {
        if (event is! Map) continue;
        final type = event['type']?.toString();
        final eventId = (event['id'] as num?)?.toInt() ?? 0;
        if (eventId > maxLocalEventID) maxLocalEventID = eventId;
        final payload = event['payload'] is Map
            ? Map<String, dynamic>.from(event['payload'] as Map)
            : <String, dynamic>{};
        final chatUUID =
            (event['chatUUID'] ?? payload['chatUUID'])?.toString() ?? '';

        switch (type) {
          case SyncUserEventType.chatPinned:
            await _emitter.user.setting.chat.update(
              chatUUID,
              'pin_add',
              eventId,
              payload,
            );
            break;
          case SyncUserEventType.chatUnpinned:
            await _emitter.user.setting.chat.update(
              chatUUID,
              'pin_remove',
              eventId,
              payload,
            );
            break;
          case SyncUserEventType.messageFavorited:
            await _emitter.user.favorite.update(
              payload['chatUUID'] as String? ?? chatUUID,
              payload['subID'] as int,
              payload['messageID'].toString(),
              'favorite_add',
              eventId,
              payload,
            );
            break;
          case SyncUserEventType.messageUnfavorited:
            await _emitter.user.favorite.update(
              payload['chatUUID'] as String? ?? chatUUID,
              payload['subID'] as int,
              payload['messageID'].toString(),
              'favorite_remove',
              eventId,
              payload,
            );
            break;
          case SyncUserEventType.settingUpdated:
            final settingKey = payload['key']?.toString() ?? '';
            final item = SettingsCatalog.findBySettingKey(settingKey);
            if (item != null && item.scope == SettingScope.synchronized) {
              await _emitter.user.setting.value.update(
                settingKey,
                payload['value'],
              );
            }
            break;
        }
      }
      if (maxLocalEventID > userEventId) {
        await _storage.write(
          key: 'localUserEventID_$_uuid',
          value: '$maxLocalEventID',
        );
      }

      // 7. Mark synced before loading in-memory stores
      _network.setSynced(true);

      // 8. Re-read the in-memory stores only when this sync inserted rows;
      // everything else was already applied to them by the event handlers.
      if (wroteRows) {
        await _ref.read(userStoreProvider.notifier).init();
        await _ref.read(chatListProvider.notifier).init();
      }

      _status.dismissStatus('sync_status');
      unawaited(_socket.open());

      AppLog.info(
        LogEvents.netSyncEnd,
        message: 'delta sync end',
        data: <String, Object?>{
          'mode': 'delta',
          'count': messages.length + local.length,
          'state': 'ok',
          'durationMs': watch.elapsedMilliseconds,
        },
      );

      _isSyncing = false;
      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.netSyncError,
        message: 'delta sync failed',
        data: <String, Object?>{
          'mode': 'delta',
          'durationMs': watch.elapsedMilliseconds,
        },
        err: e,
      );
      _network.setSynced(false);
      _isSyncing = false;
      if (_isLoggedOut) {
        _cancelRetry();
        return false;
      }
      _startRetryLoop();
      return false;
    }
  }

  void _startRetryLoop() {
    if (_isLoggedOut) {
      _cancelRetry();
      return;
    }
    _cancelRetry();
    _retryCountdown = 5;
    _status.setSyncError(
      'Sync failed',
      errorBuilder: (l10n) => l10n.syncErrorMessage,
      retryCountdown: _retryCountdown,
      onRetry: () => updateDatabase(),
    );

    _retryTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_isLoggedOut) {
        _cancelRetry();
        return;
      }
      _retryCountdown--;

      if (_retryCountdown > 0) {
        _status.setSyncError(
          'Sync failed',
          errorBuilder: (l10n) => l10n.syncErrorMessage,
          retryCountdown: _retryCountdown,
          onRetry: () => updateDatabase(),
        );
      } else {
        _cancelRetry();
        AppLog.debug(LogEvents.netSyncStart, message: 'delta retry');
        final success = await updateDatabase();
        if (success) {
          AppLog.info(LogEvents.netSyncEnd, message: 'delta retry succeeded');
        }
      }
    });
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryCountdown = 0;
  }

  void dispose() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryCountdown = 0;
  }
}

/// Global provider for [SyncService].
final syncServiceProvider = Provider<SyncService>((ref) {
  final service = SyncService(ref);
  ref.onDispose(service.dispose);
  return service;
});
