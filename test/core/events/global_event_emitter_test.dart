import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<List<Map<String, Object?>>> _rows(AppDatabase db, int id) =>
    db.message.db.rawQuery('SELECT * FROM message WHERE id = ?;', [id]);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late GlobalEventEmitter emitter;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    await db.user.add({'uuid': 'u1', 'name': 'Alice'});
    emitter = GlobalEventEmitter(EventBus.instance, db);
  });

  tearDown(() async {
    await db.close();
  });

  Map<String, dynamic> message(int id, {String? tempId}) => {
    'id': id,
    'chatUUID': 'chat-1',
    'subID': 0,
    'senderUUID': 'u1',
    'content': 'hello $id',
    'created_at': '2026-01-02T10:00:00Z',
    'tempId': ?tempId,
  };

  test('named listeners receive, ignore and unregister', () {
    final seen = <dynamic>[];
    void listener(dynamic data) => seen.add(data);
    void throwing(dynamic _) => throw StateError('boom');

    emitter.on('custom', listener);
    emitter.on('custom', throwing);
    emitter.emit('custom', 1);
    emitter.emit('unknown', 2);

    emitter.off('custom', listener);
    emitter.off('custom', listener);
    emitter.emit('custom', 3);

    expect(seen, [1]);
    expect(emitter.bus, isA<EventBus>());
  });

  test('fileDownloaded emits the event', () async {
    final future = EventBus.instance.on<FileDownloadedEvent>().first;
    emitter.fileDownloaded(fileUUID: 'f1', uri: 'https://x/y', duration: 3);

    final event = await future;
    expect(event.fileUUID, 'f1');
    expect(event.uri, 'https://x/y');
    expect(event.duration, 3);
  });

  test(
    'message.add stores the row, drops the temp row and broadcasts',
    () async {
      final newEvent = EventBus.instance.on<MessageNewEvent>().first;
      final named = Completer<dynamic>();
      emitter.on('message:new', named.complete);

      await emitter.message.add(message(7, tempId: 'temp-5'));

      expect((await newEvent).message['id'], 7);
      expect((await named.future)['id'], 7);
      expect(await _rows(db, 7), hasLength(1));
    },
  );

  test('message.failed broadcasts both channels', () async {
    final failed = EventBus.instance.on<MessageFailedEvent>().first;
    final named = Completer<dynamic>();
    emitter.on('message:failed', named.complete);

    await emitter.message.failed('temp-1', 'offline');

    expect((await failed).tempId, 'temp-1');
    expect((await failed).error, 'offline');
    expect((await named.future)['tempId'], 'temp-1');
  });

  test('message.update edits and deletes a message', () async {
    await db.message.add(message(9));
    final updates = <MessageUpdateEvent>[];
    final sub = EventBus.instance.on<MessageUpdateEvent>().listen(updates.add);
    addTearDown(sub.cancel);

    await emitter.message.update('chat-1', 0, '9', 'edit', null, {
      'content': 'edited',
    });
    final rows = await _rows(db, 9);
    expect(rows.single['content'], 'edited');

    await emitter.message.update('chat-1', 0, '9', 'delete', null, {});
    expect(await _rows(db, 9), isEmpty);

    await Future<void>.delayed(Duration.zero);
    expect(updates, hasLength(2));
    expect(updates.first.action, 'edit');
  });

  test(
    'message.update handles the pin, favorite and reaction actions',
    () async {
      await db.message.add(message(10));

      await emitter.message.update('chat-1', 0, '10', 'pin_add', null, {
        'pinnedAt': '2026-01-02T11:00:00Z',
        'userUUID': 'u1',
      });
      await emitter.message.update('chat-1', 0, '10', 'pin_remove', null, {});
      await emitter.message.update('chat-1', 0, '10', 'favorite_add', null, {
        'createdAt': '2026-01-02T11:00:00Z',
      });
      await emitter.message.update(
        'chat-1',
        0,
        '10',
        'favorite_remove',
        null,
        {},
      );
      await emitter.message.update('chat-1', 0, '10', 'reaction_add', null, {
        'reaction': '👍',
        'userUUID': 'u1',
      });
      await emitter.message.update('chat-1', 0, '10', 'reaction_remove', null, {
        'emoji': '👍',
        'user_uuid': 'u1',
      });
      await emitter.message.update('chat-1', 0, '10', 'read', null, {
        'userUUID': 'u1',
      });
      await emitter.message.update('chat-1', 0, '10', 'read', null, {
        'userUUID': '   ',
      });
      await emitter.message.update('chat-1', 0, '10', 'unknown', null, {});

      expect(await db.message.favorite.isFavorite('chat-1', 0, 10), isFalse);
    },
  );

  test('user.profile.update writes the fields and the handle', () async {
    final event = EventBus.instance.on<UserProfileUpdateEvent>().first;

    await emitter.user.profile.update({
      'userUUID': 'u1',
      'name': 'Alice B',
      'surname': 'Bianchi',
      'profilePictureUUID': '',
      'handle': 'aliceb',
      'customization': {'biography': 'hi', 'cardColor': '#fff'},
    }, null);

    final row = (await db.user.get.byUUID('u1'))!;
    expect(row['name'], 'Alice B');
    expect(row['surname'], 'Bianchi');
    expect(row['biography'], 'hi');
    expect(row['profilePictureUUID'], isNull);
    expect(row['handle'], 'aliceb');
    expect((await event).userUUID, 'u1');
  });

  test(
    'user.profile.update ignores an empty user and keeps a picture',
    () async {
      await emitter.user.profile.update({'name': 'nobody'}, null);
      await emitter.user.profile.update({
        'userUUID': 'u1',
        'profilePictureUUID': 'pic-1',
      }, null);

      expect((await db.user.get.byUUID('u1'))!['profilePictureUUID'], 'pic-1');
    },
  );

  test('user.presence.update emits the status', () async {
    final event = EventBus.instance.on<UserPresenceUpdateEvent>().first;
    await emitter.user.presence.update('u1', 'online', '2026-01-02T10:00:00Z');

    final received = await event;
    expect(received.status, 'online');
    expect(received.lastAccessAt, '2026-01-02T10:00:00Z');
  });

  test('user.setting.value.update stores the value', () async {
    final event = EventBus.instance.on<SettingValueUpdateEvent>().first;

    await emitter.user.setting.value.update('theme', 'dark');

    expect((await event).value, 'dark');
  });

  test(
    'user.favorite.update adds and removes, ignoring other actions',
    () async {
      await db.message.add(message(11));

      await emitter.user.favorite.update('chat-1', 0, '11', 'favorite_add', 3, {
        'createdAt': '2026-01-02T10:00:00Z',
      });
      expect(await db.message.favorite.isFavorite('chat-1', 0, 11), isTrue);

      await emitter.user.favorite.update(
        'chat-1',
        0,
        '11',
        'favorite_remove',
        4,
        {'createdAt': '2026-01-02T10:00:00Z'},
      );
      expect(await db.message.favorite.isFavorite('chat-1', 0, 11), isFalse);

      await emitter.user.favorite.update('chat-1', 0, '11', 'nope', 5, {});
    },
  );

  test('the provider returns the global singleton', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(globalEventEmitterProvider),
      same(globalEventEmitter),
    );
  });
}
