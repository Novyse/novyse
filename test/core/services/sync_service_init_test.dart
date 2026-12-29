import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/services/realtime_service.dart';
import 'package:novyse/core/services/sync_service.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/app/network_store.dart';
import 'package:novyse/core/stores/status/status_store.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

class _Net extends NetworkNotifier {
  @override
  NetworkState build() => const NetworkState(isConnected: true);
}

class _FakeSocket extends SocketService {
  _FakeSocket(super.ref);

  bool opened = false;

  @override
  Future<void> open({bool forceRefreshToken = false}) async => opened = true;

  @override
  Future<void> close() async {}
}

final _syncProvider = Provider<SyncService>((ref) => SyncService(ref));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late Map<String, String> storage;
  late AppDatabase db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('novyse_sync');
    storage = {'userUUID': 'me'};
    db = AppDatabase.instance;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => call.method == 'getApplicationSupportDirectory'
              ? tmp.path
              : null,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            final args = Map<String, dynamic>.from(call.arguments as Map);
            switch (call.method) {
              case 'read':
                return storage[args['key']];
              case 'write':
                storage[args['key'] as String] = args['value'] as String;
                return null;
              case 'delete':
                storage.remove(args['key']);
                return null;
              case 'readAll':
                return storage;
              default:
                return null;
            }
          },
        );

    await db.initialize(userUUID: 'me');
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    if (db.isOpen) await db.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          null,
        );
  });

  ProviderContainer container({bool loggedIn = true}) {
    final c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        authProvider.overrideWith((ref) => OnboardingManager(loggedIn)),
        socketServiceProvider.overrideWith((ref) => _FakeSocket(ref)),
        networkProvider.overrideWith(_Net.new),
      ],
    );
    return c;
  }

  test('a logged-out service never initializes', () async {
    final c = container(loggedIn: false);
    addTearDown(c.dispose);

    final service = c.read(_syncProvider);

    expect(await service.ensureInitialized(), isFalse);
    expect(await service.initializeDatabase(), isFalse);
    expect(await service.updateDatabase(), isFalse);
    expect(service.isSyncing, isFalse);
  });

  test('initializes from scratch and marks the account synced', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': {},
              'users': [],
              'chats': [],
              'messages': [],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    final ok = await service.initializeDatabase();

    expect(ok, isTrue);
    expect(c.read(networkProvider).isSynced, isTrue);
    expect(storage['init_me'], 'true');
  });

  test('stores the local user, pinned chats and favorites', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': {
                'user': {'uuid': 'me', 'name': 'Mario', 'eventID': 12},
                'pinnedChats': [
                  {'chatUUID': 'c1', 'position': 0},
                ],
              },
              'users': [
                {'uuid': 'u2', 'name': 'Alice'},
              ],
              'chats': [
                {
                  'uuid': 'c1',
                  'name': 'Team',
                  'type': 'GROUP',
                  'subs': [
                    {'id': 0, 'type': 'TEXT'},
                  ],
                },
              ],
              'messages': [],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    expect(await service.initializeDatabase(), isTrue);
    expect(storage['localUserEventID_me'], '12');
    final users = await db.user.get.all();
    expect(users.firstWhere((u) => u['uuid'] == 'me')['name'], 'Mario');
  });

  test('a refused initialize returns false and clears the flag', () async {
    setApiGatewayForTesting(FakeGateway.failure());
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    expect(await service.initializeDatabase(), isFalse);
    expect(service.isSyncing, isFalse);
    expect(storage.containsKey('init_me'), isFalse);
  });

  test('a transport error during initialize is reported, not thrown', () async {
    setApiGatewayForTesting(FakeGateway.offline());
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    expect(await service.initializeDatabase(), isFalse);
    expect(c.read(networkProvider).isSynced, isFalse);
  });

  test('ensureInitialized runs a delta sync when already initialized', () async {
    storage['init_me'] = 'true';
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': [],
              'users': {'new': []},
              'chats': {'new': [], 'events': []},
              'messages': [],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    final ok = await service.ensureInitialized();

    expect(ok, isTrue);
  });

  test('ensureInitialized initializes from scratch when needed', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': {},
              'users': [],
              'chats': [],
              'messages': [],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    expect(await service.ensureInitialized(), isTrue);
    expect(storage['init_me'], 'true');
  });

  test('delta sync applies chat events and writes rows', () async {
    storage['init_me'] = 'true';
    final events = <Map<String, dynamic>>[
      for (final type in [
        SyncChatEventType.messageEdited,
        SyncChatEventType.reactionAdded,
        SyncChatEventType.reactionRemoved,
        SyncChatEventType.messageDeleted,
        SyncChatEventType.messagePinned,
        SyncChatEventType.messageUnpinned,
        SyncChatEventType.chatRenamed,
        SyncChatEventType.chatPictureChanged,
        SyncChatEventType.subCreated,
        SyncChatEventType.subRenamed,
        SyncChatEventType.subDeleted,
        SyncChatEventType.memberJoined,
        SyncChatEventType.memberLeft,
        SyncChatEventType.messageRead,
      ])
        {
          'id': 3,
          'type': type,
          'chatUUID': 'c1',
          'userUUID': 'u2',
          'createdAt': '2026-01-01T00:00:00.000Z',
          'payload': {
            'messageID': 1,
            'subID': 0,
            'name': 'General',
            'type': 'TEXT',
            'pictureUUID': 'p1',
            'content': 'edited',
            'emoji': '👍',
          },
        },
    ];

    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': [
                {
                  'id': 4,
                  'type': SyncUserEventType.chatPinned,
                  'chatUUID': 'c1',
                  'payload': {'chatUUID': 'c1', 'position': 0},
                },
                {
                  'id': 5,
                  'type': SyncUserEventType.chatUnpinned,
                  'chatUUID': 'c1',
                  'payload': {'chatUUID': 'c1'},
                },
                {
                  'id': 6,
                  'type': SyncUserEventType.messageFavorited,
                  'chatUUID': 'c1',
                  'payload': {
                    'chatUUID': 'c1',
                    'subID': 0,
                    'messageID': 1,
                  },
                },
                {
                  'id': 7,
                  'type': SyncUserEventType.messageUnfavorited,
                  'chatUUID': 'c1',
                  'payload': {
                    'chatUUID': 'c1',
                    'subID': 0,
                    'messageID': 1,
                  },
                },
                {
                  'id': 8,
                  'type': SyncUserEventType.settingUpdated,
                  'payload': {'key': 'unknown.setting', 'value': 1},
                },
              ],
              'users': {
                'new': [
                  {'uuid': 'u2', 'name': 'Alice'},
                ],
                'events': [
                  {
                    'id': 2,
                    'userUUID': 'u2',
                    'payload': {'name': 'Alice B'},
                  },
                ],
              },
              'chats': {
                'new': [
                  {'uuid': 'c1', 'name': 'Team', 'type': 'GROUP'},
                ],
                'events': events,
              },
              'messages': [
                {
                  'id': 1,
                  'chatUUID': 'c1',
                  'subID': 0,
                  'senderUUID': 'u2',
                  'content': 'hello',
                  'createdAt': '2026-01-01T00:00:00.000Z',
                },
              ],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);

    final ok = await c.read(_syncProvider).updateDatabase();

    expect(ok, isTrue);
    expect(storage['localUserEventID_me'], '8');
    expect(c.read(networkProvider).isSynced, isTrue);
  });

  test('a failed delta schedules a retry and returns false', () async {
    storage['init_me'] = 'true';
    setApiGatewayForTesting(FakeGateway.failure());
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    expect(await service.updateDatabase(), isFalse);
    service.cancelRetry();
    expect(service.isSyncing, isFalse);
  });

  test('a refused delta cannot write the event watermark', () async {
    storage['init_me'] = 'true';
    setApiGatewayForTesting(FakeGateway.offline());
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    expect(await service.updateDatabase(), isFalse);
    service.cancelRetry();
    expect(storage['localUserEventID_me'], isNull);
  });

  test('cancelRetry is safe without a pending retry', () {
    final c = container();
    addTearDown(c.dispose);

    c.read(_syncProvider).cancelRetry();
  });

  test('a second call while syncing is skipped', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': {},
              'users': [],
              'chats': [],
              'messages': [],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    final first = service.initializeDatabase();
    final second = await service.initializeDatabase();

    expect(second, isFalse);
    expect(await first, isTrue);
  });

  test('ensureInitialized is skipped while an initialize is running', () async {
    late ProviderContainer c;
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying((options) {
          final status = c
              .read(statusProvider)
              .activeStatuses['sync_status']!;
          final l10n = lookupAppL10n();
          expect(status.titleBuilder!(l10n), isNotEmpty);
          expect(status.contentBuilders!.first(l10n), isNotEmpty);
          return envelope(
            data: {
              'success': true,
              'local': {},
              'users': [],
              'chats': [],
              'messages': [],
            },
          );
        }),
      ),
    );
    c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    final first = service.initializeDatabase();
    final second = await service.ensureInitialized();

    expect(second, isFalse);
    expect(await first, isTrue);
  });

  test('full initialize applies settings, favorites and messages', () async {
    final settingKey = SettingsCatalog.synchronizedKeys.first;
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': {
                'user': {'uuid': 'me', 'name': 'Mario'},
                'settings': {settingKey: SettingsCatalog.defaults[settingKey]},
                'favoriteMessages': [
                  {'chatUUID': 'c1', 'subID': 0, 'messageID': 1},
                ],
              },
              'users': [
                {'uuid': 'u2', 'name': 'Alice'},
              ],
              'chats': [
                {'uuid': 'c1', 'name': 'Team', 'type': 'GROUP'},
              ],
              'messages': [
                {
                  'id': 1,
                  'chatUUID': 'c1',
                  'subID': 0,
                  'senderUUID': 'u2',
                  'content': 'hello',
                  'createdAt': '2026-01-01T00:00:00.000Z',
                },
              ],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);

    expect(await c.read(_syncProvider).initializeDatabase(), isTrue);
    expect(
      await db.message.favorite.isFavorite('c1', 0, 1),
      isTrue,
    );
  });

  test('delta sync tolerates raw payloads and saves synchronized settings', () async {
    storage['init_me'] = 'true';
    final settingKey = SettingsCatalog.synchronizedKeys.first;
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': [
                {
                  'id': 9,
                  'type': 'UNKNOWN',
                  'payload': 'raw',
                },
                {
                  'id': 10,
                  'type': SyncUserEventType.settingUpdated,
                  'payload': {
                    'key': settingKey,
                    'value': SettingsCatalog.defaults[settingKey],
                  },
                },
              ],
              'users': {
                'new': [],
                'events': [
                  {'id': 2, 'userUUID': 'u2', 'payload': 'raw'},
                ],
              },
              'chats': {'new': [], 'events': []},
              'messages': [],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);

    expect(await c.read(_syncProvider).updateDatabase(), isTrue);
    expect(storage['localUserEventID_me'], '10');
  });

  test('a failed delta exposes retry builders and action', () async {
    storage['init_me'] = 'true';
    setApiGatewayForTesting(FakeGateway.failure());
    final c = container();
    addTearDown(c.dispose);
    final service = c.read(_syncProvider);

    expect(await service.updateDatabase(), isFalse);
    final status = c.read(statusProvider).activeStatuses['sync_status']!;
    final l10n = lookupAppL10n();
    expect(status.contentBuilders!.first(l10n), isNotEmpty);
    status.onAction!();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(c.read(statusProvider).activeStatuses['sync_status'], isNotNull);
    service.cancelRetry();
  });

  test('writes the database under the user file', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => envelope(
            data: {
              'success': true,
              'local': {},
              'users': [],
              'chats': [],
              'messages': [],
            },
          ),
        ),
      ),
    );
    final c = container();
    addTearDown(c.dispose);

    await c.read(_syncProvider).initializeDatabase();

    expect(
      File(p.join(tmp.path, AppDatabase.fileNameForUser('me'))).existsSync(),
      isTrue,
    );
  });
}
