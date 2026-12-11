import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_session.dart';
import 'log_sink_api.dart';

/// NDJSON file sink with rotation and retention.
class IoLogSink implements LogSink {
  IoLogSink._(
    this.directory,
    this.sessionId, {
    required this.maxFileBytes,
    required this.maxFiles,
    required this.maxAge,
  });

  /// The default budget: 8 files of 2 MiB, kept for 7 days.
  static const int defaultFileBytes = 2 * 1024 * 1024;
  static const int defaultFiles = 8;
  static const Duration defaultMaxAge = Duration(days: 7);

  static final RegExp _namePattern = RegExp(
    r'^novyse-([a-z0-9]+)-(\d+)\.ndjson$',
  );

  final Directory directory;
  final String sessionId;
  final int maxFileBytes;
  final int maxFiles;
  final Duration maxAge;

  IOSink? _sink;
  int _index = 0;
  int _size = 0;
  bool _closed = false;

  /// Opens the sink in the application support directory.
  ///
  /// Throws when unavailable: the factory then falls back to memory.
  static Future<IoLogSink> open({
    int maxFileBytes = defaultFileBytes,
    int maxFiles = defaultFiles,
    Duration maxAge = defaultMaxAge,
  }) async {
    final support = await getApplicationSupportDirectory().timeout(
      const Duration(seconds: 5),
    );
    return _create(
      Directory(p.join(support.path, 'logs')),
      AppSession.instance.appSessionId,
      maxFileBytes: maxFileBytes,
      maxFiles: maxFiles,
      maxAge: maxAge,
    );
  }

  /// A sink rooted in [directory], for tests that must not touch app data.
  @visibleForTesting
  static Future<IoLogSink> forTesting(
    Directory directory, {
    String sessionId = 'testsession',
    int maxFileBytes = defaultFileBytes,
    int maxFiles = defaultFiles,
    Duration maxAge = defaultMaxAge,
  }) {
    return _create(
      directory,
      sessionId,
      maxFileBytes: maxFileBytes,
      maxFiles: maxFiles,
      maxAge: maxAge,
    );
  }

  static Future<IoLogSink> _create(
    Directory directory,
    String sessionId, {
    required int maxFileBytes,
    required int maxFiles,
    required Duration maxAge,
  }) async {
    await directory.create(recursive: true);

    final sink = IoLogSink._(
      directory,
      sessionId,
      maxFileBytes: maxFileBytes,
      maxFiles: maxFiles,
      maxAge: maxAge,
    );

    await sink._resume();
    await sink._prune();
    return sink;
  }

  /// The files this sink owns, whatever their session.
  List<File> _files() {
    try {
      return directory
          .listSync()
          .whereType<File>()
          .where((file) => _namePattern.hasMatch(p.basename(file.path)))
          .toList();
    } catch (_) {
      return <File>[];
    }
  }

  String _pathFor(int index) =>
      p.join(directory.path, 'novyse-$sessionId-$index.ndjson');

  String get _currentPath => _pathFor(_index);

  /// Continues the highest file of this session, or starts a new session file.
  Future<void> _resume() async {
    var highest = -1;
    var size = 0;

    for (final file in _files()) {
      final match = _namePattern.firstMatch(p.basename(file.path));
      if (match == null || match.group(1) != sessionId) continue;

      final index = int.tryParse(match.group(2) ?? '') ?? 0;
      if (index <= highest) continue;

      highest = index;
      try {
        size = file.lengthSync();
      } on FileSystemException {
        size = 0;
      }
    }

    if (highest < 0) {
      _index = 0;
      _size = 0;
      return;
    }

    _index = highest;
    _size = size;

    if (_size >= maxFileBytes) {
      _index++;
      _size = 0;
    }
  }

  @override
  Future<void> write(Iterable<String> lines) async {
    if (_closed) return;

    final buffer = StringBuffer();
    for (final line in lines) {
      if (line.isEmpty) continue;
      buffer.writeln(line);
    }
    if (buffer.isEmpty) return;

    final payload = utf8.encode(buffer.toString());

    if (_size > 0 && _size + payload.length > maxFileBytes) {
      await _rotate();
    }

    try {
      final sink = _sink ??= File(_currentPath)
          .openWrite(mode: FileMode.append);
      sink.add(payload);
      await sink.flush();
      _size += payload.length;
    } on FileSystemException {
      await _closeFile();
      rethrow;
    }

    await _prune();
  }

  Future<void> _rotate() async {
    await _closeFile();
    _index++;
    _size = 0;
  }

  Future<void> _closeFile() async {
    final sink = _sink;
    _sink = null;
    if (sink == null) return;

    try {
      await sink.flush();
      await sink.close();
    } catch (_) {
      // The next write opens a new file; the buffer is already on disk.
    }
  }

  /// Deletes the files beyond the age and the count, never the current one.
  Future<void> _prune() async {
    final now = DateTime.now();

    for (final file in _files()) {
      if (file.path == _currentPath) continue;
      if (now.difference(_modified(file)) <= maxAge) continue;
      try {
        file.deleteSync();
      } catch (_) {}
    }

    while (_files().length > maxFiles) {
      final candidates = _files()
        ..sort((a, b) => _modified(a).compareTo(_modified(b)));

      final oldest = candidates.where((file) => file.path != _currentPath);
      if (oldest.isEmpty) break;

      try {
        oldest.first.deleteSync();
      } catch (_) {
        break;
      }
    }
  }

  DateTime _modified(File file) {
    try {
      return file.statSync().modified;
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  @override
  Future<List<String>> read() async {
    final files = _files()
      ..sort((a, b) => _modified(a).compareTo(_modified(b)));

    final lines = <String>[];

    for (final file in files) {
      final String content;
      try {
        content = await file.readAsString();
      } catch (_) {
        continue;
      }

      for (final line in const LineSplitter().convert(content)) {
        final trimmed = line.trim();
        if (trimmed.length < 2) continue;
        // A crash can leave a truncated final line: it is skipped, not fatal.
        if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) continue;
        lines.add(trimmed);
      }
    }

    return lines;
  }

  @override
  Future<int> sizeBytes() async {
    var total = 0;
    for (final file in _files()) {
      try {
        total += file.lengthSync();
      } catch (_) {}
    }
    return total;
  }

  @override
  Future<void> close() async {
    _closed = true;
    await _closeFile();
  }
}

/// The factory the bootstrap uses: the file sink, or memory when the log
/// directory is not available.
Future<LogSink> createLogSink() async {
  try {
    return await IoLogSink.open();
  } catch (error) {
    debugPrint('[log] file sink unavailable (${error.runtimeType}): memory');
    return MemoryLogSink();
  }
}
