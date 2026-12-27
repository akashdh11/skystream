import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfArtGround,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfOverArt,
        NfPagePill,
        NfPickerPill,
        NfPillAction,
        NfPillPicker,
        RevealPolicy;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/page_pill.dart';
import 'package:skystream/common/navigation/pill_line_end.dart';
import 'package:skystream/common/navigation/pill_line_start.dart';
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/busy_for_a_turn.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/presentation/home_header_layout.dart';
import 'package:skystream/features/profiles/profiles.dart'
    show ProfilePicture, showsProfilePicture;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The header band's focus group (Ruling 3E-14), and the status's where it has a band
/// of its own ([HomeStatusBand]).
const String _headerGroup = 'home-header';
const String _statusGroup = 'home-status';

/// The stops of Refresh, of Search and of the provider pill.
const String _refreshStop = 'home-refresh';
const String _searchStop = 'home-search';
const String _pillStop = 'home-pill';

/// The stop of the status's Verify ([HomeHeader.retryStop] is Retry's).
const String _verifyStop = 'home-status-verify';

/// The key of the status's line.
const ValueKey<String> _lineKey = ValueKey<String>('home.header.status.line');

/// What the header shows of Home's state: the pill, whether there is anybody to ask, and
/// the status over shown rows.
typedef HomeHeading = ({HomePill? pill, bool asks, HomeStatus? status});

HomeHeading homeHeadingOf(HomeViewState view) => (
  pill: view.pill,
  // Nothing is chosen, or what is chosen isn't there: nobody to ask for Home again or
  // for a search. Whatever Home can show can be searched.
  asks:
      view.pill is HomePillNamed &&
      view.body is! HomeUnavailableBody &&
      view.body is! HomeAllOffBody,
  status: _statusIn(view),
);

HomeStatus? _statusIn(HomeViewState view) => switch (view.body) {
  HomeRowsBody(:final status) => status,
  _ => null,
};

/// What the person asked Home for its titles again by, which is what shows that it runs:
/// Refresh turns, or the pull's disc does, never both.
enum HomeAsk { button, pull }

/// Where Home shows that it asks for its titles again, over the ones it has, if nobody
/// pulled: a pull shows on its own disc wherever there is one.
enum HomeLoader {
  /// On Refresh itself: a spinner turns in its place.
  button,

  /// On the disc of the pull, which comes by itself if nobody pulled: a phone held
  /// upright has no button, and a narrow window may have no room for it.
  pull,

  /// Nowhere else: in words, as the header's status. A window that has neither, as Home
  /// that shows a provider's titles while none is chosen.
  words,
}

/// Where Home shows that it loads, with [heading] over it ([HomeLoader]).
HomeLoader homeLoaderOf(
  BuildContext context,
  HomeHeaderLayout layout,
  HomeHeading heading,
) {
  final name = _nameOf(heading.pill, AppLocalizations.of(context)!);
  return _loaderOf(context, _signsOf(context, layout, heading, name));
}

HomeLoader _loaderOf(BuildContext context, HomeSigns signs) => signs.refresh
    ? HomeLoader.button
    : switch (context.nf.device) {
        DeviceClass.phone || DeviceClass.tablet => HomeLoader.pull,
        _ => HomeLoader.words,
      };

/// What [status] still has to say in words where [loader] shows a load: all but that.
HomeStatus? _inWords(HomeStatus? status, HomeLoader loader) =>
    status?.kind == HomeStatusKind.loading && loader != HomeLoader.words
    ? null
    : status;

/// Whether the header with [heading] shows a status in words, for which one that stays
/// has a line.
bool homeStatusShows(
  BuildContext context,
  HomeHeaderLayout layout,
  HomeHeading heading,
) => _inWords(heading.status, homeLoaderOf(context, layout, heading)) != null;

