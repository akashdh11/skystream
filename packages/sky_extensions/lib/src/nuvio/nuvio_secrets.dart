/// A Nuvio run's secrets, and the scrub that takes them out of a text before
/// it reaches a log (Ruling 2E-60). The logs' own redaction (`redactAndCut`)
/// knows what a secret is called, such as `api_key`, but not what a run
/// holds: a settings value named `debridKey`, or a bare TMDB key.
///
/// The worker's console runs the scrub as its redaction's first step, on
/// the whole window it redacts, so the scrub only replaces, in place, before
/// the redaction's patterns read the window and before the cut
/// (`registerNuvioChannels`, Ruling 2E-69). The runtime scrubs a run's
/// failure. It is pure Dart, so both isolates import it.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;

import '../runtime/secret_texts.dart';

/// The most a scrub reads past what its reader keeps, however long the
/// longest secret (Ruling 2E-65): a longer secret that crosses the end of
/// what is read is taken out by its start.
const int kNuvioSecretsMaxExtra = 4 * 1024;

/// The most characters of the secrets a run's search holds, as far as a
/// scrub reads into each: about 18 MiB of search. A full settings form, 200
/// texts of 1,024, holds a fifth of it. Past it, every text a scrub is given
/// comes back as [kRedactedPlaceholder] alone, as nothing of it can be
/// shown safely.
const int kNuvioSecretsMaxKept = 1024 * 1024;

/// A run's secrets: built once, from the run's TMDB key and settings, and
/// used for every text of the run.
final class NuvioSecrets {
  /// The secrets of a run whose TMDB key is [tmdbKey] and whose settings are
  /// [settings], as JSON decodes them: [tmdbKey], and every text among
  /// [settings]' values, in maps and lists nested however deep. Each counts
  /// as it is, and as JSON writes it inside a string (a `"` as `\"`, a line
  /// break as `\n`), which is how a scraper's `JSON.stringify` prints it. A
  /// text under [minLength] characters is none: it is no credential, and
  /// taking it out would garble the text. Tests pass a smaller [maxExtra]
  /// and [maxKept].
  ///
  /// A text that holds an address, a URL-valued setting such as a proxy's,
  /// gives each of its addresses' hosts, with any port and without it, and
  /// any userinfo, as secrets of their own (Ruling 2E-72): a text whose
  /// addresses were already cut to their hosts, as a load failure's comes
  /// from the pool, then loses those too. A public host in such a setting is
  /// taken out with the rest.
  ///
  /// Each of [passwords] is a secret however short, wherever a text holds it, in
  /// an address or as Base64 too ([secretFormsOf]). One under [minLength]
  /// characters takes the whole word it stands in: cut out of the middle of one,
  /// it would tell where it was.
  ///
  /// Each of [whole] is a secret as it is, and as JSON writes it, and no part of
  /// an address in it is one: for a text that may be no secret at all, whose
  /// hosts a reader needs.
  factory NuvioSecrets(
    String tmdbKey,
    Object? settings, {
    Iterable<String> whole = const [],
    Iterable<String> passwords = const [],
    @visibleForTesting int maxExtra = kNuvioSecretsMaxExtra,
    @visibleForTesting int maxKept = kNuvioSecretsMaxKept,
  }) {
    final secrets = <String>{};
    void take(String text) {
      if (text.length < minLength) return;
      final quoted = jsonEncode(text);
      secrets
        ..add(text)
        ..add(quoted.substring(1, quoted.length - 1));
    }

    void takeWithAddresses(String text) {
      take(text);
      if (text.length < minLength) return;
      _addressPartsOf(text).forEach(take);
    }

    final short = <String>{};
    var room = _mostForms;
    for (final password
        in passwords.map((password) => password.trim()).toSet().toList()
          ..sort((a, b) => a.length.compareTo(b.length))) {
      if (password.isEmpty) continue;
      if (password.length < minLength) {
        short.add(password);
        continue;
      }
      take(password);
      if ((room -= password.length) < 0) continue;
      secretFormsOf(password).forEach(take);
    }
    whole.forEach(take);
    takeWithAddresses(tmdbKey);
    // A stack of what is left to read, not recursion: settings nested
    // however deep cost no stack.
    final pending = <Object?>[settings];
    while (pending.isNotEmpty) {
      switch (pending.removeLast()) {
        case final String text:
          takeWithAddresses(text);
        case final Map<Object?, Object?> map:
          pending.addAll(map.values);
        case final List<Object?> list:
          pending.addAll(list);
        default:
          break;
      }
    }
    return NuvioSecrets._(
      secrets.toList(),
      // The longest first, so that one within another goes with it.
      short.toList().reversed.toList(),
      maxExtra,
      maxKept,
    );
  }

