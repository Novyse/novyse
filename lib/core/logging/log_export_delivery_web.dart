import 'package:file_picker/file_picker.dart';

import 'log_export_service.dart';

/// Web: [FilePicker.saveFile] starts a browser download of the bytes.
Future<void> saveDiagnosticLogs(LogExportBundle bundle) async {
  await FilePicker.saveFile(
    dialogTitle: 'Save diagnostic logs',
    fileName: bundle.fileName,
    bytes: bundle.bytes,
    mimeType: 'application/zip',
    type: FileType.custom,
    allowedExtensions: const <String>['zip'],
  );
}
