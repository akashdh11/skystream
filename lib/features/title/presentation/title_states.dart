/// What a title page says while it has no title to show, or nothing to play in
/// it, and what it offers (plan 4B, 4B-R11 and Task 4B-6). One place for every
/// layout: a layout decides only where it stands.
library;

import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfAction,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfEmptyState,
        NfIcons;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        MultimediaContentType,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:skystream/common/extensions/title_service.dart'
    show AniListNoSources;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/l10n/site_check_text.dart'
    show siteCheckHostOf;
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/features/title/application/title_checks.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/presentation/episode_section.dart'
    show EpisodeSkeletons;
import 'package:skystream/features/title/presentation/on_art.dart'
    show quietUnderButtons;
import 'package:skystream/features/title/presentation/season_chips.dart'
    show SeasonTilePlaces;
import 'package:skystream/features/title/presentation/title_auto_play.dart'
    show KeepsAutoPlay;
import 'package:skystream/features/title/presentation/title_facts.dart'
    show providerNameOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a page offers to do about what it says.
enum TitleOffer {
  /// Loads the title anew.
  retry('title-retry'),

  /// Shows the site's check to the person.
  verify('title-verify'),

  /// To the title's own extensions in Settings.
  extensions('title-extensions'),

  /// To the Stremio add-ons there are to add.
  addons('title-addons'),

  /// To what plays without a network.
  downloads('title-downloads'),

  /// To the sign-in that the Wi-Fi wants.
  signIn('title-sign-in'),

  /// Asks for a TMDB key.
  tmdbKey('title-key');

  const TitleOffer(this.stop);

  /// The focus stop of its button.
  final String stop;

  String labelOf(AppLocalizations l10n) => switch (this) {
    retry => l10n.retry,
    verify => l10n.clearanceVerify,
    extensions => l10n.goToExtensions,
    addons => l10n.gridManageAddons,
    downloads => l10n.goToDownloads,
    signIn => l10n.wifiSignInOpen,
    tmdbKey => l10n.accountTmdbEnter,
  };
}

/// One sentence that says what is the matter, and what can be done about it, the
/// main thing first. Nothing is offered that can't help.
@immutable
final class TitleNotice {
  const TitleNotice(
    this.icon,
    this.text, {
    this.isError = false,
    this.offers = const [],
  });

  final IconData icon;
  final String text;
  final bool isError;
  final List<TitleOffer> offers;

  @override
  bool operator ==(Object other) =>
      other is TitleNotice &&
      other.icon == icon &&
      other.text == text &&
      other.isError == isError &&
      listEquals(other.offers, offers);

  @override
  int get hashCode => Object.hash(icon, text, isError, Object.hashAll(offers));

  @override
  String toString() => 'TitleNotice($text, ${offers.map((it) => it.name)})';
}

/// What the page of [target] says of [load], or null while there is a title, or
/// one may still come. One that ended at [check] says that ([checkEndedAt]).
/// Where something of the title [isSaved], the way to it is offered last,
/// whatever the reason: that plays without the title's details. One that a
/// sign-in may help ([mayWantSignIn]) says that the Wi-Fi [wantsSignIn], where it
/// does.
TitleNotice? titleNoticeOf(
  TitleViewState load,
  TitleTarget target,
  AppLocalizations l10n, {
  bool isSaved = false,
  bool wantsSignIn = false,
  SearchCheck? check,
}) {
  final notice = wantsSignIn
      ? TitleNotice(
          NfIcons.wifi,
          l10n.wifiSignInTitle,
          isError: true,
          offers: const [TitleOffer.signIn, TitleOffer.retry],
        )
      : _noticeOf(load, target, l10n, check);
  if (!isSaved ||
      notice == null ||
      notice.offers.contains(TitleOffer.downloads)) {
    return notice;
  }
  return TitleNotice(
    notice.icon,
    notice.text,
    isError: notice.isError,
    offers: [...notice.offers, TitleOffer.downloads],
  );
}

