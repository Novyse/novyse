import 'package:material_ui/material_ui.dart';

/// Splits [source] around case-insensitive occurrences of [query] and returns
/// styled spans for the search highlight. Every character of [source] is kept.
List<TextSpan> buildHighlightedSpans({
  required String source,
  required String query,
  required TextStyle baseStyle,
  required TextStyle highlightStyle,
}) {
  final spans = <TextSpan>[];
  final lowerSource = source.toLowerCase();
  final lowerQuery = query.toLowerCase();
  int start = 0;
  while (true) {
    final index = lowerSource.indexOf(lowerQuery, start);
    if (index < 0) {
      spans.add(TextSpan(text: source.substring(start), style: baseStyle));
      break;
    }
    if (index > start) {
      spans.add(TextSpan(text: source.substring(start, index), style: baseStyle));
    }
    spans.add(
      TextSpan(
        text: source.substring(index, index + query.length),
        style: highlightStyle,
      ),
    );
    start = index + query.length;
  }
  return spans;
}

/// Splits [source] around [range] and highlights the selected slice.
List<TextSpan> buildRangeHighlightSpans({
  required String source,
  required TextRange range,
  required TextStyle baseStyle,
  required TextStyle highlightStyle,
}) {
  final start = range.start;
  final end = range.end;
  return [
    if (start > 0) TextSpan(text: source.substring(0, start), style: baseStyle),
    TextSpan(text: source.substring(start, end), style: highlightStyle),
    if (end < source.length)
      TextSpan(text: source.substring(end), style: baseStyle),
  ];
}