/// What the provider pill says of [pill], or null for no pill.
String? _nameOf(HomePill? pill, AppLocalizations l10n) => switch (pill) {
  null => null,
  HomePillNamed(:final name) => name,
  HomePillChoose() => l10n.chooseProvider,
};

/// Home's header (plan 3S, decision 9; plan 3E, Rulings 3E-13 and 3E-14), the
/// page's first sliver, with its controls where [HomeHeaderLayout] puts them for
/// the window:
///
/// - **The wordmark** ([Wordmark]), on an upright phone, and in a window as
///   narrow under the shell's pill, where the shell's gives way to it. On a
///   phone held sideways, a tablet and a desktop the shell draws one at the
///   start of its pill's line, and a TV has none.
/// - **Refresh** (`home-refresh`), while a provider is chosen and where the layout has
///   it ([HomeHeaderLayout.hasRefresh]): it asks the provider for Home again, and the
///   other devices for what they have ([onRefresh]), as a pull does on a touch screen. It
///   is the loader itself (the owner, 29 December 2026): a spinner turns in its place for
///   as long as Home loads over its titles, for one turn at least, but after a pull, whose
///   disc turns alone. A press asks for nothing more then, focus stays on it, and a screen
///   reader hears it once.
/// - **Search** (`home-search`), directly before the provider's name, while a provider
///   is chosen, still loading or not (the owner, 28 December 2026): it goes to Search
///   for a new search of that provider alone ([HomeController.searchProvider]). Where
///   the two signs and the name have too little room, [HomeHeaderLayout.signsFor] says
///   what goes: the name keeps its letters.
/// - **The provider** (`home-pill`): the chosen provider's name ([HomePillNamed]), or
///   "Choose provider" ([HomePillChoose]). It is absent when the state has none:
///   first run and safe start. Its press is [onChoose], which opens the picker. A name
///   that finds no room is cut with an ellipsis.
///
///   Where the shell has a pill at the window's top, the three stand in one pill of the
///   page's own beside it (`NfPagePill`, [HomeHeaderLayout.place]). Elsewhere Search is in
///   the provider's pill all the same, before its name (`NfPickerPill.action`), and
///   Refresh a disc before that; and on a TV both are discs, each on a ground of its own.
/// - **The picture of the open profile** ([ProfilePicture]), from two profiles on,
///   after the provider at the line's end in every form (batch 1, drawings h0 and
///   h1). The provider's name gives way to it. With one profile nothing is there.
/// - **The status,** over shown rows ([HomeRowsBody.status]): offline and update failed,
///   each with Retry; a check, naming its host, with Verify and Retry. A check with no
///   host to verify says update failed. That Home loads it says only where neither Refresh
///   nor the pull's disc shows it ([HomeLoader]). The line is one line, cut with an ellipsis, in
///   a live region that a screen reader reads when it changes. Its buttons are
///   the stops `home-status-verify` and `home-status-retry`.
///
/// ## Over the hero
///
/// While Home loads or shows rows ([overHero]) the header takes no room in the
/// scroll off a TV: the hero's box starts at the page's top, under it, and the
/// header paints over it and takes its taps first. The hero keeps its words
/// clear of it ([HomeHeaderLayout.contentTopInset]). Over a state, and on a TV,
/// the header has room of its own.
///
/// **It stays there** as the page scrolls under it, as Explore's does (the owner, 26
/// and 27 December 2026). The page's own pill does in every window that has one, over a
/// state too, and looks the same wherever the page is ([PagePillBand]); on a phone held
/// sideways it hides and comes back with the shell's, and the status with it. An upright
/// phone's header, and that of a computer's window as narrow, stays with its status
/// ([PinnedBandSliver]) wherever that leaves the page room enough
/// ([HomeHeaderLayout.stays]): bare at the page's top, and on the page's colour from the
/// first of the hero's words on. Else, and over a state, that one goes with the page.
///
/// Over the hero's art ([overArt]), whatever it is, a white backdrop or a busy
/// one, nothing has a shadow or a solid ground (the owner, 26 December 2026). **The
/// wordmark** lies bare on the shade that the hero has down to its foot
/// ([HomeHeaderLayout.wordsAboveFoot]), as the system bar's clock and signs do, which
/// have the shell's own once the page is off its top. The signs and the pill stand on a
/// see-through black where they are in no pill of the page's (`NfArtGround`), and **the
/// status,** its line and its buttons, on a darker one, as the shade is hardly there any
/// more: its words are small. Under an upright phone's header that stays, each goes over
/// to its own look as the page's colour comes.
///
/// Over the skeleton, and on a TV, no art lies under the header, and the line
/// is quieter and has no ground.
///
/// ## A status with little room
///
/// The status coming or going moves nothing else. In a wide window it has the line under
/// the pill, a band of its own that goes with the page ([HomeStatusBand]). Beside the
/// shell's pill on a
/// phone held sideways its buttons come first: the line is drawn while the room
/// they leave holds three em of its text (Rulings 3E-55(c) and 3E-59(b)), and is
/// else heard and not drawn. Where even the buttons don't fit there, as in the
/// largest text on a small phone, Retry goes, and a check has Verify alone:
/// Refresh, at the end of the same line, does what Retry does. On any other line
/// the words are drawn while there is room for one.
///
/// ## Focus
///
/// The band `home-header`, in reading order: Tab goes from the shell's pill to the
/// page's own and on to the page. It is entered on the pill, as from
/// the hero (decision 13), or on its first stop where there is no pill. While
/// focus is in it, a TV's page stays at its start.
class HomeHeader extends ConsumerStatefulWidget {
  /// The header, over the hero when [overHero], over its art when [overArt],
  /// whose pill calls [onChoose].
  const HomeHeader({
    super.key,
    required this.overHero,
    this.overArt = false,
    required this.asked,
    required this.onRefresh,
    required this.onChoose,
  });

