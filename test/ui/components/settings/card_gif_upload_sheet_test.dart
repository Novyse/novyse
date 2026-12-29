import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/storage/file/file.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/settings/card_gif_upload_sheet.dart';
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
  extension: name.split('.').last,
);

Future<void> _pump(WidgetTester tester, CardGifUploadSheet sheet) async {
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

void main() {
  testWidgets('starts without a preview and with upload disabled', (
    tester,
  ) async {
    await _pump(tester, const CardGifUploadSheet());

    expect(find.text(l10n.settingsCardGifChooseImage), findsOneWidget);
    expect(find.text(l10n.settingsCardGifRemoveAction), findsNothing);
    expect(
      tester
          .widget<AppButton>(_button(l10n.settingsCardGifUploadAction))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a null pick changes nothing', (tester) async {
    await _pump(
      tester,
      CardGifUploadSheet(pickGif: () async => null),
    );

    await tester.tap(_button(l10n.settingsCardGifChooseImage));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsCardGifNotGifError), findsNothing);
  });

  testWidgets('a non-GIF image is rejected', (tester) async {
    await _pump(
      tester,
      CardGifUploadSheet(
        pickGif: () async => _asset('photo.png', _png),
      ),
    );

    await tester.tap(_button(l10n.settingsCardGifChooseImage));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsCardGifNotGifError), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(_button(l10n.settingsCardGifUploadAction))
          .onPressed,
      isNull,
    );
  });

  testWidgets('an empty file is rejected by validation', (tester) async {
    await _pump(
      tester,
      CardGifUploadSheet(
        pickGif: () async => _asset('empty.gif', Uint8List(0)),
      ),
    );

    await tester.tap(_button(l10n.settingsCardGifChooseImage));
    await tester.pumpAndSettle();

    expect(find.byType(StatusMessage), findsOneWidget);
  });

  testWidgets('a GIF is accepted and uploaded', (tester) async {
    PickedFileAsset? uploaded;
    final gif = Uint8List.fromList([...'GIF89a'.codeUnits, 0, 0]);
    await _pump(
      tester,
      CardGifUploadSheet(
        pickGif: () async => _asset('anim.gif', gif),
        uploadGif: (asset) async {
          uploaded = asset;
          return true;
        },
      ),
    );

    await tester.tap(_button(l10n.settingsCardGifChooseImage));
    await tester.pumpAndSettle();

    expect(find.text('anim.gif'), findsOneWidget);
    expect(find.text(l10n.settingsCardGifNotGifError), findsNothing);

    await tester.tap(_button(l10n.settingsCardGifUploadAction));
    await tester.pumpAndSettle();

    expect(uploaded, isNotNull);
    expect(uploaded!.name, 'anim.gif');
  });

  testWidgets('a GIF detected by mime type is accepted', (tester) async {
    PickedFileAsset? uploaded;
    await _pump(
      tester,
      CardGifUploadSheet(
        pickGif: () async => _asset('anim.gif', _png),
        uploadGif: (asset) async {
          uploaded = asset;
          return false;
        },
      ),
    );

    await tester.tap(_button(l10n.settingsCardGifChooseImage));
    await tester.pumpAndSettle();
    await tester.tap(_button(l10n.settingsCardGifUploadAction));
    await tester.pumpAndSettle();

    expect(uploaded, isNotNull);
    expect(find.text(l10n.settingsCardGifUploadError), findsOneWidget);
  });

  testWidgets('cancel closes the sheet', (tester) async {
    await _pump(tester, const CardGifUploadSheet());

    await tester.tap(_button(l10n.settingsCommonCancel));
    await tester.pumpAndSettle();

    expect(find.byType(CardGifUploadSheet), findsNothing);
  });
}
