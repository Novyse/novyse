import 'package:material_ui/material_ui.dart';

import 'file_viewer_registry.dart';
import 'models/viewer_file.dart';
import 'widgets/file_viewer_unavailable.dart';

/// Generic file viewer: picks the viewer registered for the type of [file]
/// and hands the file over to it.
class FileViewer extends StatelessWidget {
  const FileViewer({super.key, required this.file});

  final ViewerFile file;

  @override
  Widget build(BuildContext context) =>
      findFileViewerType(file)?.builder(file) ?? const FileViewerUnavailable();
}
