import 'package:novyse/core/storage/file/file_type.dart';

/// A locally available file to be displayed by `FileViewer`.
class ViewerFile {
  const ViewerFile({
    required this.uri,
    required this.name,
    required this.mimeType,
    this.size,
  });

  /// Local reference readable by `FileStorage`: a `file://` URI or absolute
  /// path on native, a `blob:` URL on web.
  final String uri;
  final String name;
  final String mimeType;
  final int? size;

  /// [mimeType] without parameters (`; charset=...`), falling back to the
  /// file name when the declared type is missing or generic.
  String get resolvedMimeType => getMimeType({
    'mimeType': mimeType,
    'name': name,
  }).split(';').first.trim().toLowerCase();
}
