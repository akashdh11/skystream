/// Every text of a sources row (phase 4, contract 1), from [AppLocalizations]
/// and the row alone: plain Dart, with no `BuildContext`, as `source_row.dart`
/// is.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/sources/quiet_line.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// One short fact of a row, beside its title: a word, and what [kind] of fact
/// it is.
///
/// How it is drawn is the look's own: a card outlines the quality and writes
/// the size as text, the player draws every one alike.
@immutable
final class SourceBadge {
  const SourceBadge(this.kind, this.text);

  final SourceBadgeKind kind;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is SourceBadge && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => 'SourceBadge(${kind.name}, $text)';
}

/// What a [SourceBadge] says, in the order the badges stand.
enum SourceBadgeKind {
  /// "4K", "1080p".
  quality,

  /// The system the link is from, when links of both are in one list.
  system,

  /// A [SourceTag].
  tag,

  /// The link opens another app.
  opensApp,

  /// "2.1 GB".
  size,

  /// "45 seeders".
  seeders,

  /// The language, as the link's finder names it.
  language,
}

/// The texts of a row, in the language of the [AppLocalizations] it is made
/// with.
@immutable
final class SourceLabels {
  const SourceLabels(AppLocalizations l10n) : _l10n = l10n;

  final AppLocalizations _l10n;

  /// The word for [SourceTag.hdr], the same in every language, as "4K" is.
  static const String hdr = 'HDR';

  /// The badges of [row], in the one order they always stand in, only those
  /// it has a fact for. A quality nobody knows has none: "Auto" would say no
  /// more, and look like a choice. That nobody shares it is said of a torrent
  /// alone, which then won't start.
  List<SourceBadge> badgesOf(SourceRow row) => [
    if (_qualityOf(row.height) case final text?)
      SourceBadge(SourceBadgeKind.quality, text),
    if (row.system case final text?) SourceBadge(SourceBadgeKind.system, text),
    for (final tag in SourceTag.values)
      if (row.tags.contains(tag)) SourceBadge(SourceBadgeKind.tag, _tagOf(tag)),
    if (row.opensApp)
      SourceBadge(SourceBadgeKind.opensApp, _l10n.sourcesOpensApp),
    if (_sizeOf(row.bytes) case final text?)
      SourceBadge(SourceBadgeKind.size, text),
    if (row.seeders case final count?
        when count > 0 || count == 0 && row.tags.contains(SourceTag.torrent))
      SourceBadge(SourceBadgeKind.seeders, _l10n.playerSeeders(count)),
    if (row.language case final text?)
      SourceBadge(SourceBadgeKind.language, text),
  ];

  /// The word for what a check of [row] found, the player's own; null for a
  /// link another app opens, which nobody checks, for one that would not play:
  /// that is known now, and "Reachable" beside [unplayable] reads as a promise;
  /// and for one whose [SourceRow.reason] says why it gave nothing.
  ///
  /// A check with no answer is "Unknown", never "unreachable": a slow server,
  /// or one that refuses such requests, gives none either, and its link can
  /// still play.
  String? reachOf(SourceRow row) => row.opensApp
      ? null
      : switch (row.reach) {
          SourceReach.reachable ||
          SourceReach.unseekable ||
          SourceReach.unreachable when row.unplayable => null,
          SourceReach.unreachable when row.reason != null => null,
          SourceReach.notChecked => _l10n.playerSourceNotChecked,
          SourceReach.checking => _l10n.playerSourceChecking,
          SourceReach.reachable => _l10n.playerSourceReachable,
          SourceReach.unseekable => _l10n.playerSourceCannotSeek,
          SourceReach.unreachable => _l10n.unknown,
          SourceReach.notVideo => _l10n.playerSourceNotVideo,
        };