  NuvioSecrets._(this._secrets, this._short, this._maxExtra, this._maxKept)
    : _longest = _secrets.fold(
        0,
        (longest, secret) => math.max(longest, secret.length),
      );

  /// The fewest characters a secret has: a shorter value stays in a text, but
  /// for a password.
  static const int minLength = 4;

  /// The most characters of the passwords whose every form is looked for, the
  /// shortest first: there are up to 13 of them.
  static const int _mostForms = 4 * 1024;

  final List<String> _secrets;

  /// The passwords under [minLength] characters.
  final List<String> _short;

  /// The most a scrub reads past what is kept ([kNuvioSecretsMaxExtra]).
  final int _maxExtra;

  /// The most characters the search holds ([kNuvioSecretsMaxKept]).
  final int _maxKept;

  /// The longest secret's length, 0 with none.
  final int _longest;

  /// The search over every secret, built at the first scrub for as much as
  /// it reads, and again only for a scrub that reads more; with the reach it
  /// was built for, and none when it would hold more than [_maxKept].
  (int, _Search?)? _built;

  /// [text] without the run's secrets, for a reader that keeps no more than
  /// its first [keep] characters. The console passes the length of the
  /// window it is given (Ruling 2E-69): all of it is read, whole secrets and
  /// a start that ends it are replaced in place, and nothing is cut, so the
  /// quotes around a secret stay for the redaction that reads it next.
  ///
  /// Each secret becomes [kRedactedPlaceholder] wherever it is whole, and so
  /// does the start of one, of at least [minLength] characters, that ends
  /// the part read: the text may have been cut in the middle of a secret
  /// before it got here, or is cut there. Secrets that overlap or touch
  /// become one placeholder, so no part of either stays.
  ///
  /// The part read is the first [keep] characters, and as many more as the
  /// longest secret has, but no more than [kNuvioSecretsMaxExtra] more: a
  /// secret that starts in the part kept is whole in it, or crosses its end
  /// and is taken out by its start (Ruling 2E-65). What follows is never
  /// read, so it is left out: a longer text comes back cut there, never
  /// inside a surrogate pair. One pass over the part read finds every secret
  /// at once (Aho-Corasick), so a scrub's work is that part's length, however
  /// many the secrets, however long the text, and however repetitive both
  /// are. With no secrets, [text] comes back as it is; with more than
  /// [kNuvioSecretsMaxKept] to search, as [kRedactedPlaceholder].
  ///
  /// A secret that holds an address's `://`, or a part of it (`:\/\/` too),
  /// takes the rest of that address with it, up to a space, a quote, `<` or
  /// `>` that no other secret covers, as far as the part read (Ruling
  /// 2E-70): a URL-valued setting such as a proxy's leaves no scheme and host
  /// for the redaction's address pattern to cut the rest at, so the rest goes
  /// here, as that pattern would read it, through the placeholders.
  ///
  /// The passwords under [minLength] characters are taken out last, between the
  /// placeholders, or one would be found in them.
  String scrub(String text, {required int keep}) {
    final long = _withoutLong(text, keep: keep);
    if (_short.isEmpty) return long;
    return long
        .split(kRedactedPlaceholder)
        .map((part) => withoutShortSecrets(part, _short))
        .join(kRedactedPlaceholder);
  }

