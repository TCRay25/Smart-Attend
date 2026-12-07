import 'package:intl/intl.dart';

class Fmt {
  static final DateFormat _date = DateFormat('dd MMM yyyy');
  static final DateFormat _dateTime = DateFormat('dd MMM, hh:mm a');
  static final DateFormat _time = DateFormat('hh:mm a');
  static final DateFormat _shortDate = DateFormat('dd/MM');

  static String date(DateTime value) => _date.format(value);
  static String dateTime(DateTime value) => _dateTime.format(value);
  static String time(DateTime value) => _time.format(value);
  static String shortDate(DateTime value) => _shortDate.format(value);
  static String percent(double value) => '${value.toStringAsFixed(1)}%';
  static String count(int value, String label) => '$value $label';

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    String firstChar(String word) =>
        String.fromCharCode(word.runes.first).toUpperCase();
    if (parts.length == 1) return firstChar(parts.first);
    return '${firstChar(parts[0])}${firstChar(parts[1])}';
  }

  static String banglaDigits(String input) {
    const en = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const bn = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(en[i], bn[i]);
    }
    return out;
  }
}
