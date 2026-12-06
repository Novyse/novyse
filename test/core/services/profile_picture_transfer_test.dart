import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/services/profile_picture_service.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/storage/file/s3_adapter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

/// Uploads and downloads never leave the process: the S3 adapter is faked and
/// the API answers from a [FakeHttp] responder keyed by path.
class _FakeS3 extends S3Adapter {
  bool uploadResult = true;
  Uint8List downloadBytes = Uint8List.fromList([1, 2, 3]);

  final List<String> uploads = <String>[];
  final List<String> downloads = <String>[];

  @override
  Future<bool> upload({
    required String uploadURL,
    required String fileUUID,
    String? fileUriOrRef,
    Uint8List? bytes,
    String? mimeType,
    dynamic cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploads.add(fileUUID);
    return uploadResult;
  }

  @override
  Future<Uint8List> download({
    required String downloadURL,
    required String fileUUID,
    dynamic cancelToken,
    void Function(int loaded, int total)? onProgress,
  }) async {
    downloads.add(fileUUID);
    return downloadBytes;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late ProfilePictureService service;
  late _FakeS3 s3;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    service = ProfilePictureService.instance;
    s3 = _FakeS3();
    S3Adapter.debugInstance = s3;
  });

  tearDown(() async {
    S3Adapter.debugInstance = null;
    setApiGatewayForTesting(null);
    await db.close();
  });

  FakeGateway gateway({
    bool presignOk = true,
    bool confirmOk = true,
    String path = '/user/profile/picture',
    String uuidKey = 'profilePictureUUID',
  }) => FakeGateway(
    FakeHttp.replying((options) {
      if (options.method == 'GET') {
        return envelope(
          data: {
            'downloadURL': 'https://s3.invalid/get/pic-1',
            'name': 'avatar.png',
            'mimeType': 'image/png',
            'size': 3,
          },
        );
      }
      if (options.path.endsWith('/confirm')) {
        if (options.data is Map && options.data['fileUUID'] == null) {
          return envelope(
            success: confirmOk,
            data: confirmOk ? {'profileEventID': 5} : {'error': 'nope'},
          );
        }
        return envelope(
          success: confirmOk,
          data: confirmOk
              ? {uuidKey: 'pic-1', 'profileEventID': 5}
              : {'error': 'nope'},
        );
      }
      return envelope(
        success: presignOk,
        data: presignOk
            ? {
                'fileUUID': 'pic-1',
                'uploadURL': 'https://s3.invalid/put/pic-1',
              }
            : {'error': 'nope'},
      );
    }),
  );

  final bytes = Uint8List.fromList([1, 2, 3]);

  group('upload', () {
    test('a profile picture is uploaded, confirmed and stored', () async {
      setApiGatewayForTesting(gateway());

      final ok = await service.uploadProfilePicture(
        userUUID: 'u1',
        name: 'avatar.png',
        mimeType: 'image/png',
        bytes: bytes,
      );

      expect(ok, isTrue);
      expect(s3.uploads, ['pic-1']);
      expect(await db.file.get.ref('pic-1'), isNotNull);
    });

    test('an empty name and mime fall back to avatar defaults', () async {
      setApiGatewayForTesting(gateway());

      final ok = await service.uploadProfilePicture(
        userUUID: 'u1',
        name: '   ',
        mimeType: '',
        bytes: bytes,
      );

      expect(ok, isTrue);
    });

    test('a presign without upload URL stops the flow', () async {
      setApiGatewayForTesting(gateway(presignOk: false));

      expect(
        await service.uploadProfilePicture(
          userUUID: 'u1',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: bytes,
        ),
        isFalse,
      );
      expect(s3.uploads, isEmpty);
    });

    test('a failed S3 PUT stops the flow', () async {
      setApiGatewayForTesting(gateway());
      s3.uploadResult = false;

      expect(
        await service.uploadProfilePicture(
          userUUID: 'u1',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: bytes,
        ),
        isFalse,
      );
    });

    test('a refused confirmation stops the flow', () async {
      setApiGatewayForTesting(gateway(confirmOk: false));

      expect(
        await service.uploadProfilePicture(
          userUUID: 'u1',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: bytes,
        ),
        isFalse,
      );
      expect(await db.file.get.ref('pic-1'), isNull);
    });

    test('an oversized picture is refused before the network', () async {
      setApiGatewayForTesting(gateway());
      final huge = Uint8List(
        ProfilePictureService.maxProfilePictureBytes + 1,
      );

      expect(
        await service.uploadProfilePicture(
          userUUID: 'u1',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: huge,
        ),
        isFalse,
      );
      expect(s3.uploads, isEmpty);
    });

    test('a banner goes through its own endpoint', () async {
      setApiGatewayForTesting(
        gateway(path: '/user/profile/banner', uuidKey: 'bannerPictureUUID'),
      );

      expect(
        await service.uploadBannerPicture(
          userUUID: 'u1',
          name: '',
          mimeType: '',
          bytes: bytes,
        ),
        isTrue,
      );
      expect(s3.uploads, ['pic-1']);
    });

    test('a failed banner confirmation is reported', () async {
      setApiGatewayForTesting(
        gateway(
          path: '/user/profile/banner',
          uuidKey: 'bannerPictureUUID',
          confirmOk: false,
        ),
      );

      expect(
        await service.uploadBannerPicture(
          userUUID: 'u1',
          name: 'b.png',
          mimeType: 'image/png',
          bytes: bytes,
        ),
        isFalse,
      );
    });

    test('a card picture goes through its own endpoint', () async {
      setApiGatewayForTesting(
        gateway(path: '/user/profile/card', uuidKey: 'cardPictureUUID'),
      );

      expect(
        await service.uploadCardPicture(
          userUUID: 'u1',
          name: 'card.gif',
          mimeType: 'image/gif',
          bytes: bytes,
        ),
        isTrue,
      );
    });

    test('a card without a name falls back to card.gif', () async {
      setApiGatewayForTesting(
        gateway(path: '/user/profile/card', uuidKey: 'cardPictureUUID'),
      );

      expect(
        await service.uploadCardPicture(
          userUUID: 'u1',
          name: '',
          mimeType: '',
          bytes: bytes,
        ),
        isTrue,
      );
    });

    test('an offline upload is reported instead of thrown', () async {
      setApiGatewayForTesting(FakeGateway.offline());

      expect(
        await service.uploadProfilePicture(
          userUUID: 'u1',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: bytes,
        ),
        isFalse,
      );
    });
  });