/// What the page of [target] says while the title stands in as it was saved, where
/// [instead] says how the load of the title itself stands: that the device is offline,
/// that it loads, or why it didn't come. It offers one thing at most, the first that
/// helps: what is there plays without it.
TitleNotice savedNoticeOf(
  TitleViewState instead,
  TitleTarget target,
  AppLocalizations l10n, {
  bool wantsSignIn = false,
  SearchCheck? check,
}) {
  if (instead case TitleFailed(isOffline: true)) {
    return TitleNotice(
      NfIcons.wifiOff,
      l10n.titleOfflineSaved,
      offers: const [TitleOffer.retry],
    );
  }
  final notice = titleNoticeOf(
    instead,
    target,
    l10n,
    wantsSignIn: wantsSignIn,
    check: check,
  );
  return notice == null
      ? TitleNotice(NfIcons.download, l10n.loading)
      : TitleNotice(
          notice.icon,
          notice.text,
          isError: notice.isError,
          offers: notice.offers.take(1).toList(growable: false),
        );
}

/// Whether [load] brought no title although the device has a connection, for a
/// reason that a Wi-Fi's sign-in can lie behind: such a Wi-Fi answers with its own
/// page, in which an extension finds nothing. One that ended at [check] has
/// reached the site.
bool mayWantSignIn(TitleViewState load, SearchCheck? check) => switch (load) {
  TitleNotDescribed() => true,
  TitleFailed(isOffline: false, :final problem) =>
    check == null &&
        switch (problem.kind) {
          ExtensionProblemKind.siteCheck ||
          ExtensionProblemKind.passwordLost ||
          ExtensionProblemKind.passwordShut ||
          ExtensionProblemKind.notHandled => false,
          _ => true,
        },
  _ => false,
};

TitleNotice? _noticeOf(
  TitleViewState load,
  TitleTarget target,
  AppLocalizations l10n,
  SearchCheck? check,
) => switch (load) {
  TitleLoading() || TitleWaiting() || TitleLoaded() => null,
  TitleFailed(isOffline: true) => TitleNotice(
    NfIcons.wifiOff,
    l10n.youreOffline,
    isError: true,
    offers: const [TitleOffer.retry, TitleOffer.downloads],
  ),
  TitleFailed() when check != null => TitleNotice(
    NfIcons.alert,
    l10n.checkLineNeedsYou(siteCheckHostOf(check.host)),
    isError: true,
    // The box of the checks has its Verify.
    offers: const [TitleOffer.retry],
  ),
  TitleFailed(:final problem) => TitleNotice(
    NfIcons.alert,
    extensionProblemText(l10n, problem),
    isError: true,
    offers: [
      if (problem.kind == ExtensionProblemKind.siteCheck) TitleOffer.verify,
      TitleOffer.retry,
    ],
  ),
  // No details came, worded by the target (Ruling 3K-13).
  TitleNotDescribed() => TitleNotice(
    NfIcons.film,
    switch (target) {
      TmdbTitle() || AniListTitle() => l10n.titleNoDetails,
      ProviderTitle() || StremioTitle() => l10n.titleNotDescribed,
    },
    offers: const [TitleOffer.retry],
  ),
  // The title loads by itself once its extension is there again: a Retry would
  // change nothing.
  TitleMissing() => TitleNotice(
    NfIcons.puzzle,
    l10n.titleMissing,
    offers: const [TitleOffer.extensions],
  ),
  TitleExtensionFailed() => TitleNotice(
    NfIcons.puzzle,
    l10n.titleExtensionFailed,
    isError: true,
    offers: const [TitleOffer.extensions],
  ),
  TitleOffThisLaunch() => TitleNotice(
    NfIcons.puzzle,
    l10n.extensionsOffThisLaunch,
  ),
  // Nothing can be retried until the key changes: then it loads by itself.
  TitleNeedsTmdbKey(:final refused) => TitleNotice(
    refused ? NfIcons.alert : NfIcons.info,
    refused ? l10n.titleTmdbKeyRefused : l10n.titleNeedsTmdbKey,
    isError: refused,
    offers: const [TitleOffer.tmdbKey],
  ),
};

/// What the page says of a series that came without an episode.
TitleNotice noEpisodesNotice(AppLocalizations l10n) => TitleNotice(
  NfIcons.film,
  l10n.noEpisodesFound,
  offers: const [TitleOffer.retry],
);

