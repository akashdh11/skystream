/// The rule that keeps the names of real third-party extensions, and of the
/// sites they read, out of code, comments, tests and pictures (owner rule,
/// DMCA risk). Tests and comments use a made-up name of the same shape.
///
/// A list of the names here would be what the rule forbids, so
/// [forbiddenNames] holds each one's fingerprint ([fingerprintOf]).
library;

import 'layering_rules.dart' show Violation;

/// The names' fingerprints. To add one, print `fingerprintOf` of it, in lower
/// case and without hyphens, and write nothing else about it here.
const forbiddenNames = <int>{
  0x10a52d893b22f724,
  0x24c99e0162f08913,
  0x252eaedc9da2948b,
  0x2ac79e89a1823b53,
  0x2d8d70bfd4aa5aea,
  0x3442401052a9dd1f,
  0x3840cafa55b43f7e,
  0x3dda38f9e9e66098,
  0x407591ffcc93cfbf,
  0x434c73a8de2c55e5,
  0x4654b37f30bc8504,
  0x47c915cedebeea23,
  0x48d1918cb971e31a,
  0x49b8931b1cb49acd,
  0x4c5739fe4b8dd3d8,
  0x50428ed6f8a3763c,
  0x50c4952e882600c3,
  0x51616dca9ed7bf5f,
  0x5d39abf7a6e2b29b,
  0x5e02a92b56410dab,
  0x630c6e52483e8db8,
  0x6613a055fded6b74,
  0x6aa7f1440224ef15,
  0x721acc0bdf909028,
  0x740a350ea8e1e471,
  0x745dd6669e0191b1,
  0x7865671deac7c6b7,
  0x851991f613065362,
  0x8987b13865d7727b,
  0x9d3a76d6a5de4579,
  0xa5700bdaff7e89a1,
  0xa619348f04dceb00,
  0xa70a9a65bf1f512b,
  0xaaab585ac8ee48b4,
  0xab2dbdf959831c3d,
  0xb356714f1f26d32d,
  0xbaf69a21182eb2a6,
  0xc1b7d35e1fa60911,
  0xc44db3d8648ee7a9,
  0xc506c4dee48e95f1,
  0xc68c12788b958c7d,
  0xd244ac10d4c051c9,
  0xd921697d70baa8d0,
  0xd9d72c35cb6162fb,
  0xe792e244d8c6658e,
  0xe9006d762dba7bad,
  0xf1484922ae811fa7,
  0xf294af19169caf9c,
  0xf51909e2d56e923c,
  0xf6dc4af75bb795ea,
  0xf92673abfa3f0fa5,
};

/// The length of the longest name.
const _longest = 12;

/// Files that may hold a name:
/// - the hand-run HLS suite, whose three repositories the link rule lists too;
/// - what other projects wrote: the vendored Go sources, the public suffix
///   list.
const _exempt = [
  'integration_test/player/hls_quality_test.dart',
  'packages/flutter_torrent_server/',
  'assets/clearance/public_suffix_list.dat',
];

/// FNV-1a over [name]'s UTF-16 code units, 64 bits.
int fingerprintOf(String name) {
  var hash = _basis;
  for (final unit in name.codeUnits) {
    hash = (hash ^ unit) * _prime;
  }
  return hash;
}

const _basis = 0xcbf29ce484222325;
const _prime = 0x100000001b3;

/// A violation for each name in [text], the file at [path].
///
/// A name is found in any case, with or without hyphens and underscores
/// (`SomeName`, `some-name`, `_someNameHost`), as whole words of an identifier:
/// not in the middle of a longer word. The violation says where, never what.
List<Violation> extensionNameViolations(
  String path,
  String text, {
  Set<int> names = forbiddenNames,
  int longest = _longest,
}) {
  if (_exempt.any(path.startsWith)) return const [];
  final violations = <Violation>[];
  var line = 1;
  // The last [longest] letters, digits and spaces read, folded to lower case,
  // and whether a word can start at each.
  final units = List.filled(longest, 0);
  final starts = List.filled(longest, false);
  var read = 0;
  var previous = 0;

  // A word may end after [unit] when [next] is no letter or digit, or starts a
  // new part of the identifier.
  bool parts(int unit, int next) =>
      !_isWord(next) ||
      !_isWord(unit) ||
      _isUpper(next) && !_isUpper(unit) ||
      _isDigit(next) != _isDigit(unit);

  for (var at = 0; at < text.length; at++) {
    final unit = text.codeUnitAt(at);
    if (unit == 0x0A) {
      line++;
      read = 0;
      previous = 0;
      continue;
    }
    final joins = unit == 0x2D || unit == 0x5F; // - _
    if (!joins) {
      final slot = read % longest;
      units[slot] = _isUpper(unit) ? unit + 0x20 : unit;
      starts[slot] = parts(previous, unit);
      read++;
      final next = at + 1 < text.length ? text.codeUnitAt(at + 1) : 0;
      if (_isWord(unit) && parts(unit, next)) {
        final most = read < longest ? read : longest;
        for (var length = 2; length <= most; length++) {
          final from = read - length;
          if (!starts[from % longest]) continue;
          var hash = _basis;
          for (var i = from; i < read; i++) {
            hash = (hash ^ units[i % longest]) * _prime;
          }
          if (names.contains(hash)) {
            violations.add(
              Violation(
                rule: 'extension-name',
                path: path,
                line: line,
                detail:
                    'The name of a real extension or its site, $length letters '
                    'long, ends at column ${_column(text, at)}. Use a made-up '
                    'one.',
              ),
            );
          }
        }
      }
    }
    previous = unit;
  }
  return violations;
}

int _column(String text, int at) => at - text.lastIndexOf('\n', at);

bool _isUpper(int unit) => unit >= 0x41 && unit <= 0x5A;
bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;
bool _isWord(int unit) =>
    _isUpper(unit) || _isDigit(unit) || unit >= 0x61 && unit <= 0x7A;
