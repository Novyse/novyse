import 'package:novyse/core/chat/message_file.dart';
import 'package:novyse/core/chat/message_format.dart';
import 'package:novyse/core/stores/message/message_store.dart';

/// Caches the parsed representation of a message's files and text.
///
/// Files, content and GIF lists are immutable per message edition, so the
/// parsing runs again only when the source list/string identity changes.
class MessageContentCache {
  List<Map<String, dynamic>>? _filesSource;
  List<MessageFile> _parsedFiles = const [];
  String? _gifSource;
  List<String> _gifUrls = const [];
  String? _textSource;
  String _textWithoutGifs = '';

  List<MessageFile> filesFor(MessageModel message) {
    final files = message.files;
    if (files.isEmpty) return const [];
    if (identical(_filesSource, files)) return _parsedFiles;
    _filesSource = files;
    _parsedFiles = files
        .whereType<Map>()
        .map((f) => MessageFile.fromMap(Map<String, dynamic>.from(f)))
        .toList();
    return _parsedFiles;
  }

  List<String> gifsFor(MessageModel message) {
    final content = message.content;
    if (identical(_gifSource, content)) return _gifUrls;
    _gifSource = content;
    _gifUrls = extractGifUrls(content);
    return _gifUrls;
  }

  String textWithoutGifs(MessageModel message) {
    final content = message.content;
    if (identical(_textSource, content)) return _textWithoutGifs;
    _textSource = content;
    _textWithoutGifs = stripGifUrls(content ?? '').trim();
    return _textWithoutGifs;
  }
}
