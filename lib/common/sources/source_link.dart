/// What is behind a row of the sources panel (phase 4, 4A-1a): the link, and
/// the one order Stremio's and Nuvio's links stand in (R3).
///
/// Plain Dart, as `source_row.dart` is.
library;

import 'package:collection/collection.dart' show IterableExtension;
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, StreamResult, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show
        HeightOrder,
        LinkFacts,
        NuvioStream,
        StremioStream,
        StremioStreamKind,
        StremioStreamLabels,
        namesAnotherFilm,
        sourceScore,
        stremioStreamResults;
import 'package:skystream/common/sources/source_row.dart';

/// One link of a sources list: a Stremio stream or a Nuvio one, who found it,
/// the number it got when it arrived, its facts and its points.
///
/// Its texts were read once, when its stream was made. Making it, ranking it,
/// showing it and a test's answer read only what was kept then (4A-R3).
///
/// A link is known by who found it ([finder]) and by its [address] (4A-R5).
/// Equal only to itself, as its stream is.
@immutable
final class SourceLink {
  SourceLink._({
    required this.id,
    required this.finder,
    required this.finderName,
    required this.address,
    required this.title,
    required this.detail,
    this.language,
    required this.facts,
    this.stremio,
    this.nuvio,
  }) : score = sourceScore(facts);

  /// The link numbered [id] of [stream].
  factory SourceLink.stremio(int id, StremioStream stream) {
    final said = stream.subtitleLine;
    return SourceLink._(
      id: id,
      finder: stream.addon,
      finderName: _shown(stream.addonName),
      address: switch (stream.kind) {
        StremioStreamKind.torrent => '${stream.infoHash}/${stream.fileIdx}',
        StremioStreamKind.direct => stream.url!,
        _ => stream.launchUrl ?? '',
      },
      title: _shown(stream.headline),
      // A stream that says nothing of itself has its quality for a second
      // line, which a badge says already. No badge says "CAM".
      detail: said == stream.qualityLabel && !stream.isCam
          ? null
          : _shown(said),
      facts: stream.facts,
      stremio: stream,
    );
  }

  /// The link numbered [id] of [stream], stamped with the scraper that found
  /// it, as the runtime gives it. What it says was read when it was parsed.
  factory SourceLink.nuvio(int id, NuvioStream stream) {
    final finderName = _shown(stream.scraperName);
    // Its scraper's name is on the row already.
    final own = _shown(stream.ownText);
    final said = own.toLowerCase() == finderName.toLowerCase() ? '' : own;
    final detail = [
      stream.qualityWords,
      if (finderName.isNotEmpty) said,
    ].where((part) => part.isNotEmpty).join(' · ');
    return SourceLink._(
      id: id,
      finder: stream.scraper!,
      finderName: finderName,
      address: _addressOf(stream.url),
      title: [
        finderName,
        said,
        // The system's name, the same in every language.
        'Nuvio',
      ].firstWhere((name) => name.isNotEmpty),
      detail: detail.isEmpty ? null : detail,
      language: stream.language,
      facts: stream.facts,
      nuvio: stream,
    );
  }

  /// [text] of an extension as it may stand on the screen: an address in it is
  /// cut to its host ([redactAddresses]), since it can hold a person's key and
  /// others look at a TV too.
  static String _shown(String text) =>
      text.contains('://') ? redactAddresses(text) : text;

  /// The number it got when it arrived in its list: never reused, and never
  /// its place.
  final int id;

  /// The add-on or the scraper that found it.
  final ExtensionId finder;

  /// Its finder's name; empty for a scraper that has none.
  final String finderName;

  /// What it plays or opens: an address, or a torrent's hash and file, which
  /// stay when its name and its trackers change. Never shown and never logged:
  /// it can hold a person's key.
  final String address;

  /// The row's title: who found it, with the provider inside the add-on when
  /// it names one. A link of a scraper without a name is titled by what it says
  /// of itself, else by its system.
  final String title;

  /// What its finder wrote about it, on one line, or null when that is
  /// nothing the row doesn't show already. A Nuvio link's starts with its
  /// scraper's words for its quality where no badge says them: "CAM", "WEB-DL".
  final String? detail;

  /// Its language, as its scraper names it.
  final String? language;

  /// What it says of itself, and what a test of it found ([tested]).
  final LinkFacts facts;

  /// Its points ([sourceScore]) where the highest picture is the best.
  final int score;

  /// Its points where [heights] says which picture is the best.
  int scoreBy(HeightOrder? heights) =>
      heights == null ? score : sourceScore(facts, heights: heights);

  /// The stream, for a Stremio link; else null.
  final StremioStream? stremio;

  /// The stream, for a Nuvio link; else null.
  final NuvioStream? nuvio;

  /// Whether [other] is this link, under whatever number (4A-R5).
  bool isSameAs(SourceLink other) =>
      other.finder == finder && other.address == address;

  /// The system it is from.
  ExtensionSystem get system => finder.system;

  /// The provider inside its add-on, when that names one.
  String? get provider => switch (stremio?.providerName) {
    null => null,
    final name => _shown(name),
  };

  /// Whether it is a torrent.
  bool get isTorrent =>
      (stremio?.isTorrent ?? false) || (nuvio?.isTorrent ?? false);

  /// Whether it opens another app instead of playing here.
  bool get opensApp => stremio?.isExternal ?? false;

  /// This link after a test of it: the [height] and the size ([bytes]) the
  /// test found replace what the text said (4A-R4), and its points follow. It
  /// is the same link, with the same number.
  ///
  /// 0 or less is nothing found: a server that doesn't know a size may say so.
  SourceLink tested({int? height, int? bytes}) => _with(
    facts: LinkFacts(
      isDirect: facts.isDirect,
      height: _found(height) ?? facts.height,
      bytes: _found(bytes) ?? facts.bytes,
      seeders: facts.seeders,
      isCached: facts.isCached,
      isCam: facts.isCam,
      isHdr: facts.isHdr,
    ),
  );