/// What the page of an anime says in the place of its episodes, which come from
/// TMDB, when it has none because of [why].
TitleNotice noEpisodesBecause(AppLocalizations l10n, AniListNoSources why) =>
    TitleNotice(
      NfIcons.film,
      switch (why) {
        AniListNoSources.notLinked => l10n.titleNoEpisodesNotLinked,
        AniListNoSources.needsTmdbKey => l10n.titleNoEpisodesNeedsKey,
        AniListNoSources.tmdbKeyRefused => l10n.titleNoEpisodesKeyRefused,
        AniListNoSources.tmdbUnreachable => l10n.titleNoEpisodesUnreachable,
      },
      offers: switch (why) {
        AniListNoSources.notLinked => const [],
        AniListNoSources.needsTmdbKey ||
        AniListNoSources.tmdbKeyRefused => const [TitleOffer.tmdbKey],
        AniListNoSources.tmdbUnreachable => const [TitleOffer.retry],
      },
    );

/// Whether a page that loads keeps the room of a series' episodes: as its card,
/// or its address, says that it is one.
bool isSeriesToCome(TitleTarget target, TitleViewState load) =>
    switch (load.seed?.item.type) {
      null => target is TmdbTitle && target.kind == TmdbKind.tv,
      MultimediaContentType.series || MultimediaContentType.anime => true,
      _ => false,
    };

/// What stands in the place of what there is to play, as slivers: while the page
/// loads, still grey places, and over them why it takes longer; and once it is
/// known that there is no title, or nothing to play in it, [notice], in the
/// middle of the room that is left.
///
/// The site checks that the load has met show here too ([SiteChecksBox]). When
/// it ended in one, they stand in the place of the sentence, over what else it
/// offers. When it ended for another reason they stand over that sentence: a row
/// can be about another request, or about earlier.
///
/// A screen reader hears a new sentence without being asked for it: while the
/// page loads, and with the sites' box, from the slot's own node, and a [notice]
/// from the node that holds its words (plan 7C). Android and iOS say a live node
/// that is new as well as one that changes.
class TitleSlot extends ConsumerWidget {
  const TitleSlot({
    super.key,
    required this.page,
    required this.load,
    required this.notice,
    required this.gutter,
    required this.foot,
    this.hasSeasonTiles = false,
    this.isLast = true,
    required this.onOffer,
  });

  final TitlePageKey page;
  final TitleViewState load;

  /// What the page says, or null while it loads.
  final TitleNotice? notice;

  /// The room at each side.
  final EdgeInsetsDirectional gutter;

  /// The room at the page's foot, under all of it.
  final double foot;

  /// Whether a TMDB series shows its seasons here by their posters. Their places
  /// are kept while it loads: they reach into the first screen of a high phone and
  /// of a tablet (4B-R3). A series that has chips instead comes up by the rest.
  final bool hasSeasonTiles;

  /// Whether nothing stands under it: it then takes what is left of the page, its
  /// foot too.
  final bool isLast;

