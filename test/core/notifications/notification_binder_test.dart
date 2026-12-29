import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/auth/onboarding_manager.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/notifications/comms_notification_service.dart';
import 'package:novyse/core/notifications/notification_actions.dart';
import 'package:novyse/core/notifications/notification_binder.dart';
import 'package:novyse/core/notifications/notification_bridge.dart';
import 'package:novyse/core/notifications/notification_manager.dart';
import 'package:novyse/core/router/router.dart';
import 'package:novyse/core/services/realtime_service.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

import '../../helpers/fake_notifications.dart';

class _FakeAuth extends OnboardingManager {
  _FakeAuth(super.initial);

  void setLoggedIn(bool value) => state = value;
}

class _FakeActiveChat extends ActiveChatNotifier {
  _FakeActiveChat(this.initial);

  final ActiveChatState initial;

  @override
  ActiveChatState build() => initial;

  void setSelected(String? uuid, {String? contentView}) {
    state = state.copyWith(
      selectedChatUUID: () => uuid,
      contentView: contentView,
    );
  }
}

class _FakeUserStore extends UserNotifier {
  _FakeUserStore(this.initial);

  final UserStoreState initial;

  @override
  UserStoreState build() => initial;
}

class _FakeChatList extends ChatListNotifier {
  _FakeChatList(this.initial);

  final ChatListState initial;

  @override
  ChatListState build() => initial;
}

class _FakeComms extends CommsNotifier {
  final List<String> calls = [];

  @override
  CommsState build() => const CommsState();

  void emitState(CommsState next) => state = next;

  @override
  void syncCommsNotification() => calls.add('sync');

  @override
  Future<void> setAudioEnabled(bool enabled) async =>
      calls.add('audio:$enabled');

  @override
  Future<void> toggleAudio() async => calls.add('toggleAudio');

  @override
  Future<void> setVideoEnabled(bool enabled) async =>
      calls.add('video:$enabled');

  @override
  Future<void> toggleVideo() async => calls.add('toggleVideo');

  @override
  Future<void> leave() async => calls.add('leave');
}

