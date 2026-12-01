import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/profile_picture_service.dart';

void main() {
  final service = ProfilePictureService.instance;
  final bytes = Uint8List.fromList([1, 2, 3]);

  group('early returns', () {
    test('rejects an empty user or empty bytes for pictures', () async {
      expect(
        await service.uploadProfilePicture(
          userUUID: '',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: bytes,
        ),
        isFalse,
      );
      expect(
        await service.uploadProfilePicture(
          userUUID: 'u1',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: Uint8List(0),
        ),
        isFalse,
      );
    });

    test('rejects a picture larger than the ceiling', () async {
      final tooBig = Uint8List(ProfilePictureService.maxProfilePictureBytes + 1);

      expect(
        await service.uploadProfilePicture(
          userUUID: 'u1',
          name: 'a.png',
          mimeType: 'image/png',
          bytes: tooBig,
        ),
        isFalse,
      );
    });

    test('rejects empty users and bytes for banners', () async {
      expect(
        await service.uploadBannerPicture(
          userUUID: '',
          name: 'b.png',
          mimeType: 'image/png',
          bytes: bytes,
        ),
        isFalse,
      );
      expect(
        await service.uploadBannerPicture(
          userUUID: 'u1',
          name: 'b.png',
          mimeType: 'image/png',
          bytes: Uint8List(0),
        ),
        isFalse,
      );
      expect(
        await service.uploadBannerPicture(
          userUUID: 'u1',
          name: 'b.png',
          mimeType: 'image/png',
          bytes: Uint8List(ProfilePictureService.maxProfilePictureBytes + 1),
        ),
        isFalse,
      );
    });

    test('rejects empty users and bytes for cards', () async {
      expect(
        await service.uploadCardPicture(
          userUUID: '',
          name: 'c.gif',
          mimeType: 'image/gif',
          bytes: bytes,
        ),
        isFalse,
      );
      expect(
        await service.uploadCardPicture(
          userUUID: 'u1',
          name: 'c.gif',
          mimeType: 'image/gif',
          bytes: Uint8List(0),
        ),
        isFalse,
      );
      expect(
        await service.uploadCardPicture(
          userUUID: 'u1',
          name: 'c.gif',
          mimeType: 'image/gif',
          bytes: Uint8List(ProfilePictureService.maxProfilePictureBytes + 1),
        ),
        isFalse,
      );
    });

    test('rejects an empty user on every removal', () async {
      expect(await service.removeProfilePicture(userUUID: ''), isFalse);
      expect(await service.removeBannerPicture(userUUID: ''), isFalse);
      expect(await service.removeCardPicture(userUUID: ''), isFalse);
    });

    test('returns null for an empty download uuid', () async {
      expect(await service.downloadProfilePicture(''), isNull);
    });
  });

  group('uri resolution', () {
    test('returns a provided uri as-is', () async {
      expect(
        await service.getProfilePictureUri(null, uri: 'https://cdn.test/a.png'),
        'https://cdn.test/a.png',
      );
    });

    test('returns null without a uri or a uuid', () async {
      expect(await service.getProfilePictureUri(null), isNull);
      expect(await service.getProfilePictureUri(''), isNull);
    });

    test('the provider resolves the same service', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(profilePictureServiceProvider),
        same(ProfilePictureService.instance),
      );
    });

    test('the uri provider short circuits a null uuid', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(await container.read(profilePictureUriProvider(null).future), isNull);
      expect(await container.read(profilePictureUriProvider('').future), isNull);
    });
  });
}
