import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';
import 'package:novyse/core/plugins/ui/plugin_detail_sheet.dart';

final l10n = lookupAppL10n(const Locale('en'));

PluginEntry _entry({
  String name = 'Chess',
  String version = '2.1.0',
  String description = 'Play chess together',
  PluginAuthor author = const PluginAuthor(name: 'Novyse'),
  String iconUrl = '',
  String bannerUrl = '',
  String readmeUrl = '',
  List<String> locales = const ['en', 'it'],
  List<String> capabilities = const ['state', 'stream'],
  List<String> channels = const ['state', 'action'],
  List<String> frameOrigins = const ['https://example.com'],
  int sizeBytes = 53412,
  String minAppVersion = '1.2.0',
}) => PluginEntry(
  slug: name.toLowerCase(),
  name: name,
  description: description,
  version: version,
  iconUrl: iconUrl,
  downloadUrl: 'https://cdn.test/plugin.zip',
  author: author,
  entryUrl: 'https://cdn.test/index.html',
  sha256: '',
  sizeBytes: sizeBytes,
  minAppVersion: minAppVersion,
  capabilities: capabilities,
  manifestUrl: '',
  bannerUrl: bannerUrl,
  readmeUrl: readmeUrl,
  locales: locales,
  channels: channels,
  frameOrigins: frameOrigins,
);

Widget _app(PluginEntry entry, {double width = 900}) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, height: 900, child: PluginDetailSheet(entry: entry)),
    ),
  ),
);

void main() {
  test('formats the bundle size', () {
    expect(formatPluginSize(0), '0 B');
    expect(formatPluginSize(1023), '1023 B');
    expect(formatPluginSize(1024), '1 KB');
    expect(formatPluginSize(53412), '52 KB');
    expect(formatPluginSize(1024 * 1024), '1.0 MB');
    expect(formatPluginSize(1024 * 1024 * 3 ~/ 2), '1.5 MB');
  });

  testWidgets('renders the metadata of the build', (tester) async {
    await tester.pumpWidget(_app(_entry()));
    await tester.pumpAndSettle();

    expect(find.text('CHESS'), findsNothing); // the title is the overlay header
    expect(find.text('2.1.0'), findsOneWidget);
    expect(find.text('Play chess together'), findsOneWidget);
    expect(find.text('VERSION'), findsOneWidget);
    expect(find.text('52 KB'), findsOneWidget);
    expect(find.text('en, it'), findsOneWidget);
    expect(find.text('1.2.0'), findsOneWidget);
    expect(find.text('state'), findsWidgets);
    expect(find.text('action'), findsOneWidget);
    expect(find.text('https://example.com'), findsOneWidget);
    expect(find.text(l10n.pluginDetailReadmeEmpty), findsOneWidget);
  });

  testWidgets('shows the plugin initial when it has no logo', (tester) async {
    await tester.pumpWidget(_app(_entry(name: 'Chess')));
    await tester.pumpAndSettle();

    expect(find.text('C'), findsOneWidget);
  });

  testWidgets('shows a question mark for a nameless plugin', (tester) async {
    await tester.pumpWidget(_app(_entry(name: '')));
    await tester.pumpAndSettle();

    expect(find.text('?'), findsOneWidget);
  });

  testWidgets('omits the optional rows when absent', (tester) async {
    await tester.pumpWidget(
      _app(
        _entry(
          description: '',
          author: const PluginAuthor(name: ''),
          locales: const [],
          capabilities: const [],
          channels: const [],
          frameOrigins: const [],
          sizeBytes: 0,
          minAppVersion: '',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DESCRIPTION'), findsNothing);
    expect(find.text('AUTHOR'), findsNothing);
    expect(find.text('SIZE'), findsNothing);
    expect(find.text('MIN APP VERSION'), findsNothing);
    expect(find.text(l10n.pluginDetailNone), findsNWidgets(4));
  });

  testWidgets('renders a linked author', (tester) async {
    await tester.pumpWidget(
      _app(
        _entry(
          author: const PluginAuthor(
            name: 'Novyse',
            url: 'https://novyse.com',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Novyse'), findsOneWidget);
    expect(find.byType(InkWell), findsOneWidget);
  });

  testWidgets('renders an author without a launchable url as text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(_entry(author: const PluginAuthor(name: 'Novyse', url: 'not a url'))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Novyse'), findsOneWidget);
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('uses a column layout on narrow screens', (tester) async {
    await tester.pumpWidget(_app(_entry(), width: 500));
    await tester.pumpAndSettle();

    expect(find.text('VERSION'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reports a failing readme and offers a retry', (tester) async {
    await tester.pumpWidget(_app(_entry(readmeUrl: 'x')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.pluginDetailReadmeError), findsOneWidget);
    expect(find.text(l10n.pluginDetailReadmeRetry), findsOneWidget);

    await tester.tap(find.text(l10n.pluginDetailReadmeRetry));
    await tester.pumpAndSettle();

    expect(find.text(l10n.pluginDetailReadmeError), findsOneWidget);
  });

  testWidgets('a linked author launches the external url when tapped', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call);
        return true;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await tester.pumpWidget(
      _app(
        _entry(
          author: const PluginAuthor(
            name: 'Novyse',
            url: 'https://novyse.com',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Novyse'));
    await tester.pump();

    expect(calls, isNotEmpty);
  });

  testWidgets('PluginDetailSheet.show opens the overlay', (tester) async {
    final entry = _entry();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: localizationsDelegates,
        supportedLocales: supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => PluginDetailSheet.show(context, entry: entry),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(PluginDetailSheet), findsOneWidget);
    expect(find.text('2.1.0'), findsOneWidget);
  });
}
