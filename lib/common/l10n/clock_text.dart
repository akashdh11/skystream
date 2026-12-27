import 'package:intl/intl.dart' show DateFormat;

/// The two halves of a day in the languages for which package:intl has them only as
/// "a" and "p", which nobody writes: "7:30 p". As CLDR has them.
const Map<String, (String, String)> kDayHalves = {
  'az': ('AM', 'PM'),
  'kn': ('ಪೂರ್ವಾಹ್ನ', 'ಅಪರಾಹ್ನ'),
  'mr': ('AM', 'PM'),
  'pl': ('AM', 'PM'),
  'ur': ('AM', 'PM'),
};

/// The time of day of [at] as the language of [locale] writes it: "21:00" or
/// "9:00 PM". [use24Hours] is the device's own setting, where it is known: the
/// language alone doesn't tell.
String clockTextOf(DateTime at, String locale, {bool use24Hours = false}) {
  if (use24Hours) return DateFormat.Hm(locale).format(at);
  final format = DateFormat.jm(locale);
  final halves = kDayHalves[locale.split(RegExp('[_-]')).first];
  final pattern = format.pattern;
  if (halves == null || pattern == null || !pattern.contains('a')) {
    return format.format(at);
  }
  final (morning, evening) = halves;
  final half = at.hour < 12 ? morning : evening;
  return DateFormat(pattern.replaceFirst('a', "'$half'"), locale).format(at);
}
