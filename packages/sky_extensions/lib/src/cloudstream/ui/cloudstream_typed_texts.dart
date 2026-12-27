/// What a person typed into the screens of one CloudStream plugin (plan
/// 6D-4a). Not exported: the screens' link keeps one a plugin.
library;

import 'dart:convert' show jsonEncode;
import 'dart:math' as math;

import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;

import '../../skystream/skystream_secrets.dart' show SkyStreamSecrets;

/// The texts a person typed into one plugin's screens since the app started,
/// and the cut that takes them out of what the plugin says went wrong.
///
/// A plugin reads what was typed itself, so it can quote it, a password too: in
/// a crash, and in why it doesn't load once its settings are saved. The app
/// keeps the texts in memory alone, and tells nobody. Which count:
/// - **a password's** ([note]), of any length;
/// - **another field's** as an unsure setting of a SkyStream plugin's does
///   ([SkyStreamSecrets]): from 4 characters on, no yes or no, and of an
///   address only what follows its host, or a failure would no longer say
///   which site is down;
/// - **one over [_headLength] characters,** a pasted page say, of any field: it
///   is found by its first [_headLength] too, as it is and as JSON writes it,
///   also where a text ends within them, and goes as far as both run equal,
///   since who quotes it may cut it. Not an address up to [_longest].
final class CloudStreamTypedTexts {
  /// Each field's texts, by its screen and its node there, the one typed into
  /// last at the end.
  final _fields = <(int, int), _Field>{};

  /// How many texts of a field, how many fields, and how much of each text it
  /// keeps: the search for them is made on the UI's isolate.
  static const int _keptTexts = 2;
  static const int _keptFields = 16;
  static const int _keptLength = 4 * 1024;

  static const int _longest = 512;
  static const int _headLength = 64;

  static final RegExp _address = RegExp('https?://', caseSensitive: false);

  /// Fewer characters than this are nothing to look for once more follow them,
  /// or none.
  static const int _wordStart = 4;

  /// The search for them, made at the first text after a change.
  ({SkyStreamSecrets short, List<String> long})? _search;

  /// Takes up that [text] was typed into [node] of screen [session], a field
  /// for a [password] or not: one that ever was stays one, whatever it shows
  /// it as now. A field sends what stands in it at each pause: the first
  /// letters of a longer text are dropped with it, and as it is emptied, or
  /// every word that has them would be taken out.
  void note(int session, int node, String text, {required bool password}) {
    final field = _fields.remove((session, node)) ?? _Field();
    _fields[(session, node)] = field;
    if (_fields.length > _keptFields) _fields.remove(_fields.keys.first);
    if (password) field.password = true;
    final typed = text.length > _keptLength
        ? text.substring(0, _keptLength)
        : text;
    final empty = typed.trim().isEmpty;
    field.texts.removeWhere(
      (before) =>
          before == typed ||
          (before.length < _wordStart && (empty || typed.startsWith(before))),
    );
    if (!empty) field.texts.add(typed);
    if (field.texts.length > _keptTexts) field.texts.removeAt(0);
    _search = null;
  }

  /// [text] without them, each replaced in place. Nothing is cut or redacted
  /// besides.
  String without(String text) {
    if (_fields.isEmpty) return text;
    final (:short, :long) = _search ??= _made();
    return short.scrub(_withoutLong(text, long));
  }

  ({SkyStreamSecrets short, List<String> long}) _made() {
    final short = SkyStreamSecrets((
      masked: {
        for (final MapEntry(key: (session, node), value: field)
            in _fields.entries)
          if (field.password) '$session.$node',
      },
      plain: const {},
    ));
    final long = <String>[];
    for (final MapEntry(key: (session, node), value: field)
        in _fields.entries) {
      for (final text in field.texts) {
        final typed = text.trim();
        final isLongest = typed.length > _longest;
        if (!isLongest) short.note('$session.$node', typed);
        // Of an address, only what follows its host may go.
        if (isLongest ||
            typed.length > _headLength && !typed.startsWith(_address)) {
          final asJson = jsonEncode(typed);
          long.addAll({typed, asJson.substring(1, asJson.length - 1)});
        }
      }
    }
    return (short: short, long: long);
  }

  /// [text] without what it holds of [long]. Two that begin alike each go as
  /// far as they run.
  static String _withoutLong(String text, List<String> long) {
    final found = <(int, int)>[];
    for (final typed in long) {
      var at = _startOf(typed, text, 0);
      while (at >= 0) {
        final most = math.min(typed.length, text.length - at);
        var length = 0;
        while (length < most &&
            text.codeUnitAt(at + length) == typed.codeUnitAt(length)) {
          length++;
        }
        found.add((at, at + length));
        at = _startOf(typed, text, at + length);
      }
    }
    if (found.isEmpty) return text;
    found.sort((a, b) => a.$1.compareTo(b.$1));
    final left = StringBuffer();
    var from = 0;
    for (final (start, end) in found) {
      // One within the last, or running on from it, goes with it.
      if (start >= from) {
        left
          ..write(text.substring(from, start))
          ..write(kRedactedPlaceholder);
      }
      from = math.max(from, end);
    }
    left.write(text.substring(from));
    return left.toString();
  }

  /// Where [typed] begins in [text], from [from] on: at its first
  /// [_headLength] characters, or at as many of them, [_wordStart] at least, as
  /// end [text]; -1 when nowhere.
  static int _startOf(String typed, String text, int from) {
    final at = text.indexOf(typed.substring(0, _headLength), from);
    if (at >= 0) return at;
    final most = math.min(_headLength - 1, text.length - from);
    for (var length = most; length >= _wordStart; length--) {
      if (text.endsWith(typed.substring(0, length))) {
        return text.length - length;
      }
    }
    return -1;
  }

  @override
  String toString() => 'CloudStreamTypedTexts';
}

/// One field a person typed into.
final class _Field {
  /// Whether it was ever one for a password.
  bool password = false;

  /// The last texts it held, the newest last.
  final texts = <String>[];
}