  final ValueChanged<TitleOffer> onOffer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final load = this.load, notice = this.notice;
    final gap = context.nf.spacing.s24;
    final (:rows, :isOpen) = ref.watch(page.checks);
    if (load case TitleFailed(isOffline: true)) {
      // Watched, and never built again for it: only what a widget watches rests
      // while the page is covered.
      ref.watch(page.waitsForNetwork.select((_) => null));
    }
    final isLoading = notice == null;
    final hasBox = hasChecksBox(load, notice, rows);
    final isAtCheck =
        load is TitleFailed &&
            load.problem.kind == ExtensionProblemKind.siteCheck ||
        checkEndedAt(load, rows) != null;
    final hasRows = isLoading && isSeriesToCome(page.target, load);
    return SliverMainAxisGroup(
      slivers: [
        if (hasRows && hasSeasonTiles && page.target is TmdbTitle)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: gap),
              child: const SeasonTilePlaces(),
            ),
          ),
        FillRemainingSliver(
          fills: !isLoading && isLast,
          child: Padding(
            padding: gutter.add(
              EdgeInsets.only(
                top: gap,
                bottom: hasRows
                    ? gap
                    : isLast
                    ? foot
                    : 0,
              ),
            ),
            child: Semantics(
              container: true,
              // A notice says itself, in a node of its own.
              liveRegion: hasBox || notice == null,
              // The box and its rows are nodes of their own, and nothing of them
              // is said by itself.
              label: hasBox
                  ? siteChecksLineOf(AppLocalizations.of(context)!, rows)
                  : null,
              child: ConstrainedBox(
                // A node without room is left out of the tree.
                constraints: const BoxConstraints(minHeight: 1),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [
                    if (hasBox)
                      TitleChecksBox(page: page, rows: rows, isOpen: isOpen),
                    if (notice == null)
                      if (hasBox)
                        const SizedBox.shrink()
                      else
                        TitleSlowLine(isWaiting: load is TitleWaiting)
                    else if (hasBox && isAtCheck)
                      Center(
                        child: _UnderChecks(
                          offers: notice.offers,
                          onOffer: onOffer,
                        ),
                      )
                    else
                      Center(
                        child: _Block(notice: notice, onOffer: onOffer),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (hasRows) ...[
          const EpisodeSkeletons(),
          SliverToBoxAdapter(child: SizedBox(height: foot)),
        ],
      ],
    );
  }
}

/// The place of the text about a TMDB or an AniList title, until that is here:
/// [child], still grey lines; and once it is known that none comes, [notice] and
/// what it offers. The page's first button, and its sources, which are asked for by
/// name alone, stay as they are (plan 4D, 4D-R5).
///
/// It is as high as those lines, or higher where a sentence needs it. A screen
/// reader hears the sentence as it comes ([TitleSlot]).
class TitleTextPlace extends StatelessWidget {
  const TitleTextPlace({
    super.key,
    required this.notice,
    required this.height,
    required this.onOffer,
    required this.child,
  });

  final TitleNotice? notice;
  final double height;
  final ValueChanged<TitleOffer> onOffer;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: math.max(1, height),
        minWidth: double.infinity,
      ),
      child: switch (notice) {
        null => child,
        final notice => LayoutBuilder(
          builder: (context, room) => _said(context, notice, room.maxWidth),
        ),
      },
    ),
  );

  Widget _said(BuildContext context, TitleNotice notice, double width) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    final text = Text(
      notice.text,
      key: const ValueKey<String>('title-notice'),
      style: context.nf.typography.body.copyWith(
        color: context.nf.colors.text1,
      ),
    );
    if (notice.offers.isEmpty) return text;
    final buttons = TitleOffers(offers: notice.offers, onOffer: onOffer);
    final room = [
      for (final offer in notice.offers)
        NfButton.widthOf(context, offer.labelOf(l10n), size: NfButtonSize.s) +
            spacing.s12,
    ].fold(0.0, (sum, it) => sum + it);
    // Right beside the sentence, where that keeps more than half of the line; at
    // the top of the place, which can be higher.
    return room <= width / 2
        ? Align(
            alignment: AlignmentDirectional.topStart,
            child: Row(
              spacing: spacing.s12,
              children: [
                Flexible(child: text),
                buttons,
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: spacing.s8,
            children: [text, buttons],
          );
  }
}

/// The small buttons of what a page offers beside its sentence.
class TitleOffers extends StatelessWidget {
  const TitleOffers({super.key, required this.offers, required this.onOffer});

  final List<TitleOffer> offers;
  final ValueChanged<TitleOffer> onOffer;

  @override
  Widget build(BuildContext context) {
    final gap = context.nf.spacing.s12;
    return FocusGroup(
      id: 'title-offers',
      kind: FocusGroupKind.row,
      leavesAtEnd: true,
      // Under the page's buttons, and over its sources; over the buttons on a TV.
      order: context.nf.device == DeviceClass.tv ? -3 : -2,
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (index, offer) in offers.indexed)
            NfButton(
              // A press that began on another button is none on this one.
              key: ValueKey<String>(offer.stop),
              label: offer.labelOf(AppLocalizations.of(context)!),
              size: NfButtonSize.s,
              onPressed: () => onOffer(offer),
              stopId: offer.stop,
              order: index,
            ),
        ],
      ),
    );
  }
}

/// Whether the page shows the site checks that its load has met: while it loads,
/// all of them, and once it has ended without a title, [notice], those with
/// something left to do. One that refuses the app ([isShut]) shows too where the
/// load failed: the sentence alone wouldn't say so. Without a network nothing can
/// be done for a site, and the page says that instead.
bool hasChecksBox(
  TitleViewState load,
  TitleNotice? notice,
  List<SearchCheck> rows,
) => switch (load) {
  _ when notice == null => rows.isNotEmpty,
  TitleFailed(isOffline: true) => false,
  TitleFailed() => rows.any(
    (row) => row.wantsPerson || row.pending || isShut(row),
  ),
  _ => rows.any((row) => row.wantsPerson || row.pending),
};