  String _withoutLong(String text, {required int keep}) {
    if (_secrets.isEmpty) return text;
    final int reach = math.max(keep, 0) + math.min(_longest, _maxExtra);
    var end = math.min(text.length, reach);
    if (end > 0 &&
        end < text.length &&
        _isLead(text.codeUnitAt(end - 1)) &&
        _isTrail(text.codeUnitAt(end))) {
      end++;
    }
    final search = _searchFor(reach + 1);
    if (search == null) return kRedactedPlaceholder;
    final separators = _separatorsIn(text, end);
    // How many secrets cover each character, as differences: a secret from
    // i up to j adds one at i and takes one at j.
    final cover = Int32List(end + 1);
    // Where each secret that holds or splits a `://` ends.
    final addressesFrom = <int>[];
    var state = 0;
    for (var i = 0; i < end; i++) {
      state = search.next(state, text.codeUnitAt(i));
      // The longest secret that ends here covers every other that does.
      final whole = search.whole[state];
      if (whole > 0) {
        final from = i + 1 - whole;
        cover[from]++;
        cover[i + 1]--;
        // A `://` that starts up to two characters before the secret, or
        // inside it, is one the secret holds, or a part of; a `:\/\/` up
        // to four.
        if (separators != null &&
            (separators.plain[i + 1] >
                    separators.plain[math.max(from - 2, 0)] ||
                separators.escaped[i + 1] >
                    separators.escaped[math.max(from - 4, 0)])) {
          addressesFrom.add(i + 1);
        }
      }
    }
    // [state] spells the longest start of a secret that ends the part read.
    final start = search.depth[state];
    if (start >= minLength) {
      cover[end - start]++;
      cover[end]--;
    }
    final covered = Uint8List(end);
    var covering = 0;
    for (var i = 0; i < end; i++) {
      covering += cover[i];
      if (covering > 0) covered[i] = 1;
    }
    // The rest of each such address, up to the first character that ends
    // an address and that no secret covers: the redaction's address pattern
    // reads the placeholder that will stand for a secret as part of an
    // address. Each match that ends inside a rest walked ends in the same
    // rest, so each character is walked once.
    var walked = 0;
    for (final from in addressesFrom) {
      if (from < walked) continue;
      walked = from;
      while (walked < end &&
          (covered[walked] == 1 || !_endsAddress(text.codeUnitAt(walked)))) {
        covered[walked] = 1;
        walked++;
      }
    }
    final scrubbed = StringBuffer();
    var from = 0;
    var inside = false;
    for (var i = 0; i < end; i++) {
      if (covered[i] == 1) {
        if (!inside) {
          scrubbed
            ..write(text.substring(from, i))
            ..write(kRedactedPlaceholder);
          inside = true;
        }
      } else if (inside) {
        from = i;
        inside = false;
      }
    }
    if (!inside) scrubbed.write(text.substring(from, end));
    return scrubbed.toString();
  }

  /// The userinfo, the host with its port, and the host without it, of each
  /// address in [text]: as the redaction's address pattern reads an
  /// authority, up to a space, a quote, `<`, `>`, `/`, `\`, `?` or `#`, its
  /// userinfo up to the last `@`.
  static Iterable<String> _addressPartsOf(String text) sync* {
    for (
      var at = text.indexOf('://');
      at >= 0;
      at = text.indexOf('://', at + 3)
    ) {
      final rest = text.substring(at + 3, _hostEnd(text, at + 3));
      final authority = rest.substring(0, _firstOf(rest, _endsAddress));
      final split = authority.lastIndexOf('@');
      if (split > 0) yield authority.substring(0, split);
      final host = authority.substring(split + 1);
      yield host;
      final port = _port.firstMatch(host);
      if (port != null) yield host.substring(0, port.start);
    }
  }

  /// The userinfo of each address in [text] that has one, whatever its scheme,
  /// and the password in it by itself: what of an address is a secret even
  /// where its host is none. Each as the address writes it, and as it is meant
  /// where that is percent-encoded: so a script hands it on, in a header say.
  /// A name counts by itself where its password is too short to: some services
  /// take their key as the name. A text without an address may be one without
  /// its scheme, as a proxy often is; with a space in it, its first word is no
  /// name ("Contact: me@…").
  ///
  /// Where an address in a longer text ends can't be known: a password may hold
  /// a quote, which ends it there. So it is read three ways, up to any quote or
  /// space, past an apostrophe, and as far as an address can go. A wrong one
  /// gives a text that nothing else holds.
  static Iterable<String> signInsOf(String text) sync* {
    final addresses = _addressStart.allMatches(text).map((found) => found.end);
    final bare = addresses.isEmpty;
    for (final start in bare ? const [0] : addresses) {
      final rest = text.substring(start, _hostEnd(text, start));
      for (final end in {
        _firstOf(rest, _endsAddress),
        _firstOf(rest, (unit) => unit != 0x27 && _endsAddress(unit)),
        rest.length,
      }) {
        final signIn = rest.substring(
          0,
          math.max(rest.substring(0, end).lastIndexOf('@'), 0),
        );
        final colon = signIn.indexOf(':');
        if (signIn.isEmpty || (bare && colon < 0)) continue;
        final name = colon < 0 ? signIn : signIn.substring(0, colon);
        final password = colon < 0 ? '' : signIn.substring(colon + 1);
        for (final part in {
          if (password.isNotEmpty) ...[signIn, password],
          if (password.length < minLength && !(bare && signIn.contains(' ')))
            name,
        }) {
          yield part;
          yield _decoded(part);
        }
      }
    }
  }