  /// This link under the number [id], which its finder's last answer gave the
  /// same link (4A-R5). Its text is not read again.
  SourceLink numbered(int id) => _with(id: id);

  SourceLink _with({int? id, LinkFacts? facts}) => SourceLink._(
    id: id ?? this.id,
    finder: finder,
    finderName: finderName,
    address: address,
    title: title,
    detail: detail,
    language: language,
    facts: facts ?? this.facts,
    stremio: stremio,
    nuvio: nuvio,
  );

  /// This link as the player takes it, the one place where a list's link
  /// becomes the player's. Its height is the one its row shows, a test's
  /// ([tested]) or else what its text says, so that `closestFirst` chooses the
  /// next episode's links by what the person saw; null when nobody knows it.
  ///
  /// Null for a link the player can't play ([opensApp]). [languageName] names
  /// a subtitle's language, as [stremioStreamResults] has it.
  StreamResult? toStreamResult({String? Function(String code)? languageName}) {
    final link = switch (stremio) {
      final stream? => stremioStreamResults([
        stream,
      ], languageName: languageName).firstOrNull,
      null => nuvio!.toStreamResult(),
    };
    return link?.copyWith(quality: facts.height);
  }

  /// Its row, with what only its list knows: the name of its [system] when
  /// links of both are in it (4A-R12), what a check found ([reach], [reason]),
  /// and whether it offers a [download].
  SourceRow row({
    String? system,
    SourceReach reach = SourceReach.notChecked,
    String? reason,
    SourceDownload download = SourceDownload.hidden,
  }) => SourceRow(
    id: id,
    title: title,
    provider: finderName.isEmpty ? null : finderName,
    detail: detail,
    height: facts.height,
    bytes: facts.bytes,
    seeders: facts.seeders,
    language: language,
    tags: {
      if (facts.isHdr) SourceTag.hdr,
      if (isTorrent) SourceTag.torrent,
      if (facts.isCached) SourceTag.cached,
    },
    system: system,
    reach: reach,
    reason: reason,
    opensApp: opensApp,
    download: download,
  );

  /// Its number, its finder and its points: never its address, and every
  /// address in a name cut to its host.
  @override
  String toString() =>
      redactAddresses('SourceLink($id, $finderName, $score points)');
}

/// [links] best first, whichever system each is from (R3): by their points
/// ([SourceLink.scoreBy] of [heights]), except that a Stremio link which looks
/// like another film than [title] goes after every other link.
///
/// That rule judges a link by the others of its own add-on
/// ([namesAnotherFilm], where [year] counts as the film's name too), so a
/// scraper's link is never judged, and nor is an add-on's that names no film.
///
/// Equal links stand by the name of who found them, two finders of one name
/// by their ids, and each finder's in its own order, which [links] keeps. So
/// the list is the same whoever answered first. No pattern runs over a link's
/// text here, and no link is compared with another: they are dealt out by
/// finder, then by points. Some installs find thousands of them, while the page
/// or the player is being drawn.
List<SourceLink> rankLinks(
  List<SourceLink> links, {
  String? title,
  int? year,
  HeightOrder? heights,
}) {
  final streams = [for (final link in links) ?link.stremio];
  final suspect = namesAnotherFilm(streams, title: title, year: year);
  final elsewhere = {
    for (final (i, stream) in streams.indexed)
      if (suspect[i]) stream,
  };

  final byFinder = <(String, ExtensionId), List<SourceLink>>{};
  SourceLink? before;
  var own = <SourceLink>[];
  for (final link in links) {
    // A finder's links mostly stand together.
    if (before == null ||
        !identical(before.finder, link.finder) ||
        !identical(before.finderName, link.finderName)) {
      own = byFinder[(link.finderName, link.finder)] ??= [];
    }
    own.add(link);
    before = link;
  }
  final finders = byFinder.keys.sorted((a, b) {
    final byName = a.$1.compareTo(b.$1);
    return byName != 0 ? byName : a.$2.key.compareTo(b.$2.key);
  });

  final byScore = <int, List<SourceLink>>{};
  final late = <int, List<SourceLink>>{};
  for (final finder in finders) {
    for (final link in byFinder[finder]!) {
      final isLate = elsewhere.isNotEmpty && elsewhere.contains(link.stremio);
      ((isLate ? late : byScore)[link.scoreBy(heights)] ??= []).add(link);
    }
  }
  return [
    for (final group in [byScore, late])
      for (final score in group.keys.sorted((a, b) => b.compareTo(a)))
        ...group[score]!,
  ];
}

/// [value] when a test found it, else null.
int? _found(int? value) => value != null && value > 0 ? value : null;

/// What a link at [url] is known by: a magnet's hash and the file it selects
/// (of several the first, which is the one the player plays), as a Stremio
/// torrent's are, so the same torrent under another name or with other trackers
/// is the same link. Any other address, and a magnet with no such hash, as it
/// stands.
String _addressOf(String url) {
  if (!url.startsWith('magnet:')) return url;
  final hash = _hashInMagnet.firstMatch(url)?[1]?.toLowerCase();
  return hash == null ? url : '$hash/${_fileInMagnet.firstMatch(url)?[1]}';
}

final RegExp _hashInMagnet = RegExp(
  '[?&]xt=urn:btih:([0-9a-z]+)',
  caseSensitive: false,
);
final RegExp _fileInMagnet = RegExp(r'[?&]so=(\d+)');
