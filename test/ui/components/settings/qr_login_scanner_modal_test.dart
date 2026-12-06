import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/settings/qr_login_scanner_modal.dart';
import 'package:novyse_auth/novyse_auth.dart' show AuthResult, JsonMap;

typedef _Auth = Future<AuthResult<JsonMap>> Function(String token);

final l10n = lookupAppL10n(const Locale('en'));

void _detect(WidgetTester tester, String? rawValue) {
  final scanner = tester.widget<MobileScanner>(find.byType(MobileScanner));
  scanner.onDetect!(
    BarcodeCapture(barcodes: [Barcode(rawValue: rawValue)]),
  );
}

Future<void> _pumpModal(
  WidgetTester tester, {
  _Auth? authenticator,
  bool throughDialog = false,
}) async {
  if (!throughDialog) {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: QrLoginScannerModal(authenticator: authenticator),
      ),
    );
    await tester.pump();
    return;
  }

  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showQrLoginScannerModal(
              context,
              authenticator: authenticator,
            ),
            child: const Text('open scanner'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open scanner'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('renders the modal chrome', (tester) async {
    await _pumpModal(tester);

    expect(find.text('Scan QR Code'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byType(MobileScanner), findsOneWidget);
  });

  testWidgets('the back button closes the modal', (tester) async {
    await _pumpModal(tester, throughDialog: true);
    expect(find.byType(QrLoginScannerModal), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(QrLoginScannerModal), findsNothing);
    expect(find.text('open scanner'), findsOneWidget);
  });

  testWidgets('a scan opens the authorizing overlay then succeeds', (
    tester,
  ) async {
    final completer = Completer<AuthResult<JsonMap>>();
    await _pumpModal(tester, authenticator: (token) => completer.future);

    _detect(tester, 'token-1');
    await tester.pump();

    expect(find.text('Authorizing sign-in...'), findsOneWidget);

    completer.complete(const AuthResult<JsonMap>.success({}));
    await tester.pump();
    await tester.pump();

    expect(find.text('Device authorized'), findsOneWidget);
    expect(find.textContaining('Done'), findsOneWidget);
  });

  testWidgets('a refused token shows the failure overlay', (tester) async {
    await _pumpModal(
      tester,
      authenticator: (_) async =>
          const AuthResult<JsonMap>.failure('invalid token'),
    );

    _detect(tester, 'token-2');
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Scan again'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('the failure overlay can be dismissed', (tester) async {
    await _pumpModal(
      tester,
      throughDialog: true,
      authenticator: (_) async =>
          const AuthResult<JsonMap>.failure('invalid token'),
    );

    _detect(tester, 'token-3');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(QrLoginScannerModal), findsNothing);
  });

  testWidgets('scan again returns to the camera', (tester) async {
    await _pumpModal(
      tester,
      authenticator: (_) async =>
          const AuthResult<JsonMap>.failure('invalid token'),
    );

    _detect(tester, 'token-4');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.textContaining('Scan again'));
    await tester.pump();

    expect(find.textContaining('Scan again'), findsNothing);
  });

  testWidgets('the success button closes the modal', (tester) async {
    await _pumpModal(
      tester,
      throughDialog: true,
      authenticator: (_) async => const AuthResult<JsonMap>.success({}),
    );

    _detect(tester, 'token-5');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.textContaining('Done'));
    await tester.pumpAndSettle();

    expect(find.byType(QrLoginScannerModal), findsNothing);
  });

  testWidgets('an empty barcode is ignored', (tester) async {
    var calls = 0;
    await _pumpModal(
      tester,
      authenticator: (_) async {
        calls++;
        return const AuthResult<JsonMap>.success({});
      },
    );

    _detect(tester, null);
    _detect(tester, '   ');
    await tester.pump();

    expect(calls, 0);
    expect(find.text('Authorizing sign-in...'), findsNothing);
  });

  testWidgets('a thrown authenticator shows the failure overlay', (
    tester,
  ) async {
    await _pumpModal(
      tester,
      authenticator: (_) async => throw StateError('boom'),
    );

    _detect(tester, 'token-6');
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Scan again'), findsOneWidget);
  });

  testWidgets('an empty barcode list is ignored', (tester) async {
    var calls = 0;
    await _pumpModal(
      tester,
      authenticator: (_) async {
        calls++;
        return const AuthResult<JsonMap>.success({});
      },
    );

    final scanner = tester.widget<MobileScanner>(find.byType(MobileScanner));
    scanner.onDetect!(const BarcodeCapture(barcodes: []));
    await tester.pump();

    expect(calls, 0);
  });

  group('camera state', () {
    MobileScannerController controller(WidgetTester tester) =>
        tester.widget<MobileScanner>(find.byType(MobileScanner)).controller!;

    Future<void> setState(
      WidgetTester tester, {
      bool isRunning = true,
      int? cameras = 2,
      TorchState torch = TorchState.off,
      MobileScannerException? error,
    }) async {
      controller(tester).value = MobileScannerState(
        availableCameras: cameras,
        cameraDirection: CameraFacing.back,
        cameraLensType: CameraLensType.any,
        isInitialized: true,
        isStarting: false,
        isRunning: isRunning,
        size: const Size(720, 1280),
        torchState: torch,
        zoomScale: 1,
        deviceOrientation: DeviceOrientation.portraitUp,
        error: error,
      );
      await tester.pump();
    }

    testWidgets('a running camera shows the scan frame and the hint', (
      tester,
    ) async {
      await _pumpModal(tester);
      await setState(tester);

      expect(find.text(l10n.qrLoginScannerInstruction), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('a stopped camera hides the scan frame', (tester) async {
      await _pumpModal(tester);
      await setState(tester, isRunning: false);

      expect(find.text(l10n.qrLoginScannerInstruction), findsNothing);
    });

    testWidgets('the torch and switch actions are mobile-only', (
      tester,
    ) async {
      await _pumpModal(tester);
      await setState(tester, torch: TorchState.on);

      // On desktop the header has no camera actions at all.
      expect(find.byTooltip(l10n.qrLoginScannerTorchOn), findsNothing);
      expect(find.byTooltip(l10n.qrLoginScannerTorchOff), findsNothing);
      expect(find.byTooltip(l10n.qrLoginScannerSwitchCamera), findsNothing);
      expect(find.byType(QrLoginScannerModal), findsOneWidget);
    });

    testWidgets('a camera error shows the generic error card', (tester) async {
      await _pumpModal(tester);
      await setState(
        tester,
        isRunning: false,
        error: const MobileScannerException(
          errorCode: MobileScannerErrorCode.genericError,
        ),
      );

      expect(find.text(l10n.qrLoginScannerCameraErrorTitle), findsOneWidget);
      expect(find.text(l10n.qrLoginScannerCameraErrorMessage), findsOneWidget);
    });

    testWidgets('a denied permission shows the permission card', (
      tester,
    ) async {
      await _pumpModal(tester);
      await setState(
        tester,
        isRunning: false,
        error: const MobileScannerException(
          errorCode: MobileScannerErrorCode.permissionDenied,
        ),
      );

      expect(
        find.text(l10n.qrLoginScannerCameraPermissionTitle),
        findsOneWidget,
      );
      expect(
        find.text(l10n.qrLoginScannerCameraPermissionMessage),
        findsOneWidget,
      );
    });
  });
}
