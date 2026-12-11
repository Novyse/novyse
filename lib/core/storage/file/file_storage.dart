import 'dart:io' as io;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/file/file_uri.dart';
import 'package:novyse/core/storage/file/web_blob_url.dart' as web_blob;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class FileSaveResult {
  final String ref;
  final int size;

  FileSaveResult({required this.ref, required this.size});

  Map<String, dynamic> toMap() => {'ref': ref, 'size': size};
}

/// Cross-platform local file storage manager.
///
/// Files are isolated per user under `novyse_files/<userUUID>/`. Logout wipes
/// the account folder via [clearForUser]`.
class FileStorage {
  FileStorage._();
  static final FileStorage instance = FileStorage._();

  // In-memory fallback for web or testing
  final Map<String, Uint8List> _webMemoryStore = {};
  String? _customStoragePath;
  String? _currentUserUUID;

  /// Memoised result of [_resolveStorageDirectoryPath]. The path only changes
  /// on user switch or [setCustomStoragePath], so the directory lookup and its
  /// `exists()`/`create()` round trips do not have to run for every file read.
  String? _cachedDirectoryPath;
  String? _cachedDirectoryKey;

  String? get currentUserUUID => _currentUserUUID;

  void setCustomStoragePath(String? path) {
    _customStoragePath = path;
    _invalidateDirectoryCache();
  }

  /// Sets the active user for file isolation. Null while logged out.
  void setCurrentUser(String? userUUID) {
    if (_currentUserUUID == userUUID) return;
    _currentUserUUID = userUUID;
    _invalidateDirectoryCache();
  }

  void _invalidateDirectoryCache() {
    _cachedDirectoryPath = null;
    _cachedDirectoryKey = null;
  }

  late final FileSaveService save = FileSaveService(this);

  Future<String> _getStorageDirectoryPath() async {
    final cacheKey =
        '${_customStoragePath ?? ''}\u0000${_currentUserUUID ?? ''}\u0000$kIsWeb';
    final cached = _cachedDirectoryPath;
    if (cached != null && _cachedDirectoryKey == cacheKey) return cached;

    final path = await _resolveStorageDirectoryPath();
    _cachedDirectoryKey = cacheKey;
    _cachedDirectoryPath = path;
    return path;
  }

  Future<String> _resolveStorageDirectoryPath() async {
    if (_customStoragePath != null && _customStoragePath!.isNotEmpty) {
      final base = io.Directory(_customStoragePath!);
      final target = _currentUserUUID != null
          ? io.Directory(p.join(base.path, _currentUserUUID!))
          : base;
      if (!await target.exists()) {
        await target.create(recursive: true);
      }
      return target.path;
    }

    if (kIsWeb) return '';
    String basePath;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final storageDir = io.Directory(p.join(dir.path, 'novyse_files'));
      if (!await storageDir.exists()) {
        await storageDir.create(recursive: true);
      }
      basePath = storageDir.path;
    } catch (_) {
      try {
        final temp = await getTemporaryDirectory();
        basePath = temp.path;
      } catch (_) {
        // Fallback for tests or environments without platform channels
        final sysTemp = io.Directory.systemTemp;
        final storageDir = io.Directory(
          p.join(sysTemp.path, 'novyse_local_files'),
        );
        if (!storageDir.existsSync()) {
          storageDir.createSync(recursive: true);
        }
        basePath = storageDir.path;
      }
    }

