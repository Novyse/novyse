/// Second line of defence: only allowlisted keys reach a record.
///
/// A call site passes technical data; every other key is dropped, never
/// copied. A body shape (see `BodyShape`) is already value-free and passes
/// through unchanged.
class Redactor {
  const Redactor._();

  /// Written in the export manifest.
  static const String policy = 'novyse-redact/1';

  static const int maxDepth = 4;
  static const int maxKeys = 40;
  static const int maxTextLength = 256;

  /// Every key that may be written, at any level.
  static const Set<String> allowedKeys = <String>{
    // blocks and body shape
    'http',
    'request',
    'response',
    'headers',
    'fields',
    'files',
    'present',
    'type',
    'len',
    'count',
    // request facts
    'method',
    'path',
    'correlationId',
    'status',
    'attempt',
    'durationMs',
    'reqBytes',
    'resBytes',
    'transport',
    'retryable',
    // app and device
    'platform',
    'os',
    'osVersion',
    'version',
    'channel',
    'locale',
    'store',
    'installSource',
    'appId',
    'device',
    'screen',
    'mode',
    'source',
    // flow
    'action',
    'event',
    'evt',
    'step',
    'state',
    'reason',
    'slug',
    'kind',
    'tag',
    'op',
    'table',
    'dbName',
    'key',
    'settingKey',
    'pluginRef',
    'instanceId',
    'mimeType',
    'position',
    'local',
    'chats',
    'users',
    'route',
    'fromRoute',
    'channelName',
    // opaque references
    'chatRef',
    'fileRef',
    'chatUUID',
    'messageID',
    'messageUUID',
    'memberUUIDs',
    'userUUIDs',
    'replyTos',
    'fileUUID',
    'subID',
    'userEventID',
    'socketId',
    'appSessionId',
    'userRef',
    'msg',
    // metrics
    'bytes',
    'size',
    'max',
    'memory',
    'backgroundMs',
    'delayMs',
    'initMs',
    'online',
    'authenticated',
    'ok',
    'on',
    'themed',
    // safe headers
    'content-type',
    'accept',
    'x-platform',
    'x-operating-system',
    'x-app-version',
    'user-agent',
  };

  /// Keys whose value is a URL: the query and fragment are dropped.
  static const Set<String> _urlKeys = <String>{'path', 'route'};

  static final Set<String> _allowed = allowedKeys.map(_normalize).toSet();
  static final Set<String> _url = _urlKeys.map(_normalize).toSet();

  static final RegExp _fieldPattern = RegExp(r'^[A-Za-z0-9_.-]{1,64}$');
  static final RegExp _tokenPattern = RegExp(r'^[A-Za-z0-9_.,;:/=+-]{1,128}$');

  static final RegExp _email = RegExp(
    r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _bearer = RegExp(
    r'(bearer\s+)[^\s,;]+',
    caseSensitive: false,
  );
  static final RegExp _secretPair = RegExp(
    r'(password|passcode|token|secret|api[_-]?key|otp)(\s*[=:]\s*)\S+',
    caseSensitive: false,
  );
  static final RegExp _urlPattern = RegExp(r'https?://[^\s]+');
  static final RegExp _absolutePath = RegExp(
    r'(\s|\()(?:/|[A-Za-z]:[\\/])[^\s()]*[/\\]([^/\\\s()]+\.dart)',
  );

  /// Keeps the allowlisted keys of [data]; everything else is dropped.
  static Map<String, Object?> redact(Map<String, Object?>? data) {
    if (data == null || data.isEmpty) return const <String, Object?>{};
    return _map(data, 0);
  }

  /// Removes emails, credentials and URLs with a query from a free text
  /// fragment, and bounds its length.
  static String scrubText(String input) {
    if (input.isEmpty) return input;

    var output = input;
    output = output.replaceAll(_email, '<email>');
    output = output.replaceAllMapped(
      _bearer,
      (match) => '${match[1]}<redacted>',
    );
    output = output.replaceAllMapped(
      _secretPair,
      (match) => '${match[1]}${match[2]}<redacted>',
    );
    output = output.replaceAllMapped(
      _urlPattern,
      (match) => scrubUrl(match[0]!),
    );
    return _bound(output);
  }

  /// Keeps scheme, host and path of a URL; the query and the fragment are
  /// dropped because they can carry a token or a search term.
  static String scrubUrl(String value) {
    final trimmed = value.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return _bound(trimmed);
    if (uri.hasScheme) return '${uri.scheme}://${uri.host}${uri.path}';
    return uri.path;
  }

  /// Reduces a stack to a few lines without absolute filesystem paths.
  static String scrubStack(StackTrace stack, {int maxLines = 12}) {
    final lines = <String>[];

    for (final line in stack.toString().split('\n')) {
      if (lines.length >= maxLines) break;
      if (line.trim().isEmpty) continue;
      lines.add(
        line
            .replaceAllMapped(
              _absolutePath,
              (match) => '${match[1]}${match[2]}',
            )
            .trimRight(),
      );
    }

    return lines.join('\n');
  }

  static Map<String, Object?> _map(Map<Object?, Object?> map, int depth) {
    final result = <String, Object?>{};

    for (final entry in map.entries) {
      if (result.length >= maxKeys) break;

      final key = entry.key.toString().trim();
      if (key.isEmpty || !_fieldPattern.hasMatch(key)) continue;
      if (!_allowed.contains(_normalize(key))) continue;

      final value = entry.value;

      // A body shape names its fields in `fields`, so those keys are kept.
      if (_normalize(key) == 'fields' && value is Map) {
        final fields = _shapeFields(value, depth + 1);
        if (fields.isNotEmpty) result[key] = fields;
        continue;
      }

      final kept = _value(key, value, depth);
      if (kept != null) result[key] = kept;
    }

    return result;
  }

  static Object? _value(String key, Object? value, int depth) {
    if (value == null) return null;

    if (value is Map) {
      if (depth >= maxDepth) return null;
      final map = _map(value, depth + 1);
      return map.isEmpty ? null : map;
    }

    if (value is Iterable) {
      return <String, Object?>{'count': value.length};
    }

    if (value is num || value is bool) return value;

    if (value is String) {
      final normalized = _normalize(key);

      if (normalized == 'msg') return scrubText(value);
      if (_url.contains(normalized)) return scrubUrl(value);
      if (!_tokenPattern.hasMatch(value)) return null;

      return _bound(value);
    }

    return null;
  }

  /// Body shape fields: the names are kept, each value is a summary.
  static Map<String, Object?> _shapeFields(
    Map<Object?, Object?> fields,
    int depth,
  ) {
    final result = <String, Object?>{};

    for (final entry in fields.entries) {
      if (result.length >= maxKeys) break;

      final key = entry.key.toString().trim();
      if (key.isEmpty || !_fieldPattern.hasMatch(key)) continue;

      final value = entry.value;
      if (value is! Map) continue;

      final summary = _map(value, depth);
      if (summary.isNotEmpty) result[key] = summary;
    }

    return result;
  }

  static String _bound(String text) {
    if (text.length <= maxTextLength) return text;
    return '${text.substring(0, maxTextLength)}…';
  }

  static String _normalize(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[_-]'), '');
}