  /// [part] of an address without its percent-encoding; as it is when that is
  /// none, or none that can be read.
  static String _decoded(String part) {
    try {
      return Uri.decodeComponent(part);
    } on Object {
      return part; // A `%` with no byte after it, or bytes that are no UTF-8.
    }
  }

  /// What stands before an address's authority, as JSON may write it too.
  static final _addressStart = RegExp(r':(?:\\?/){2}');

  /// Where the authority of an address that starts at [start] in [text] ends at
  /// the latest: at its path, its query or its fragment.
  static int _hostEnd(String text, int start) => _firstOf(
    text,
    (unit) => unit == 0x2F || unit == 0x5C || unit == 0x3F || unit == 0x23,
    start,
  );

  /// The place of the first unit of [text] from [start] on that [test] takes,
  /// its end for none.
  static int _firstOf(
    String text,
    bool Function(int unit) test, [
    int start = 0,
  ]) {
    var at = start;
    while (at < text.length && !test(text.codeUnitAt(at))) {
      at++;
    }
    return at;
  }

  /// A host's port, at its end.
  static final _port = RegExp(r':[0-9]*$');

  /// How many of [text]'s `://` ([_Separators.plain]) and `:\/\/`
  /// ([_Separators.escaped]) start before each place up to [end], each that
  /// fits before [end]; none when the part read holds neither. It reads no
  /// further than [end].
  static _Separators? _separatorsIn(String text, int end) {
    Int32List? plain;
    Int32List? escaped;
    for (var at = 0; at < end; at++) {
      if (text.codeUnitAt(at) != 0x3A) continue;
      final isPlain = at + 3 <= end && text.startsWith('//', at + 1);
      final isEscaped = at + 5 <= end && text.startsWith(r'\/\/', at + 1);
      if (!isPlain && !isEscaped) continue;
      plain ??= Int32List(end + 1);
      escaped ??= Int32List(end + 1);
      if (isPlain) plain[at + 1] = 1;
      if (isEscaped) escaped[at + 1] = 1;
    }
    if (plain == null || escaped == null) return null;
    for (var at = 1; at <= end; at++) {
      plain[at] += plain[at - 1];
      escaped[at] += escaped[at - 1];
    }
    return (plain: plain, escaped: escaped);
  }

  /// Whether [unit] ends an address's rest, as the redaction's address
  /// pattern reads one: a space as a JavaScript pattern's `\s` knows it, a
  /// quote, `<` or `>`.
  static bool _endsAddress(int unit) => switch (unit) {
    0x09 || 0x0A || 0x0B || 0x0C || 0x0D || 0x20 || 0x22 || 0x27 => true,
    0x3C || 0x3E || 0xA0 || 0x1680 || 0x2028 || 0x2029 || 0x202F => true,
    0x205F || 0x3000 || 0xFEFF => true,
    _ => unit >= 0x2000 && unit <= 0x200A,
  };

  /// The search, for a scrub that reads up to [reach] characters, or none
  /// when it would hold more than [_maxKept]. One that holds every secret
  /// whole serves every reach. Past that, a new one is built for twice the
  /// last one's reach, so that lines of growing length, each read whole by
  /// the console, cost few builds; or for [reach] alone, when twice would
  /// pass the bound that [reach] keeps under.
  _Search? _searchFor(int reach) {
    final built = _built;
    if (built case (final builtFor, final search)
        when builtFor == reach ||
            (search != null && (search.complete || search.reach >= reach))) {
      return search;
    }
    final grown = math.max(reach, 2 * (built?.$2?.reach ?? 0));
    final search =
        (grown > reach ? _Search.build(_secrets, grown, _maxKept) : null) ??
        _Search.build(_secrets, reach, _maxKept);
    _built = (reach, search);
    return search;
  }

  static bool _isLead(int unit) => (unit & 0xFC00) == 0xD800;

  static bool _isTrail(int unit) => (unit & 0xFC00) == 0xDC00;
}

/// Where a text's `://` and `:\/\/` start, as counts before each place.
typedef _Separators = ({Int32List plain, Int32List escaped});

