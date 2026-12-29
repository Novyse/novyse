import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api/modules/user_module.dart';
import 'package:novyse/core/services/profile_picture_service.dart';
import 'package:novyse/core/storage/file/file.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/image_crop/image_crop_encode.dart';
import 'package:novyse/ui/components/image_crop/image_crop_geometry.dart';
import 'package:novyse/ui/components/image_crop/image_crop_guide.dart';
import 'package:novyse/ui/components/settings/banner_upload_sheet.dart';
import 'package:novyse/ui/components/status/status_message.dart';

final l10n = lookupAppL10n(const Locale('en'));

class _EmptyUsers extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState();
}

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

PickedFileAsset _asset(String name, Uint8List bytes) => PickedFileAsset(
  name: name,
  size: bytes.length,
  bytes: bytes,
  extension: 'png',
);

Future<void> _pump(
  WidgetTester tester,
  BannerUploadSheet sheet,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [userStoreProvider.overrideWith(_EmptyUsers.new)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(child: sheet),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AppButton, label);

Future<void> _decode(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  }
  await tester.pump();
}

/// Drives the guide callback with a full-frame crop: the real decode is
/// covered by the `ImageCropGuide` tests.
Future<void> _selectCrop(WidgetTester tester) async {
  tester
      .widget<ImageCropGuide>(find.byType(ImageCropGuide))
      .onChanged!(
        const ImageCropSelection(
          normalized: Rect.fromLTWH(0, 0, 1, 1),
          sourceWidth: 1,
          sourceHeight: 1,
          shape: ImageCropShape.rectangle,
        ),
      );
  await tester.pump();
}

/// Cropping encodes the image through the engine, so the upload has to run
/// outside the fake async zone.
Future<void> _tapUpload(WidgetTester tester) async {
  final button = tester.widget<AppButton>(
    _button(l10n.settingsBannerUploadAction),
  );
  await tester.runAsync(() async {
    button.onPressed!();
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the empty banner and disabled upload', (tester) async {
    await _pump(tester, const BannerUploadSheet());

    expect(find.text(l10n.settingsBannerChooseImage), findsOneWidget);
    expect(find.text(l10n.settingsBannerUploadAction), findsOneWidget);
    expect(find.text(l10n.settingsBannerRemoveAction), findsNothing);

    final upload = tester.widget<AppButton>(_button(l10n.settingsBannerUploadAction));
    expect(upload.onPressed, isNull);
  });

  testWidgets('a null pick leaves the sheet untouched', (tester) async {
    await _pump(
      tester,
      BannerUploadSheet(pickImage: () async => null),
    );

    await tester.tap(_button(l10n.settingsBannerChooseImage));
    await tester.pumpAndSettle();

    expect(find.byType(ImageCropGuide), findsNothing);
  });

  testWidgets('an empty pick is rejected by validation', (tester) async {
    await _pump(
      tester,
      BannerUploadSheet(
        pickImage: () async => _asset('empty.png', Uint8List(0)),
      ),
    );

    await tester.tap(_button(l10n.settingsBannerChooseImage));
    await tester.pumpAndSettle();

    expect(find.byType(StatusMessage), findsOneWidget);
    expect(find.byType(ImageCropGuide), findsNothing);
    expect(
      tester
          .widget<AppButton>(_button(l10n.settingsBannerUploadAction))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a valid image opens the crop guide and uploads', (tester) async {
    PickedFileAsset? uploaded;
    await _pump(
      tester,
      BannerUploadSheet(
        pickImage: () async => _asset('banner.png', _png),
        uploadImage: (asset) async {
          uploaded = asset;
          return true;
        },
      ),
    );

    await tester.tap(_button(l10n.settingsBannerChooseImage));
    await _decode(tester);

    expect(find.byType(ImageCropGuide), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await _selectCrop(tester);

    expect(find.text('banner.png'), findsOneWidget);
    expect(find.text(l10n.settingsBannerCropHint), findsOneWidget);

    await _tapUpload(tester);

    expect(uploaded, isNotNull);
    expect(uploaded!.name, endsWith('.png'));
    expect(uploaded!.bytes, isNotEmpty);
  });

  testWidgets('a failed upload shows the error', (tester) async {
    await _pump(
      tester,
      BannerUploadSheet(
        pickImage: () async => _asset('banner.png', _png),
        uploadImage: (_) async => false,
      ),
    );

    await tester.tap(_button(l10n.settingsBannerChooseImage));
    await _decode(tester);
    await _selectCrop(tester);
    await _tapUpload(tester);

    expect(find.text(l10n.settingsBannerUploadError), findsOneWidget);
  });

  testWidgets('an invalid image bytes fail during the crop', (tester) async {
    await _pump(
      tester,
      BannerUploadSheet(
        pickImage: () async =>
            _asset('broken.png', Uint8List.fromList([1, 2, 3, 4, 5])),
      ),
    );

    await tester.tap(_button(l10n.settingsBannerChooseImage));
    await _decode(tester);

    expect(find.text(l10n.settingsBannerCropError), findsOneWidget);
  });

  testWidgets('cancel closes the sheet', (tester) async {
    await _pump(tester, const BannerUploadSheet());

    await tester.tap(_button(l10n.settingsCommonCancel));
    await tester.pumpAndSettle();

    expect(find.byType(BannerUploadSheet), findsNothing);
  });

  testWidgets('a current banner renders its network image and gradient', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localUserProvider.overrideWithValue(
            const UserModel(
              uuid: 'u1',
              name: 'Ada',
              bannerPictureUUID: 'banner-1',
              bannerColor: ProfileGradient(
                angle: 45,
                stops: [
                  ProfileGradientStop(color: '#FF0000', position: 0),
                  ProfileGradientStop(color: '#0000FF', position: 100),
                ],
              ),
            ),
          ),
          profilePictureUriProvider('banner-1').overrideWith(
            (ref) async => 'https://cdn.test/banner.png',
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: Scaffold(
            body: SingleChildScrollView(child: BannerUploadSheet()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(Image), findsOneWidget);
    expect(find.text(l10n.settingsBannerRemoveAction), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed upload error can be dismissed', (tester) async {
    await _pump(
      tester,
      BannerUploadSheet(
        pickImage: () async => _asset('banner.png', _png),
        uploadImage: (_) async => false,
      ),
    );

    await tester.tap(_button(l10n.settingsBannerChooseImage));
    await _decode(tester);
    await _selectCrop(tester);
    await _tapUpload(tester);
    expect(find.text(l10n.settingsBannerUploadError), findsOneWidget);

    final status = tester.widget<StatusMessage>(find.byType(StatusMessage));
    status.onClose!.call();
    await tester.pump();

    expect(find.text(l10n.settingsBannerUploadError), findsNothing);
  });
}
