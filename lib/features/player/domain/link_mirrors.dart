/// Which of a provider's fresh links is which of the ones the player has.
library;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:sky_core/sky_core.dart';

import 'stream_resolver.dart' show isTorrentSource, isUncheckableSource;

/// What stays the same about a link that is asked for again, all of it
/// together: who found it, the provider's name, its height, its binge group,
/// and its text without what changes from one ask to the next. None of these
/// names a file by itself: one group holds several.
///
/// Never logged: an add-on's id can hold a person's key.
String mirrorKeyOf(StreamResult stream) {
  final finder = stream.finder;
  return [
    finder?.key ?? '',
    finder == null ? stream.providerName : _lastingText(stream.providerName),
    // The text of what an add-on or a scraper found says its height. The number
    // beside it can come from a test of the link, which the fresh one hasn't
    // had.
    if (finder == null) '${stream.quality}',
    stream.bingeGroup ?? '',
    finder == null ? stream.source : _lastingText(stream.source),
  ].join('\n');
}

/// The parts of an add-on link's text and name that are of the moment: whether
/// somebody has the torrent ready (`RD+`, `RD download`), and how many share
/// it.
final RegExp _ofTheMoment = RegExp(
  r'^(?:Cached|Torrent|\d+ seeds|(?:RD|PM|AD|DL|OC|TB|ED)(?:\+| download)?)$',
  caseSensitive: false,
);

String _lastingText(String text) => [
  for (final part in text.split(' · '))
    if (!_ofTheMoment.hasMatch(part)) part,
].join(' · ');

/// How surely the link at [fresh] is the one that was at [old], of the links
/// with one key: the same address but for the query, all the more the more of
/// the query is the same; then the same server and file name; then the same
/// server.
int _likeness(String old, String fresh) {
  final (path, asked) = _pathAndQuery(old);
  final (freshPath, freshAsked) = _pathAndQuery(fresh);
  if (path == freshPath) return 3 + asked.intersection(freshAsked).length;
  final parts = path.split('/');
  final freshParts = freshPath.split('/');
  // `https:`, nothing, the server, and what is on it.
  if (parts.length < 4 || freshParts.length < 4) return 0;
  if (parts[2] != freshParts[2]) return 0;
  return parts.last == freshParts.last ? 2 : 1;
}

(String, Set<String>) _pathAndQuery(String url) {
  final address = url.split('#').first;
  final query = address.indexOf('?');
  if (query < 0) return (address, const {});
  return (
    address.substring(0, query),
    address.substring(query + 1).split('&').toSet(),
  );
}

/// Which of [fresh] each of [rows] is now, all of one key. The surest pair
/// comes first, and of pairs that are as sure the one that stands first on both
/// sides: the provider's order is the last to go by, as the player puts the
/// link that was picked in front. No link is given twice.
Map<int, StreamResult> _pairUp(
  Map<int, StreamResult> rows,
  List<StreamResult> fresh,
) {
  final pairs =
      [
        for (final MapEntry(key: row, value: link) in rows.entries)
          for (final (place, mirror) in fresh.indexed)
            (row: row, place: place, likeness: _likeness(link.url, mirror.url)),
      ]..sort((a, b) {
        if (a.likeness != b.likeness) return b.likeness - a.likeness;
        return a.row != b.row ? a.row - b.row : a.place - b.place;
      });
  final paired = <int, StreamResult>{};
  final taken = <int>{};
  for (final (:row, :place, likeness: _) in pairs) {
    if (paired.containsKey(row) || !taken.add(place)) continue;
    paired[row] = fresh[place];
  }
  return paired;
}

/// The rows of [links] that [fresh] has anew, each with its new link. [fresh]
/// is what came of asking for the link in row [playing].
///
/// What debrid made only debrid makes again, one link at a time. So it answers
/// for no other row, and nobody else answers for its own. A torrent and a file
/// don't run out, and stay.
Map<int, StreamResult> renewedLinks(
  List<StreamResult> links,
  List<StreamResult> fresh, {
  required int playing,
}) {
  final byDebrid = links[playing].madeFrom != null;
  final rows = <String, Map<int, StreamResult>>{};
  for (final (row, link) in links.indexed) {
    if (isUncheckableSource(link)) continue;
    if (byDebrid ? row != playing : link.madeFrom != null) continue;
    (rows[mirrorKeyOf(link)] ??= {})[row] = link;
  }
  final came = <String, List<StreamResult>>{};
  for (final link in fresh) {
    if (!isTorrentSource(link)) (came[mirrorKeyOf(link)] ??= []).add(link);
  }
  return {
    for (final MapEntry(:key, value: alike) in rows.entries)
      for (final MapEntry(key: row, value: link) in _pairUp(
        alike,
        came[key] ?? const [],
      ).entries)
        if (!_isTheSame(link, links[row]))
          // With the height that is known of it, which may have taken a test.
          row: link.copyWith(quality: links[row].quality),
  };
}

/// The one of [fresh] that [link] is, now that all of a film's links were asked
/// for again: the only one of its kind, or of several the one with its address
/// but for the query, or with its server and file name. Null where that leaves
/// none or more than one.
StreamResult? sameLinkIn(List<StreamResult> fresh, StreamResult link) {
  final key = mirrorKeyOf(link);
  final alike = [
    for (final other in fresh)
      if (mirrorKeyOf(other) == key) other,
  ];
  if (alike.length == 1) return alike.single;
  final close = alike.where((other) => _likeness(link.url, other.url) >= 2);
  return close.length == 1 ? close.single : null;
}

/// Whether a server would be asked the very same again, through the very same
/// interceptor: an extension's own is gone once the extension is unloaded, and
/// then only the fresh link names one that is there.
bool _isTheSame(StreamResult a, StreamResult b) =>
    a.url == b.url &&
    a.interceptorHandle == b.interceptorHandle &&
    mapEquals(a.headers ?? const {}, b.headers ?? const {});
