/// The rows of a sources list as data (phase 4, contract 1): what a row and a
/// section say, the quality tiers a list can be narrowed to, and how a size is
/// read out of a text ([bytesOfText], `sky_core`'s).
///
/// Plain Dart: no widget and no `BuildContext`, here and in
/// `source_labels.dart` and `source_link.dart` (`test/architecture/` checks
/// it). The list draws these, and so can a side that has no widgets, such as
/// the player's controls where mpv draws them.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals, setEquals;
import 'package:sky_core/sky_core.dart'
    show
        StreamQualityTier,
        bytesOfText,
        redactAddresses,
        streamQualityTierForHeight;
import 'package:skystream/common/downloads/download_shown.dart';

export 'package:sky_core/sky_core.dart' show bytesOfText;

/// One link of a sources list, as its row shows it.
///
/// Equal by value, so a row that did not change is not built again.
@immutable
final class SourceRow {
  const SourceRow({
    required this.id,
    required this.title,
    this.provider,
    this.detail,
    this.height,
    this.bytes,
    this.seeders,
    this.language,
    this.tags = const {},
    this.system,
    this.reach = SourceReach.notChecked,
    this.reason,
    this.note,
    this.playing = false,
    this.unplayable = false,
    this.opensApp = false,
    this.download = SourceDownload.hidden,
  });

  /// The link's own number in its list. Never reused, and never its place.
  final int id;

  /// The row's first text, up to two lines.
  final String title;

  /// Who found it: a scraper, an add-on, a server.
  final String? provider;

  /// The release's name, or the add-on's own text.
  final String? detail;

  /// The picture's height in lines (2160, 1080...), or null when unknown.
  final int? height;

  /// The size in bytes, or null when unknown. [bytesOfText] reads one out of a
  /// text.
  final int? bytes;

  /// How many people share a torrent, or null when nobody counted.
  final int? seeders;

  /// The language, as its finder names it.
  final String? language;

  /// What else is true of it. Their words come from `SourceLabels`.
  final Set<SourceTag> tags;

  /// Its system's name, "Stremio" or "Nuvio": given only when links of both
  /// are in one list (4A-R12).
  final String? system;

  /// What a check of the link found.
  final SourceReach reach;

  /// Why it can't be used, "Blocked (403)" say.
  final String? reason;

  /// One line about it as it is right now, in the words of who shows the list:
  /// "Trying…", or what went wrong when it was tried ([unplayable]).
  final String? note;

  /// Whether it is on the screen now.
  final bool playing;

  /// Whether it was tried and would not play.
  final bool unplayable;

  /// Whether it opens outside SkyStream.
  final bool opensApp;

  /// Whether the row offers to save it.
  final SourceDownload download;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SourceRow &&
          other.id == id &&
          other.title == title &&
          other.provider == provider &&
          other.detail == detail &&
          other.height == height &&
          other.bytes == bytes &&
          other.seeders == seeders &&
          other.language == language &&
          setEquals(other.tags, tags) &&
          other.system == system &&
          other.reach == reach &&
          other.reason == reason &&
          other.note == note &&
          other.playing == playing &&
          other.unplayable == unplayable &&
          other.opensApp == opensApp &&
          other.download == download;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    provider,
    detail,
    height,
    bytes,
    seeders,
    language,
    Object.hashAllUnordered(tags),
    system,
    reach,
    reason,
    note,
    playing,
    unplayable,
    opensApp,
    download,
  );

  /// Its number and its title, every address cut to its host.
  @override
  String toString() => redactAddresses('SourceRow($id, $title)');
}

/// What a row says of its link beside its quality and size, in the order the
/// badges stand.
enum SourceTag {
  /// The picture is HDR.
  hdr,

  /// It is a torrent.
  torrent,

  /// The person's debrid service already holds it, so it starts at once.
  cached,
}

/// What a check of a link found: the player's answers, by their names there
/// (`SourceReachability`). Its `gone` is an [unreachable] with a reason.
enum SourceReach {
  /// Nobody asked.
  notChecked,

  /// The check is out.
  checking,

  /// It answered.
  reachable,

  /// It answered, but plays only from its start.
  unseekable,

  /// It gave no answer, which a slow or a shy server gives too: it may still
  /// play.
  unreachable,

  /// It answered with something that is no video.
  notVideo,
}

/// Whether a row offers to save its link: not at all ([hidden]), by a button
/// that works ([offered]), or by one that is there but [SourceDownload.off]
/// and says why. Once it was pressed the button shows that it is being looked
/// into ([checking]), and then how the download is doing
/// ([SourceDownload.begun]).
@immutable
final class SourceDownload {
  const SourceDownload._({required this.isShown, this.isChecking = false})
    : reason = null,
      begun = null;

  /// A button that does nothing, and [reason], a plain sentence, says why.
  const SourceDownload.off(String this.reason)
    : isShown = true,
      isChecking = false,
      begun = null;