  /// Whether a hero, or its skeleton's box, comes after the header: Home loads
  /// or shows rows. Off a TV it lies under it.
  final bool overHero;

  /// Whether that is the hero with its art: Home shows rows. Off a TV the
  /// status's line then lies on a picture.
  final bool overArt;

  /// What the person asked Home again by, for as long as that runs, else null.
  final ValueListenable<HomeAsk?> asked;

  /// Asks Home again: Refresh's press.
  final VoidCallback onRefresh;

  /// Opens the provider picker: the pill's press.
  final VoidCallback onChoose;

  /// The status's Retry.
  static const String retryStop = 'home-status-retry';

  /// The header's stops. They outlive a reload of Home's rows, which Home's
  /// screen keeps their focus memory across (Ruling 3E-59(a)).
  static const Set<String> stops = {
    _refreshStop,
    _searchStop,
    _pillStop,
    _verifyStop,
    retryStop,
    ProfilePicture.stopId,
  };

  @override
  ConsumerState<HomeHeader> createState() => _HomeHeaderState();
}

class _HomeHeaderState extends ConsumerState<HomeHeader> {
  /// Keeps the controls, and focus on one, as the page goes from a state, whose
  /// header goes with it, to a hero under a header that stays, and back.
  final _band = GlobalKey(debugLabel: "Home's header");

  @override
  Widget build(BuildContext context) {
    final layout = HomeHeaderLayout.of(
      context,
      hasPicture: showsProfilePicture(ref),
    );
    if (layout.place case final place?) {
      return _PillBand(
        layout: layout,
        place: place,
        overArt: widget.overArt,
        asked: widget.asked,
        onRefresh: widget.onRefresh,
        onChoose: widget.onChoose,
      );
    }
    final overlaps = widget.overHero && layout.overHero;
    final band = _Band(
      key: _band,
      layout: layout,
      asked: widget.asked,
      onRefresh: widget.onRefresh,
      onChoose: widget.onChoose,
      overHero: widget.overHero,
      overArt: overlaps && widget.overArt,
    );
    return overlaps && layout.stays
        ? PinnedBandSliver(
            color: context.nf.colors.base,
            fade: layout.fadeOf(context),
            overArt: widget.overArt,
            child: band,
          )
        : BandSliver(
            overlap: overlaps ? double.infinity : 0,
            child: NfArtGround(
              color: overlaps && widget.overArt ? NfOverArt.control : null,
              child: band,
            ),
          );
  }
}

