import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/appicon/app_icon_binder.dart';
import 'package:novyse/core/config/global.dart';
import 'package:novyse/core/events/global_event_receiver.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/notifications/notification_binder.dart';
import 'package:novyse/core/router/router.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/share/share_intent_binder.dart';
import 'package:novyse/core/shortcuts/shortcuts_binder.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/window/desktop_window_frame.dart';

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
