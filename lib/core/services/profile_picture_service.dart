import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/storage/file/file_storage.dart';
import 'package:novyse/core/storage/file/s3_adapter.dart';

/// Singleton service responsible for managing, downloading, and resolving profile pictures.
class ProfilePictureService {
  ProfilePictureService._();

  static final ProfilePictureService instance = ProfilePictureService._();

  AppDatabase get _database => AppDatabase.instance;
  FileStorage get _storage => FileStorage.instance;
  Gateway get _gateway => apiGateway;
  S3Adapter get _s3Adapter => S3Adapter.instance;

  /// In-flight downloads map to avoid concurrent duplicate requests.
  final Map<String, Future<String?>> _inFlightDownloads = {};

  /// Same ceiling the previous client enforced for a profile photo.
  static const int maxProfilePictureBytes = 5 * 1024 * 1024;

  /// Requests a presigned upload, puts the bytes on S3, confirms with the
  /// backend, then stores the file locally and links it to [userUUID].
  ///
  /// `picture.update` → S3 PUT → `picture.confirm` → local file + profile event.
  Future<bool> uploadProfilePicture({
    required String userUUID,
    required String name,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    if (userUUID.isEmpty || bytes.isEmpty) return false;
    if (bytes.length > maxProfilePictureBytes) return false;
    final safeName = name.trim().isEmpty ? 'avatar.jpg' : name.trim();
    final safeMime = mimeType.trim().isEmpty
        ? 'application/octet-stream'
        : mimeType;

    try {
      final presign = await _gateway.user.profile.picture.update(
        safeName,
        safeMime,
        bytes.length,
      );
      final fileUUID = presign.fileUUID;
      final uploadURL = presign.uploadURL;
      if (!presign.success ||
          fileUUID == null ||
          fileUUID.isEmpty ||
          uploadURL == null ||
          uploadURL.isEmpty) {
        return false;
      }

      final uploaded = await _s3Adapter.upload(
        uploadURL: uploadURL,
        fileUUID: fileUUID,
        bytes: bytes,
        mimeType: safeMime,
      );
      if (!uploaded) return false;

      final confirm = await _gateway.user.profile.picture.confirm(fileUUID);
      if (!confirm.success) return false;

      final confirmedUUID = confirm.fileUUID;
      final linkedUUID = (confirmedUUID != null && confirmedUUID.isNotEmpty)
          ? confirmedUUID
          : fileUUID;

      // Persist the same bytes that were PUT to S3 (the cropped PNG). Copying
      // the picker file would store the uncropped original locally, so the
      // avatar and ColorScheme sampling saw mostly background white.
      final ref = (await _storage.save.byBytes(bytes, linkedUUID)).ref;

      await _database.file.add(
        linkedUUID,
        safeName,
        safeMime,
        bytes.length,
        ref: ref,
      );

      await GlobalEventEmitter.instance.user.profile.update({
        'userUUID': userUUID,
        'profilePictureUUID': linkedUUID,
      }, confirm.profileEventID);

      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.profileMedia,
        message: 'avatar upload failed',
        err: e,
      );
      return false;
    }
  }

  Future<bool> uploadBannerPicture({
    required String userUUID,
    required String name,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    if (userUUID.isEmpty || bytes.isEmpty) return false;
    if (bytes.length > maxProfilePictureBytes) return false;
    final safeName = name.trim().isEmpty ? 'banner.jpg' : name.trim();
    final safeMime = mimeType.trim().isEmpty
        ? 'application/octet-stream'
        : mimeType;

    try {
      final presign = await _gateway.user.profile.banner.update(
        safeName,
        safeMime,
        bytes.length,
      );
      final fileUUID = presign.fileUUID;
      final uploadURL = presign.uploadURL;
      if (!presign.success ||
          fileUUID == null ||
          fileUUID.isEmpty ||
          uploadURL == null ||
          uploadURL.isEmpty) {
        return false;
      }

      final uploaded = await _s3Adapter.upload(
        uploadURL: uploadURL,
        fileUUID: fileUUID,
        bytes: bytes,
        mimeType: safeMime,
      );
      if (!uploaded) return false;

      final confirm = await _gateway.user.profile.banner.confirm(fileUUID);
      if (!confirm.success) return false;

      final confirmedUUID = confirm.fileUUID;
      final linkedUUID = (confirmedUUID != null && confirmedUUID.isNotEmpty)
          ? confirmedUUID
          : fileUUID;

      final ref = (await _storage.save.byBytes(bytes, linkedUUID)).ref;

      await _database.file.add(
        linkedUUID,
        safeName,
        safeMime,
        bytes.length,
        ref: ref,
      );

      await GlobalEventEmitter.instance.user.profile.update({
        'userUUID': userUUID,
        'bannerPictureUUID': linkedUUID,
      }, confirm.profileEventID);

      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.profileMedia,
        message: 'banner upload failed',
        err: e,
      );
      return false;
    }
  }

