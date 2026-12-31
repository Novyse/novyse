import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:novyse/core/chat/message_file.dart';
import 'package:novyse/core/shortcuts/shortcuts.dart';
import 'package:novyse/core/storage/file/playable_uri.dart';
import 'package:novyse/core/storage/file/uri_resolver.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/utils/media_kit_initializer.dart';
import 'package:novyse/ui/components/appbar/viewer_app_bar.dart';
import 'package:novyse/ui/components/chat/media/photo_viewer_page.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:photo_view/photo_view.dart';

class ChatMediaItem {
  const ChatMediaItem({
    required this.id,
    this.fileRef,
    this.fileUUID,
    this.isVideo = false,
    this.mimeType,
  });

  final String id;
  final String? fileRef;
  final String? fileUUID;
  final bool isVideo;
  final String? mimeType;
}

List<ChatMediaItem> collectChatMedia(List<MessageModel> messages) {
  final sorted = List<MessageModel>.from(messages)
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final items = <ChatMediaItem>[];
  for (final message in sorted) {
    for (final raw in message.files) {
      final file = MessageFile.fromMap(Map<String, dynamic>.from(raw));
      if (file.isImage) {
        items.add(
          ChatMediaItem(
            id: file.uuid,
            fileRef: file.playableUri ?? file.ref,
            fileUUID: file.uuid,
            mimeType: file.mimeType,
          ),
        );
      } else if (file.isVideo) {
        items.add(
          ChatMediaItem(
            id: file.uuid,
            fileRef: file.playableUri ?? file.ref,
            fileUUID: file.uuid,
            isVideo: true,
            mimeType: file.mimeType,
          ),
        );
      }
    }
  }
  return items;
}

Future<void> showChatMediaViewer(
  BuildContext context, {
  required String chatUUID,
  String? initialFileUUID,
  String? initialUrl,
  List<ChatMediaItem>? items,
}) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ChatMediaViewerPage(
        chatUUID: chatUUID,
        initialFileUUID: initialFileUUID,
        initialUrl: initialUrl,
        items: items,
      ),
    ),
  );
}

class ChatMediaViewerPage extends ConsumerStatefulWidget {
  const ChatMediaViewerPage({
    super.key,
    required this.chatUUID,
    this.initialFileUUID,
    this.initialUrl,
    this.items,
  });

  final String chatUUID;
  final String? initialFileUUID;
  final String? initialUrl;
  final List<ChatMediaItem>? items;

  @override
  ConsumerState<ChatMediaViewerPage> createState() =>
      _ChatMediaViewerPageState();
}

class _ChatMediaViewerPageState extends ConsumerState<ChatMediaViewerPage> {
  PageController? _controller;
  int _index = 0;
  bool _ready = false;

  String? get _initialId => widget.initialFileUUID ?? widget.initialUrl;

  void _ensureController(List<ChatMediaItem> items) {
    if (items.isEmpty) return;
    var start = 0;
    final initialId = _initialId;
    if (initialId != null) {
      final found = items.indexWhere((e) => e.id == initialId);
      if (found >= 0) start = found;
    }
    if (_controller == null) {
      _controller = PageController(initialPage: start);
      _index = start;
      _ready = true;
    } else if (_index >= items.length) {
      _index = items.length - 1;
    }
  }

