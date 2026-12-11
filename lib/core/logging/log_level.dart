/// Log severity, ascending.
enum LogLevel {
  debug(10, 'debug'),
  info(20, 'info'),
  warn(30, 'warn'),
  error(40, 'error');

  const LogLevel(this.severity, this.label);

  /// A minimum of [severity] allows this level and every level above it.
  final int severity;

  /// Value written in the `lvl` field.
  final String label;

  /// Whether a record at [level] passes a minimum of `this`.
  bool allows(LogLevel level) => level.severity >= severity;

  /// Parses [label] back, for the export and the tests.
  static LogLevel? parse(String label) {
    for (final value in values) {
      if (value.label == label) return value;
    }
    return null;
  }
}
