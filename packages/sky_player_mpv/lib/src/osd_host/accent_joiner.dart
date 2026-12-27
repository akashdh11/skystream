import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'mpv_keys.dart';
import 'viewer_keyboard.dart';

/// Puts an accent and the letter after it together, as Windows does in other
/// programs: ´ and a type á. mpv clears a dead key and tells its accent like
/// any other character.
///
/// The accent waits until the next key goes down. A letter that takes it, and a
/// space, type the two as one. Backspace takes it away, Escape drops it and
/// does what it always does, and before any other key it is typed as it is.
final class AccentJoiner {
  AccentJoiner(this._keyboard);

  final ViewerKeyboard _keyboard;
  bool _isTyping = false;

  /// The key of the accent that waits.
  OsdKey? _accent;

  /// Whether the viewer types into a text field. Otherwise an accent is a key
  /// like any other.
  set isTyping(bool value) {
    _isTyping = value;
    if (!value) drop();
  }

  /// What goes out when [key] goes down. The last one, if there is any, is
  /// [key] with what it types now.
  List<OsdKey> add(OsdKey key) {
    final waiting = flush();
    if (waiting.isEmpty) {
      if (!_isTyping || !_isDeadAccent(key.text)) return [key];
      _accent = key;
      return const [];
    }
    if (key.name == MpvKeys.backspace) return const [];
    if (key.name == MpvKeys.back) return [key];
    final accent = waiting.first.text!;
    if (_join(accent, key.text) case final joined?) {
      return [OsdKey(key.name, key.phase, text: joined)];
    }
    return [...waiting, key];
  }

  /// Types the accent that waits, if one does.
  List<OsdKey> flush() {
    final accent = _accent;
    drop();
    return [
      if (accent != null) ...[accent, OsdKey(accent.name, OsdKeyPhase.up)],
    ];
  }

  /// Forgets the accent that waits.
  void drop() => _accent = null;

  bool _isDeadAccent(String? text) =>
      _joined.containsKey(text) && _keyboard.isDead(text!);

  String? _join(String accent, String? text) {
    if (text == null) return null;
    if (text == ' ') return accent;
    final letter = text.toLowerCase();
    final joined =
        _find(_joined[accent]!, letter) ??
        (accent == '´' && _keyboard.isDead('ˇ')
            ? _find(_joinedInCentralEurope, letter)
            : null);
    if (joined == null || text == letter) return joined;
    // ΐ has no capital, and Dart gives it back as it is.
    final capital = joined.toUpperCase();
    return capital == joined ? null : capital;
  }

  static String? _find((String, String) table, String letter) {
    final place = table.$1.indexOf(letter);
    return place < 0 ? null : table.$2[place];
  }
}

/// What each accent makes of which letters: what the Windows layouts that have
/// the dead key do with them, by Unicode's CLDR 42. Not every letter that could
/// carry an accent: `~user` stays what it is.
const _joined = {
  '`': ('aeiou', 'àèìòù'),
  '´': ('aeiouy', 'áéíóúý'),
  "'": ('aceiouy', 'áçéíóúý'),
  '^': ('aeiouwy', 'âêîôûŵŷ'),
  '~': ('ano', 'ãñõ'),
  '¨': ('aeiouyιυ', 'äëïöüÿϊϋ'),
  '"': ('aeiouy', 'äëïöüÿ'),
  'ˇ': ('cdelnrstz', 'čďěľňřšťž'),
  '˝': ('ou', 'őű'),
  '˘': ('a', 'ă'),
  '˙': ('z', 'ż'),
  '¸': ('cst', 'çşţ'),
  '˛': ('ae', 'ąę'),
  '°': ('au', 'åů'),
  '΄': ('αεηιουω', 'άέήίόύώ'),
  '΅': ('ιυ', 'ΐΰ'),
};

/// What ´ joins as well on the keyboards that have a dead ˇ too. On the others
/// it often stands for an apostrophe, as in We´re.
const _joinedInCentralEurope = ('clnrsz', 'ćĺńŕśź');
