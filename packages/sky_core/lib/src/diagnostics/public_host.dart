import 'redaction.dart' show kRedactedPlaceholder;

/// [host] as a text may name it: to be shown, logged and stored.
///
/// A host is public, but for one case: some services give each person an
/// address of their own, with their key in one of the host's labels
/// (`<key>.addon.test`), as a Stremio add-on's can. So a piece of a label that
/// looks like a key goes, and `…` stands in its place: `….addon.test`,
/// `films-….addon.test`. Pieces side by side that go are one `…`, and
/// everything else stays, so the text never names another host than it means.
///
/// **What always stays:** an IP address, a label in punycode (`xn--…`), and the
/// name somebody registered, without which nothing is named: the last two
/// labels, or three where the last two are a country's own (`co.uk`,
/// [_countrySeconds]) or a hosting service's ([_hosting]). A service that is
/// missing there costs a `…`, never a false name. Under a hosting service a
/// key-like piece still goes when words are left beside it
/// (`films-….vercel.app`), for those tell the site; alone, it is the name.
///
/// **What nobody registered** may be a key somebody typed where an address
/// belongs, so there a key-like piece goes wherever it stands: in a host of one
/// label (`localhost`, a computer at home), and in one whose last label can't be
/// a top-level name ([_topLevel]). A text that is no host at all, words or a
/// name with something behind a colon, is `…` whole.
///
/// **What looks like a key:** a piece, between a label's hyphens and
/// underscores, that is
/// - of letters alone, and longer than [_longestWord];
/// - of digits alone, and longer than [_longestNumber];
/// - of both, but for a word with one number of at most [_longestNumber]
///   digits before or after it (`v3`, `node12`), or a piece of at most five
///   characters (`b2b4u`);
/// - of both, whatever its length, in a label with [_group] or more such
///   pieces: a key written in groups;
/// - in such a group by its shape: [_group] or more pieces side by side, all
///   of one length from [_shortestGroup] to [_longestGroup], with letters and
///   digits mixed in one of them (`ab12-cdef-ghij`);
/// - or one with a digit, in a label with more than [_mostDigits] of them.
///
/// It errs on the side of the key: a hash a host puts beside an add-on's name
/// goes too. It can't know a key made of words, or a short one of letters
/// alone, and leaves it. Its own answer it gives back as it is.
String publicHostOf(String host) {
  if (host.contains(':')) return isIPv6Host(host) ? host : _mark;
  // The root's full stop, or what closes the sentence a host stands in.
  var end = host.length;
  while (end > 0 && _closing.contains(host[end - 1])) {
    end--;
  }
  final name = host.substring(0, end);
  return _noHost.hasMatch(name.replaceAll(kRedactedPlaceholder, ''))
      ? _mark
      : '${_publicName(name)}${host.substring(end)}';
}

const String _closing = ".,;!?)]}'";

/// Whether [host] is an IPv6 address, without its brackets, maybe with the
/// network it is on (`fe80::1%25en0`).
bool isIPv6Host(String host) {
  if (host.length > 64) return false;
  final zone = host.indexOf('%');
  if (zone >= 0 && !_zone.hasMatch(host.substring(zone))) return false;
  try {
    Uri.parseIPv6Address(zone < 0 ? host : host.substring(0, zone));
    return true;
  } on FormatException {
    return false;
  }
}

final RegExp _zone = RegExp(r'^%(?:25)?[a-z]{1,8}[0-9]{0,3}$');

/// A sign that no host's name has: a space, a bracket, a comma, as it is or
/// escaped (`two%20words`). Letters of other scripts, escaped too, are none.
final RegExp _noHost = RegExp(
  r'[\x00-\x24\x26-\x2C/;=?@<>\[\\\]^`{|}\x7F]|%(?![89A-Fa-f][0-9A-Fa-f])',
);

String _publicName(String host) {
  final labels = host.split('.');
  final (:own, :hosted) = _registered(host.toLowerCase(), labels.length);
  return [
    for (final (i, label) in labels.indexed)
      switch (labels.length - i) {
        final left when left > own => _cut(label) ?? _mark,
        final left when left == own && hosted => _cut(label) ?? label,
        _ => label,
      },
  ].join('.');
}

const String _mark = '…';

