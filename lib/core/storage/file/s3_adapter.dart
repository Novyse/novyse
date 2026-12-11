import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/file/file_storage.dart';
import 'package:novyse/core/storage/file/file_type.dart';

typedef TransferProgressCallback = void Function({
  required int loaded,
  required int total,
});

/// S3 upload and download adapter using presigned URLs and Dio.
class S3Adapter {
  static final S3Adapter _defaultInstance = S3Adapter();

  static S3Adapter? debugInstance;
  static S3Adapter get instance => debugInstance ?? _defaultInstance;

  static final Map<String, CancelToken> _activeTransfers = {};
  final Dio _dio;
  final FileStorage _storage;

  S3Adapter({Dio? dio, FileStorage? storage})
    : _dio = dio ?? Dio(),
      _storage = storage ?? FileStorage.instance;

  /// Uploads a file or byte array to an S3 bucket using a presigned PUT URL with progress tracking.
  Future<bool> upload({
    required String uploadURL,
    required String fileUUID,
    String? fileUriOrRef,
    Uint8List? bytes,
    String? mimeType,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    if (uploadURL.isEmpty) {
      throw ArgumentError('Presigned uploadURL is required.');
    }

    final fileBytes =
        bytes ??
        (fileUriOrRef != null ? await _storage.getBytes(fileUriOrRef) : null);
    if (fileBytes == null || fileBytes.isEmpty) {
      AppLog.warn(LogEvents.fileUpload, message: 'upload skipped: bytes unavailable', data: <String, Object?>{'fileRef': fileUUID});
      return false;
    }

    final token = cancelToken ?? CancelToken();
    _activeTransfers[fileUUID] = token;
    final watch = Stopwatch()..start();

    AppLog.info(
      LogEvents.fileUpload,
      message: 'file upload start',
      data: <String, Object?>{'fileRef': fileUUID, 'bytes': fileBytes.length},
    );

    final resolvedMime =
        (mimeType != null && mimeType.isNotEmpty && mimeType != defaultMimeType)
        ? mimeType
        : getMimeType(fileUriOrRef, headerBytes: fileBytes);

    try {
      if (onProgress != null) {
        onProgress(0, fileBytes.length);
      }

      final response = await _dio.put(
        uploadURL,
        data: Stream.fromIterable([fileBytes]),
        options: Options(
          headers: {
            'Content-Type': resolvedMime,
            'Content-Length': fileBytes.length.toString(),
          },
        ),
        cancelToken: token,
        onSendProgress: (sent, total) {
          if (onProgress != null) {
            onProgress(sent, total > 0 ? total : fileBytes.length);
          }
        },
      );

      final ok =
          response.statusCode != null &&
          response.statusCode! >= 200 &&
          response.statusCode! < 300;
      AppLog.info(
        LogEvents.fileUpload,
        message: 'file upload end',
        data: <String, Object?>{
          'fileRef': fileUUID,
          'bytes': fileBytes.length,
          'status': response.statusCode,
          'state': ok ? 'ok' : 'failed',
          'durationMs': watch.elapsedMilliseconds,
        },
      );
      return ok;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        
        AppLog.warn(
          LogEvents.fileUpload,
          message: 'file upload cancelled',
          data: <String, Object?>{
            'fileRef': fileUUID,
            'bytes': fileBytes.length,
            'durationMs': watch.elapsedMilliseconds,
          },
          err: e,
        );
        return false;
      }
      
      AppLog.error(
        LogEvents.fileUpload,
        message: 'file upload failed',
        data: <String, Object?>{
          'fileRef': fileUUID,
          'bytes': fileBytes.length,
          'durationMs': watch.elapsedMilliseconds,
        },
        err: e,
      );
      return false;
    } catch (e) {
      
      AppLog.error(
        LogEvents.fileUpload,
        message: 'file upload failed',
        data: <String, Object?>{'fileRef': fileUUID},
        err: e,
      );
      return false;
    } finally {
      _activeTransfers.remove(fileUUID);
    }
  }

  /// Downloads a file from S3 using a presigned GET URL with progress tracking.
  Future<Uint8List> download({
    required String downloadURL,
    required String fileUUID,
    CancelToken? cancelToken,
    void Function(int loaded, int total)? onProgress,
  }) async {
    if (downloadURL.isEmpty) {
      throw ArgumentError('Presigned downloadURL is required.');
    }

    final token = cancelToken ?? CancelToken();
    _activeTransfers[fileUUID] = token;
    final watch = Stopwatch()..start();

    AppLog.info(
      LogEvents.fileDownload,
      message: 'file download start',
      data: <String, Object?>{'fileRef': fileUUID},
    );

    try {
      final response = await _dio.get<List<int>>(
        downloadURL,
        options: Options(responseType: ResponseType.bytes),
        cancelToken: token,
        onReceiveProgress: (received, total) {
          if (onProgress != null) {
            onProgress(received, total > 0 ? total : 0);
          }
        },
      );

      if (response.statusCode != null &&
          response.statusCode! >= 200 &&
          response.statusCode! < 300 &&
          response.data != null) {
        final data = response.data!;
        final bytes = data is Uint8List ? data : Uint8List.fromList(data);
        AppLog.info(
          LogEvents.fileDownload,
          message: 'file download end',
          data: <String, Object?>{
            'fileRef': fileUUID,
            'bytes': bytes.length,
            'status': response.statusCode,
            'state': 'ok',
            'durationMs': watch.elapsedMilliseconds,
          },
        );
        return bytes;
      }
      throw Exception(
        'Failed to download file from S3: status ${response.statusCode}',
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        
        AppLog.warn(
          LogEvents.fileDownload,
          message: 'file download cancelled',
          data: <String, Object?>{'fileRef': fileUUID},
          err: e,
        );
        throw Exception('Download cancelled');
      }
      
      AppLog.error(
        LogEvents.fileDownload,
        message: 'file download failed',
        data: <String, Object?>{
          'fileRef': fileUUID,
          'durationMs': watch.elapsedMilliseconds,
        },
        err: e,
      );
      rethrow;
    } catch (e) {
      
      AppLog.error(
        LogEvents.fileDownload,
        message: 'file download failed',
        data: <String, Object?>{'fileRef': fileUUID},
        err: e,
      );
      rethrow;
    } finally {
      _activeTransfers.remove(fileUUID);
    }
  }

  /// Cancels an active file transfer by its UUID.
  static void cancel(String fileUUID) {
    if (_activeTransfers.containsKey(fileUUID)) {
      _activeTransfers[fileUUID]?.cancel('Transfer cancelled by user.');
      _activeTransfers.remove(fileUUID);
    }
  }

  /// Checks if a file transfer is currently active.
  static bool isActive(String fileUUID) {
    return _activeTransfers.containsKey(fileUUID);
  }
}