    if (_currentUserUUID != null) {
      final userDir = io.Directory(p.join(basePath, _currentUserUUID!));
      if (!await userDir.exists()) {
        await userDir.create(recursive: true);
      }
      return userDir.path;
    }
    return basePath;
  }

  /// Retrieves the file URI for a given reference key.
  Future<String?> read(String ref, [String? mimeType]) async {
    if (ref.isEmpty) return null;
    if (kIsWeb) {
      if (ref.startsWith('blob:') ||
          ref.startsWith('http://') ||
          ref.startsWith('https://') ||
          ref.startsWith('data:')) {
        return ref;
      }
      final bytes = _webMemoryStore[ref];
      if (bytes != null) {
        return web_blob.createWebBlobUrl(bytes, mimeType);
      }
      return null;
    }

    // If already a full file path that exists
    if (ref.startsWith('file://') || p.isAbsolute(ref)) {
      final file = fileFromUri(ref);
      if (await file.exists()) return file.uri.toString();
    }

    final dirPath = await _getStorageDirectoryPath();
    final file = io.File(p.join(dirPath, ref));
    if (await file.exists()) {
      return file.uri.toString();
    }
    return null;
  }

  /// Synchronously gets bytes from memory store (primarily on web/in-memory).
  Uint8List? getBytesSync(String ref) {
    if (ref.isEmpty) return null;
    return _webMemoryStore[ref];
  }

  /// Reads raw bytes of a file by its URI or reference key.
  Future<Uint8List?> getBytes(String uriOrRef) async {
    if (uriOrRef.isEmpty) return null;
    if (kIsWeb) {
      if (_webMemoryStore.containsKey(uriOrRef)) {
        return _webMemoryStore[uriOrRef];
      }
      if (uriOrRef.startsWith('blob:') ||
          uriOrRef.startsWith('http://') ||
          uriOrRef.startsWith('https://') ||
          uriOrRef.startsWith('data:')) {
        try {
          final dioInstance = Dio();
          final res = await dioInstance.get<List<int>>(
            uriOrRef,
            options: Options(responseType: ResponseType.bytes),
          );
          if (res.data != null) {
            return Uint8List.fromList(res.data!);
          }
        } catch (e) {
          AppLog.warn(LogEvents.fileStorage, message: 'web uri read failed', data: <String, Object?>{'action': 'getBytesWeb'}, err: e);
        }
      }
      return null;
    }

    try {
      String path;
      if (uriOrRef.startsWith('file://')) {
        path = filePathFromUri(uriOrRef);
      } else if (p.isAbsolute(uriOrRef)) {
        path = uriOrRef;
      } else {
        final dirPath = await _getStorageDirectoryPath();
        path = p.join(dirPath, uriOrRef);
      }

      final file = io.File(path);
      if (await file.exists()) {
        return await file.readAsBytes();
      }
      return null;
    } catch (e) {
      AppLog.warn(LogEvents.fileStorage, message: 'get bytes failed', data: <String, Object?>{'action': 'getBytes'}, err: e);
      return null;
    }
  }

  /// Checks if a file exists locally.
  Future<bool> exists(String ref) async {
    if (ref.isEmpty) return false;
    if (kIsWeb) {
      return _webMemoryStore.containsKey(ref);
    }
    try {
      final path = await read(ref);
      return path != null;
    } catch (_) {
      return false;
    }
  }

  /// Returns file size in bytes.
  Future<int?> getSize(String ref) async {
    if (ref.isEmpty) return null;
    if (kIsWeb) {
      return _webMemoryStore[ref]?.length;
    }
    try {
      final fileUri = await read(ref);
      if (fileUri != null) {
        return await fileFromUri(fileUri).length();
      }
      return null;
    } catch (e) {
      AppLog.warn(LogEvents.fileStorage, message: 'get size failed', data: <String, Object?>{'action': 'getSize'}, err: e);
      return null;
    }
  }

  /// Deletes a file by its reference key.
  Future<bool> delete(String ref) async {
    if (ref.isEmpty) return false;
    if (kIsWeb) {
      return _webMemoryStore.remove(ref) != null;
    }
    try {
      final fileUri = await read(ref);
      if (fileUri != null) {
        final file = fileFromUri(fileUri);
        if (await file.exists()) {
          await file.delete();
          return true;
        }
      }
      return false;
    } catch (e) {
      AppLog.warn(LogEvents.fileStorage, message: 'delete failed', data: <String, Object?>{'action': 'delete'}, err: e);
      return false;
    }
  }

  /// Clears files of the currently active user only.
  Future<void> clearCurrentUser() async {
    if (kIsWeb) {
      _webMemoryStore.clear();
      return;
    }
    try {
      final dirPath = await _getStorageDirectoryPath();
      final dir = io.Directory(dirPath);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        await dir.create(recursive: true);
      }
    } catch (e) {
      AppLog.warn(LogEvents.fileStorage, message: 'clear current user failed', data: <String, Object?>{'action': 'clearCurrentUser'}, err: e);
    }
  }

  /// Clears files of a specific user without switching the active user.
  Future<void> clearForUser(String userUUID) async {
    final previous = _currentUserUUID;
    try {
      setCurrentUser(userUUID);
      await clearCurrentUser();
    } finally {
      _currentUserUUID = previous;
      _invalidateDirectoryCache();
    }
  }

  /// Clears all files in local storage (all users, explicit full wipe).
  Future<void> clearAll() async {
    if (kIsWeb) {
      _webMemoryStore.clear();
      return;
    }
    try {
      final dirPath = await _getStorageDirectoryPath();
      final dir = io.Directory(dirPath);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        await dir.create(recursive: true);
      }
    } catch (e) {
      AppLog.warn(LogEvents.fileStorage, message: 'clear all failed', data: <String, Object?>{'action': 'clearAll'}, err: e);
    }
  }
}