  Future<bool> removeProfilePicture({required String userUUID}) async {
    if (userUUID.isEmpty) return false;
    try {
      final res = await _gateway.user.profile.picture.remove();
      if (!res.success) return false;

      await GlobalEventEmitter.instance.user.profile.update({
        'userUUID': userUUID,
        'profilePictureUUID': null,
      }, res.profileEventID);

      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.profileMedia,
        message: 'avatar remove failed',
        err: e,
      );
      return false;
    }
  }

  Future<bool> removeBannerPicture({required String userUUID}) async {
    if (userUUID.isEmpty) return false;
    try {
      final res = await _gateway.user.profile.banner.remove();
      if (!res.success) return false;

      await GlobalEventEmitter.instance.user.profile.update({
        'userUUID': userUUID,
        'bannerPictureUUID': null,
      }, res.profileEventID);

      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.profileMedia,
        message: 'banner remove failed',
        err: e,
      );
      return false;
    }
  }

  Future<bool> uploadCardPicture({
    required String userUUID,
    required String name,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    if (userUUID.isEmpty || bytes.isEmpty) return false;
    if (bytes.length > maxProfilePictureBytes) return false;
    final safeName = name.trim().isEmpty ? 'card.gif' : name.trim();
    final safeMime = mimeType.trim().isEmpty ? 'image/gif' : mimeType;

    try {
      final presign = await _gateway.user.profile.card.update(
        safeName,
        safeMime,
        bytes.length,
      );
      final fileUUID = presign.fileUUID;
      final uploadURL = presign.uploadURL;
      if (!presign.success ||
          fileUUID == null ||
          fileUUID.isEmpty ||
          uploadURL == null ||
          uploadURL.isEmpty) {
        return false;
      }

      final uploaded = await _s3Adapter.upload(
        uploadURL: uploadURL,
        fileUUID: fileUUID,
        bytes: bytes,
        mimeType: safeMime,
      );
      if (!uploaded) return false;

      final confirm = await _gateway.user.profile.card.confirm(fileUUID);
      if (!confirm.success) return false;

      final confirmedUUID = confirm.fileUUID;
      final linkedUUID = (confirmedUUID != null && confirmedUUID.isNotEmpty)
          ? confirmedUUID
          : fileUUID;

      final ref = (await _storage.save.byBytes(bytes, linkedUUID)).ref;

      await _database.file.add(
        linkedUUID,
        safeName,
        safeMime,
        bytes.length,
        ref: ref,
      );

      await GlobalEventEmitter.instance.user.profile.update({
        'userUUID': userUUID,
        'cardPictureUUID': linkedUUID,
      }, confirm.profileEventID);

      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.profileMedia,
        message: 'card upload failed',
        err: e,
      );
      return false;
    }
  }

  Future<bool> removeCardPicture({required String userUUID}) async {
    if (userUUID.isEmpty) return false;
    try {
      final res = await _gateway.user.profile.card.remove();
      if (!res.success) return false;

      await GlobalEventEmitter.instance.user.profile.update({
        'userUUID': userUUID,
        'cardPictureUUID': null,
      }, res.profileEventID);

      return true;
    } catch (e) {
      AppLog.error(
        LogEvents.profileMedia,
        message: 'card remove failed',
        err: e,
      );
      return false;
    }
  }

  /// Downloads profile picture metadata from the server, fetches file bytes from S3,
  /// saves to local storage, and updates SQLite database ref.
  Future<String?> downloadProfilePicture(String fileUUID) async {
    if (fileUUID.isEmpty) {
      return null;
    }

    try {
      // 1. Download file metadata from server via API Gateway
      final meta = await _gateway.file.retrieve(fileUUID);
      if (!meta.success ||
          meta.downloadURL == null ||
          meta.downloadURL!.isEmpty) {
        AppLog.warn(
          LogEvents.fileDownload,
          message: 'download metadata unavailable',
          data: <String, Object?>{'fileRef': fileUUID},
        );
        return null;
      }

      if (meta.mimeType == null || meta.size == null) {
        AppLog.warn(
          LogEvents.fileDownload,
          message: 'metadata incomplete',
          data: <String, Object?>{'fileRef': fileUUID},
        );
        return null;
      }

      final downloadURL = meta.downloadURL!;
      final name = meta.name ?? fileUUID;
      final mimeType = meta.mimeType!;
      final size = meta.size!;

      // 2. Insert file info into SQLite database
      await _database.file.add(fileUUID, name, mimeType, size);

      // 3. Download bytes from S3 presigned URL
      final Uint8List bytes = await _s3Adapter.download(
        downloadURL: downloadURL,
        fileUUID: fileUUID,
      );

      if (bytes.isEmpty) {
        AppLog.warn(
          LogEvents.fileDownload,
          message: 'downloaded empty body',
          data: <String, Object?>{'fileRef': fileUUID},
        );
        return null;
      }

      // 4. Save bytes to local file storage
      final saveResult = await _storage.save.byBytes(bytes, fileUUID);
      if (saveResult.ref.isEmpty) {
        AppLog.warn(
          LogEvents.fileDownload,
          message: 'save returned empty ref',
          data: <String, Object?>{'fileRef': fileUUID},
        );
        return null;
      }

      // 5. Update file info in database
      await _database.file.update.ref(fileUUID, saveResult.ref);

      return saveResult.ref;
    } catch (e) {
      AppLog.error(
        LogEvents.fileDownload,
        message: 'profile picture download failed',
        data: <String, Object?>{'fileRef': fileUUID},
        err: e,
      );
      return null;
    }
  }

  /// Resolves the local or remote URI of a profile picture given its [uuid] or direct [uri].
  ///
  /// Returns `null` if no profile picture exists or if retrieval fails.
  Future<String?> getProfilePictureUri(String? uuid, {String? uri}) async {
    if (uri != null && uri.isNotEmpty) {
      return uri;
    }

    if (uuid == null || uuid.isEmpty) {
      return null;
    }

    try {
      // Check if file ref exists in database
      String? fetchedRef = await _database.file.get.ref(uuid);

      // If ref exists in DB, check if file exists on disk/storage
      if (fetchedRef != null && fetchedRef.isNotEmpty) {
        final existingUri = await _storage.read(fetchedRef);
        if (existingUri != null && existingUri.isNotEmpty) {
          return existingUri;
        }
      }

      // If missing from DB or storage, download it with deduplication
      if (_inFlightDownloads.containsKey(uuid)) {
        return await _inFlightDownloads[uuid];
      }

      final downloadFuture = _downloadAndResolveUri(uuid);
      _inFlightDownloads[uuid] = downloadFuture;

      try {
        return await downloadFuture;
      } finally {
        final inFlight = _inFlightDownloads.remove(uuid);
        if (inFlight != null) unawaited(inFlight);
      }
    } catch (error) {
      AppLog.error(
        LogEvents.fileDownload,
        message: 'profile picture ref fetch failed',
        err: error,
      );
      return null;
    }
  }

  Future<String?> _downloadAndResolveUri(String uuid) async {
    final downloadedRef = await downloadProfilePicture(uuid);
    if (downloadedRef != null && downloadedRef.isNotEmpty) {
      return await _storage.read(downloadedRef);
    }
    return null;
  }
}

/// Riverpod provider for [ProfilePictureService].
final profilePictureServiceProvider = Provider<ProfilePictureService>((ref) {
  return ProfilePictureService.instance;
});

/// Riverpod FutureProvider family for resolving a profile picture URI by UUID.
final profilePictureUriProvider = FutureProvider.family<String?, String?>((
  ref,
  uuid,
) async {
  if (uuid == null || uuid.isEmpty) return null;
  final service = ref.watch(profilePictureServiceProvider);
  return service.getProfilePictureUri(uuid);
});
