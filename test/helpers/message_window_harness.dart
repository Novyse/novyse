import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_loading.dart' as loading;
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Shared fixture for the message window tests.
late AppDatabase db;

typedef MessageWindowKey = ({String chatUUID, int subID});
const messageWindowKey = (chatUUID: 'chat-1', subID: 0);

Map<String, dynamic> raw(
  int id, {
  String user = 'u2',
  String? content,
  String? tempId,
}) => {
  'id': id,
  'chatUUID': 'chat-1',
  'subID': 0,
  'userUUID': user,
  'content': content ?? 'message $id',
  'created_at': DateTime.utc(2026, 1, 1, 10, id).toIso8601String(),
  'tempId': ?tempId,
};

class TestUsers extends UserNotifier {
  TestUsers(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

class TestChats extends ChatListNotifier {
  static final reads = <String>[];

  @override
  ChatListState build() => const ChatListState();

  @override
  Future<void> init() async {}

  @override
  void applyRead(String chatUUID, int subID, int messageID, int count) {
    reads.add('$chatUUID:$subID:$messageID:$count');
  }
}

class GatedAdapter implements HttpClientAdapter {
  GatedAdapter(this.inner);

  final HttpClientAdapter inner;
  Completer<void>? gate;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    return inner.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {
    inner.close(force: force);
  }
}

void setUpMessageWindowTestsAll() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  db = AppDatabase.instance;
}

Future<void> setUpMessageWindowTests() async {
  await db.initialize(inMemory: true);
  await db.chat.add({'uuid': 'chat-1', 'name': 'Chat', 'type': 'GROUP'});
}

Future<void> tearDownMessageWindowTests() async {
  setApiGatewayForTesting(null);
  if (db.isOpen) await db.close();
}

Future<void> insert(
  int id, {
  String user = 'u2',
  String? content,
  String? createdAt,
  String chatUUID = 'chat-1',
  int subID = 0,
}) async {
  await db.message.add({
    'id': id,
    'chatUUID': chatUUID,
    'subID': subID,
    'senderUUID': user,
    'content': content ?? 'message $id',
    'created_at':
        createdAt ?? DateTime.utc(2026, 1, 1, 10, id).toIso8601String(),
  });
}

Future<void> seed(int count, {String user = 'u2'}) async {
  for (var i = 1; i <= count; i++) {
    await insert(i, user: user);
  }
}

Future<void> reopen() async {
  await db.initialize(inMemory: true);
  await db.clear();
  await db.chat.add({'uuid': 'chat-1', 'name': 'Chat', 'type': 'GROUP'});
}

ProviderContainer container({
  UserStoreState users = const UserStoreState(localUserUUID: 'me'),
}) {
  TestChats.reads.clear();
  final c = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      loading.messageLoadingConfigProvider.overrideWithValue(
        const loading.MessageLoadingConfig(
          pageSize: 3,
          aroundBefore: 2,
          aroundAfter: 1,
        ),
      ),
      userStoreProvider.overrideWith(() => TestUsers(users)),
      chatListProvider.overrideWith(TestChats.new),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

MessageListNotifier notifier(
  ProviderContainer c, [
  MessageWindowKey key = messageWindowKey,
]) => c.read(chatMessagesProvider(key).notifier);

MessageListState state(
  ProviderContainer c, [
  MessageWindowKey key = messageWindowKey,
]) => c.read(chatMessagesProvider(key));

List<int> ids(MessageListState s) =>
    s.messages.map((m) => int.parse(m.id.toString())).toList();

Future<void> flush() async {
  await Future<void>.delayed(const Duration(milliseconds: 20));
}
