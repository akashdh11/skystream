import 'package:flutter/services.dart'
    show KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIcons,
        NfRow,
        NfRowPlace,
        NfSectionHeader;
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show WifiSignInBuilder, kSignInStop;
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/presentation/episode_grid_tv.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/episode_section.dart';
import 'package:skystream/features/title/presentation/settled_sliver_list.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop id of the Retry of a season whose episodes failed to load (plan
/// 3K, Ruling 3K-16).
const String seasonRetryStop = 'title-season-retry';

/// The stop id of the row that opens the next range of a season's episodes
/// (plan 4C, 4C-R8).
const String nextEpisodesStop = 'title-episodes-next';

/// The stop ids of [episodes], the episodes of [season], in their order:
/// `title-episode-<season>-<number>`, by each episode's number.
///
/// Two episodes of one season can share a number, as a dubbed and a subbed
/// copy of one episode do, and stop ids are unique: the second of a number is
/// `title-episode-<season>-<number>-2`, the third `-3`, and so on.
List<String> episodeStops(int season, List<Episode> episodes) {
  final seen = <int, int>{};
  return [
    for (final episode in episodes)
      switch (seen.update(episode.episode, (n) => n + 1, ifAbsent: () => 1)) {
        1 => 'title-episode-$season-${episode.episode}',
        final repeat => 'title-episode-$season-${episode.episode}-$repeat',
      },
  ];
}

/// The episodes of a series' season on its title page (plan 2J-8, Ruling 2J-7),
/// as slivers of the page's scroll view; or the copies of a film and of a live
/// channel to choose from ([sources]; plan 4B, 4B-R2). The seasons are over them
/// (`SeasonChips`).
///
/// ## Layout
///
/// Under an "Episodes" header, or the head with [tools] of its own:
/// - **the episodes** of [season] that are shown, as cards ([EpisodeCards], and
///   on a TV [TvEpisodeGrid]). A source is an [NfRow], with its name, and "Sub"
///   or "Dub" or nothing. A press plays it ([onPlay]). They are built as they come
///   into view. A season with none says so;
/// - **the next ones** ([next]): a button under the last, "Episodes 21–40", which
///   opens them in the place of those shown ([onNext]). It is as wide as the
///   page on a phone;
/// - **a season that loads** ([loading]): the cards' places, still and grey. They
///   are a live region, read as it shows, with no stop and nothing that moves
///   (plan 3K, Ruling 3K-16);
/// - **a season that failed** ([failure]): why, in the person's language,
///   never the failure's own words, and a Retry after it ([onRetry]).
///
/// ## Focus
///
/// The episodes are `title-episodes`, a list, and as cards a grid, each an
/// [episodeStops] id. On a TV, Up from the first episode goes to the seasons'
/// chips, and Down from the chips to the episodes. A failed season's Retry,
/// [seasonRetryStop], is in the episodes' list, so Down from the chips reaches
/// it. A season that loads, or has no episode, has no stop under the chips.
class EpisodeList extends StatelessWidget {
  const EpisodeList({
    super.key,
    required this.season,
    required this.looks,
    required this.television,
    required this.onPlay,
    this.onOptions,
    this.endOf,
    this.sources = false,
    this.tools,
    this.entryStop,
    this.next,
    this.onNext,
    this.loading = false,
    this.failure,
    this.onRetry,
  });

  /// The season shown.
  final int season;

  /// How each episode of [season] that is shown looks, in the order they are
  /// shown in.
  final List<EpisodeLook> looks;

  /// Whether the page is on a TV: the page's own answer, which the episodes'
  /// cards take.
  final bool television;

  /// Plays an episode.
  final ValueChanged<Episode> onPlay;

  /// Opens an episode's menu, or null for none. A source has none.
  final EpisodeOptions? onOptions;

  /// What stands at the end of each episode's title, its download control, or
  /// null for nothing. A source has none.
  final EpisodeEnd? endOf;

  /// Whether [looks] are the sources of a film or of a live channel, and no
  /// episodes: their header says so.
  final bool sources;

  /// What stands over the episodes, heading and tools (`EpisodeTools`), or null
  /// for a plain heading: a film's sources have no tools.
  final Widget? tools;

  /// On a TV, the stop that the episodes are entered on when none of them had the
  /// focus yet, or null for the first ([TvEpisodeGrid.entryStop]).
  final String? entryStop;

  /// The range that goes on from the last episode shown, or null at the end.
  final EpisodeRange? next;

