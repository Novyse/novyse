import 'models/file_viewer_type.dart';
import 'models/viewer_file.dart';
import 'viewers/txt/txt_file_viewer.dart';

/// Every viewer available in the app.
///
/// To support a new file type, create its widget in `viewers/<type>/` and add
/// an entry here: nothing else needs to change.
final List<FileViewerType> fileViewerTypes = [
  FileViewerType(
    mimeTypes: const {'text/plain'},
    maxBytes: 1024 * 1024,
    builder: (file) => TxtFileViewer(file: file),
  ),
];

/// Returns the viewer for [file], or `null` when none supports it.
FileViewerType? findFileViewerType(ViewerFile file) {
  for (final type in fileViewerTypes) {
    if (type.supports(file)) return type;
  }
  return null;
}