/// The page's own pill, with Refresh, Search and the provider, at its [place] beside the shell's
/// ([PagePillBand]); and on a phone held sideways the status at the start of that line.
class _PillBand extends ConsumerWidget {
  const _PillBand({
    required this.layout,
    required this.place,
    required this.overArt,
    required this.asked,
    required this.onRefresh,
    required this.onChoose,
  });

  final HomeHeaderLayout layout;
  final PillLineEnd place;

  /// Whether the page shows the hero with its art.
  final bool overArt;

  final ValueListenable<HomeAsk?> asked;
  final VoidCallback onRefresh;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(homeControllerProvider.select(homeHeadingOf));
    final l10n = AppLocalizations.of(context)!;
    final name = _nameOf(header.pill, l10n);
    // The status's buttons come before the pill there ([_orderOf]).
    final order = _orderOf(layout, _refreshStop);
    final signs = _signsOf(context, layout, header, name);
    final loader = _loaderOf(context, signs);
    final status = layout.form == HomeHeaderForm.sideways
        ? _inWords(header.status, loader)
        : null;
    return _Loads(
      asked: asked,
      status: header.status,
      builder: (context, loads) => PagePillBand(
        group: _headerGroup,
        entryStopId: _pillStop,
        place: place,
        pill: name == null
            ? null
            : NfPagePill(
                style: place.style,
                most: place.most,
                order: order,
                // The one that a route is entered on while the hero, or a state's own
                // stop, is still to come: the header's first stop to be there.
                pickerFirst: true,
                actions: [
                  if (signs.refresh)
                    NfPillAction(
                      icon: NfIcons.refresh,
                      label: l10n.homeRefresh,
                      stopId: _refreshStop,
                      busy: loads,
                      onPressed: onRefresh,
                    ),
                  if (signs.search)
                    NfPillAction(
                      icon: NfIcons.search,
                      label: l10n.searchIn(inOwnDirection(context, name)),
                      stopId: _searchStop,
                      onPressed: () => _search(ref, name),
                    ),
                ],
                picker: NfPillPicker(
                  label: name,
                  icon: NfIcons.puzzle,
                  stopId: _pillStop,
                  onPressed: (_) => onChoose(),
                ),
              ),
        others: [
          if (loads && loader == HomeLoader.button)
            _loadingSaid(context, layout, top: place.top, height: place.height),
          if (layout.hasPicture)
            _pictureOf(
              layout,
              top: place.top,
              height: place.height,
              hides: true,
            ),
          if (status != null)
            _statusOf(
              context,
              ref,
              layout,
              status,
              layout.statusMost,
              overArt: overArt,
            ),
        ],
      ),
    );
  }
}

/// Builds the header's controls with whether Refresh turns, and says so: for as long as
/// what the person [asked] for by it runs, or Home loads over its titles by itself
/// ([status]), and for one turn at least. While a pull runs it doesn't: its disc turns and
/// says it.
class _Loads extends StatelessWidget {
  const _Loads({
    required this.asked,
    required this.status,
    required this.builder,
  });

  final ValueListenable<HomeAsk?> asked;
  final HomeStatus? status;
  final Widget Function(BuildContext context, bool loads) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: asked,
    builder: (context, asked, _) {
      final pulled = asked == HomeAsk.pull;
      return BusyForATurn(
        busy:
            !pulled &&
            (asked != null || status?.kind == HomeStatusKind.loading),
        // Not to the end of a turn that a press began, either.
        builder: (context, loads) => builder(context, loads && !pulled),
      );
    },
  );
}

