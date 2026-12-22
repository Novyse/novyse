import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/appicon/app_icon_binder.dart';
import 'package:novyse/core/config/global.dart';
import 'package:novyse/core/events/global_event_receiver.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_bootstrap.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/notifications/fcm_service.dart';
import 'package:novyse/core/notifications/notification_binder.dart';
import 'package:novyse/core/notifications/notification_manager.dart';
import 'package:novyse/core/performance/image_cache_limiter.dart';
import 'package:novyse/core/share/share_intent_binder.dart';
import 'package:novyse/core/shortcuts/shortcuts_binder.dart';
import 'package:novyse/core/updater/app_updater.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:novyse/ui/components/window/desktop_tray_controller.dart';
import 'package:novyse/ui/components/window/desktop_window_controller.dart';
import 'package:novyse/ui/components/window/desktop_window_frame.dart';
import 'package:novyse_audio/novyse_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_linux/path_provider_linux.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

import 'core/auth/onboarding_manager.dart';
import 'core/chat/chat_audio_handler.dart';
import 'core/router/router.dart';
import 'core/settings/settings_controller.dart';
import 'core/themes/themes.dart';

Future<void> _initDesktopWindow({bool startHidden = false}) async {
  await DesktopWindowController.init(startHidden: startHidden);
  await DesktopTrayController.init();
}

Future<void> _initFirebase() async {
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

void main(List<String> args) {
  LogBootstrap.runGuarded(() => _boot(args));
}

Future<void> _boot(List<String> args) async {
  final startup = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  ImageCacheLimiter.instance.install();
  await LogBootstrap.init();
  if (kIsWeb) usePathUrlStrategy();
  if (!kIsWeb) {
    if (Platform.isLinux) {
      PathProviderLinux.registerWith();
      SharedPreferencesLinux.registerWith();
    } else if (Platform.isWindows) {
      PathProviderWindows.registerWith();
      SharedPreferencesWindows.registerWith();
    }
    await NovyseAudio.useDataDirectory(
      (await getApplicationSupportDirectory()).path,
    );
  }
  await initializeDateFormatting();
  await ChatAudioBackground.init();
  final startHidden = args.contains('--hidden');
  await _initDesktopWindow(startHidden: startHidden);
  await recoverPendingDesktopInstall();
  await _initFirebase();
  if (kIsWeb) {
    unawaited(BrowserContextMenu.disableContextMenu());
  }
  await onboardingManager.checkInitialSession();
  final prefs = await SharedPreferences.getInstance();
  AppLog.info(
    LogEvents.appReady,
    data: <String, Object?>{'initMs': startup.elapsedMilliseconds},
  );
  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final palette = paletteFromSettings(settings);
    final surface = surfaceFromSetting(settings['appearance.surfaceMode']);
    return MaterialApp.router(
      title: appName,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: supportedLocales,
      locale: Locale(
        supportedLocales.any(
              (locale) => locale.languageCode == settings['locale.appLanguage'],
            )
            ? settings['locale.appLanguage']! as String
            : 'en',
      ),
      localeResolutionCallback: resolveLocale,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(
        brightness: Brightness.light,
        palette: palette,
        surface: surface,
      ),
      darkTheme: AppTheme.build(
        brightness: Brightness.dark,
        palette: palette,
        surface: surface,
      ),
      themeMode: themeModeFromSetting(settings['appearance.themeMode']),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => KeyboardScope(
        child: GlobalEventReceiver(
          child: NotificationBinder(
            child: ShareIntentBinder(
              child: AppIconBinder(
                child: DesktopWindowFrame(
                  child: ShortcutsBinder(
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
