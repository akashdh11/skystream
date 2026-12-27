/// Readers for add-on JSON, which is third-party and only as well-typed as the
/// add-on that served it (Ruling 2G-4): a field of the wrong type is absent,
/// a number where text is expected is its text, and nothing here throws.
///
/// Internal to the Stremio files; the barrel does not export it.
library;

/// [value] as text: a string as it is, a number as its text, else null. With
/// [max], the text is cut to it ([cutText]).
String? asString(Object? value, {int? max}) {
  final String text;
  if (value is String) {
    text = value;
  } else if (value is num) {
    text = '$value';
  } else {
    return null;
  }
  return max == null ? text : cutText(text, max);
}

/// [text] cut to at most [max] UTF-16 code units, as `String.length` counts
/// them, on a boundary that splits no surrogate pair: a pair the cut would
/// split is left out whole. Text no longer than [max] is [text] itself.
///
/// Tolerance keeps more of what an add-on sends, but never unbounded text
/// (Ruling 2G-4, as Ruling 2G-33 amends it): each text field is cut to its
/// cap when it is read.
String cutText(String text, int max) {
  if (text.length <= max) return text;
  var end = max;
  if (end > 0 &&
      _isLeadSurrogate(text.codeUnitAt(end - 1)) &&
      _isTrailSurrogate(text.codeUnitAt(end))) {
    end--;
  }
  return text.substring(0, end);
}

bool _isLeadSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

bool _isTrailSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// [value] as text only when it is a string. For the few fields whose text
/// decides what a thing is (a stream's `infoHash` and `ytId`), where a number
/// would read as a made-up identifier rather than as a label.
String? asTextOnly(Object? value) => value is String ? value : null;

/// [value] as a whole number: an int, a finite number cut to one, or a string
/// that parses as either.
int? asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.toInt() : null;
  if (value is String) {
    final text = value.trim();
    final whole = int.tryParse(text);
    if (whole != null) return whole;
    final fraction = double.tryParse(text);
    return fraction != null && fraction.isFinite ? fraction.toInt() : null;
  }
  return null;
}

/// [value] when it is a boolean, else null. Nothing else reads as one.
bool? asBool(Object? value) => value is bool ? value : null;

/// [value] when it is a list, else null.
List<Object?>? asList(Object? value) => value is List ? value : null;

/// [value] as a map with text keys, else null. A map already typed so is
/// returned as it is, which is what `jsonDecode` gives, so no copy is made.
Map<String, Object?>? asMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return {
      for (final entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }
  return null;
}

/// The entries of [value] that read as text, trimmed, blanks dropped. Not a
/// list reads as empty.
List<String> asStringList(Object? value) {
  if (value is! List) return const [];
  final out = <String>[];
  for (final entry in value) {
    final text = asString(entry)?.trim();
    if (text != null && text.isNotEmpty) out.add(text);
  }
  return out;
}