/// How long a load may take before the page says that it takes longer.
const _longLoad = Duration(seconds: 8);

/// Why the page still loads: that its extension is still starting ([isWaiting]),
/// from the start, or that it takes longer than usual, after [_longLoad]. Nothing
/// until then.
class TitleSlowLine extends StatefulWidget {
  const TitleSlowLine({super.key, required this.isWaiting});

  final bool isWaiting;

  @override
  State<TitleSlowLine> createState() => _SlowState();
}

class _SlowState extends State<TitleSlowLine> {
  Timer? _timer;
  bool _isLong = false;

  void _start() {
    _timer?.cancel();
    _timer = widget.isWaiting
        ? null
        : Timer(_longLoad, () => setState(() => _isLong = true));
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(TitleSlowLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Its extension has started, and is asked for the title now.
    if (oldWidget.isWaiting != widget.isWaiting) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    if (!widget.isWaiting && !_isLong) return const SizedBox.shrink();
    return Text(
      widget.isWaiting ? l10n.titleWaiting : l10n.titleStillLoading,
      key: const ValueKey<String>('title-slow'),
      style: tokens.typography.body.copyWith(color: quietUnderButtons(context)),
    );
  }
}

/// The id of the box of site checks, which its stops begin with.
const _checksId = 'title-checks';

/// The stop of Verify in that box.
const titleChecksVerifyStop = 'title-checks.verify';

/// Whether [stop] is in the box of the site checks.
bool isTitleChecksStop(String stop) => stop.startsWith('$_checksId.');

/// The site checks the load has met, in the app's one box for them.
class TitleChecksBox extends ConsumerWidget {
  const TitleChecksBox({
    super.key,
    required this.page,
    required this.rows,
    required this.isOpen,
  });

  final TitlePageKey page;
  final List<SearchCheck> rows;
  final bool isOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checks = ref.read(page.checks.notifier);
    final name = ref.watch(
      searchableProvidersProvider.select(
        (view) => providerNameOf(view.value, page.target),
      ),
    );
    return KeepsAutoPlay(
      child: LayoutBuilder(
        builder: (context, room) => SiteChecksBox(
          groupId: _checksId,
          rows: rows,
          open: isOpen,
          names: {titleChecksSection: ?name, ...checks.addonNames()},
          width: room.maxWidth,
          onOpen: checks.open,
          onVerify: (host) => unawaited(checks.verify(host)),
          onVerifyAll: () =>
              checks.verifyAll(stands: () => siteChecksStillShow(context)),
          onUnsilence: checks.unsilence,
        ),
      ),
    );
  }
}

/// What a page [offers] under the box of the site checks that its load ended in:
/// all but Verify, which the box has for each site.
class _UnderChecks extends StatelessWidget {
  const _UnderChecks({required this.offers, required this.onOffer});

  final List<TitleOffer> offers;
  final ValueChanged<TitleOffer> onOffer;

  @override
  Widget build(BuildContext context) => NfEmptyState.actionsOf(context, [
    for (final offer in offers)
      if (offer != TitleOffer.verify)
        NfButton(
          key: ValueKey<String>(offer.stop),
          label: offer.labelOf(AppLocalizations.of(context)!),
          onPressed: () => onOffer(offer),
          style: NfButtonStyle.tonal,
          size: NfButtonSize.l,
          labelLines: NfEmptyState.buttonLines,
          stopId: offer.stop,
        ),
  ]);
}

/// [notice] as the kit's empty state. The page names a TV's first stop itself.
class _Block extends StatelessWidget {
  const _Block({required this.notice, required this.onOffer});

  final TitleNotice notice;
  final ValueChanged<TitleOffer> onOffer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final offers = notice.offers;
    NfAction? actionOf(TitleOffer? offer) => offer == null
        ? null
        : NfAction(
            label: offer.labelOf(l10n),
            onPressed: () => onOffer(offer),
            stopId: offer.stop,
          );
    return NfEmptyState(
      // Its buttons are other ones when the first is.
      key: ValueKey<String?>(offers.firstOrNull?.stop),
      live: true,
      claimFocus: false,
      icon: notice.icon,
      title: notice.text,
      error: notice.isError,
      primary: actionOf(offers.firstOrNull),
      secondary: actionOf(offers.elementAtOrNull(1)),
      tertiary: actionOf(offers.elementAtOrNull(2)),
    );
  }
}
