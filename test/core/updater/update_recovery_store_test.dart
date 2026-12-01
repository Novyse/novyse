import 'dart:convert';
import 'dart:io';

import 'package:desktop_updater/updater_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/updater/update_recovery_store.dart';

UpdateInstallRecoveryMarker _marker({
  String channel = 'stable',
  String packageVersion = '1.4.0',
}) => UpdateInstallRecoveryMarker(
  createdAt: DateTime.utc(2026, 3, 4, 5, 6, 7),
  packageVersion: packageVersion,
  platform: 'linux',
  channel: channel,
  appVersion: '1.4.0',
  updateVersion: '1.5.0',
  updateBuildNumber: 13,
  expectedPackageId: 'com.novyse.v1',
  stagingPath: '/tmp/stage',
  stageProvenanceSha256: 'abc',
  diagnosticsText: 'ok',
  transactionId: 'tx-1',
);

void main() {
  late Directory tempDir;
  late File file;
  late JsonFileUpdateRecoveryStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('recovery-store-test');
    file = File('${tempDir.path}/nested/recovery.json');
    store = JsonFileUpdateRecoveryStore(file);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('readPendingInstall', () {
    test('returns null when the marker file does not exist', () async {
      expect(await store.readPendingInstall(channel: 'stable'), isNull);
    });

    test('round-trips every marker field through the file', () async {
      await store.writePendingInstall(_marker());

      final restored = await store.readPendingInstall(channel: 'stable');

      expect(restored, isNotNull);
      expect(restored!.createdAt, DateTime.utc(2026, 3, 4, 5, 6, 7));
      expect(restored.packageVersion, '1.4.0');
      expect(restored.platform, 'linux');
      expect(restored.channel, 'stable');
      expect(restored.appVersion, '1.4.0');
      expect(restored.updateVersion, '1.5.0');
      expect(restored.updateBuildNumber, 13);
      expect(restored.expectedPackageId, 'com.novyse.v1');
      expect(restored.stagingPath, '/tmp/stage');
      expect(restored.stageProvenanceSha256, 'abc');
      expect(restored.diagnosticsText, 'ok');
      expect(restored.transactionId, 'tx-1');
    });

    test('returns null for a marker of another channel', () async {
      await store.writePendingInstall(_marker(channel: 'beta'));

      expect(await store.readPendingInstall(channel: 'stable'), isNull);
      expect(
        (await store.readPendingInstall(channel: 'beta'))?.channel,
        'beta',
      );
    });

    test('rejects a non-object payload', () async {
      await file.parent.create(recursive: true);
      await file.writeAsString('[1, 2, 3]');

      expect(
        store.readPendingInstall(channel: 'stable'),
        throwsFormatException,
      );
    });

    test('rejects a marker missing a required field', () async {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({'channel': 'stable'}));

      expect(
        store.readPendingInstall(channel: 'stable'),
        throwsFormatException,
      );
    });

    test('rejects a non-string optional field', () async {
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'createdAt': '2026-03-04T05:06:07Z',
          'packageVersion': '1.4.0',
          'platform': 'linux',
          'channel': 'stable',
          'appVersion': 1,
        }),
      );

      expect(
        store.readPendingInstall(channel: 'stable'),
        throwsFormatException,
      );
    });

    test('accepts a marker without the optional fields', () async {
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'createdAt': '2026-03-04T05:06:07Z',
          'packageVersion': '1.4.0',
          'platform': 'linux',
          'channel': 'stable',
        }),
      );

      final marker = await store.readPendingInstall(channel: 'stable');

      expect(marker, isNotNull);
      expect(marker!.appVersion, isNull);
      expect(marker.updateBuildNumber, isNull);
    });
  });

  group('clearPendingInstall', () {
    test('deletes a marker of the requested channel', () async {
      await store.writePendingInstall(_marker());

      await store.clearPendingInstall(channel: 'stable');

      expect(await file.exists(), isFalse);
    });

    test('keeps a marker of another channel', () async {
      await store.writePendingInstall(_marker(channel: 'beta'));

      await store.clearPendingInstall(channel: 'stable');

      expect(await file.exists(), isTrue);
    });

    test('is a no-op without a marker file', () async {
      await expectLater(
        store.clearPendingInstall(channel: 'stable'),
        completes,
      );
    });
  });

  group('writePendingInstall', () {
    test('replaces an existing marker atomically', () async {
      await store.writePendingInstall(_marker(packageVersion: '1.0.0'));
      await store.writePendingInstall(_marker(packageVersion: '2.0.0'));

      final marker = await store.readPendingInstall(channel: 'stable');

      expect(marker!.packageVersion, '2.0.0');
      final leftovers = tempDir
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.path)
          .where((path) => path != file.path)
          .toList();
      expect(leftovers, isEmpty);
    });
  });
}
