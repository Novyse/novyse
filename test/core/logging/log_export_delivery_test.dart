import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_export_delivery.dart';
import 'package:novyse/core/logging/log_export_service.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:path/path.dart' as p;

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
const _pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;

  LogExportBundle bundle() => LogExportBundle(
    bytes: Uint8List.fromList(<int>[0x50, 0x4b, 0x03, 0x04]),
    fileName: 'test-logs.zip',
    records: 1,
    dropped: 0,
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('log_delivery_');
    debugOverridePlatform = AppPlatform.mobile;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _pathProviderChannel,
          (call) async =>
              call.method == 'getTemporaryDirectory' ? temp.path : null,
        );
  });

  tearDown(() async {
    debugOverridePlatform = null;
    if (temp.existsSync()) temp.deleteSync(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, null);
  });

  test('mobile writes the archive to a temporary file and shares it', () async {
    final shares = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, (call) async {
          shares.add(call);
          return '';
        });

    await saveDiagnosticLogs(bundle());

    expect(shares, hasLength(1));
    expect(shares.single.method, 'share');

    expect(shares.single.arguments.toString(), contains('test-logs.zip'));

    final written = File(p.join(temp.path, 'test-logs.zip'));
    expect(written.existsSync(), isTrue);
    expect(written.readAsBytesSync(), <int>[0x50, 0x4b, 0x03, 0x04]);
  });

  test('mobile surfaces a share sheet that cannot be opened', () async {
    // No handler registered: the platform side is missing, so the share call
    // itself fails. The archive must already be on disk at that point.
    await expectLater(saveDiagnosticLogs(bundle()), throwsA(anything));

    final written = File(p.join(temp.path, 'test-logs.zip'));
    expect(written.existsSync(), isTrue);
    written.deleteSync();
  });
}