class _FakeSocket implements SocketService {
  @override
  bool get isOpen => true;

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GoRouter _router() {
  final router = GoRouter(
    initialLocation: '/chats/chat-1/2',
    routes: [
      GoRoute(
        path: '/chats/:chatUUID/:subID',
        builder: (context, state) => const Text('detail'),
      ),
      GoRoute(
        path: '/other',
        builder: (context, state) => const Text('other'),
      ),
    ],
  );
  addTearDown(router.dispose);
  return router;
}

typedef _Rig = ({
  ProviderContainer container,
  _FakeAuth auth,
  _FakeActiveChat active,
  _FakeComms comms,
});

Future<_Rig> _pumpBinder(
  WidgetTester tester, {
  bool loggedIn = true,
  ActiveChatState activeState = const ActiveChatState(),
}) async {
  final auth = _FakeAuth(loggedIn);
  final active = _FakeActiveChat(activeState);
  final comms = _FakeComms();
  final users = _FakeUserStore(
    const UserStoreState(
      localUserUUID: 'me',
      users: {
        'u1': UserModel(uuid: 'u1', name: 'Alice'),
      },
    ),
  );
  final chats = _FakeChatList(
    const ChatListState(
      chats: [
        ChatModel(
          uuid: 'chat-1',
          name: 'Team',
          type: 'DM',
          members: [
            {'uuid': 'me', 'is_muted': false},
            {'uuid': 'u1'},
          ],
        ),
        ChatModel(
          uuid: 'chat-muted',
          name: 'Muted',
          type: 'GROUP',
          members: [
            {'uuid': 'me', 'is_muted': true},
          ],
        ),
      ],
    ),
  );
  final router = _router();
  final container = ProviderContainer(
    overrides: [
      authProvider.overrideWith((ref) => auth),
      routerProvider.overrideWithValue(router),
      activeChatProvider.overrideWith(() => active),
      userStoreProvider.overrideWith(() => users),
      chatListProvider.overrideWith(() => chats),
      commsProvider.overrideWith(() => comms),
      socketServiceProvider.overrideWithValue(_FakeSocket()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) =>
            NotificationBinder(child: child ?? const SizedBox.shrink()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container: container, auth: auth, active: active, comms: comms);
}

Map<String, dynamic> _message({
  required String id,
  String content = 'hello',
  int subID = 0,
}) => {
  'id': id,
  'chatUUID': 'chat-1',
  'userUUID': 'u1',
  'content': content,
  'subID': subID,
  'at': '2026-01-01T00:00:00.000Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNotifications notifications;
  final manager = NotificationManager.instance;

  setUp(() async {
    notifications = FakeNotifications.install();
    NotificationBridge.unregister();
    CommsNotificationService.instance.clearHandlers();
    manager.isSocketOpen = null;
    manager.activeChatUUID = null;
    manager.activeChatSubID = null;
    manager.activeChatContentView = null;
    manager.localUserUUID = null;
    manager.getChat = null;
    manager.getUser = null;
    manager.isChatMuted = null;
    manager.setLifecycle(AppLifecycleState.resumed);
    await manager.reset();
    notifications.clearRecords();
  });

  tearDown(() {
    NotificationBridge.unregister();
    CommsNotificationService.instance.clearHandlers();
    manager.setLifecycle(AppLifecycleState.resumed);
    manager.isSocketOpen = null;
    manager.activeChatUUID = null;
    manager.activeChatSubID = null;
    manager.activeChatContentView = null;
    manager.localUserUUID = null;
    manager.getChat = null;
    manager.getUser = null;
    manager.isChatMuted = null;
  });

  testWidgets('binds manager hooks, stores and router state', (tester) async {
    final rig = await _pumpBinder(tester);
    expect(find.text('detail'), findsOneWidget);

    expect(manager.isSocketOpen!(), isTrue);
    expect(manager.activeChatUUID!(), 'chat-1');
    expect(manager.activeChatSubID!(), 2);
    expect(manager.activeChatContentView!(), 'chat');
    expect(manager.localUserUUID!(), 'me');
    expect(manager.getChat!('chat-1')!['name'], 'Team');
    expect(manager.getChat!('chat-1')!['type'], 'DM');
    expect(manager.getChat!('chat-1')!['members'], hasLength(2));
    expect(manager.getChat!('missing'), isNull);
    expect(manager.getUser!('u1')!['name'], 'Alice');
    expect(manager.getUser!('missing'), isNull);
    expect(manager.isChatMuted!('chat-1'), isFalse);
    expect(manager.isChatMuted!('chat-muted'), isTrue);
    expect(manager.isChatMuted!('missing'), isFalse);

    expect(notifications.inits, isNotEmpty);

    rig.comms.emitState(const CommsState(connected: true));
    await tester.pump();
    expect(rig.comms.calls, contains('sync'));
  });

  testWidgets('comms notification actions call the comms notifier', (
    tester,
  ) async {
    final rig = await _pumpBinder(tester);
    expect(CommsNotificationService.instance.hasHandlers, isTrue);

    await tester.runAsync(() async {
      expect(
        NotificationBridge.forwardMessage({
          'type': 'comms_action',
          'actionId': NotificationActionIds.commsMute,
        }),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    expect(rig.comms.calls, contains('audio:false'));

    for (final action in [
      NotificationActionIds.commsUnmute,
      NotificationActionIds.commsToggleMic,
      NotificationActionIds.commsCameraOff,
      NotificationActionIds.commsCameraOn,
      NotificationActionIds.commsToggleVideo,
      NotificationActionIds.commsLeave,
    ]) {
      await CommsNotificationService.instance.executeAction(action);
    }
    expect(
      rig.comms.calls,
      containsAll([
        'audio:true',
        'toggleAudio',
        'video:false',
        'video:true',
        'toggleVideo',
        'leave',
      ]),
    );
  });

  testWidgets('message:new shows a notification through the wired hooks', (
    tester,
  ) async {
    await _pumpBinder(tester);
    GlobalEventEmitter.instance.emit('message:new', _message(id: 'm1'));
    await tester.pumpAndSettle();

    expect(notifications.showCount, 1);
    expect(notifications.last.title, 'Alice');
    expect(notifications.last.body, contains('hello'));

    // A non-map named event is ignored.
    GlobalEventEmitter.instance.emit('message:new', 'not-a-map');
    await tester.pumpAndSettle();
    expect(notifications.showCount, 1);
  });

  testWidgets('message:new forwards a message to the bridge receiver', (
    tester,
  ) async {
    await _pumpBinder(tester);
    await tester.runAsync(() async {
      expect(
        NotificationBridge.forwardMessage({'chatUUID': 'chat-1'}),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    // The emitter needs an open database; the failure is swallowed by the
    // bridge and the widget stays healthy.
    expect(find.text('detail'), findsOneWidget);
  });

  testWidgets('app lifecycle is forwarded to the notification manager', (
    tester,
  ) async {
    await _pumpBinder(tester);

    // Active chat chat-1/2 matches the route: suppressed while resumed.
    GlobalEventEmitter.instance.emit(
      'message:new',
      _message(id: 'm-active', subID: 2),
    );
    await tester.pumpAndSettle();
    expect(notifications.showCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    GlobalEventEmitter.instance.emit(
      'message:new',
      _message(id: 'm-paused', subID: 2),
    );
    await tester.pumpAndSettle();
    expect(notifications.showCount, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    GlobalEventEmitter.instance.emit(
      'message:new',
      _message(id: 'm-resumed', subID: 2),
    );
    await tester.pumpAndSettle();
    expect(notifications.showCount, 1);
  });

  testWidgets('selecting a chat clears its notification', (tester) async {
    final rig = await _pumpBinder(tester);
    expect(notifications.cancelled, isEmpty);

    rig.active.setSelected('chat-1');
    await tester.pumpAndSettle();
    expect(notifications.cancelled, contains('chat-1'.hashCode & 0x7fffffff));

    rig.active.setSelected(null);
    await tester.pumpAndSettle();
    expect(notifications.cancelled, hasLength(1));
  });

  testWidgets('logging in requests notification permissions', (tester) async {
    final rig = await _pumpBinder(tester, loggedIn: false);
    expect(rig.auth.state, isFalse);

    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, (call) async {
          calls.add(call.method);
          return true;
        });

    rig.auth.setLoggedIn(true);
    await tester.pumpAndSettle();
    expect(calls, contains('requestNotificationsPermission'));
  });

  testWidgets('a permission request failure is swallowed', (tester) async {
    final rig = await _pumpBinder(tester, loggedIn: false);
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, (call) async {
          calls.add(call.method);
          if (call.method == 'requestNotificationsPermission') {
            throw PlatformException(code: 'denied');
          }
          return true;
        });

    rig.auth.setLoggedIn(true);
    await tester.pumpAndSettle();

    expect(calls, contains('requestNotificationsPermission'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing unregisters bridge, handlers and emitter listener', (
    tester,
  ) async {
    await _pumpBinder(tester);
    expect(CommsNotificationService.instance.hasHandlers, isTrue);
    expect(NotificationBridge.forwardMessage({'type': 'noop'}), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    expect(CommsNotificationService.instance.hasHandlers, isFalse);
    expect(NotificationBridge.forwardMessage({'type': 'noop'}), isFalse);

    GlobalEventEmitter.instance.emit('message:new', _message(id: 'm-after'));
    await tester.pumpAndSettle();
    expect(notifications.showCount, 0);
  });

  testWidgets('hooks fall back safely when providers are unavailable', (
    tester,
  ) async {
    final auth = _FakeAuth(false);
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        activeChatProvider.overrideWith(
          () => _FakeActiveChat(const ActiveChatState()),
        ),
        commsProvider.overrideWith(_FakeComms.new),
        routerProvider.overrideWith((ref) => throw StateError('no router')),
        socketServiceProvider.overrideWith(
          (ref) => throw StateError('no socket'),
        ),
        userStoreProvider.overrideWith(
          () => throw StateError('no user store'),
        ),
        chatListProvider.overrideWith(
          () => throw StateError('no chat list'),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: NotificationBinder(child: Text('fallback')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('fallback'), findsOneWidget);
    expect(manager.isSocketOpen!(), isFalse);
    expect(manager.activeChatUUID!(), isNull);
    expect(manager.activeChatSubID!(), isNull);
    expect(manager.activeChatContentView!(), 'chat');
    expect(manager.localUserUUID!(), isNull);
    expect(manager.getChat!('chat-1'), isNull);
    expect(manager.getUser!('u1'), isNull);
    expect(manager.isChatMuted!('chat-1'), isFalse);
  });
}
