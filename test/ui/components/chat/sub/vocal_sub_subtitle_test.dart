import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';
import 'package:novyse/ui/components/chat/sub/vocal_sub_subtitle.dart';

import '../../../../helpers/fake_gateway.dart';

class _Comms extends CommsNotifier {
  @override
  CommsState build() => const CommsState();
}

class _Users extends UserNotifier {
  _Users(this.seed);

  final UserStoreState seed;

  @override
  UserStoreState build() => seed;
}

UserStoreState _users() => const UserStoreState(
  localUserUUID: 'me',
  users: {
    'u1': UserModel(uuid: 'u1', name: 'Ada'),
    'u2': UserModel(uuid: 'u2', name: 'Bob'),
    'u3': UserModel(uuid: 'u3', name: 'Cara'),
    'u4': UserModel(uuid: 'u4', name: 'Dan'),
  },
);

Map<String, dynamic> _roomPayload(List<String> identities) => {
  'room': {'name': 'chat-1_0'},
  'participants': [
    for (final identity in identities) {'identity': identity, 'tracks': []},
  ],
  'activities': [],
};

Future<void> pumpSubtitle(
  WidgetTester tester,
  ProviderContainer container, {
  String? defaultPreview,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: VocalSubSubtitle(
            chatUUID: 'chat-1',
            subId: 0,
            defaultPreview: defaultPreview,
          ),
        ),
      ),
    ),
  );
}

ProviderContainer _container() => ProviderContainer(
  overrides: [
    commsProvider.overrideWith(() => _Comms()),
    userStoreProvider.overrideWith(() => _Users(_users())),
  ],
);

/// Unmounts and disposes the container: the polling provider cancels its
/// 5-second timer only when it is actually disposed, which the widget tree
/// alone does not do before the test invariants run.
Future<void> unmount(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  container.dispose();
}

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  testWidgets('renders nothing for an empty room without a preview', (
    tester,
  ) async {
    setApiGatewayForTesting(FakeGateway.failure());
    final container = _container();

    await pumpSubtitle(tester, container);
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(Avatar), findsNothing);
    expect(find.text('No one yet'), findsNothing);
    await unmount(tester, container);
  });

  testWidgets('falls back to the default preview text', (tester) async {
    setApiGatewayForTesting(FakeGateway.failure());
    final container = _container();

    await pumpSubtitle(tester, container, defaultPreview: 'No one yet');
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('No one yet'), findsOneWidget);
    await unmount(tester, container);
  });

  testWidgets('shows an avatar per participant and an overflow count', (
    tester,
  ) async {
    setApiGatewayForTesting(
      FakeGateway.always(_roomPayload(['u1_s1', 'u2_s1', 'u3_s1', 'u4_s1'])),
    );
    final container = _container();

    await pumpSubtitle(tester, container);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);
    expect(find.text('D'), findsNothing);
    await unmount(tester, container);
  });

  testWidgets('shows at most three avatars without overflow', (tester) async {
    setApiGatewayForTesting(
      FakeGateway.always(_roomPayload(['u1_s1', 'u2_s1'])),
    );
    final container = _container();

    await pumpSubtitle(tester, container);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.textContaining('+'), findsNothing);
    await unmount(tester, container);
  });
}