  /// The link's download is there, and the button shows how it is doing.
  const SourceDownload.begun(DownloadShown this.begun)
    : isShown = true,
      isChecking = false,
      reason = null;

  /// No button.
  static const SourceDownload hidden = SourceDownload._(isShown: false);

  /// A button that works.
  static const SourceDownload offered = SourceDownload._(isShown: true);

  /// The button was pressed, and nobody knows yet whether the link can be
  /// saved. It keeps the focus.
  static const SourceDownload checking = SourceDownload._(
    isShown: true,
    isChecking: true,
  );

  /// Whether there is a button.
  final bool isShown;

  /// Whether the link is being looked into.
  final bool isChecking;

  /// How the link's download is doing, or null when it has none.
  final DownloadShown? begun;

  /// Why the link can't be saved, when the button is off; else null.
  final String? reason;

  /// Whether there is a button, and it isn't off: a stop for the focus.
  bool get isOffered => isShown && reason == null;

  @override
  bool operator ==(Object other) =>
      other is SourceDownload &&
      other.isShown == isShown &&
      other.isChecking == isChecking &&
      other.reason == reason &&
      other.begun == begun;

  @override
  int get hashCode => Object.hash(isShown, isChecking, reason, begun);

  @override
  String toString() => switch (this) {
    SourceDownload(:final reason?) => 'SourceDownload.off($reason)',
    SourceDownload(:final begun?) => 'SourceDownload.begun($begun)',
    SourceDownload(isChecking: true) => 'SourceDownload.checking',
    _ => 'SourceDownload.${isShown ? 'offered' : 'hidden'}',
  };
}

/// A run of rows under one heading: "TOP PICK", "Ready to play (12)",
/// "3 unavailable".
@immutable
final class SourceSection {
  const SourceSection({
    required this.id,
    this.heading,
    this.tone = SourceSectionTone.plain,
    required this.rows,
    this.open,
  });

  /// Its key among the list's sections.
  final String id;

  /// The words over its rows, or null for none.
  final String? heading;

  /// How its rows are drawn.
  final SourceSectionTone tone;

  /// Its rows, in the order they are shown: a list never sorts.
  final List<SourceRow> rows;

  /// Whether it is open. Null when it has no toggle; false when it is closed,
  /// and its rows are not built.
  final bool? open;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SourceSection &&
          other.id == id &&
          other.heading == heading &&
          other.tone == tone &&
          listEquals(other.rows, rows) &&
          other.open == open;

  @override
  int get hashCode =>
      Object.hash(id, heading, tone, Object.hashAll(rows), open);

  @override
  String toString() => 'SourceSection($id, ${rows.length} rows, open: $open)';
}

/// How a section's rows are drawn.
enum SourceSectionTone {
  /// The best link, set off from the rest.
  topPick,

  /// As any row.
  plain,

  /// Set back: links that can't be used now.
  faded,
}

/// A quality a list can be narrowed to, best first.
enum SourceTier {
  p2160('4K'),
  p1440('2K'),
  p1080('1080p'),
  p720('720p'),
  p480('480p'),
  p360('360p');

  const SourceTier(this.label);

  /// Its name, the same in every language.
  final String label;

  /// The tier of a picture [height] lines high, or null when that is unknown.
  /// An odd height goes to the nearest one, by the player's own rule, so a
  /// link is in one tier here and there.
  static SourceTier? ofHeight(int? height) {
    if (height == null || height <= 0) return null;
    return switch (streamQualityTierForHeight(height)) {
      StreamQualityTier.q4k => p2160,
      StreamQualityTier.q1440 => p1440,
      StreamQualityTier.q1080 => p1080,
      StreamQualityTier.q720 => p720,
      StreamQualityTier.q480 => p480,
      StreamQualityTier.q360 => p360,
      StreamQualityTier.unknown => null,
    };
  }
}

/// The tiers of [rows], best first whatever order the rows are in, and only
/// those there are: a strip that turned with every list would have to be read
/// anew each time.
List<SourceTier> tiersOf(Iterable<SourceRow> rows) {
  final present = {for (final row in rows) ?SourceTier.ofHeight(row.height)};
  return [
    for (final tier in SourceTier.values)
      if (present.contains(tier)) tier,
  ];
}

/// The [rows] of [tier], in their order; all of them with no [tier].
///
/// A tier that has gone is no filter either. Rows come and go while a list is
/// open, and once the last one of the chosen tier has left, its chip is no
/// longer there to undo the choice.
List<SourceRow> rowsOfTier(List<SourceRow> rows, SourceTier? tier) {
  if (tier == null) return rows;
  final kept = [
    for (final row in rows)
      if (SourceTier.ofHeight(row.height) == tier) row,
  ];
  return kept.isEmpty ? rows : kept;
}
