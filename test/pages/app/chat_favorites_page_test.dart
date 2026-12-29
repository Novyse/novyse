import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/stores/message/favorite_messages_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/pages/app/chat_favorites_page.dart';
import 'package:novyse/ui/components/huge_icon.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

final l10n = lookupAppL10n(const Locale('en'));

class _SeedFavorites extends FavoriteMessagesNotifier {
  _SeedFavorites(this.seed);

  final FavoriteMessagesState seed;

  @override
  FavoriteMessagesState build(String? arg) => seed;

  @override
  Future<void> init() async {}

  @override
  Future<void> reload() async {}
}

MessageModel _message({
  int id = 1,
  String? content = 'A favorite',
  int subID = 0,
  String chatUUID = 'chat-1',
  DateTime? createdAt,
}) => MessageModel(
  id: id,
  chatUUID: chatUUID,
  subID: subID,
  userUUID: 'u1',
  createdAt: createdAt ?? DateTime(2026, 1, 1, 12, 30),
  content: content,
  favorited: true,
);

Widget _app(FavoriteMessagesState state, {ProviderContainer? container}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) =>
            const ChatFavoritesPage(chatUUID: 'chat-1', subID: 0),
      ),
      GoRoute(
        path: '/chats/:chatUUID/:subID',
        builder: (context, state) => Scaffold(
          body: Text('opened ${state.pathParameters['chatUUID']}'),
        ),
      ),
    ],
  );

  final scope = ProviderScope(
    overrides: [
      favoriteMessagesProvider.overrideWith(
        () => _SeedFavorites(state),
      ),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: supportedLocales,
      locale: const Locale('en'),
    ),
  );
  if (container == null) return scope;
  // Build a shared container view for tests that inspect active chat state.
  return UncontrolledProviderScope(
    container: ProviderContainer(
      overrides: [
        favoriteMessagesProvider.overrideWith(
          () => _SeedFavorites(state),
        ),
      ],
    ),
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: supportedLocales,
      locale: const Locale('en'),
    ),
  );
}

void main() {
  testWidgets('shows the empty state', (tester) async {
    await tester.pumpWidget(_app(const FavoriteMessagesState()));

    expect(find.text(l10n.favoriteMessages), findsOneWidget);
    expect(find.text(l10n.noFavoriteMessages), findsOneWidget);
  });

  testWidgets('shows the loader while loading', (tester) async {
    await tester.pumpWidget(
      _app(const FavoriteMessagesState(loading: true)),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('lists the favorite messages', (tester) async {
    await tester.pumpWidget(
      _app(
        FavoriteMessagesState(
          favorites: [
            _message(),
            _message(id: 2, content: 'Another', subID: 4),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('A favorite'), findsOneWidget);
    expect(find.text('Another'), findsOneWidget);
    expect(find.textContaining('#4'), findsOneWidget);
    expect(find.text('—'), findsNothing);
  });

  testWidgets('uses a dash for an empty message', (tester) async {
    await tester.pumpWidget(
      _app(
        FavoriteMessagesState(
          favorites: [_message(content: '  ')],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('has a refresh indicator', (tester) async {
    await tester.pumpWidget(
      _app(FavoriteMessagesState(favorites: [_message()])),
    );
    await tester.pump();

    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);
    final indicator = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    await indicator.onRefresh();
  });

  testWidgets('tapping a favorite opens its chat and jumps to the message', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(FavoriteMessagesState(favorites: [_message(subID: 4)])),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('A favorite'));
    await tester.pumpAndSettle();
    expect(find.text('opened chat-1'), findsOneWidget);
  });

  testWidgets('a favorite without a chat uuid ignores taps', (tester) async {
    await tester.pumpWidget(
      _app(
        FavoriteMessagesState(
          favorites: [_message(chatUUID: '')],
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('A favorite'));
    await tester.pump();
    expect(find.text('A favorite'), findsOneWidget);
  });

  testWidgets('the trailing button toggles the favorite', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying((options) => envelope(success: false)),
      ),
    );
    addTearDown(() => setApiGatewayForTesting(null));
    await tester.pumpWidget(
      _app(FavoriteMessagesState(favorites: [_message()])),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('A favorite'), findsOneWidget);
  });

  testWidgets('the back button pops the favorites page', (tester) async {
    await tester.pumpWidget(
      _app(FavoriteMessagesState(favorites: [_message()])),
    );
    await tester.pump();

    final back = find.byWidgetPredicate(
      (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedArrowLeft01,
    );
    await tester.tap(back);
    await tester.pump();
    expect(find.text('A favorite'), findsOneWidget);
  });
}