  void _go(int delta, int length) {
    final c = _controller;
    if (c == null || length <= 1) return;
    final next = (_index + delta).clamp(0, length - 1);
    if (next == _index) return;
    c.animateToPage(
      next,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(
      chatMessagesProvider((chatUUID: widget.chatUUID, subID: 0))
          .select((s) => s.messages),
    );
    final items = widget.items ?? collectChatMedia(messages);
    _ensureController(items);

    final wide = MediaQuery.sizeOf(context).width >= 720;

    return CallbackShortcuts(
      bindings: ShortcutsCatalog.contextBindings(
        ShortcutContextId.mediaViewer,
        actions: {
          ShortcutActionId.mediaPrevious: () => _go(-1, items.length),
          ShortcutActionId.mediaNext: () => _go(1, items.length),
          ShortcutActionId.mediaClose: () => Navigator.of(context).maybePop(),
        },
      ),
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: ViewerAppBar(
            title: items.isEmpty ? null : '${_index + 1} / ${items.length}',
          ),
          body: items.isEmpty
              ? Center(
                  child: Text(
                    'Nessun media',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Stack(
                  children: [
                    PageView.builder(
                      controller: _controller,
                      itemCount: items.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (context, i) {
                        final item = items[i];
                        return _ViewerPage(
                          item: item,
                          active: _ready && i == _index,
                        );
                      },
                    ),
                    if (wide && items.length > 1) ...[
                      Positioned(
                        left: 8,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _NavButton(
                            key: const ValueKey('media-previous'),
                            icon: HugeIcons.strokeRoundedArrowLeft01,
                            onTap: () => _go(-1, items.length),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _NavButton(
                            key: const ValueKey('media-next'),
                            icon: HugeIcons.strokeRoundedArrowRight01,
                            onTap: () => _go(1, items.length),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({super.key, required this.icon, required this.onTap});

  final List<List<dynamic>> icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FloatingPill(
      padding: FloatingConsts.iconPillPadding,
      child: FloatingIconButton(
        icon: AppHugeIcon(icon: icon),
        onPressed: onTap,
      ),
    );
  }
}

/// Icon shown in place of a media that cannot be displayed.
class _UnavailableMedia extends StatelessWidget {
  const _UnavailableMedia({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(
        icon,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        size: 48,
      ),
    );
  }
}

class _ViewerPage extends StatelessWidget {
  const _ViewerPage({required this.item, required this.active});

  final ChatMediaItem item;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (item.isVideo) {
      return _ViewerVideo(
        key: ValueKey('video-${item.id}'),
        fileRef: item.fileRef,
        fileUUID: item.fileUUID,
        autoplay: active,
      );
    }
    return UriResolver(
      ref: item.fileRef,
      fileUUID: item.fileUUID,
      mimeType: item.mimeType ?? 'image/jpeg',
      autoDownload: true,
      placeholder: const Center(
        child: CircularProgressIndicator(),
      ),
      builder: (context, resolvedUri) {
        final uri = resolvedUri ?? item.fileRef;
        if (uri == null || uri.isEmpty) {
          return const _UnavailableMedia(icon: Icons.broken_image);
        }
        return PhotoView(
          imageProvider: mediaImageProviderForUri(uri),
          backgroundDecoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
          ),
          minScale: PhotoViewComputedScale.contained,
          maxScale: PhotoViewComputedScale.covered * 3,
          filterQuality: FilterQuality.high,
          loadingBuilder: (context, event) => const Center(
            child: CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}

class _ViewerVideo extends StatefulWidget {
  const _ViewerVideo({
    super.key,
    required this.fileRef,
    required this.fileUUID,
    required this.autoplay,
  });

  final String? fileRef;
  final String? fileUUID;
  final bool autoplay;

  @override
  State<_ViewerVideo> createState() => _ViewerVideoState();
}

class _ViewerVideoState extends State<_ViewerVideo> {
  Player? _player;
  VideoController? _controller;
  String? _openedUri;

  @override
  void didUpdateWidget(covariant _ViewerVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoplay != widget.autoplay) {
      if (widget.autoplay) {
        _player?.play();
      } else {
        _player?.pause();
      }
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _ensureOpen(String uri) async {
    try {
      if (_openedUri == uri && _controller != null) {
        if (widget.autoplay) {
          await _player?.play();
        }
        return;
      }
      MediaKitInitializer.ensureInitialized();
      _player ??= Player();
      _controller ??= VideoController(_player!);
      if (mounted) setState(() {});
      final mediaUri = normalizeMediaUri(uri) ?? uri;
      await _player!.open(Media(mediaUri), play: widget.autoplay);
      if (!mounted) return;
      setState(() => _openedUri = uri);
      if (!widget.autoplay) await _player?.pause();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return UriResolver(
      ref: widget.fileRef,
      fileUUID: widget.fileUUID,
      mimeType: 'video/mp4',
      autoDownload: true,
      placeholder: const Center(
        child: CircularProgressIndicator(),
      ),
      builder: (context, resolvedUri) {
        final uri = resolvedUri ?? widget.fileRef;
        if (uri == null || uri.isEmpty) {
          return const _UnavailableMedia(icon: Icons.videocam_off);
        }
        if (_openedUri != uri) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _ensureOpen(uri);
          });
        } else if (_controller != null && widget.autoplay) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _player?.play();
          });
        }
        final controller = _controller;
        if (controller == null) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }
        return Video(
          controller: controller,
          controls: AdaptiveVideoControls,
          fill: Theme.of(context).scaffoldBackgroundColor,
        );
      },
    );
  }
}
