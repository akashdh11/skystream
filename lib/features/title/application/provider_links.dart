import 'package:flutter/widgets.dart' show IconData, immutable;
import 'package:sky_core/sky_core.dart'
    show
        StreamQualityTier,
        StreamResult,
        detectStreamQualityTier,
        streamQualityTierForHeight;
import 'package:skystream/common/downloads/link_looks.dart' show LinkLooks;
import 'package:skystream/common/downloads/link_problem.dart'
    show isTorrentLink, webAddressOf;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show qualityBadgeLabel, sortStreamsByQuality;
import 'package:skystream/features/settings/settings.dart'
    show QualityPreference;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the links are asked for: a download, or another player.
@immutable
final class LinkPurpose {
  const LinkPurpose({
    required this.title,
    required this.icon,
    this.about,
    this.problem,
    this.noneWillDo,
    this.ready,
    this.looks,
    this.usual,
  }) : assert(
         problem == null || noneWillDo != null,
         'where a link may not do, all of them may not: say what then',
       );

  /// What the list of links is called: "Select Source".
  final String title;

  /// Which of several episodes they are asked for, "First of 12 · Glass Harbor ·
  /// S1 E4", said over a problem; null for the one that was pressed.
  final String? about;

  /// The glyph of a row: what a press on it does.
  final IconData icon;

  /// Why a link won't do, in one plain sentence, or null when it will. Null for
  /// a purpose that every link serves.
  final String? Function(StreamResult link)? problem;

  /// What is said when no link will do.
  final String? noneWillDo;

  /// What has to be known before the links are judged by [problem], or null for
  /// nothing. It ends soon, whatever happens, and never with an error.
  final Future<void> Function(List<StreamResult> links)? ready;

  /// What the sites say of the links while the list shows them, or null when
  /// nobody is asked. [problem] knows what of it speaks against one.
  final LinkLooks? looks;

  /// Which of several that will do is taken at once, without the list, or null
  /// for none. Null for a purpose that always asks.
  final ProviderLink? Function(List<ProviderLink> links)? usual;
}

/// One link a provider gave, and how it is called.
@immutable
final class ProviderLink {
  const ProviderLink(this.stream, this.number);

  final StreamResult stream;

  /// Its place in what the provider sent, from 1. A setting that turns the
  /// order leaves it, so "Source 2" is the same link tomorrow.
  final int number;

  /// What the provider calls it, else "Source 2".
  String labelIn(AppLocalizations l10n) {
    final name = stream.source.trim();
    return name.isEmpty || name.toLowerCase() == 'auto'
        ? l10n.sourceNumber(number)
        : name;
  }

  /// Where it comes from: "1080p · cdn.example.com", the height only when the
  /// label doesn't say it; "Torrent" for one. Null when neither is known.
  ///
  /// Never more of the address than its host: the rest can hold a person's key.
  String? detailIn(AppLocalizations l10n) {
    if (isTorrentLink(stream)) return l10n.torrent;
    final quality = stream.quality ?? 0;
    // A label can name another height than it has: "HD-1" is a server.
    final height =
        quality > 0 &&
            detectStreamQualityTier(stream.source) !=
                streamQualityTierForHeight(quality)
        ? qualityBadgeLabel(stream)
        : null;
    final parts = [?height, ?_host];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// The site it comes from, or null when the app itself hands it out.
  String? get _host {
    final host = webAddressOf(stream)?.host;
    if (host == null || host == '127.0.0.1') return null;
    return host.startsWith('www.') ? host.substring(4) : host;
  }
}

/// The link a person wants, what it is called, and the links it was among.
/// [isChosen] says that they picked it in the list.
typedef PickedLink = ({
  StreamResult link,
  String label,
  ProviderLinks all,
  bool isChosen,
});

/// The links of one title or episode from its provider, in the order the player
/// would try them.
@immutable
final class ProviderLinks {
  /// The links in [found], as the provider sent them, sorted by [preference],
  /// where that is automatic by what is [covering] the screen and the [highest]
  /// quality the device decodes; with none the provider's order stands. None is left out: the player's
  /// quality filter hides links, and a person who picks one by hand sees all.
  factory ProviderLinks(
    List<StreamResult> found, {
    QualityPreference? preference,
    StreamQualityTier covering = StreamQualityTier.q1080,
    StreamQualityTier? highest,
  }) {
    final numbers = Map<StreamResult, int>.identity();
    for (final (index, stream) in found.indexed) {
      numbers.putIfAbsent(stream, () => index + 1);
    }
    return ProviderLinks._([
      for (final stream in sortStreamsByQuality(
        found,
        preference ?? QualityPreference.any,
        covering: covering,
        highest: highest,
      ))
        ProviderLink(stream, numbers[stream]!),
    ]);
  }

  const ProviderLinks._(this._all);

  final List<ProviderLink> _all;

  /// The links alone, in that order.
  Iterable<StreamResult> get streams => _all.map((link) => link.stream);

  /// Every link with what speaks against it for [purpose], or null: first those
  /// that will do, then the others, each part in the player's order.
  List<({ProviderLink link, String? problem})> arrangedFor(
    LinkPurpose purpose,
  ) {
    final judged = [
      for (final link in _all)
        (link: link, problem: purpose.problem?.call(link.stream)),
    ];
    return [
      ...judged.where((entry) => entry.problem == null),
      ...judged.where((entry) => entry.problem != null),
    ];
  }

  /// Whether a link that leads elsewhere than [link] will do for [purpose]:
  /// whether it is worth offering another one.
  bool hasAnother(StreamResult link, LinkPurpose purpose) => _all.any(
    (other) =>
        other.stream.url != link.url &&
        purpose.problem?.call(other.stream) == null,
  );
}
