import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/appbar/viewer_app_bar.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';

import 'file_viewer.dart';
import 'models/viewer_file.dart';

/// Opens [file] in the fullscreen [FileViewerPage].
Future<void> showFileViewerPage(
  BuildContext context, {
  required ViewerFile file,
  VoidCallback? onOpenExternally,
}) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) =>
          FileViewerPage(file: file, onOpenExternally: onOpenExternally),
    ),
  );
}

/// Page shared by all viewers: file name, external open action and content.
class FileViewerPage extends StatelessWidget {
  const FileViewerPage({super.key, required this.file, this.onOpenExternally});

  final ViewerFile file;

  /// Opens the file with the system app.
  final VoidCallback? onOpenExternally;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ViewerAppBar(
        title: file.name,
        actions: [
          if (onOpenExternally != null)
            FloatingIconButton(
              tooltip:
                  AppLocalizations.of(context)?.openWithAnotherApp ??
                  'Open with another app',
              icon: const AppHugeIcon(
                icon: HugeIcons.strokeRoundedArrowUpRight01,
              ),
              onPressed: onOpenExternally,
            ),
        ],
      ),
      body: FileViewer(file: file),
    );
  }
}
