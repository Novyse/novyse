import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../utils/platform.dart';
import 'log_export_service.dart';

/// Saves the archive: share sheet on mobile, save dialog on desktop.
Future<void> saveDiagnosticLogs(LogExportBundle bundle) async {
  if (currentPlatform == AppPlatform.mobile) {
    final directory = await getTemporaryDirectory();
    final file = File(p.join(directory.path, bundle.fileName));
    await file.writeAsBytes(bundle.bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, name: bundle.fileName)],
        text: bundle.fileName,
      ),
    );
    return;
  }

  // The dialog falls back to Home/Documents on its own, so open it in
  // Downloads instead.
  String? initialDirectory;
  try {
    initialDirectory = (await getDownloadsDirectory())?.path;
  } catch (_) {
    // No download folder is known: the dialog keeps its default.
  }

  try {
    await FilePicker.saveFile(
      dialogTitle: 'Save diagnostic logs',
      fileName: bundle.fileName,
      bytes: bundle.bytes,
      mimeType: 'application/zip',
      initialDirectory: initialDirectory,
      type: FileType.custom,
      allowedExtensions: const <String>['zip'],
    );
    // A null result is the user cancelling; nothing is written behind them.
    return;
  } catch (_) {
    // The native dialog is not available: fall back to Downloads.
  }

  final downloads = await getDownloadsDirectory();
  if (downloads == null) {
    throw const FileSystemException('No download directory is available');
  }

  final file = File(p.join(downloads.path, bundle.fileName));
  await file.writeAsBytes(bundle.bytes, flush: true);
}
