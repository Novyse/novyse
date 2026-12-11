import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../config/global.dart' as config;
import 'app_environment.dart';
import 'app_session.dart';
import 'log.dart';
import 'log_device.dart';
import 'log_record.dart';
import 'log_sink.dart';
import 'redactor.dart';

/// The archive the user downloads.
class LogExportBundle {
  const LogExportBundle({
    required this.bytes,
    required this.fileName,
    required this.records,
    required this.dropped,
  });

  final Uint8List bytes;
  final String fileName;
  final int records;
  final int dropped;

  /// Whether the export contains no record at all.
  bool get isEmpty => records == 0;
}

/// Builds a zero-PII archive from the records on disk.
///
/// The policy is applied again, so a record from an older build is covered.
class LogExportService {
  LogExportService({
    required this.sink,
    this.dropped = 0,
    DateTime? generatedAt,
  }) : generatedAt = generatedAt ?? DateTime.now();

  final LogSink sink;
  final int dropped;
  final DateTime generatedAt;

  /// Flushes the writer, then exports the attached sink.
  ///
  /// Without a sink the export is empty instead of an error.
  static Future<LogExportBundle> capture({DateTime? generatedAt}) async {
    await AppLog.flush();
    return LogExportService(
      sink: AppLog.sink ?? MemoryLogSink(),
      dropped: AppLog.dropped,
      generatedAt: generatedAt,
    ).build();
  }

  Future<LogExportBundle> build() async {
    final lines = await sink.read();

    final events = <String>[];
    DateTime? first;
    DateTime? last;

    for (final line in lines) {
      final decoded = _decode(line);
      if (decoded == null) continue;

      final record = _sanitize(decoded);
      events.add(jsonEncode(record));

      final timestamp = DateTime.tryParse(record['ts']?.toString() ?? '');
      if (timestamp == null) continue;
      first ??= timestamp;
      last = timestamp;
    }

    final eventsBytes = utf8.encode(
      events.isEmpty ? '' : '${events.join('\n')}\n',
    );

    final manifest = <String, Object?>{
      'schemaVersion': LogRecord.schemaVersion,
      'redactionPolicy': Redactor.policy,
      'generatedAt': generatedAt.toUtc().toIso8601String(),
      'app': <String, Object?>{
        'version': config.appVersion,
        'platform': AppEnvironment.record['platform'],
        'os': AppEnvironment.record['os'],
      },
      'session': <String, Object?>{
        'appSessionId': AppSession.instance.appSessionId,
        'installId': AppSession.instance.installId,
        'userRef': ?AppSession.instance.userRef,
      },
      'export': <String, Object?>{
        'records': events.length,
        'dropped': dropped,
        'from': ?first?.toUtc().toIso8601String(),
        'to': ?last?.toUtc().toIso8601String(),
      },
      'integrity': <String, Object?>{
        'eventsSha256': sha256.convert(eventsBytes).toString(),
      },
    };

    final archive = Archive();
    _add(archive, 'manifest.json', utf8.encode(jsonEncode(manifest)));
    _add(archive, 'events.ndjson', eventsBytes);
    _add(archive, 'device.json', utf8.encode(jsonEncode(deviceInfo())));

    final encoded = ZipEncoder().encode(archive);

    return LogExportBundle(
      bytes: Uint8List.fromList(encoded),
      fileName: _fileName(generatedAt),
      records: events.length,
      dropped: dropped,
    );
  }

  static void _add(Archive archive, String name, List<int> bytes) {
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  static Map<String, Object?>? _decode(String line) {
    if (line.isEmpty) return null;

    try {
      final decoded = jsonDecode(line);
      if (decoded is Map) return Map<String, Object?>.from(decoded);
    } catch (_) {
      // A truncated or corrupt line is skipped, never fatal.
    }

    return null;
  }

  /// Second pass of the policy: message, context, identity and error are
  /// redacted again, and an older record gains the `app` block.
  static Map<String, Object?> _sanitize(Map<String, Object?> record) {
    final out = Map<String, Object?>.of(record);

    final message = out['msg'];
    if (message is String) out['msg'] = Redactor.scrubText(message);

    final data = out['data'];
    if (data is Map) {
      out['data'] = Redactor.redact(Map<String, Object?>.from(data));
    }

    final session = out['session'];
    if (session is Map) {
      out['session'] = Redactor.redact(Map<String, Object?>.from(session));
    }

    final error = out['err'];
    if (error is Map) {
      final block = Map<String, Object?>.from(error);
      final text = block['msg'];
      if (text is String) block['msg'] = Redactor.scrubText(text);

      final stack = block['stack'];
      if (stack is String && stack.length > 4000) {
        block['stack'] = stack.substring(0, 4000);
      }
      out['err'] = block;
    }

    if (out['app'] is! Map) out['app'] = AppEnvironment.record;

    return out;
  }

  static String _fileName(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');

    final stamp =
        '${date.year}${two(date.month)}${two(date.day)}'
        '-${two(date.hour)}${two(date.minute)}${two(date.second)}';

    final version = _slug(config.appVersion);

    return 'novyse-logs-$version-$stamp.zip';
  }

  static String _slug(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-');
}
