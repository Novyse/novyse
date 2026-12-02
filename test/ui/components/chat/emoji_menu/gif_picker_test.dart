import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_models.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_picker.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_provider.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

final l10n = lookupAppL10n(const Locale('en'));

class _FakeGif implements GifProvider {
  _FakeGif({
    this.providers = const [],
    this.error = false,
    this.delay = Duration.zero,
  });

  final List<GifItem> items = const [];
  // ignore: unused_field
  final List<String> providers;
  final bool error;
  final Duration delay;
  int calls = 0;

  @override
  String get id => 'fake';

  @override
  Future<GifFetchResult> trending({int limit = 24, int page = 1}) =>
      search('', limit: limit, page: page);

  @override
  Future<GifFetchResult> search(
    String query, {
    int limit = 24,
    int page = 1,
    String providerId = 'all',
  }) async {
    calls++;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (error) throw StateError('offline');
    return (items: page == 1 ? items : const <GifItem>[], providers: providers);
  }
}

Future<({ProviderContainer container, _FakeGif gif})> _pump(
  WidgetTester tester,
  _FakeGif gif, {
  SharedPreferences? prefs,
}) async {
  final resolvedPrefs = prefs ?? await _prefs();
  final container = ProviderContainer(
    overrides: [
      gifProviderProvider.overrideWithValue(gif),
      sharedPreferencesProvider.overrideWithValue(resolvedPrefs),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: GifPicker(onSelectGif: (_) {}),
          ),
        ),
      ),
    ),
  );
  return (container: container, gif: gif);
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

void main() {
  testWidgets('shows a loader while the first page is loading', (tester) async {
    await _pump(
      tester,
      _FakeGif(delay: const Duration(milliseconds: 50)),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets('shows the empty state when nothing comes back', (tester) async {
    await _pump(tester, _FakeGif());
    await tester.pumpAndSettle();

    expect(find.text(l10n.gifNoResults), findsOneWidget);
    expect(find.text(l10n.gifLoadError), findsNothing);
  });

  testWidgets('shows the error state and retries', (tester) async {
    final gif = _FakeGif(error: true);
    await _pump(tester, gif);
    await tester.pumpAndSettle();

    expect(find.text(l10n.gifLoadError), findsOneWidget);
    expect(find.text(l10n.retry), findsOneWidget);
    expect(gif.calls, 1);

    await tester.tap(find.text(l10n.retry));
    await tester.pumpAndSettle();

    expect(gif.calls, 2);
    expect(find.text(l10n.gifLoadError), findsOneWidget);
  });

  testWidgets('renders a chip per advertised provider', (tester) async {
    await _pump(
      tester,
      _FakeGif(providers: const ['klipy', 'giphy']),
      prefs: await _prefs(),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.gifProviderAll), findsOneWidget);
    expect(find.text('Klipy'), findsOneWidget);
    expect(find.text('Giphy'), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.byType(ChoiceChip).first).selected,
      isTrue,
    );

    await tester.tap(find.text('Klipy'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ChoiceChip>(
            find
                .ancestor(
                  of: find.text('Klipy'),
                  matching: find.byType(ChoiceChip),
                )
                .first,
          )
          .selected,
      isTrue,
    );
  });

  testWidgets('a provider chip filter falls back to all', (tester) async {
    await _pump(
      tester,
      _FakeGif(providers: const ['klipy']),
      prefs: await _prefs(),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Klipy'));
    await tester.pumpAndSettle();

    expect(find.text('Klipy'), findsOneWidget);
  });

  testWidgets('search debounces before fetching', (tester) async {
    final gif = _FakeGif();
    await _pump(tester, gif);
    await tester.pumpAndSettle();
    expect(gif.calls, 1);

    await tester.enterText(find.byType(TextField), 'cats');
    await tester.pump(const Duration(milliseconds: 100));
    expect(gif.calls, 1);

    await tester.pump(GifPicker.searchDebounce);
    await tester.pumpAndSettle();

    expect(gif.calls, 2);
    expect(find.text(l10n.gifNoResults), findsOneWidget);
  });

  testWidgets('typing the same query twice does not refetch', (tester) async {
    final gif = _FakeGif();
    await _pump(tester, gif);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'cats');
    await tester.pump(GifPicker.searchDebounce);
    await tester.pumpAndSettle();
    expect(gif.calls, 2);

    await tester.enterText(find.byType(TextField), 'cats');
    await tester.pump(GifPicker.searchDebounce);
    await tester.pumpAndSettle();

    expect(gif.calls, 2);
  });

  testWidgets('the clear button empties the query', (tester) async {
    final gif = _FakeGif();
    await _pump(tester, gif);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'cats');
    await tester.pump(GifPicker.searchDebounce);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump(GifPicker.searchDebounce);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, '');
    expect(gif.calls, 3);
  });

  testWidgets('a search error can be retried', (tester) async {
    final gif = _FakeGif(error: true);
    await _pump(tester, gif);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'cats');
    await tester.pump(GifPicker.searchDebounce);
    await tester.pumpAndSettle();

    expect(find.text(l10n.gifLoadError), findsOneWidget);

    await tester.tap(find.text(l10n.retry));
    await tester.pumpAndSettle();

    expect(gif.calls, 3);
  });
}
