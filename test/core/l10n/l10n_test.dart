import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';

void main() {
  group('resolveLocale', () {
    test('keeps a supported language', () {
      expect(
        resolveLocale(const Locale('it', 'IT'), supportedLocales),
        const Locale('it'),
      );
      expect(
        resolveLocale(const Locale('en', 'US'), supportedLocales),
        const Locale('en'),
      );
    });

    test('falls back to English for unsupported or missing locales', () {
      expect(resolveLocale(const Locale('de'), supportedLocales), const Locale('en'));
      expect(resolveLocale(null, supportedLocales), const Locale('en'));
      expect(resolveLocale(const Locale('it'), const []), const Locale('en'));
    });
  });

  group('supportedLocales and delegates', () {
    test('support English and Italian', () {
      final codes = supportedLocales.map((l) => l.languageCode).toSet();

      expect(codes, containsAll(['en', 'it']));
    });

    test('expose the app delegate plus the Material delegates', () {
      expect(localizationsDelegates, contains(AppLocalizations.delegate));
      expect(localizationsDelegates.length, greaterThan(1));
    });
  });

  group('lookupAppL10n', () {
    test('returns the Italian copy for Italian', () {
      final it = lookupAppL10n(const Locale('it'));
      final en = lookupAppL10n(const Locale('en'));

      expect(it.settingsSearchHint, isNotEmpty);
      expect(it.settingsSearchHint, isNot(en.settingsSearchHint));
    });

    test('falls back to English for an unknown locale', () {
      expect(
        lookupAppL10n(const Locale('de')).settingsSearchHint,
        lookupAppL10n(const Locale('en')).settingsSearchHint,
      );
    });

    test('resolves a copy when no locale is passed', () {
      expect(lookupAppL10n().settingsSearchHint, isNotEmpty);
    });
  });
}
