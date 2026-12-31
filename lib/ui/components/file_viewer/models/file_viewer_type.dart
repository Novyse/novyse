import 'package:material_ui/material_ui.dart';

import 'viewer_file.dart';

/// Describes a viewer: which files it handles and how to build it.
class FileViewerType {
  const FileViewerType({
    required this.mimeTypes,
    required this.maxBytes,
    required this.builder,
  });

  final Set<String> mimeTypes;

  /// Files above this size are left to the system app.
  final int maxBytes;

  final Widget Function(ViewerFile file) builder;

  bool supports(ViewerFile file) =>
      mimeTypes.contains(file.resolvedMimeType) && (file.size ?? 0) <= maxBytes;
}
