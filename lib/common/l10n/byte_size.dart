import 'package:flutter/foundation.dart' show Unicode;
import 'package:intl/intl.dart' show Bidi, NumberFormat;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Sizes of files, in the words and the numbers of a language.
extension ByteSize on AppLocalizations {
  /// [bytes] as a person reads a size: "850 MB", "1.9 GB". A gigabyte is 1,000
  /// megabytes, as the system's own settings count.
  /// It keeps its own direction in whatever text it is put into.
  String byteSize(int bytes) => inReadingOrder(_bare(bytes));

  String _bare(int bytes) {
    const mega = 1000 * 1000;
    final megas = bytes <= 0 ? 0 : (bytes / mega).round().clamp(1, 1 << 40);
    if (megas < 1000) {
      return librarySizeMb(
        NumberFormat.decimalPattern(localeName).format(megas),
      );
    }
    final gigas = NumberFormat.decimalPatternDigits(
      locale: localeName,
      decimalDigits: 1,
    ).format(bytes / (1000 * mega));
    return librarySizeGb(gigas);
  }

  /// [text], which begins with a number, as it is read, also in a sentence that
  /// goes from right to left: there "18.4 GB" would stand as "GB 18.4".
  String inReadingOrder(String text) =>
      Bidi.isRtlLanguage(localeName) && Bidi.hasAnyLtr(text)
      ? '${Unicode.FSI}$text${Unicode.PDI}'
      : text;
}
