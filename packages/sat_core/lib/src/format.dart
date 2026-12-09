import 'package:intl/intl.dart';

final _rupee =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
final _rupeeShort =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _dateTime = DateFormat('d MMM yyyy, h:mm a');
final _date = DateFormat('d MMM');

/// Money is whole paise everywhere in the app (as the API sends it); it
/// becomes rupees only here, for display.
String rupees(int paise) => paise % 100 == 0
    ? _rupeeShort.format(paise ~/ 100)
    : _rupee.format(paise / 100);
String formatDateTime(DateTime d) => _dateTime.format(d.toLocal());
String formatShortDate(DateTime d) => _date.format(d.toLocal());

/// 2.0 -> "2", 0.5 -> "0.5"
String formatQty(num q) => q == q.roundToDouble()
    ? q.toInt().toString()
    : q.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

double toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

DateTime? toDate(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString());
