import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:sky_core/sky_core.dart' show redactSecrets;

/// A one-line summary of [details] fit to show a user and to paste into a bug
/// report, with the credentials that [redactSecrets] knows by name taken out:
/// `token=`, `api_key=`, `Authorization: Bearer`, JWTs and the like. That is a
/// match by name and no promise: a secret in a text that names it by none of
/// those stays in the summary.
///
/// It is the one place that turns an error into text for a screen: the app's
/// error panel shows it, the start-up failure screen shows it, and v2's own
/// `describeErrorForDisplay` returns this one's answer, so the rule exists once
/// (1G Ruling 23). It was v2's. It lives in `lib/common/` because v2's file,
/// which the layering rules keep from `lib/app/`, calls it.
///
/// A framework error is described by the first part of its report, its summary.
/// Any other error is described by its own text. An error that cannot say what
/// it is, because its text throws, is described by the name of its type, and
/// one that cannot name its type either by nothing: the start-up screens call
/// this outside any guard of their own, and a failure to describe a failure
/// must not be a second one.
///
/// The text is cut to 2,000 UTF-16 units and made fit for `Text`
/// ([displayableText]), redacted, has every run of white space made one space,
/// and is cut again to 240, which ends in `…` when it was cut. A cut never
/// leaves half of a surrogate pair, and a half that the error's text held alone
/// becomes U+FFFD: `Text` reports a text that holds a lone half as ill-formed.
String describeErrorForDisplay(FlutterErrorDetails details) {
  final Object exception = details.exception;
  String text;
  try {
    if (exception is FlutterError && exception.diagnostics.isNotEmpty) {
      text = exception.diagnostics.first.toDescription();
    } else {
      text = exception.toString();
    }
  } catch (_) {
    try {
      text = exception.runtimeType.toString();
    } catch (_) {
      text = '';
    }
  }
  // Cut before redacting: this runs during a build, and the redaction regexes
  // are only cheap on bounded input.
  text = displayableText(text, _rawTextCap);
  text = redactSecrets(text).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length > 240) text = '${_cut(text, 239)}…';
  return text;
}

/// The same for the words that were kept of an error.
String describeErrorTextForDisplay(String text) =>
    describeErrorForDisplay(FlutterErrorDetails(exception: text));

/// [text] cut to at most [length] UTF-16 units, as `Text` can draw it: the cut
/// never leaves half of a surrogate pair, and each half that stands alone in
/// what is kept becomes U+FFFD, the replacement character, in one pass.
///
/// Every error text the app shows goes through it: the summary
/// ([describeErrorForDisplay]) and the stack of the error panel.
String displayableText(String text, int length) =>
    _withoutLoneHalves(_cut(text, length));

/// How much of an exception is worth redacting and showing.
const int _rawTextCap = 2000;

/// [text] with each half of a surrogate pair that has no other half beside it
/// replaced by U+FFFD, in one pass. A text with none is given back as it is.
String _withoutLoneHalves(String text) {
  StringBuffer? repaired;
  var kept = 0;
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit < 0xD800 || unit > 0xDFFF) continue;
    if (unit <= 0xDBFF && i + 1 < text.length) {
      final next = text.codeUnitAt(i + 1);
      if (next >= 0xDC00 && next <= 0xDFFF) {
        i++; // a whole pair
        continue;
      }
    }
    (repaired ??= StringBuffer())
      ..write(text.substring(kept, i))
      ..writeCharCode(0xFFFD);
    kept = i + 1;
  }
  if (repaired == null) return text;
  return (repaired..write(text.substring(kept))).toString();
}

/// The first [length] units of [text], or one fewer when the last unit kept is
/// the high half of a surrogate pair, whose low half the cut would leave out.
String _cut(String text, int length) {
  if (text.length <= length) return text;
  final last = text.codeUnitAt(length - 1);
  final splitsPair = last >= 0xD800 && last <= 0xDBFF;
  return text.substring(0, splitsPair ? length - 1 : length);
}
