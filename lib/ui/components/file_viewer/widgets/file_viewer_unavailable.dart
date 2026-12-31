import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';

/// Shown when a file has no viewer or its content cannot be read.
class FileViewerUnavailable extends StatelessWidget {
  const FileViewerUnavailable({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          AppLocalizations.of(context)?.previewFileUnavailable ??
              'Unable to preview this file',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
