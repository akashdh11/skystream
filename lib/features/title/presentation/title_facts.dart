import 'package:collection/collection.dart' show groupBy;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show NfFact, NfFactsRow, NfIcons, NfSkeleton;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        ShowStatus,
        StremioTitle,
        TitleTarget,
        TmdbTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/extensions/title_facts.dart' show AddonSource;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, StremioOrigin, TmdbOrigin;
import 'package:skystream/features/title/application/title_seasons.dart'
    show seasonNumberOf;
import 'package:skystream/features/title/domain/dub_kind.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The name of the provider that listed [target], as [view] has it, or null.
String? providerNameOf(SearchableProviders? view, TitleTarget target) =>
    target is! ProviderTitle
    ? null
    : view?.providers
          .where(
            (entry) =>
                entry.plugin == target.plugin &&
                entry.provider == target.provider,
          )
          .firstOrNull
          ?.name;

/// A title's facts, in the line under its name (plan 4B, 4B-R12): plain words with dots
/// between them (the owner, 29 December 2026).
///
/// While the title loads the line has what its [card] knew. What the title adds
/// comes after that, so nothing that shows moves (4B-R3), and where it comes from
/// last of all, once there is nothing left to come before it. They are made when
/// what they are made of changes, and not in a build. Without any it keeps their
/// place while the title loads, and builds nothing after.
class TitleFacts extends ConsumerStatefulWidget {
  const TitleFacts({
    super.key,
    required this.target,
    required this.card,
    required this.title,
    required this.isLoading,
    this.hasCount = false,
    this.isSourceBelow = false,
  });

  final TitleTarget target;

  /// What the page's card knew of the title, or null without one.
  final BrowseItem? card;

  /// The title, or null until it has loaded.
  final LoadedTitle? title;

  /// Whether the title may still come: only then is there a place kept.
  final bool isLoading;

  /// Whether how many episodes there are is one of them (DET-04): on a TV, where
  /// they are far below.
  final bool hasCount;

  /// Whether where it comes from has a line of its own, as beside a phone's poster.
  final bool isSourceBelow;

  @override
  ConsumerState<TitleFacts> createState() => _TitleFactsState();
}

class _TitleFactsState extends ConsumerState<TitleFacts> {
  List<NfFact> _facts = const [];
  (BrowseItem?, LoadedTitle?, String?, AppLocalizations)? _madeOf;

  @override
  Widget build(BuildContext context) {
    final TitleFacts(:target, :card, :title, :isLoading, :hasCount) = widget;
    final l10n = AppLocalizations.of(context)!;
    final provider = target is ProviderTitle
        ? ref.watch(
            searchableProvidersProvider.select(
              (view) => providerNameOf(view.value, target),
            ),
          )
        : null;
    // Until the title is here, or won't come, something may still stand before it.
    final source = isLoading && title == null
        ? null
        : provider ?? _sourceOf(target, title);
    final of = (card, title, source, l10n);
    if (_madeOf != of) {
      _madeOf = of;
      _facts = titleFactsOf(
        l10n,
        source: source,
        card: card,
        title: title,
        hasCount: hasCount,
      );
    }
    if (_facts.isNotEmpty) {
      return NfFactsRow(
        isLastBelow: widget.isSourceBelow && _facts.last.aside,
        children: _facts,
      );
    }
    if (!isLoading) return const SizedBox.shrink();
    return SizedBox(
      height: NfFactsRow.lineHeightOf(context),
      child: const Align(
        alignment: AlignmentDirectional.centerStart,
        child: NfSkeleton.text(width: 160),
      ),
    );
  }
}

/// Where a title that no provider gave comes from: TMDB, AniList, or the add-on that
/// [title] says.
String? _sourceOf(TitleTarget target, LoadedTitle? title) => switch (target) {
  TmdbTitle() => 'TMDB',
  AniListTitle() => 'AniList',
  ProviderTitle() || StremioTitle() => switch (title?.origin) {
    StremioOrigin(:final addon) => addon.name,
    _ => null,
  },
};

