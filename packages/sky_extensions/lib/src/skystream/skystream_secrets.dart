/// What a SkyStream plugin's stored preferences hold that nobody may read in a
/// log or in what the plugin says went wrong (plan 6D, 6D-R5).
library;

import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;

import '../nuvio/nuvio_secrets.dart' show NuvioSecrets;
import '../runtime/secret_texts.dart';
import 'skystream_models.dart';

/// What is known of a plugin's settings: the keys whose values are passwords,
/// and those whose values can't be one. It crosses to the worker with the slot.
typedef SkyStreamSecretKeys = ({Set<String> masked, Set<String> plain});

/// The passwords among one plugin's preferences, and the scrub that takes them
/// out of a text of the plugin's before anybody else gets it.
///
/// A plugin's script reads the person's password itself, so it can quote it: in
/// an error, which the app shows and stores, and on its console, which goes to
/// the app's log. The logs' own redaction knows what a secret is called, not
/// what it is. Both isolates keep one of these: the worker's cleans the console
/// before the redaction and its cut, the main one what a call fails with.
///
/// **Which values** ([note]):
/// - **a password's:** its key is known to be one ([learn]: a masked field of
///   the plugin's form, [SkyStreamField.secret]), or its key is called like
///   one and nothing else is known of it. Any length counts;
/// - **one nobody is sure about:** its key is in no form read so far, or a form
///   has it as a text or an address that isn't called a password. A script can
///   declare a setting called "p1" whose title alone says "Password", and until
///   the script is asked, nobody knows; and "Login code" is none of the words.
///   So such a value counts too, unless it can't be a password: one under 4
///   characters, one that says nothing (a yes or no, `null`), a scheme, or a
///   bare address. Of a longer address only what follows its host counts, or
///   an error would no longer say which site is down;
/// - **a switch's or a choice's:** never. The plugin lists those itself
///   ([SkyStreamField.listsItsValues]).
///
/// The last few values of each key count, not only the newest: a script can
/// hold the one from before. Those before the newest count while there is room
/// ([_mostOlder]).
///
/// **How it is found:** as it is, and as JSON, an address, a form, HTML or
/// Base64 writes it. In Base64 it is found also inside a longer text
/// (`name:password`). Values within others go with them, and so does the start
/// of one at the very end of a text that was cut there. A value under 4
/// characters takes the whole word it stands in: cut out of the middle of one,
/// it would tell where it was.
final class SkyStreamSecrets {
  /// The secrets of a plugin of which [keys] are known.
  SkyStreamSecrets([SkyStreamSecretKeys? keys]) {
    if (keys != null) learn(keys);
  }

  final Set<String> _masked = {};
  final Set<String> _plain = {};

  /// The last [_keptValues] values of each key, the newest last.
  final Map<String, List<String>> _values = {};

  /// How many values of one key are kept: a script that writes a new session
  /// at each call must not make the search grow for as long as the app runs.
  static const int _keptValues = 4;

  /// The longest value that counts though nobody knows what it is, and the
  /// most characters of them that a search holds, the shortest first: a script
  /// can keep whole pages among its preferences. The sign-ins in such pages have
  /// as much for themselves, so that they take no room from a value, and so
  /// have those in a page that counts as a password by its name.
  static const int _longestUnknown = 512;
  static const int _mostUnknown = 4 * 1024;

  /// The most characters of the passwords from before the newest of each key
  /// that a search holds, the shortest first: a script can keep a jar of cookies
  /// under a name like that, and write it anew at each call. The newest always
  /// count, up to where the search tells nothing at all ([NuvioSecrets]).
  static const int _mostOlder = 16 * 1024;

  /// The search over the long ones, and the short ones, made at the first
  /// text after a change.
  ({NuvioSecrets long, List<String> short})? _search;

  /// What it knows of the plugin's settings, for the slot's worker.
  SkyStreamSecretKeys get keys => (masked: {..._masked}, plain: {..._plain});

  /// Takes up what a form's fields say. A key once masked stays so: of two
  /// readings, the careful one.
  void learn(SkyStreamSecretKeys keys) {
    _masked.addAll(keys.masked);
    _plain
      ..addAll(keys.plain)
      ..removeAll(_masked);
    _search = null;
  }

  /// Takes up that the preference [key] is [value], or gone.
  void note(String key, String? value) {
    if (value == null || value.trim().isEmpty) return;
    final values = _values[key] ??= [];
    if (values.isNotEmpty && values.last == value) return;
    values
      ..remove(value)
      ..add(value);
    if (values.length > _keptValues) values.removeAt(0);
    _search = null;
  }

  /// [note]s each of [preferences].
  void noteAll(Map<String, String> preferences) => preferences.forEach(note);

