import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_events.dart';

void main() {
  test('LogEvents.all is a non-empty unique dotted vocabulary', () {
    expect(LogEvents.all, isNotEmpty);
    expect(LogEvents.all.length, greaterThan(80));
    expect(LogEvents.all.toSet().length, LogEvents.all.length);

    final format = RegExp(r'^[a-z][a-z0-9]*(\.[a-z0-9]+)+$');
    for (final event in LogEvents.all) {
      expect(event, matches(format), reason: event);
    }
  });

  test('LogEvents.all contains the declared event constants', () {
    expect(
      LogEvents.all,
      containsAll(<String>[
        LogEvents.appStart,
        LogEvents.appErrorZone,
        LogEvents.httpRetry,
        LogEvents.realtimeReconnect,
        LogEvents.dbBatch,
        LogEvents.authSessionStart,
        LogEvents.chatQueue,
        LogEvents.fileResolve,
        LogEvents.notifPermission,
        LogEvents.profileDraft,
        LogEvents.pluginSandbox,
        LogEvents.appIcon,
        LogEvents.updater,
        LogEvents.localStore,
        LogEvents.settingsSync,
        LogEvents.netSyncError,
        LogEvents.mediaError,
        LogEvents.commsAudio,
        LogEvents.uiNavigate,
        LogEvents.perfFrameBudget,
      ]),
    );
  });
}
