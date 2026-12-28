import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_validation.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/chat/message/message_markdown.dart';
import 'package:novyse/ui/components/chat/message/text_spans.dart';

/// Message text: search/quote highlight overrides, Markdown fallback and
/// selection wrapper. Markdown parsing lives in [MessageMarkdown].
class MessageText extends StatelessWidget {
  const MessageText({
    super.key,
    required this.content,
    this.isSender = false,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.onLinkTap,
    this.highlightQuery = '',
    this.isCurrentMatch = false,
    this.quoteHighlightRange,
    this.onSelectionChanged,
    this.onOpenContextMenu,
  });

  final String content;
  final bool isSender;
  final bool isSelected;
  final bool isSelectionMode;
  final void Function(String url)? onLinkTap;
  final String highlightQuery;
  final bool isCurrentMatch;
  final TextRange? quoteHighlightRange;
  final ValueChanged<String?>? onSelectionChanged;
  final void Function(Offset position)? onOpenContextMenu;

  TextStyle _baseStyle(ColorScheme colorScheme) => TextStyle(
    fontSize: 15,
    height: 1.35,
    color: isSender ? colorScheme.onPrimary : colorScheme.onSurface,
  );

  @override
  Widget build(BuildContext context) {
    if (content.trim().isEmpty) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    final trimmedHighlight = highlightQuery.trim();
    final Widget bodyWidget;
    if (trimmedHighlight.isNotEmpty &&
        content.toLowerCase().contains(trimmedHighlight.toLowerCase())) {
      final baseStyle = _baseStyle(colorScheme);
      final highlightStyle = baseStyle.copyWith(
        backgroundColor: isCurrentMatch
            ? colorScheme.primaryContainer.withValues(alpha: 0.85)
            : colorScheme.primaryContainer.withValues(alpha: 0.35),
        color: isCurrentMatch ? colorScheme.onPrimary : baseStyle.color,
        fontWeight: FontWeight.w700,
      );
      bodyWidget = Text.rich(
        TextSpan(
          children: buildHighlightedSpans(
            source: content,
            query: trimmedHighlight,
            baseStyle: baseStyle,
            highlightStyle: highlightStyle,
          ),
        ),
      );
    } else if (isCurrentMatch &&
        isValidQuoteRange(
          content,
          quoteHighlightRange?.start,
          quoteHighlightRange?.end,
        )) {
      final baseStyle = _baseStyle(colorScheme);
      final highlightStyle = baseStyle.copyWith(
        backgroundColor: isSender
            ? colorScheme.onPrimary.withValues(alpha: 0.35)
            : colorScheme.primaryContainer.withValues(alpha: 0.85),
        color: isSender
            ? colorScheme.onPrimary
            : colorScheme.onPrimaryContainer,
        fontWeight: FontWeight.w700,
      );
      bodyWidget = Text.rich(
        TextSpan(
          children: buildRangeHighlightSpans(
            source: content,
            range: quoteHighlightRange!,
            baseStyle: baseStyle,
            highlightStyle: highlightStyle,
          ),
        ),
      );
    } else {
      bodyWidget = MessageMarkdown(
        content: content,
        isSender: isSender,
        onLinkTap: onLinkTap,
      );
    }

    // SelectionArea registers a selection region for every bubble: keep it
    // only on desktop/web (mouse selection) and in mobile selection mode.
    final selectionActive =
        currentPlatform != AppPlatform.mobile || isSelectionMode;
    if (!selectionActive) return bodyWidget;

    return SelectionArea(
      onSelectionChanged: (SelectedContent? selectedContent) {
        final text = selectedContent?.plainText;
        onSelectionChanged?.call(
          (text != null && text.trim().isNotEmpty) ? text : null,
        );
      },
      contextMenuBuilder: (context, selectableRegionState) {
        final anchor = selectableRegionState.contextMenuAnchors.primaryAnchor;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          selectableRegionState.hideToolbar();
          onOpenContextMenu?.call(anchor);
        });
        return const SizedBox.shrink();
      },
      child: bodyWidget,
    );
  }
}