  /// The one line under the title of [row], in the panels over the film.
  ///
  /// First why it can't be used, then what people choose by: the quality, what is
  /// special about it and the size. Who found it follows, where the title doesn't
  /// say it, and then the rest: a narrow panel cuts the line at its end. One with
  /// something to explain has two lines.
  ///
  /// A check that found the link is a dot, with its word where the row knows nothing
  /// else: a dot alone says nothing. One that is out or found something that matters
  /// has its word always. That nobody checked it, or that no answer came, helps
  /// nobody to choose, and only a screen reader hears it ([semanticsOf]).
  ///
  /// [whileOpening] is for the list of a film that isn't there yet. There
  /// [SourceRow.note] says how far the link that is being opened has come, so it is
  /// first, and [SourceRow.reason] is read whole: it is all that is to be known then.
  QuietLine lineOf(SourceRow row, {bool whileOpening = false}) {
    final opening = whileOpening ? row.note : null;
    final wrong = opening != null
        ? null
        : row.reason ?? (row.unplayable ? row.note : null) ?? _wrongOf(row);
    final note = whileOpening || wrong == row.note ? null : row.note;
    final provider = row.provider;
    final facts = badgesOf(row);
    // What the check says of a link that can be used and plays here.
    final reach = wrong != null || opening != null || row.opensApp
        ? null
        : row.reach;
    Iterable<QuietPart> of(Set<SourceBadgeKind> kinds) => [
      for (final SourceBadge(:kind, :text) in facts)
        if (kinds.contains(kind))
          QuietPart(
            text,
            tone: kind == SourceBadgeKind.quality && wrong == null
                ? QuietTone.strong
                : QuietTone.quiet,
          ),
    ];
    final parts = [
      if (wrong != null) QuietPart(wrong, tone: QuietTone.bad),
      if (opening != null) QuietPart(opening, tone: QuietTone.strong),
      ...of(const {
        SourceBadgeKind.quality,
        SourceBadgeKind.tag,
        SourceBadgeKind.size,
      }),
      if (reach == SourceReach.unseekable)
        QuietPart(_l10n.playerSourceCannotSeek),
      if (provider != null && !row.title.contains(provider))
        QuietPart(provider),
      if (reach == SourceReach.checking) QuietPart(_l10n.playerSourceChecking),
      ...of(const {
        SourceBadgeKind.opensApp,
        SourceBadgeKind.seeders,
        SourceBadgeKind.language,
        SourceBadgeKind.system,
      }),
      if (note != null) QuietPart(note),
      if (row.detail case final detail?) QuietPart(detail),
    ];
    final isGood = reach == SourceReach.reachable;
    return QuietLine(
      isGood && parts.isEmpty
          ? [QuietPart(_l10n.playerSourceReachable)]
          : parts,
      isGood: isGood,
      most: switch (wrong) {
        _ when note != null => 2,
        final wrong? when wrong == row.reason || wrong == row.note =>
          whileOpening ? 3 : 2,
        _ => 1,
      },
    );
  }

  String? _wrongOf(SourceRow row) => row.unplayable
      ? unplayable
      : row.reach == SourceReach.notVideo
      ? _l10n.playerSourceNotVideo
      : null;

  /// What a row on the screen now is marked with ([SourceRow.playing]).
  String get nowPlaying => _l10n.playerNowPlaying;

  /// What a row that was tried and would not play is marked with
  /// ([SourceRow.unplayable]).
  String get unplayable => _l10n.playerSourceUnplayable;

  /// What stands on a torrent where other rows show how their check went: it
  /// plays from other people's devices, so there is no server to check.
  String get peerToPeer => _l10n.sourcesPeerToPeer;

  /// [row] as one sentence for a screen reader: its title, who found it when
  /// the title doesn't say, how it is right now, its badges, its state, and last
  /// its long text.
  ///
  /// What a check found is said when somebody checked, and by the reason when
  /// there is one: "Blocked (403)" says more than "Unknown".
  String semanticsOf(SourceRow row) => [
    row.title,
    if (row.provider case final name? when !row.title.contains(name)) name,
    ?row.note,
    for (final badge in badgesOf(row)) badge.text,
    if (row.playing) nowPlaying,
    if (row.unplayable) unplayable,
    ?row.reason ?? (row.reach == SourceReach.notChecked ? null : reachOf(row)),
    ?row.detail,
  ].join(', ');

  String _tagOf(SourceTag tag) => switch (tag) {
    SourceTag.hdr => hdr,
    SourceTag.torrent => _l10n.torrent,
    SourceTag.cached => _l10n.sourcesCached,
  };
}

/// A picture [height] lines high as people name it, as a Stremio stream's own
/// label does (`StremioStreamLabels.qualityLabel`): `4K`, `2K`, else `1080p`,
/// `576p`. Null when it is unknown.
String? _qualityOf(int? height) => switch (height) {
  null || <= 0 => null,
  >= 2160 => SourceTier.p2160.label,
  >= 1440 => SourceTier.p1440.label,
  _ => '${height}p',
};

/// [bytes] as a size, `2.1 GB` or `700 MB`, with one decimal at most; null
/// when it is unknown. It counts as [bytesOfText] does.
String? _sizeOf(int? bytes) {
  if (bytes == null || bytes <= 0) return null;
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value.toStringAsFixed(value >= 100 ? 0 : 1);
  final whole = text.endsWith('.0');
  return '${whole ? text.substring(0, text.length - 2) : text} ${units[unit]}';
}