class FileSaveService {
  final FileStorage _storage;
  FileSaveService(this._storage);

  /// Saves a file by its existing URI.
  Future<FileSaveResult> byUri(String uri, [String? key]) async {
    if (uri.isEmpty) {
      throw ArgumentError('URI is required to save a file.');
    }

    final finalKey = key ?? p.basename(uri.split('?').first);

    if (kIsWeb) {
      final bytes = await _storage.getBytes(uri);
      if (bytes != null) {
        return byBytes(bytes, finalKey);
      }
      return FileSaveResult(ref: finalKey, size: 0);
    }

    try {
      final sourceFile = fileFromUri(uri);

      if (!await sourceFile.exists()) {
        throw io.FileSystemException('Source file does not exist: $uri');
      }

      final dirPath = await _storage._getStorageDirectoryPath();
      final destPath = p.join(dirPath, finalKey);
      final destFile = io.File(destPath);

      if (await destFile.exists()) {
        await destFile.delete();
      }

      await sourceFile.copy(destPath);
      final size = await destFile.length();

      return FileSaveResult(ref: finalKey, size: size);
    } catch (e) {
      AppLog.warn(LogEvents.fileStorage, message: 'save by uri failed', data: <String, Object?>{'action': 'saveUri'}, err: e);
      rethrow;
    }
  }

  /// Saves a file from raw bytes.
  Future<FileSaveResult> byBytes(List<int> bytes, [String? key]) async {
    if (bytes.isEmpty) {
      throw ArgumentError('Bytes are required to save a file.');
    }

    final finalKey = key ?? DateTime.now().millisecondsSinceEpoch.toString();
    final uint8Bytes = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

    if (kIsWeb) {
      _storage._webMemoryStore[finalKey] = uint8Bytes;
      return FileSaveResult(ref: finalKey, size: uint8Bytes.length);
    }

    try {
      final dirPath = await _storage._getStorageDirectoryPath();
      final destPath = p.join(dirPath, finalKey);
      final destFile = io.File(destPath);

      await destFile.writeAsBytes(uint8Bytes, flush: true);
      return FileSaveResult(ref: finalKey, size: uint8Bytes.length);
    } catch (e) {
      AppLog.warn(LogEvents.fileStorage, message: 'save by bytes failed', data: <String, Object?>{'action': 'saveBytes'}, err: e);
      rethrow;
    }
  }
}

/// Riverpod provider for [FileStorage].
final fileStorageProvider = Provider<FileStorage>((ref) {
  return FileStorage.instance;
});