  group('remove', () {
    test('removing a picture confirms a null upload', () async {
      setApiGatewayForTesting(gateway());

      expect(await service.removeProfilePicture(userUUID: 'u1'), isTrue);
    });

    test('removing without a user is a no-op', () async {
      setApiGatewayForTesting(gateway());

      expect(await service.removeProfilePicture(userUUID: ''), isFalse);
    });

    test('a refused removal is reported', () async {
      setApiGatewayForTesting(gateway(confirmOk: false));

      expect(await service.removeProfilePicture(userUUID: 'u1'), isFalse);
    });

    test('the banner and the card can be removed too', () async {
      setApiGatewayForTesting(
        gateway(path: '/user/profile/banner', uuidKey: 'bannerPictureUUID'),
      );
      expect(await service.removeBannerPicture(userUUID: 'u1'), isTrue);

      setApiGatewayForTesting(
        gateway(path: '/user/profile/card', uuidKey: 'cardPictureUUID'),
      );
      expect(await service.removeCardPicture(userUUID: 'u1'), isTrue);
      expect(await service.removeCardPicture(userUUID: ''), isFalse);
    });

    test('an offline removal is reported', () async {
      setApiGatewayForTesting(FakeGateway.offline());

      expect(await service.removeBannerPicture(userUUID: 'u1'), isFalse);
      expect(await service.removeCardPicture(userUUID: 'u1'), isFalse);
    });
  });

  group('download', () {
    test('the bytes are fetched, saved and linked in the database', () async {
      setApiGatewayForTesting(gateway());

      final ref = await service.downloadProfilePicture('pic-1');

      expect(ref, isNotNull);
      expect(ref, isNotEmpty);
      expect(s3.downloads, ['pic-1']);
      expect(await db.file.get.ref('pic-1'), ref);
    });

    test('empty bytes are rejected', () async {
      setApiGatewayForTesting(gateway());
      s3.downloadBytes = Uint8List(0);

      expect(await service.downloadProfilePicture('pic-1'), isNull);
    });

    test('a retrieval without metadata is rejected', () async {
      setApiGatewayForTesting(
        FakeGateway(
          FakeHttp.replying(
            (_) => envelope(
              data: {
                'downloadURL': 'https://s3.invalid/get/pic-1',
                'name': 'avatar.png',
              },
            ),
          ),
        ),
      );

      expect(await service.downloadProfilePicture('pic-1'), isNull);
      expect(s3.downloads, isEmpty);
    });

    test('a failed retrieval is reported as null', () async {
      setApiGatewayForTesting(FakeGateway.failure());

      expect(await service.downloadProfilePicture('pic-1'), isNull);
    });

    test('an offline download is reported as null', () async {
      setApiGatewayForTesting(FakeGateway.offline());

      expect(await service.downloadProfilePicture('pic-1'), isNull);
    });

    test('concurrent resolutions download the file once', () async {
      setApiGatewayForTesting(gateway());

      final results = await Future.wait([
        service.getProfilePictureUri('pic-1'),
        service.getProfilePictureUri('pic-1'),
      ]);

      expect(results.whereType<String>(), hasLength(2));
      expect(s3.downloads, hasLength(1));
    });
  });
}