/// What stands in the header, each by its key: the loader's word and the status come and
/// go beside the controls, which must stay the ones they are. By its place alone the word
/// would take theirs, and they would be built anew, without the focus for a frame.
enum _Part { said, controls, picture, status }

/// What a screen reader hears as Refresh begins to turn, at the start of its line, which
/// is [top] down the page and [height] high, out of the way of what is there.
Widget _loadingSaid(
  BuildContext context,
  HomeHeaderLayout layout, {
  required double top,
  required double height,
}) {
  final gap = homeStatusGapOf(context.nf);
  return PositionedDirectional(
    key: const ValueKey(_Part.said),
    top: top,
    start: layout.sides.start - gap,
    height: height,
    child: Semantics(
      container: true,
      liveRegion: true,
      label: AppLocalizations.of(context)!.loading,
      child: SizedBox(width: gap),
    ),
  );
}

/// The room that Home's header takes under a page's own pill, which takes none itself
/// ([HomeHeaderLayout.place]), as the sliver after it.
///
/// Over the hero ([overHero]) it takes none either, and in a wide window it holds the
/// status, on the line under the pill: a band of its own, `home-status`, which goes with
/// the page. Tab comes to it after the pill. Over a state it is as high as the header
/// reaches.
class HomeStatusBand extends ConsumerWidget {
  /// The band after the header, over the hero when [overHero], over its art when
  /// [overArt].
  const HomeStatusBand({
    super.key,
    required this.overHero,
    required this.overArt,
  });

  /// See [HomeHeader.overHero].
  final bool overHero;

