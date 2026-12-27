import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:sky_core/sky_core.dart' show addressKeyOf;

import '../stores/extension_records.dart';
import 'extension_ids.dart';

// A repository that a person removed is remembered, so that no collection and
// no extension brings it back, but its address isn't: an address can hold a key,
// and which repositories somebody had is nobody's business once they are gone
// (plan 6C, 6C-R20). What stays is a hash of it.
//
// **This file is the only one that makes the hash, and the only one that asks
// whether an address is a removed one's** (test/architecture holds both). A hash
// can't be undone, but it can be tried: whoever has a list of known addresses can
// still find out which of them was removed.
//
// What stands in the `url` column of a removed row is
// `removed:<hash>/<slug>`, or `removed:<hash>/<slug>/<hash>`:
// - the first hash, 64 hex digits of SHA-256, is of the address as
//   `addressKeyOf` spells it, so that every spelling counts as the same;
// - the slug is `ExtensionIds.nuvioSlug`'s, of the address as it was spelled: the
//   ids of a Nuvio repository's scrapers begin with it, and their rows outlive
//   the removal. It also keeps two spellings of one address apart, which can both
//   have had a row, in the table's key;
// - the second hash is of the address that a short code led to, for a repository
//   that was added by its code: a collection may list it by either.
//
// The settings and the rows of a SkyStream extension from there have the first
// part alone, `removed:<hash>` ([removedKeyOf]), in the address's place.

const String _mark = 'removed:';

/// Whether [stored], what stands where an address does, stands for one that was
/// removed, and is none.
bool isRemovedAddress(String stored) => stored.startsWith(_mark);

/// What stands for [address] in what is kept of its extensions once its
/// repository was removed: the same for every spelling. What stands for one
/// already gives its own.
String removedKeyOf(String address) {
  if (!isRemovedAddress(address)) {
    return '$_mark${sha256.convert(utf8.encode(addressKeyOf(address)))}';
  }
  final end = address.indexOf('/');
  return end < 0 ? address : address.substring(0, end);
}

/// What stands for [address] in its repository's row once that was removed.
/// [leadsTo] is the [removedKeyOf] of the address a short code leads to, where
/// [address] is one's. What stands for one already stays as it is.
String removedAddressOf(String address, {String? leadsTo}) {
  if (isRemovedAddress(address)) return address;
  final also = leadsTo == null
      ? ''
      : '/${removedKeyOf(leadsTo).substring(_mark.length)}';
  return '${removedKeyOf(address)}/${ExtensionIds.nuvioSlug(address)}$also';
}

/// The slug of the Nuvio repository whose row has [stored]
/// (`ExtensionIds.nuvioSlug`), be it removed or not.
String nuvioSlugOfStored(String stored) => isRemovedAddress(stored)
    ? stored.split('/')[1]
    : ExtensionIds.nuvioSlug(stored);

/// The one of [rows], those of one system, that is at [url]: the one that has
/// this address, or else the one that was removed there, however it was spelled,
/// and whether or not its row still has the address, as one that an older build
/// left; or else, where [url] leads elsewhere, the one that was removed at
/// [leadsTo], that address or its [removedKeyOf]. Null for none. Of several that
/// were removed there, each spelled its own way, it is the one spelled as [url].
///
/// An active one that is spelled another way isn't it: that is another
/// repository, as it always was.
ExtensionRepository? repositoryAt(
  Iterable<ExtensionRepository> rows,
  String url, {
  String? leadsTo,
}) {
  for (final row in rows) {
    if (row.url == url) return row;
  }
  final own = removedAddressOf(url);
  for (final address in [url, ?leadsTo]) {
    final key = removedKeyOf(address);
    ExtensionRepository? there;
    for (final row in rows) {
      if (row.state != ExtensionRepository.removedState ||
          !removedKeysOf(row.url).contains(key)) {
        continue;
      }
      if (row.url == own || row.url.startsWith('$own/')) return row;
      there ??= row;
    }
    if (there != null) return there;
  }
  return null;
}

/// The keys that stand for what [stored], a removed row's, was at.
Iterable<String> removedKeysOf(String stored) => [
  removedKeyOf(stored),
  if (isRemovedAddress(stored))
    for (final also in stored.split('/').skip(2)) '$_mark$also',
];

/// The repositories of a system that one list has, for whoever asks which of
/// another's it has too: by the address, or, where one of the two rows is a
/// removed one's, by what stands for that, however it was spelled.
final class KnownRepositories {
  KnownRepositories(Iterable<({String url, String state})> rows)
    : _urls = {for (final row in rows) row.url},
      _removed = _keysIn(rows, areRemoved: true),
      _others = _keysIn(rows, areRemoved: false);

  final Set<String> _urls;
  final Set<String> _removed;
  final Set<String> _others;

  static Set<String> _keysIn(
    Iterable<({String url, String state})> rows, {
    required bool areRemoved,
  }) => {
    for (final (:url, :state) in rows)
      if (areRemoved == (state == ExtensionRepository.removedState))
        ...removedKeysOf(url),
  };

  /// Whether the list has the repository of the row with [url], in [state].
  bool has(String url, String state) =>
      _urls.contains(url) ||
      removedKeysOf(url).any(
        (key) =>
            _removed.contains(key) ||
            state == ExtensionRepository.removedState && _others.contains(key),
      );
}

/// The removed ones among the repositories of a system, for whoever asks of many
/// addresses.
final class RemovedRepositories {
  RemovedRepositories(Iterable<ExtensionRepository> rows)
    : _keys = {
        for (final row in rows)
          if (row.state == ExtensionRepository.removedState)
            ...removedKeysOf(row.url),
      };

  final Set<String> _keys;

  /// Whether the repository at [address] is one of them ([repositoryAt]).
  bool holds(String address) =>
      _keys.isNotEmpty && _keys.contains(removedKeyOf(address));
}
