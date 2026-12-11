import 'log_export_service.dart';

/// A platform with neither a filesystem nor a browser has nowhere to save.
Future<void> saveDiagnosticLogs(LogExportBundle bundle) async {
  throw UnsupportedError('Saving a log archive is not supported here');
}