  /// See [HomeHeader.overArt].
  final bool overArt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = HomeHeaderLayout.of(
      context,
      hasPicture: showsProfilePicture(ref),
    );
    final header = layout.form == HomeHeaderForm.wide && overHero
        ? ref.watch(homeControllerProvider.select(homeHeadingOf))
        : null;
    final status = header == null
        ? null
        : _inWords(header.status, homeLoaderOf(context, layout, header));
    return BandSliver(
      overlap: overHero ? double.infinity : 0,
      child: status == null
          ? SizedBox(height: overHero ? 0 : layout.stateExtent)
          : FocusTraversalOrder(
              order: const NumericFocusOrder(1),
              child: FocusGroup(
                id: _statusGroup,
                kind: FocusGroupKind.band,
                entry: FocusEntry.first,
                bandReveal: const RevealPolicy.pageStart(),
                // Below the pill, so that Down from there finds it.
                coveredTop: layout.place!.foot,
                child: SizedBox(
                  height: layout.extent,
                  child: Stack(
                    children: [
                      _statusOf(
                        context,
                        ref,
                        layout,
                        status,
                        layout.statusMost,
                        overArt: overArt,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

void _search(WidgetRef ref, String name) =>
    ref.read(homeControllerProvider.notifier).searchProvider(name);

/// The signs before the provider's [name]: none while there is nobody to ask.
HomeSigns _signsOf(
  BuildContext context,
  HomeHeaderLayout layout,
  HomeHeading header,
  String? name,
) => name != null && header.asks
    ? layout.signsFor(context, name)
    : const (refresh: false, search: false);

/// The header's controls and its status, where [layout] puts them, as high as it
/// says: an upright phone's, and a TV's.
class _Band extends ConsumerWidget {
  const _Band({
    super.key,
    required this.layout,
    required this.asked,
    required this.onRefresh,
    required this.onChoose,
    required this.overHero,
    required this.overArt,
  });

  final HomeHeaderLayout layout;

  final ValueListenable<HomeAsk?> asked;
  final VoidCallback onRefresh;
  final VoidCallback onChoose;

  /// Whether a hero, or its skeleton's box, comes after the header.
  final bool overHero;

  /// Whether the header lies over the hero's art.
  final bool overArt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(homeControllerProvider.select(homeHeadingOf));
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final sides = layout.sides;
    final gap = controlsGapOf(context);
    final name = _nameOf(header.pill, l10n);
    final signs = _signsOf(context, layout, header, name);
    final loader = _loaderOf(context, signs);
    final status = _inWords(header.status, loader);
    final search = signs.search && name != null
        ? NfPillAction(
            icon: NfIcons.search,
            label: l10n.searchIn(inOwnDirection(context, name)),
            stopId: _searchStop,
            onPressed: () => _search(ref, name),
          )
        : null;
    final inPill = layout.searchIsInPill ? search : null;
    // Laid from its end, so that the pill is the header's first stop to be there:
    // the one a route is entered on while the hero, or a state's own stop, is
    // still to come. The keys go by [_orderOf], as the header reads.
    Widget controlsOf({required bool loads}) => Row(
      textDirection: switch (Directionality.of(context)) {
        TextDirection.ltr => TextDirection.rtl,
        TextDirection.rtl => TextDirection.ltr,
      },
      mainAxisSize: MainAxisSize.min,
      children: [
        if (name != null)
          Flexible(
            child: NfPickerPill(
              label: name,
              action: inPill,
              onPressed: onChoose,
              stopId: _pillStop,
              order: _orderOf(layout, inPill?.stopId ?? _pillStop),
            ),
          ),
        if (search != null && inPill == null) ...[
          SizedBox(width: gap),
          NfIconButton(
            icon: search.icon,
            tooltip: search.label,
            style: NfIconButtonStyle.floating,
            stopId: search.stopId,
            order: _orderOf(layout, _searchStop),
            onPressed: search.onPressed,
          ),
        ],
        if (signs.refresh) ...[
          SizedBox(width: gap),
          NfIconButton(
            icon: NfIcons.refresh,
            tooltip: l10n.homeRefresh,
            style: NfIconButtonStyle.floating,
            stopId: _refreshStop,
            order: _orderOf(layout, _refreshStop),
            busy: loads,
            onPressed: onRefresh,
          ),
        ],
      ],
    );
    // How wide the signs and the pill may be, and the status. On one line they
    // share, the pill's name gives way until the status can say something, and
    // the status has what they leave.
    var controlsMost = layout.controlsMost;
    var statusMost = layout.statusMost;
    if (layout.sharesLine && status != null && name != null) {
      final apart = tokens.spacing.s16;
      final wanted = layout.controlsOf(context, name, signs);
      controlsMost = math.min(
        wanted,
        math.max(
          controlsLeastOf(context, discs: 2),
          statusMost - apart - homeStatusLeastOf(context),
        ),
      );
      statusMost = math.max(0, statusMost - controlsMost - apart);
    }
    // The wordmark gives its name wherever that would take letters from the provider's.
    final markOnly =
        name != null &&
        Wordmark.widthOf(context) +
                tokens.spacing.s8 +
                layout.controlsOf(context, name, signs) >
            layout.controlsMost;
    return _Loads(
      asked: asked,
      status: header.status,
      builder: (context, loads) {
        final controls = controlsOf(loads: loads);
        final band = FocusGroup(
          id: _headerGroup,
          kind: FocusGroupKind.band,
          entry: FocusEntry.first,
          entryStopId: _pillStop,
          bandReveal: const RevealPolicy.pageStart(),
          staysOver: overHero && layout.stays,
          child: Stack(
            children: [
              if (loads && loader == HomeLoader.button)
                _loadingSaid(
                  context,
                  layout,
                  top: layout.top,
                  height: layout.line,
                ),
              if (layout.form == HomeHeaderForm.title)
                PositionedDirectional(
                  key: const ValueKey(_Part.controls),
                  top: layout.top,
                  start: sides.start,
                  end: sides.end + layout.pictureRoom,
                  height: layout.line,
                  child: Row(
                    children: [
                      // Under a top pill too, in a split screen: one is enough.
                      TakesPillLineStart(
                        takes: true,
                        child: Wordmark(markOnly: markOnly),
                      ),
                      SizedBox(width: tokens.spacing.s8),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: controls,
                        ),
                      ),
                    ],
                  ),
                )
              else
                PositionedDirectional(
                  key: const ValueKey(_Part.controls),
                  top: layout.top,
                  end: sides.end + layout.pictureRoom,
                  height: layout.line,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: controlsMost),
                    child: controls,
                  ),
                ),
              if (layout.hasPicture)
                _pictureOf(layout, top: layout.top, height: layout.line),
              if (status != null)
                _statusOf(
                  context,
                  ref,
                  layout,
                  status,
                  statusMost,
                  overArt: overArt,
                ),
            ],
          ),
        );
        return SizedBox(
          height: overHero
              ? layout.extentWith(status: status != null)
              : layout.stateExtent,
          child: band,
        );
      },
    );
  }
}

/// The picture of the open profile, at the end of the line [top] down the page and
/// [height] high, which the rest of the line leaves free
/// ([HomeHeaderLayout.pictureRoom]). It [hides] with the shell's pill where that is
/// the pill's line. It comes after the provider's pill, which stays the first stop
/// to be there.
Widget _pictureOf(
  HomeHeaderLayout layout, {
  required double top,
  required double height,
  bool hides = false,
}) {
  final picture = Center(
    child: ProfilePicture(order: _orderOf(layout, ProfilePicture.stopId)),
  );
  return PositionedDirectional(
    key: const ValueKey(_Part.picture),
    top: top,
    end: layout.sides.end,
    height: height,
    child: hides ? GoesWithShellPill(child: picture) : picture,
  );
}

/// The status, at most [room] wide, at its place on its line: its words, cut
/// with an ellipsis to the room its buttons leave, then Verify for a check with
/// its host, and Retry.
Widget _statusOf(
  BuildContext context,
  WidgetRef ref,
  HomeHeaderLayout layout,
  HomeStatus status,
  double room, {
  required bool overArt,
}) {
  final l10n = AppLocalizations.of(context)!;
  final tokens = context.nf;
  final gap = homeStatusGapOf(tokens);
  final host = status.host;
  final check = status.kind == HomeStatusKind.check && host != null;
  final controller = ref.read(homeControllerProvider.notifier);
  // See "A status with little room".
  final tight = layout.form == HomeHeaderForm.sideways;
  // How wide the buttons are, Retry's where it is one of them. While it loads
  // there is nothing to retry.
  final loading = status.kind == HomeStatusKind.loading;
  final both = loading ? 0.0 : homeStatusButtonsWidthOf(context, verify: check);
  final retries = !loading && (!tight || both <= room);
  final buttons = switch ((retries, check)) {
    (true, _) => both,
    (false, true) =>
      both - homeStatusButtonsWidthOf(context, verify: false) - gap,
    (false, false) => 0.0,
  };
  final em = MediaQuery.textScalerOf(context)
      .scale(tokens.typography.body.fontSize!);
  final left =
      room -
      buttons -
      (buttons > 0 ? gap : 0) -
      (overArt ? homeStatusPadding(tokens) : 0);
  final drawn = left >= (tight ? 3 * em : 0);
  final gives = buttons > room;
  final text = switch (status.kind) {
    HomeStatusKind.loading => l10n.loading,
    HomeStatusKind.offline => l10n.homeOfflineSaved,
    HomeStatusKind.check when check => l10n.checkLineNeedsYou(host),
    HomeStatusKind.check ||
    HomeStatusKind.updateFailed => l10n.homeUpdateFailedSaved,
  };
  final atStart = layout.statusAtStart;
  // A line that isn't drawn keeps a box the gap wide, before the buttons and
  // out of their way, as the semantics tree drops a node with no room.
  final silent = drawn ? 0.0 : gap;
  final row = Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (drawn) ...[
        Flexible(
          child: Builder(
            builder: (context) =>
                _lineOf(context, layout, text, overArt: overArt),
          ),
        ),
        if (check || retries) SizedBox(width: gap),
      ] else
        Semantics(
          liveRegion: true,
          label: text,
          child: SizedBox(width: gap, height: layout.line),
        ),
      if (check) ...[
        _button(
          layout,
          l10n.clearanceVerify,
          _verifyStop,
          () => unawaited(controller.verify(host)),
          gives: gives,
        ),
        if (retries) SizedBox(width: gap),
      ],
      if (retries)
        _button(
          layout,
          l10n.retry,
          HomeHeader.retryStop,
          controller.retry,
          gives: gives,
        ),
    ],
  );
  final line = ConstrainedBox(
    constraints: BoxConstraints(maxWidth: room + silent),
    // Its look goes with the scroll, and its row stays as it was built.
    child: Builder(
      builder: (context) => NfArtGround(
        color: overArt ? NfOverArt.ground : null,
        // Beside or under the page's own pill no colour comes.
        own: layout.place == null ? NfArtGround.ownIn(context) : 0,
        child: row,
      ),
    ),
  );
  return PositionedDirectional(
    key: const ValueKey(_Part.status),
    top: layout.statusTop,
    start: atStart ? layout.sides.start - silent : null,
    end: atStart ? null : layout.sides.end,
    height: layout.line,
    // Sideways that is where the shell has its wordmark, on the line that hides with
    // its pill.
    child: tight
        ? TakesPillLineStart(
            takes: drawn || check || retries,
            child: GoesWithShellPill(child: line),
          )
        : line,
  );
}

/// The place of the stop [id] among the header's, by which Left, Right and Tab
/// go: as one reads, the status's buttons before Refresh, Search, the pill and the
/// picture where the status starts their line, else after them.
int _orderOf(HomeHeaderLayout layout, String id) {
  final (:status, :controls) = layout.statusAtStart
      ? (status: 0, controls: 2)
      : (status: 4, controls: 0);
  return switch (id) {
    _verifyStop => status,
    HomeHeader.retryStop => status + 1,
    _refreshStop => controls,
    _searchStop => controls + 1,
    ProfilePicture.stopId => controls + 3,
    _ => controls + 2,
  };
}

/// One of the status's buttons: whole, as the line gives way to it, but where
/// the room holds not even the buttons and it [gives] way itself.
Widget _button(
  HomeHeaderLayout layout,
  String label,
  String stopId,
  VoidCallback onPressed, {
  required bool gives,
}) {
  final button = NfButton(
    label: label,
    onPressed: onPressed,
    style: NfButtonStyle.tonal,
    size: NfButtonSize.s,
    stopId: stopId,
    order: _orderOf(layout, stopId),
  );
  return gives ? Flexible(child: button) : button;
}

/// The status's line, [text]: one line, cut with an ellipsis, in a live region
/// that reads it whole when it changes. Over the hero's art it is as bright as
/// the wordmark, on a see-through black inside the line's height at any text
/// scale.
Widget _lineOf(
  BuildContext context,
  HomeHeaderLayout layout,
  String text, {
  required bool overArt,
}) {
  final tokens = context.nf;
  final words = Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    style: tokens.typography.body.copyWith(
      color: overArt ? tokens.colors.text1 : tokens.colors.text2,
      decoration: TextDecoration.none,
    ),
  );
  return Semantics(
    liveRegion: true,
    child: DecoratedBox(
      key: _lineKey,
      decoration: ShapeDecoration(
        color: NfArtGround.fillIn(context, null),
        shape: const StadiumBorder(),
      ),
      child: overArt
          ? Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: homeStatusPadding(tokens) / 2,
                vertical: math.max(
                  0,
                  math.min(
                    tokens.spacing.s4,
                    (layout.line - homeStatusLineOf(context)) / 2,
                  ),
                ),
              ),
              child: words,
            )
          : words,
    ),
  );
}
