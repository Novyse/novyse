import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_validation.dart';
import 'package:novyse/ui/components/markdown/markdown_style.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renders a message text as plain [Text], or as Markdown only when the
/// text actually uses Markdown/mention syntax.
///
/// The Markdown widget and its style sheet are cached in the state and reused
/// while content and theme do not change, so Flutter skips the whole Markdown
/// subtree on rebuilds.
class MessageMarkdown extends StatefulWidget {
  const MessageMarkdown({
    super.key,
    required this.content,
    this.isSender = false,
    this.onLinkTap,
  });

  final String content;
  final bool isSender;
  final void Function(String url)? onLinkTap;

  @override
  State<MessageMarkdown> createState() => _MessageMarkdownState();
}

class _MessageMarkdownState extends State<MessageMarkdown> {
  Object? _styleSignature;
  MarkdownStyleSheet? _styleSheet;
  String? _markdownSource;
  Widget? _markdownBody;

  MarkdownStyleSheet _styleSheetFor(
    BuildContext context,
    ColorScheme colorScheme, {
    required bool isSender,
    required Color textColor,
    required Color codeBgColor,
    required Color linkColor,
  }) {
    final signature = (
      isSender,
      Theme.of(context).brightness,
      colorScheme.primary.toARGB32(),
      colorScheme.onPrimary.toARGB32(),
      colorScheme.onSurface.toARGB32(),
      colorScheme.surface.toARGB32(),
      colorScheme.outlineVariant.toARGB32(),
    );
    if (_styleSheet == null || _styleSignature != signature) {
      _styleSignature = signature;
      _styleSheet = appMarkdownStyleSheet(
        context,
        textColor: textColor,
        background: codeBgColor,
        linkColor: linkColor,
        paragraphPadding: EdgeInsets.zero,
      );
      _markdownBody = null;
      _markdownSource = null;
    }
    return _styleSheet!;
  }

  Future<void> _handleLinkTap(String? href) async {
    if (href == null) return;
    final onLinkTap = widget.onLinkTap;
    if (onLinkTap != null) {
      onLinkTap(href);
      return;
    }
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _buildMarkdownBody(
    BuildContext context,
    String content,
    ColorScheme colorScheme,
  ) {
    final isSender = widget.isSender;
    final textColor = isSender ? colorScheme.onPrimary : colorScheme.onSurface;
    final codeBgColor = isSender
        ? colorScheme.onPrimary.withValues(alpha: 0.15)
        : colorScheme.surface.withValues(alpha: 0.7);
    final linkColor = isSender ? colorScheme.onPrimary : colorScheme.primary;
    final styleSheet = _styleSheetFor(
      context,
      colorScheme,
      isSender: isSender,
      textColor: textColor,
      codeBgColor: codeBgColor,
      linkColor: linkColor,
    );

    final cached = _markdownBody;
    if (cached != null && identical(_markdownSource, content)) {
      return cached;
    }

    final preprocessed = preprocessMessageMentions(content);
    _markdownSource = content;
    final body = MarkdownBody(
      data: preprocessed,
      selectable: false,
      softLineBreak: true,
      styleSheet: styleSheet,
      onTapLink: (text, href, title) => _handleLinkTap(href),
    );
    _markdownBody = body;
    return body;
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.content;
    final colorScheme = Theme.of(context).colorScheme;
    if (hasMessageMarkdownSyntax(content)) {
      return _buildMarkdownBody(context, content, colorScheme);
    }
    final textColor = widget.isSender
        ? colorScheme.onPrimary
        : colorScheme.onSurface;
    return Text(
      content,
      style: TextStyle(fontSize: 15, height: 1.35, color: textColor),
    );
  }
}
