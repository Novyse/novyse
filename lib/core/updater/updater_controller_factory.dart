library;

import 'dart:io';

import 'package:desktop_updater/desktop_updater.dart';
import 'package:flutter/foundation.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:path_provider/path_provider.dart';

import '../config/global.dart' as config;
import '../utils/platform.dart';
import 'self_update_capability.dart';
import 'update_recovery_store.dart';
import 'updater_keys.dart';

const String _updateChannel = 'stable';

/// Stores the pending install marker under the app's support directory.
Future<JsonFileUpdateRecoveryStore> createUpdateRecoveryStore() async {
  final dir = await getApplicationSupportDirectory();
  return JsonFileUpdateRecoveryStore(
    File(
      '${dir.path}${Platform.pathSeparator}desktop_updater'
      '${Platform.pathSeparator}pending-install-$_updateChannel.json',
    ),
  );
}

Future<DesktopUpdaterController> createDesktopUpdaterController({
  DesktopUpdateLocalization? localization,
  Uri? appArchiveUrl,
}) async {
  if (trustedReleasePublicKeys.isEmpty) {
    throw StateError('No production update public keys are configured.');
  }
  final recoveryStore = await createUpdateRecoveryStore();
  final overrideEnv = Platform.environment['NOVYSE_UPDATE_ARCHIVE_URL'];
  final resolvedUrl = appArchiveUrl ??
      (overrideEnv != null && overrideEnv.isNotEmpty
          ? Uri.parse(overrideEnv)
          : productionAppArchiveUrl);

  return DesktopUpdaterController(
    appArchiveUrl: resolvedUrl,
    expectedPackageId: config.appId,
    trustedReleasePublicKeys: trustedReleasePublicKeys,
    recoveryStore: recoveryStore,
    channel: _updateChannel,
    localization: localization,
    skipInitialVersionCheck: true,
    diagnosticsRecorder: UpdateDiagnosticsRecorder(channel: _updateChannel),
  );
}

/// Clears a wedged pending-install marker left behind by a failed attempt.
///
/// [keepForRecovery] is true while native recovery is still in flight
Future<void> clearStalePendingDesktopInstall({
  bool keepForRecovery = false,
}) async {
  if (keepForRecovery) return;
  try {
    final recoveryStore = await createUpdateRecoveryStore();
    final marker = await recoveryStore.readPendingInstall(
      channel: _updateChannel,
    );
    if (marker == null) return;
    final stagingPath = marker.stagingPath;
    if (stagingPath != null && stagingPath.isNotEmpty) {
      try {
        final stageDir = Directory(stagingPath);
        if (await stageDir.exists()) {
          await stageDir.delete(recursive: true);
        }
      } catch (e) {
        AppLog.warn(LogEvents.updater, message: 'stale stage cleanup skipped', err: e);
      }
    }
    await recoveryStore.clearPendingInstall(channel: _updateChannel);
    AppLog.info(LogEvents.updater, message: 'stale pending install cleared', data: <String, Object?>{'version': marker.updateVersion});
  } catch (e) {
    AppLog.warn(LogEvents.updater, message: 'stale pending install cleanup skipped', err: e);
  }
}

Future<void> recoverPendingDesktopInstall() async {
  if (kIsWeb) return;
  var keepForRecovery = false;
  if (currentPlatform == AppPlatform.desktop &&
      currentInstallSource == AppInstallSource.direct &&
      canSelfUpdateInstallation()) {
    DesktopUpdaterController? controller;
    try {
      controller = await createDesktopUpdaterController();
      await controller.recoverPendingInstall();
      keepForRecovery = controller.state is UpdateInstalling;
    } catch (e) {
      AppLog.warn(LogEvents.updater, message: 'pending install recovery skipped', err: e);
    } finally {
      controller?.dispose();
    }
  }
  await clearStalePendingDesktopInstall(keepForRecovery: keepForRecovery);
}