/// An Aho-Corasick automaton over every secret's first [reach] characters:
/// one state per start of a secret, numbered breadth first, so that each
/// state's children are consecutive and in the order of their code units.
/// A secret longer than [reach] cannot be whole in a part read no longer,
/// so only its start is kept, which is all a scrub can meet of it.
///
/// It takes 18 bytes a state, a code unit and four `Int32List` entries, and
/// at most one state per character it holds of the secrets: secrets that
/// share a start share its states.
final class _Search {
  /// The search over [secrets]' first [reach] characters each, or none when
  /// that is more than [maxKept] characters.
  static _Search? build(List<String> secrets, int reach, int maxKept) {
    // Each secret as kept, and whether it is whole in it: sorted, so the
    // secrets that share a start sit together, a shorter one first.
    final kept = <String, bool>{};
    var complete = true;
    for (final secret in secrets) {
      final cut = secret.length > reach;
      if (cut) complete = false;
      final key = cut ? secret.substring(0, reach) : secret;
      kept[key] = (kept[key] ?? false) || !cut;
    }
    var capacity = 1;
    for (final pattern in kept.keys) {
      capacity += pattern.length;
    }
    if (capacity - 1 > maxKept) return null;
    final patterns = kept.keys.toList()..sort();
    final unit = Uint16List(capacity);
    final depth = Int32List(capacity);
    final first = Int32List(capacity + 1);
    final whole = Int32List(capacity);
    // The patterns each state starts, as a range of [patterns].
    final lo = Int32List(capacity);
    final hi = Int32List(capacity)..[0] = patterns.length;
    var count = 1;
    for (var state = 0; state < count; state++) {
      final at = depth[state];
      var i = lo[state];
      final end = hi[state];
      // The one pattern that ends here sorts first among those it starts.
      if (i < end && patterns[i].length == at) {
        if (kept[patterns[i]]!) whole[state] = at;
        i++;
      }
      first[state] = count;
      while (i < end) {
        final next = patterns[i].codeUnitAt(at);
        var j = i + 1;
        while (j < end && patterns[j].codeUnitAt(at) == next) {
          j++;
        }
        unit[count] = next;
        depth[count] = at + 1;
        lo[count] = i;
        hi[count] = j;
        count++;
        i = j;
      }
    }
    first[count] = count;
    // Copies, when secrets shared starts, so the room left over goes.
    final search = count == capacity
        ? _Search._(
            reach,
            complete,
            unit,
            depth,
            first,
            whole,
            Int32List(count),
          )
        : _Search._(
            reach,
            complete,
            unit.sublist(0, count),
            depth.sublist(0, count),
            first.sublist(0, count + 1),
            whole.sublist(0, count),
            Int32List(count),
          );
    search._link();
    return search;
  }

  _Search._(
    this.reach,
    this.complete,
    this._unit,
    this.depth,
    this._first,
    this.whole,
    this._fail,
  );

  /// The most characters a scrub with this search may read, unless it is
  /// [complete].
  final int reach;

  /// Whether it holds every secret whole, so that a scrub reading any number
  /// of characters may use it.
  final bool complete;

  /// The code unit on the edge into each state.
  final Uint16List _unit;

  /// Each state's length: the start of a secret it spells.
  final Int32List depth;

  /// Each state's first child; its children run to the next state's first.
  final Int32List _first;

  /// The longest secret each state ends with, 0 for none.
  final Int32List whole;

  /// Each state's fallback: the longest proper end of what it spells that
  /// is itself a state.
  final Int32List _fail;

  /// The state after [state] reads [codeUnit].
  int next(int state, int codeUnit) {
    var at = state;
    while (true) {
      final child = _child(at, codeUnit);
      if (child >= 0) return child;
      if (at == 0) return 0;
      at = _fail[at];
    }
  }

  /// [state]'s child on [codeUnit], or -1.
  int _child(int state, int codeUnit) {
    var low = _first[state];
    var high = _first[state + 1] - 1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      final unit = _unit[middle];
      if (unit < codeUnit) {
        low = middle + 1;
      } else if (unit > codeUnit) {
        high = middle - 1;
      } else {
        return middle;
      }
    }
    return -1;
  }

  /// Sets each state's fallback, breadth first, and the longest secret it
  /// ends with: its own, or its fallback's.
  void _link() {
    for (var state = 0; state < depth.length; state++) {
      for (var child = _first[state]; child < _first[state + 1]; child++) {
        var fallback = 0;
        if (state != 0) {
          final unit = _unit[child];
          var at = _fail[state];
          while (true) {
            final next = _child(at, unit);
            if (next >= 0) {
              fallback = next;
              break;
            }
            if (at == 0) break;
            at = _fail[at];
          }
        }
        _fail[child] = fallback;
        if (whole[child] == 0) whole[child] = whole[fallback];
      }
    }
  }
}
