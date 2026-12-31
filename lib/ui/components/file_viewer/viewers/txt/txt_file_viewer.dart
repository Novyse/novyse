import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/storage/file/file_storage.dart';

import '../../models/viewer_file.dart';
import '../../utils/text_decoder.dart';
import '../../widgets/file_viewer_unavailable.dart';

/// Displays a plain text file as scrollable, selectable text.
class TxtFileViewer extends StatefulWidget {
  const TxtFileViewer({super.key, required this.file});

  final ViewerFile file;

  @override
  State<TxtFileViewer> createState() => _TxtFileViewerState();
}

class _TxtFileViewerState extends State<TxtFileViewer> {
  late Future<String?> _text = _load();

  @override
  void didUpdateWidget(covariant TxtFileViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.file.uri != oldWidget.file.uri) _text = _load();
  }

  Future<String?> _load() async {
    final bytes = await FileStorage.instance.getBytes(widget.file.uri);
    return bytes == null ? null : decodeTextBytes(bytes);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _text,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final text = snapshot.data;
        if (text == null) return const FileViewerUnavailable();

        return SingleChildScrollView(
          padding: MediaQuery.paddingOf(context) + const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: SelectableText(
              text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        );
      },
    );
  }
}
