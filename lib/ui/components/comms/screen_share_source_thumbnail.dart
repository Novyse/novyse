import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/comms/screen_share_thumbnails.dart';

/// Static thumbnail of a single desktop source (screen or window):
/// preview image + name, highlighted when selected.
class ScreenShareSourceThumbnail extends StatelessWidget {
  const ScreenShareSourceThumbnail({
    super.key,
    required this.source,
    this.expand = false,
    this.size = 56.0,
    this.isSelected = false,
    this.showLabel = true,
  });

  final DesktopCapturerSource source;
  final bool expand;
  final double size;

  final bool isSelected;

  /// Whether the source name is drawn under the preview. Callers that already
  /// label the source next to it (the row picker) turn it off.
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final own = source.thumbnail;
    final bytes = own == null || own.isEmpty
        ? ScreenShareThumbnails.thumbnailFor(source.id)
        : own;
    final hasThumbnail = bytes != null && bytes.isNotEmpty;

    final placeholder = Container(
      color: Colors.black26,
      child: const Center(
        child: Icon(
          Icons.screen_share_rounded,
          color: Colors.white54,
          size: 32,
        ),
      ),
    );

    final thumbnail = hasThumbnail
        ? Image.memory(
            bytes,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          )
        : placeholder;

    final thumbnailBox = expand
        ? Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: thumbnail,
            ),
          )
        : SizedBox(
            width: size,
            height: size * 9 / 16,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: thumbnail,
            ),
          );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        thumbnailBox,
        if (showLabel) ...[
          const SizedBox(height: 6),
          Text(
            source.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: expand ? TextAlign.center : TextAlign.left,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? colorScheme.primary : colorScheme.onSurface,
            ),
          ),
        ],
      ],
    );

    return expand ? content : SizedBox(width: size, child: content);
  }
}
