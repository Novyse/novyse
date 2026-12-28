final RegExp _mentionPattern = RegExp(r'(^|\s)@([a-zA-Z0-9_.-]+)');
final RegExp _blockPattern = RegExp(r'(^|\n)\s*(#{1,6}\s|[-*+]\s|\d+\.\s|>\s)');
final RegExp _linkPattern = RegExp(r'\[[^\]]*\]\([^)]*\)');

/// True when [start]..[end] is a valid, non-empty range inside [content].
bool isValidQuoteRange(String content, int? start, int? end) {
  return start != null &&
      end != null &&
      start >= 0 &&
      start < content.length &&
      end <= content.length &&
      start < end;
}

/// Returns [content] clipped to [start]..[end].
///
/// When either bound is missing, returns [content] unchanged.
String quoteRangeText(String content, int? start, int? end) {
  if (start == null || end == null || content.isEmpty) return content;
  final from = start.clamp(0, content.length);
  final to = end.clamp(from, content.length);
  return content.substring(from, to);
}

/// True when [source] uses Markdown or mention syntax.
bool hasMessageMarkdownSyntax(String source) {
  return source.contains('`') ||
      source.contains('*') ||
      source.contains('_') ||
      source.contains('~') ||
      source.contains('|') ||
      source.contains('://') ||
      _linkPattern.hasMatch(source) ||
      _blockPattern.hasMatch(source) ||
      _mentionPattern.hasMatch(source);
}

/// Replaces `@user` mentions with Markdown links.
String preprocessMessageMentions(String content) {
  return content.replaceAllMapped(
    _mentionPattern,
    (match) => '${match[1]}[@${match[2]}](novyse://user/${match[2]})',
  );
}
