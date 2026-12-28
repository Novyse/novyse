import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/storage/file/file_uri.dart';
import 'package:photo_view/photo_view.dart';

/// ImageProvider for a remote (http/https/blob/data) or local file URI.
ImageProvider mediaImageProviderForUri(String uri) {
  if (kIsWeb ||
      uri.startsWith('blob:') ||
      uri.startsWith('data:') ||
      uri.startsWith('http://') ||
      uri.startsWith('https://')) {
    return NetworkImage(uri);
  }
  return FileImage(fileFromUri(uri));
}

/// Opens the fullscreen black [PhotoView] page for a single image.
Future<void> showPhotoViewerPage(
  BuildContext context, {
  required ImageProvider provider,
  String? heroTag,
  bool rootNavigator = true,
  bool fullscreenDialog = true,
}) {
  final navigator = rootNavigator
      ? Navigator.of(context, rootNavigator: true)
      : Navigator.of(context);
  return navigator.push(
    MaterialPageRoute(
      fullscreenDialog: fullscreenDialog,
      builder: (_) => PhotoViewerPage(provider: provider, heroTag: heroTag),
    ),
  );
}

class PhotoViewerPage extends StatelessWidget {
  const PhotoViewerPage({super.key, required this.provider, this.heroTag});

  final ImageProvider provider;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: PhotoView(
        imageProvider: provider,
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 3,
        filterQuality: FilterQuality.high,
        heroAttributes: heroTag == null
            ? null
            : PhotoViewHeroAttributes(tag: heroTag!),
        loadingBuilder: (context, event) => Center(
          child: CircularProgressIndicator(
            value: event == null
                ? null
                : event.cumulativeBytesLoaded /
                      (event.expectedTotalBytes ?? 1),
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