  /// [text] without the secrets, each replaced in place by
  /// [kRedactedPlaceholder]. Nothing is cut, so the redaction that reads it
  /// next sees all that was there.
  String scrub(String text) {
    final search = _search ??= _made();
    final long = search.long.scrub(text, keep: text.length);
    if (search.short.isEmpty) return long;
    // Between the placeholders alone, or a short one would be found in them.
    return long
        .split(kRedactedPlaceholder)
        .map((part) => withoutShortSecrets(part, search.short))
        .join(kRedactedPlaceholder);
  }

  ({NuvioSecrets long, List<String> short}) _made() {
    bool isPage(String value) => value.length > _longestUnknown;
    final known = <String>{};
    final older = <String>{};
    final unknown = <String>{};
    final inPages = <String>{};
    for (final MapEntry(:key, value: values) in _values.entries) {
      if (_plain.contains(key)) continue;
      final declared = _masked.contains(key);
      final masked =
          declared ||
          (looksLikeSkyStreamSecret(key) &&
              !key.startsWith(kSkyStreamProviderSwitch));
      for (final value in values) {
        final trimmed = value.trim();
        if (!declared && saysNothing(trimmed)) continue;
        if (masked) {
          final into = value == values.last ? known : older;
          into.add(trimmed);
          if (value != trimmed) into.add(value);
        } else {
          (isPage(trimmed) ? inPages : unknown).addAll(_secretPartsOf(trimmed));
        }
      }
    }
    known.addAll(_shortest(older, _mostOlder));
    final unsure = [
      ..._shortest(unknown, _mostUnknown),
      ..._shortest(inPages, _mostUnknown),
    ];
    bool isShort(String value) => value.trim().length < NuvioSecrets.minLength;
    return (
      // It adds how JSON writes each, and the parts of an address in a password.
      long: NuvioSecrets('', [
        for (final value in known)
          if (!isShort(value)) ...secretFormsOf(value),
        for (final part in [
          for (final value in known)
            if (!isPage(value)) ..._signInsOf(value),
          ..._shortest({
            for (final value in known)
              if (isPage(value)) ..._signInsOf(value),
          }, _mostUnknown),
        ])
          ...secretFormsOf(part),
      ], whole: unsure.expand(secretFormsOf)),
      // The longest first, so that one within another goes with it.
      short: {
        for (final value in known)
          if (isShort(value)) value.trim(),
      }.toList()..sort((a, b) => b.length.compareTo(a.length)),
    );
  }

  /// The shortest of [values], up to [most] characters together.
  static Iterable<String> _shortest(Set<String> values, int most) sync* {
    var left = most;
    for (final value
        in values.toList()..sort((a, b) => a.length.compareTo(b.length))) {
      if ((left -= value.length) < 0) return;
      yield value;
    }
  }

  /// What of [value], of a setting nobody knows, could be a password: all of it,
  /// or nothing. Of an address, what follows its host, which says no more than
  /// the site. The sign-in of every address in it counts by itself too, whatever
  /// the address's scheme, and wherever in the value it stands.
  static Iterable<String> _secretPartsOf(String value) sync* {
    final signIns = _signInsOf(value).toList();
    yield* signIns;
    if (value.length < NuvioSecrets.minLength ||
        value.length > _longestUnknown ||
        value == 'http' ||
        value == 'https') {
      return;
    }
    final address = Uri.tryParse(value);
    if (signIns.isNotEmpty ||
        address == null ||
        !(address.isScheme('http') || address.isScheme('https')) ||
        address.host.isEmpty) {
      yield value;
      return;
    }
    // As it is written, not as it was parsed.
    final host = value.indexOf('//') + 2;
    var rest = value.indexOf(_endsHost, host);
    if (rest < 0) rest = value.length;
    if (value.length > rest + 1) yield value.substring(rest);
  }

  static final RegExp _endsHost = RegExp(r'[/\\?#]');

  /// The sign-ins in [value], but for what a script writes there that has none
  /// (`http://undefined:undefined@…`).
  static Iterable<String> _signInsOf(String value) =>
      NuvioSecrets.signInsOf(value).where((part) => !saysNothing(part));

  /// Nothing of what it holds.
  @override
  String toString() => 'SkyStreamSecrets';
}

/// What [fields] say of the keys of a plugin's preferences: which hold a
/// password, and which can't. A text or an address that isn't called one is in
/// neither.
SkyStreamSecretKeys skyStreamSecretKeysOf(Iterable<SkyStreamField> fields) => (
  masked: {
    for (final field in fields)
      if (field.secret) field.key,
  },
  plain: {
    for (final field in fields)
      if (field.listsItsValues) field.key,
  },
);
