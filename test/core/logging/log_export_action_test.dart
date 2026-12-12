import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_export_action.dart';
import 'package:novyse/core/logging/log_sink_api.dart';
import 'package:novyse/core/logging/log_writer.dart';
import 'package:novyse/core/utils/platform.dart';

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
const _pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

final _en = AppLocalizationsEn();

/// Pumps one-second frames until [finder] matches, or gives up.
Future<bool> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int frames = 12,
}) async {
  for (var i = 0; i < frames; i++) {
    if (finder.evaluate().isNotEmpty) return true;
    await tester.pump(const Duration(seconds: 1));
  }
  return finder.evaluate().isNotEmpty;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BuildContext context;
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('log_action_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _pathProviderChannel,
          (call) async =>
              call.method == 'getTemporaryDirectory' ? temp.path : null,
        );
    // Mobile delivery keeps the archive in the temporary directory, so the
    // test never writes into the developer's Downloads folder.
    debugOverridePlatform = AppPlatform.mobile;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, (call) async => '');
  });

  tearDown(() {
    debugOverridePlatform = null;
    AppLog.reset();
    if (temp.existsSync()) temp.deleteSync(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, null);
  });

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (ctx) {
            context = ctx;
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
      ),
    );
  }

  testWidgets('shows the preparing message before the export starts', (
    tester,
  ) async {
    AppLog.configure(writer: LogWriter(sink: MemoryLogSink()));
    await pumpHost(tester);

    final future = tester.runAsync(() => exportDiagnosticLogs(context));
    await tester.pump();

    expect(find.text(_en.settingsExportLogsPreparing), findsOneWidget);

    await future;
  });

  testWidgets('an empty sink still exports the action record itself', (
    tester,
  ) async {
    // The action logs `logs.export` before capturing, so the archive is never
    // empty and the export always reaches the delivery step.
    AppLog.configure(writer: LogWriter(sink: MemoryLogSink()));
    await pumpHost(tester);

    final exported = await tester.runAsync(() => exportDiagnosticLogs(context));
    expect(exported, isTrue);

    expect(
      await _pumpUntilFound(tester, find.textContaining('novyse-logs-'), frames: 12),
      isTrue,
    );
  });

  testWidgets('reports success with the archive name once it is saved', (
    tester,
  ) async {
    final sink = MemoryLogSink();
    AppLog.configure(writer: LogWriter(sink: sink));
    AppLog.info('test.event');
    await AppLog.flush();

    await pumpHost(tester);

    final exported = await tester.runAsync(() => exportDiagnosticLogs(context));
    expect(exported, isTrue);

    expect(
      await _pumpUntilFound(tester, find.textContaining('novyse-logs-')),
      isTrue,
    );
  });

  testWidgets('reports a failure when the archive cannot be delivered', (
    tester,
  ) async {
    final sink = MemoryLogSink();
    AppLog.configure(writer: LogWriter(sink: sink));
    AppLog.info('test.event');
    await AppLog.flush();

    // A share sheet that throws makes the delivery fail.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _shareChannel,
          (call) async => throw PlatformException(code: 'unavailable'),
        );

    await pumpHost(tester);

    final exported = await tester.runAsync(() => exportDiagnosticLogs(context));
    expect(exported, isTrue);

    expect(
      await _pumpUntilFound(tester, find.text(_en.settingsExportLogsFailed)),
      isTrue,
    );
  });
}
