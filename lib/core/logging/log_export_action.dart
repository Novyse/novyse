import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'log.dart';
import 'log_events.dart';
import 'log_export_delivery.dart';
import 'log_export_service.dart';

/// Export action in Settings → Info & Diagnostics.
Future<bool> exportDiagnosticLogs(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);

  messenger.showSnackBar(
    SnackBar(content: Text(l10n.settingsExportLogsPreparing)),
  );

  AppLog.info(
    LogEvents.uiAction,
    message: 'logs.export',
    data: <String, Object?>{'action': 'logs.export'},
  );

  try {
    final bundle = await LogExportService.capture();

    if (bundle.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.settingsExportLogsEmpty)),
      );
      return true;
    }

    await saveDiagnosticLogs(bundle);

    messenger.showSnackBar(
      SnackBar(content: Text(l10n.settingsExportLogsSuccess(bundle.fileName))),
    );
  } catch (error) {
    AppLog.error(LogEvents.uiAction, message: 'logs.export failed', err: error);
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.settingsExportLogsFailed)),
    );
  }

  return true;
}