/// The facts of a title in their order (4B-R12): that it is live, its year, whether it
/// still runs, with [hasCount] how many episodes it has, how long it is, its content
/// rating, its playback policy, 18+, its score, and its [source]. Each only when it was
/// sent, and none that makes no sense: no year 0, no score 0. That it is a film or a
/// series the page itself shows.
///
/// [card] is what its card knew, and [title] the title, null until it has loaded. What
/// was known first stands first, and stays as it was. [source] is where it comes from,
/// null as long as something may still come before it.
List<NfFact> titleFactsOf(
  AppLocalizations l10n, {
  required String? source,
  required BrowseItem? card,
  required LoadedTitle? title,
  bool hasCount = false,
}) {
  final item = title?.item;
  final year = _positive(card?.year) ?? _positive(item?.year);
  final rating = _given(item?.contentRating);
  final status = item == null ? null : _statusOf(item, l10n);
  final minutes = _positive(item?.duration);
  final score = item == null ? null : _scoreOf(item.score ?? card?.score);
  final policy = _given(item?.playbackPolicy);
  final scoreText = score?.toStringAsFixed(1);
  final count = hasCount && title != null
      ? _positive(episodeCountOf(title))
      : null;
  return [
    if (_isLive(card, title)) NfFact(l10n.searchTypeLive),
    if (year != null) NfFact('$year'),
    // From here on it is what the title adds.
    if (status != null) NfFact(status),
    if (count != null) NfFact(l10n.episodeCountOnly(count)),
    if (minutes != null)
      NfFact(
        runtimeTextOf(minutes, l10n),
        semanticLabel: l10n.titleSpokenMinutes(minutes),
      ),
    if (rating != null) NfFact(rating),
    if (policy != null && policy.toLowerCase() != 'none') NfFact(policy),
    if (item?.isAdult ?? false) const NfFact('18+'),
    if (scoreText != null)
      NfFact(
        // An add-on's is IMDb's (DET-14), a name that no language translates.
        title?.facts?.source is AddonSource ? '$scoreText IMDb' : scoreText,
        icon: NfIcons.starFilled,
        strong: true,
        semanticLabel: l10n.titleSpokenRating(scoreText),
      ),
    if (_given(source) case final source?) NfFact(source, aside: true),
  ];
}

/// How many episodes [title] has in all its seasons, as far as its source says;
/// null for a film and a live channel. One that comes in Sub and in Dub counts
/// once, as its page shows it once. A TMDB series has as many as TMDB lists, its
/// Specials apart.
int? episodeCountOf(LoadedTitle title) {
  if (titleKindOf(title) != TitleKind.series) return null;
  if (title.origin is TmdbOrigin) {
    return title.facts?.seasons
        .where((season) => season.number > 0)
        .fold<int>(0, (sum, season) => sum + (season.episodeCount ?? 0));
  }
  return groupBy(
    title.item.episodes ?? const <Episode>[],
    (episode) => seasonNumberOf(title, episode),
  ).values.fold<int>(0, (sum, season) => sum + shownOf(season, null).length);
}

/// Whether a title is a live channel: as its [card] says, until the [title] shows what
/// it is.
bool _isLive(BrowseItem? card, LoadedTitle? title) => title == null
    ? card?.type == MultimediaContentType.livestream
    : titleKindOf(title) == TitleKind.live;

/// Whether a series still runs, when its source says so.
String? _statusOf(MultimediaItem item, AppLocalizations l10n) =>
    switch (item.contentType) {
      MultimediaContentType.series ||
      MultimediaContentType.anime => switch (item.status) {
        ShowStatus.ongoing => l10n.showStatusOngoing,
        ShowStatus.completed => l10n.showStatusCompleted,
        ShowStatus.upcoming || ShowStatus.unknown => null,
      },
      _ => null,
    };

/// A score that shows as more than "0.0".
double? _scoreOf(double? score) =>
    score == null || !score.isFinite || score < 0.05 ? null : score;

int? _positive(int? number) => number == null || number <= 0 ? null : number;

/// [text] without the space round it, or null for a blank one.
String? _given(String? text) {
  final given = text?.trim() ?? '';
  return given.isEmpty ? null : given;
}
