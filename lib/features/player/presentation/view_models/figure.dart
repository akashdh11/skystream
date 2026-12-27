import 'package:flutter/foundation.dart' show Unicode;
import 'package:intl/intl.dart' show Bidi;

import '../../../../l10n/generated/app_localizations.dart';

/// [text], a figure with a sign or a unit ("+15s (31:19)", "412.0 MB / 1.2 GB",
/// "1.25x"), held together from left to right wherever it stands in a line. In
/// Arabic, Hebrew, Persian and Urdu the sign would go to the other end, and the
/// two halves would change places. In the other languages it is [text] itself.
///
/// Not for what the language writes itself, such as "48 min". A text that is
/// nothing but a figure can be set from left to right as a whole, as the clock
/// is.
String figure(String text, AppLocalizations l10n) =>
    Bidi.isRtlLanguage(l10n.localeName)
    ? '${Unicode.LRI}$text${Unicode.PDI}'
    : text;
