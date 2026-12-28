import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/storage/file/uri_resolver.dart';
import 'package:novyse/ui/components/chat/media/chat_media_viewer.dart';
import 'package:novyse/ui/components/chat/media/media_layout.dart';
import 'package:novyse/ui/components/chat/media/photo_viewer_page.dart';
import 'package:novyse/ui/components/huge_icon.dart';

class MessageImage extends StatefulWidget {
  const MessageImage({
    super.key,
    required this.fileRef,
    required this.uuid,
    this.size,
    this.width,
    this.height,
    this.isSingle = true,
    this.isPending = false,
    this.aspectRatio,
    this.chatUUID,
  });

  final String? fileRef;
  final String uuid;
  final String? chatUUID;
  final int? size;
  final int? width;
  final int? height;
  final bool isSingle;
  final bool isPending;
  final double? aspectRatio;

  @override
  State<MessageImage> createState() => _MessageImageState();
}

class _MessageImageState extends State<MessageImage> {
  static const double _maxWidth = 240.0;
  static const double _maxHeight = 320.0;
  static const double _fallbackAspect = 4 / 3;
  static const double _minBoxHeight = 50.0;
  static const double _maxBoxHeight = 1000.0;

  double? _resolvedAspect;
  String? _listenedKey;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void dispose() {
    _detachListener();
    super.dispose();
  }

  void _detachListener() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _ensureResolved(String key, ImageProvider provider) {
    if (_listenedKey == key) return;
    _detachListener();
    _listenedKey = key;
    _stream = provider.resolve(const ImageConfiguration());
    _listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      if (info.image.height > 0) {
        setState(() {
          _resolvedAspect = info.image.width / info.image.height;
        });
      }
    });
    _stream!.addListener(_listener!);
  }

  MediaLayout get _layout => MediaLayout(
    maxWidth: _maxWidth,
    maxHeight: _maxHeight,
    width: widget.width,
    height: widget.height,
    aspectRatio: widget.aspectRatio,
    fallbackAspect: _fallbackAspect,
  );

  (double, double) _boxSize(BuildContext context) {
    final layout = _layout;
    final width = layout.boxWidth(context);
    final aspect = layout.effectiveAspect(_resolvedAspect);
    final height = width / aspect;
    if (height > _maxBoxHeight) {
      return (_maxBoxHeight * aspect, _maxBoxHeight);
    }
    if (height < _minBoxHeight) {
      var clampedWidth = _minBoxHeight * aspect;
      final cap = layout.capWidth(context);
      if (clampedWidth > cap) clampedWidth = cap;
      return (clampedWidth, _minBoxHeight);
    }
    return (width, height);
  }

  ImageProvider _providerFor(
    String uri, {
    required int cacheWidth,
    required int cacheHeight,
  }) {
    // Decode at display size instead of the full resolution original: a phone
    // photo is otherwise decoded in full into a box capped at 240x320 and
    // fills the image cache after a handful of messages.
    return ResizeImage(
      mediaImageProviderForUri(uri),
      width: cacheWidth,
      height: cacheHeight,
      policy: ResizeImagePolicy.fit,
    );
  }

  /// Physical (device) pixels for [logical] size, clamped to a sane decode
  /// ceiling.
  int _decodePixels(double logical, double devicePixelRatio) =>
      (logical * devicePixelRatio).round().clamp(1, 4096);

  Widget _buildImage(ThemeData theme, ImageProvider provider) {
    return Image(
      image: provider,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => _buildError(theme, context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);

    return UriResolver(
      ref: widget.fileRef,
      fileUUID: widget.uuid,
      mimeType: 'image/jpeg',
      autoDownload: true,
      placeholder: _buildPlaceholder(theme, context),
      builder: (context, resolvedUri) {
        final displayUri = resolvedUri ?? widget.fileRef;

        if (displayUri == null || displayUri.isEmpty) {
          return _buildPlaceholder(theme, context);
        }

        final content = widget.isSingle
            ? Builder(
                builder: (context) {
                  final (width, height) = _boxSize(context);
                  final provider = _providerFor(
                    displayUri,
                    cacheWidth: _decodePixels(width, devicePixelRatio),
                    cacheHeight: _decodePixels(height, devicePixelRatio),
                  );
                  _ensureResolved(displayUri, provider);
                  return SizedBox(
                    width: width,
                    height: height,
                    child: _buildImage(theme, provider),
                  );
                },
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.hasBoundedWidth
                      ? constraints.maxWidth
                      : _layout.capWidth(context);
                  final provider = _providerFor(
                    displayUri,
                    cacheWidth: _decodePixels(width, devicePixelRatio),
                    cacheHeight: _decodePixels(
                      width / _layout.gridAspect(_resolvedAspect),
                      devicePixelRatio,
                    ),
                  );
                  _ensureResolved(displayUri, provider);
                  return AspectRatio(
                    aspectRatio: _layout.gridAspect(_resolvedAspect),
                    child: _buildImage(theme, provider),
                  );
                },
              );

        final container = ClipRRect(
          borderRadius: BorderRadius.circular(widget.isSingle ? 12 : 4),
          child: content,
        );

        return GestureDetector(
          onTap: () => _openViewer(context, displayUri),
          child: widget.isPending
              ? Opacity(opacity: 0.6, child: container)
              : container,
        );
      },
    );
  }

  Widget _buildPlaceholder(ThemeData theme, BuildContext context) {
    final indicator = Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(widget.isSingle ? 12 : 4),
      ),
      child: Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: theme.colorScheme.primary,
        ),
      ),
    );

    if (!widget.isSingle) {
      return AspectRatio(
        aspectRatio: _layout.gridAspect(_resolvedAspect),
        child: indicator,
      );
    }

    final (width, height) = _boxSize(context);
    return SizedBox(width: width, height: height, child: indicator);
  }

  Widget _buildError(ThemeData theme, BuildContext context) {
    final errorWidget = Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(widget.isSingle ? 12 : 4),
      ),
      child: AppHugeIcon(
        icon: HugeIcons.strokeRoundedImageNotFound01,
        size: 36,
        color: theme.colorScheme.onErrorContainer,
      ),
    );

    if (!widget.isSingle) {
      return AspectRatio(
        aspectRatio: _layout.gridAspect(_resolvedAspect),
        child: errorWidget,
      );
    }

    final (width, height) = _boxSize(context);
    return SizedBox(width: width, height: height, child: errorWidget);
  }

  void _openViewer(BuildContext context, String imageUrl) {
    if (imageUrl.isEmpty) return;
    final chatUUID = widget.chatUUID;
    if (chatUUID != null) {
      showChatMediaViewer(
        context,
        chatUUID: chatUUID,
        initialFileUUID: widget.uuid,
      );
      return;
    }
    showPhotoViewerPage(
      context,
      provider: mediaImageProviderForUri(imageUrl),
      heroTag: 'image-${widget.uuid}',
    );
  }
}
