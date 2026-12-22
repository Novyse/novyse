import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:novyse/core/chat/chat_audio_handler.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_bootstrap.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/notifications/fcm_service.dart';
import 'package:novyse/core/notifications/notification_manager.dart';
import 'package:novyse/core/performance/image_cache_limiter.dart';
import 'package:novyse/core/updater/app_updater.dart';
import 'package:novyse/ui/components/window/desktop_tray_controller.dart';
import 'package:novyse/ui/components/window/desktop_window_controller.dart';
import 'package:novyse_audio/novyse_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_linux/path_provider_linux.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

bool _platformPrepared = false;

/// Synchronous setup that must happen before any plugin or storage call.
void prepareStartup() {
  if (_platformPrepared) return;
  _platformPrepared = true;
  ImageCacheLimiter.instance.install();
  if (kIsWeb) {
    usePathUrlStrategy();
    return;
  }
  if (Platform.isLinux) {
    PathProviderLinux.registerWith();
    SharedPreferencesLinux.registerWith();
  } else if (Platform.isWindows) {
    PathProviderWindows.registerWith();
    SharedPreferencesWindows.registerWith();
  }
}

/// Opens logging and installs the global error handlers.
Future<void> initLogging() => LogBootstrap.init();

Future<SharedPreferences> initPreferences() => SharedPreferences.getInstance();

Future<void> initDateFormatting() => initializeDateFormatting();

Future<void> initFirebase() async {
  if (!FcmService.instance.isSupported) return;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (e) {
    AppLog.warn(
      LogEvents.appStart,
      message: 'firebase init skipped',
      err: e,
    );
  }
}

Future<void> initAudioDirectory() async {
  if (kIsWeb) return;
  await NovyseAudio.useDataDirectory(
    (await getApplicationSupportDirectory()).path,
  );
}

Future<void> initAudioBackground() => ChatAudioBackground.init();

Future<void> initDesktopWindow({bool startHidden = false}) async {
  await DesktopWindowController.init(startHidden: startHidden);
}

Future<void> initDesktopTray() => DesktopTrayController.init();

Future<void> recoverDesktopInstall() => recoverPendingDesktopInstall();

Future<void> disableWebContextMenu() async {
  await BrowserContextMenu.disableContextMenu();
}
