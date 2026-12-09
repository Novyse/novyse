import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/appicon/app_icon_bundle_io.dart';
import 'package:novyse/core/appicon/app_icon_favicon_stub.dart';

void main() {
  group('AppIconBundle', () {
    test('returns null when the asset is not next to the executable', () {
      expect(
        AppIconBundle.resolveAssetPath('missing/definitely-not-here.png'),
        isNull,
      );
    });

    test('returns null for an empty asset name', () {
      expect(AppIconBundle.resolveAssetPath(''), isNull);
    });
  });

  group('AppIconFavicon stub', () {
    test('cannot swap a favicon outside the web build', () async {
      expect(await AppIconFavicon.applyAsset('assets/icon.png'), isFalse);
    });
  });
}