  /// Opens [next].
  final VoidCallback? onNext;

  /// Whether [season]'s episodes still load (Ruling 3K-16).
  final bool loading;

  /// Why [season]'s episodes failed to load, or null when they did not: the
  /// reason's line shows in their place, with a Retry (Ruling 3K-16).
  final FailureReason? failure;

  /// Asks [season]'s episodes again, after they failed: the Retry's press.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final stops = episodeStops(season, [for (final it in looks) it.episode]);
    final next = this.next;
    final line = tokens.typography.body.copyWith(color: tokens.colors.text2);
    final failure = this.failure;
    // A line in the rows' place, on the gutter.
    Widget inRowsPlace(Widget child) => SliverPadding(
      padding: EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
      sliver: SliverToBoxAdapter(child: child),
    );
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            onKeyEvent: loading ? _holdDown : null,
            child:
                tools ??
                NfSectionHeader(title: sources ? l10n.sources : l10n.episodes),
          ),
        ),
        SliverToBoxAdapter(
          // A line of tools has room under it already.
          child: SizedBox(height: tools == null ? spacing.s12 : spacing.s4),
        ),
        if (loading)
          television ? const TvEpisodeSkeletons() : const EpisodeSkeletons()
        else if (failure != null)
          // In the episodes' list, so Down from the chips reaches the Retry.
          FocusGroup(
            id: 'title-episodes',
            kind: FocusGroupKind.list,
            order: 2,
            child: inRowsPlace(
              SeasonFailed(
                why: extensionFailureText(l10n, failure),
                onRetry: onRetry,
                mayWantSignIn: SeasonFailed.maySignInHelp(failure),
              ),
            ),
          )
        else if (looks.isEmpty)
          inRowsPlace(Text(l10n.noEpisodesFound, style: line))
        else if (television && !sources)
          TvEpisodeGrid(
            looks: looks,
            stops: stops,
            onPlay: onPlay,
            onOptions: onOptions,
            endOf: endOf,
            entryStop: entryStop,
            nextLabel: next == null ? null : openRangeTextOf(next, l10n),
            nextStop: nextEpisodesStop,
            onNext: onNext,
          )
        else
          FocusGroup(
            id: 'title-episodes',
            kind: sources ? FocusGroupKind.list : FocusGroupKind.grid,
            order: 2,
            child: SliverMainAxisGroup(
              slivers: [
                if (sources)
                  _rows(l10n, stops)
                else
                  EpisodeCards(
                    looks: looks,
                    stops: stops,
                    onPlay: onPlay,
                    onOptions: onOptions,
                    endOf: endOf,
                  ),
                if (next != null)
                  inRowsPlace(
                    Padding(
                      padding: EdgeInsetsDirectional.only(top: spacing.s12),
                      child: _WayOn(
                        label: openRangeTextOf(next, l10n),
                        order: looks.length,
                        onPressed: onNext,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Keeps the focus over the episodes while they load. Down would go past them to
  /// what is under them, and they would then land on top of it.
  static KeyEventResult _holdDown(FocusNode node, KeyEvent event) =>
      event is! KeyUpEvent && event.logicalKey == LogicalKeyboardKey.arrowDown
      ? KeyEventResult.handled
      : KeyEventResult.ignored;

  /// A film's or a live channel's sources: a row each, and all of them one card,
  /// but on a TV, where each row is a card.
  Widget _rows(AppLocalizations l10n, List<String> stops) => Builder(
    builder: (context) {
      final spacing = context.nf.spacing;
      final apart = context.nf.sizes.rowsApart;
      final last = looks.length - 1;
      return SliverPadding(
        padding: EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
        sliver: SettledSliverList.builder(
          itemCount: looks.length,
          itemBuilder: (context, index) {
            final look = looks[index];
            final episode = look.episode;
            final name = episode.name.trim();
            return Padding(
              padding: EdgeInsetsDirectional.only(top: index > 0 ? apart : 0),
              child: NfRow(
                icon: NfIcons.play,
                title: name.isEmpty
                    ? l10n.playerEpisodeNumber(episode.episode)
                    : name,
                line: switch (episode.dubStatus) {
                  DubStatus.subbed => l10n.sub,
                  DubStatus.dubbed => l10n.dub,
                  _ => null,
                },
                place: switch (index) {
                  _ when last == 0 => NfRowPlace.only,
                  0 => NfRowPlace.first,
                  _ when index == last => NfRowPlace.last,
                  _ => NfRowPlace.middle,
                },
                stopId: stops[index],
                order: index,
                onTap: () => onPlay(episode),
              ),
            );
          },
        ),
      );
    },
  );
}

/// [why] a season's episodes aren't here, and the Retry, unless there is none
/// ([onRetry]): beside it, or [isUnder] it, where there is little room, with all
/// of the words.
///
/// Where a Wi-Fi's sign-in may lie behind it ([mayWantSignIn]) and the Wi-Fi wants
/// one, it says that, with a button to it before the Retry. After the sign-in it
/// tries again by itself.
class SeasonFailed extends StatefulWidget {
  const SeasonFailed({
    super.key,
    required this.why,
    required this.onRetry,
    this.mayWantSignIn = false,
    this.isUnder = false,
  });

  final String why;
  final VoidCallback? onRetry;
  final bool mayWantSignIn;
  final bool isUnder;

  /// Whether a season that failed for [reason] may want a sign-in: not one whose
  /// site has a check, for that was reached.
  static bool maySignInHelp(FailureReason? reason) =>
      reason != FailureReason.needsCheck;

  @override
  State<SeasonFailed> createState() => _SeasonFailedState();
}

class _SeasonFailedState extends State<SeasonFailed> {
  static const String _signInStop = '$seasonRetryStop$kSignInStop';

  /// Retry stays itself, and keeps the focus, as the sign-in comes beside it.
  final GlobalKey _retry = GlobalKey(debugLabel: 'SeasonFailed retry');

  void _tryAgain() {
    final again = widget.onRetry;
    if (again == null) return;
    // The page does with Retry's focus what it does as that is pressed.
    if (stopIdOf(FocusManager.instance.primaryFocus) == _signInStop) {
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), seasonRetryStop);
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    again();
  }

  @override
  Widget build(BuildContext context) => WifiSignInBuilder(
    hasFailed: widget.mayWantSignIn,
    onSignedIn: _tryAgain,
    builder: _said,
  );

  Widget _said(BuildContext context, VoidCallback? openSignIn) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    // Two buttons have no room beside the words.
    final isUnder = widget.isUnder || openSignIn != null;
    // The heading over it says this as it comes; here it is for whoever explores
    // the screen.
    final words = Text(
      openSignIn == null ? widget.why : l10n.wifiSignInTitle,
      key: const ValueKey<String>('title-season-failed'),
      maxLines: isUnder ? null : 2,
      overflow: isUnder ? null : TextOverflow.ellipsis,
      style: tokens.typography.body.copyWith(color: tokens.colors.text2),
    );
    final retry = widget.onRetry == null
        ? null
        : NfButton(
            key: _retry,
            label: l10n.retry,
            onPressed: widget.onRetry,
            style: NfButtonStyle.tonal,
            size: NfButtonSize.s,
            icon: NfIcons.refresh,
            stopId: seasonRetryStop,
            // Behind the way to the sign-in, though it was there first.
            order: openSignIn == null ? null : 1,
          );
    return isUnder
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: tokens.spacing.s12,
            children: [
              words,
              if (openSignIn != null)
                // Left and Right go from one to the other. The group around is a
                // list, which knows Up and Down alone.
                FocusGroup(
                  id: 'title-season-failed',
                  kind: FocusGroupKind.row,
                  child: Wrap(
                    spacing: tokens.spacing.s8,
                    runSpacing: tokens.spacing.s8,
                    children: [
                      NfButton(
                        label: l10n.wifiSignInOpen,
                        onPressed: openSignIn,
                        style: NfButtonStyle.tonal,
                        size: NfButtonSize.s,
                        icon: NfIcons.wifi,
                        stopId: _signInStop,
                        order: 0,
                      ),
                      ?retry,
                    ],
                  ),
                )
              else
                ?retry,
            ],
          )
        : Row(
            spacing: tokens.spacing.s12,
            children: [
              Flexible(child: words),
              ?retry,
            ],
          );
  }
}

/// The button that opens the next range, off a TV.
class _WayOn extends StatelessWidget {
  const _WayOn({
    required this.label,
    required this.order,
    required this.onPressed,
  });

  final String label;
  final int order;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final button = NfButton(
      label: label,
      onPressed: onPressed,
      style: NfButtonStyle.tonal,
      stopId: nextEpisodesStop,
      order: order,
    );
    return context.nf.device == DeviceClass.phone
        ? button
        : Align(alignment: AlignmentDirectional.centerStart, child: button);
  }
}
