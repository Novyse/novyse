import 'package:intl/intl.dart';

final Map<String, DateFormat> _dateFormatsByLocale = {};
final DateFormat _fallbackDateFormat = DateFormat('dd/MM/yyyy');

/// Formats a date separator with a cached [DateFormat] per locale.
String formatMessageListDate(DateTime date, String localeName) {
  try {
    final format = _dateFormatsByLocale.putIfAbsent(localeName, () {
      try {
        return DateFormat.yMd(localeName);
      } catch (_) {
        return _fallbackDateFormat;
      }
    });
    return format.format(date);
  } catch (_) {
    return _fallbackDateFormat.format(date);
  }
}