/// How many labels at the end of [host], of [count], are the name somebody
/// registered, and whether the first of them was chosen at a hosting service.
({int own, bool hosted}) _registered(String host, int count) {
  for (final service in _hosting) {
    if (host.endsWith('.$service')) {
      return (own: service.split('.').length + 1, hosted: true);
    }
  }
  if (count == 1 || !_topLevel.hasMatch(host)) return (own: 0, hosted: false);
  return (own: _country.hasMatch(host) ? 3 : 2, hosted: false);
}

/// Hosting services that give each site a name of its own under theirs.
const Set<String> _hosting = {
  'vercel.app',
  'github.io',
  'gitlab.io',
  'netlify.app',
  'pages.dev',
  'workers.dev',
  'web.app',
  'firebaseapp.com',
  'herokuapp.com',
  'onrender.com',
  'fly.dev',
  'hf.space',
  'deno.dev',
  'up.railway.app',
};

/// The second labels a country commonly registers names under.
const String _countrySeconds = 'co|com|net|org|gov|edu|ac|or|ne|go';

final RegExp _country = RegExp('\\.(?:$_countrySeconds)\\.[a-z]{2}\$');

/// A last label that can be a top-level name: letters alone, of any script, or
/// punycode.
final RegExp _topLevel = RegExp(
  r'\.(?:[a-z]{2,20}|xn--[a-z0-9-]{1,59}|(?:%[0-9a-f]{2}|[^\x00-\x7F])+)$',
);

/// The longest run of letters that still reads as words written together.
const int _longestWord = 20;

/// The longest number a name carries: a year.
const int _longestNumber = 4;

/// The most digits a label holds, all its numbers together: an address
/// written into one (`ip-10-0-0-12`).
const int _mostDigits = 8;

/// So many pieces of letters and digits in one label are a key in groups, and
/// so are as many side by side of one length, from [_shortestGroup] to
/// [_longestGroup]: some have no digit by chance.
const int _group = 3;
const int _shortestGroup = 4;
const int _longestGroup = 6;

final RegExp _joins = RegExp('[-_]');
final RegExp _digit = RegExp('[0-9]');
final RegExp _numbered = RegExp(r'^(?:[0-9]{1,4}[^0-9]+|[^0-9]+[0-9]{1,4})$');

/// [label] with [_mark] for what looks like a key in it; null when nothing
/// else is left of it.
String? _cut(String label) {
  if (label.toLowerCase().startsWith('xn--')) return label;
  final pieces = label.split(_joins);
  final joins = [for (final join in _joins.allMatches(label)) join[0]!];
  final digits = _digit.allMatches(label).length > _mostDigits;
  final grouped = pieces.where(_isMixed).length >= _group;
  final even = _evenGroups(pieces);
  final left = StringBuffer();
  var words = false;
  var cut = false;
  for (final (i, piece) in pieces.indexed) {
    final goes =
        _isKeyPiece(piece) ||
        grouped && _isMixed(piece) ||
        even.contains(i) ||
        digits && piece.contains(_digit);
    if (goes && cut) continue;
    if (i > 0) left.write(joins[i - 1]);
    left.write(goes ? _mark : piece);
    words = words || !goes && piece.isNotEmpty;
    cut = goes;
  }
  return words || !cut ? '$left' : null;
}

/// Where in [pieces] a key stands that was written in groups of one length.
Set<int> _evenGroups(List<String> pieces) {
  final found = <int>{};
  var start = 0;
  for (var i = 1; i <= pieces.length; i++) {
    final length = pieces[start].length;
    if (i < pieces.length && pieces[i].length == length) continue;
    if (i - start >= _group &&
        length >= _shortestGroup &&
        length <= _longestGroup &&
        pieces.sublist(start, i).any(_isMixed)) {
      found.addAll([for (var at = start; at < i; at++) at]);
    }
    start = i;
  }
  return found;
}

bool _isMixed(String piece) =>
    piece.contains(_digit) && _digit.allMatches(piece).length < piece.length;

bool _isKeyPiece(String piece) {
  final digits = _digit.allMatches(piece).length;
  if (digits == 0) return piece.length > _longestWord;
  if (digits == piece.length) return digits > _longestNumber;
  if (piece.length <= 5) return false;
  return piece.length > _longestWord || !_numbered.hasMatch(piece);
}
