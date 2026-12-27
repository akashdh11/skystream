/// The room beside the shell's pill at the top of the window, for a page that
/// puts a control of its own on the pill's line, and where on that line the pill stands.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        NavChrome,
        NfContext,
        NfIcons,
        NfNavItem,
        NfPagePill,
        NfTopPill,
        NfTopPillStyle;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How wide the room is before the shell's pill at the top of the page of [context],
/// from the window's edge to 8 dp short of the pill: the icon pill of a tablet, the
/// labelled one of a large window, or a sideways phone's (`NavChrome.landscapeTopPill`,
/// Ruling 3E-37(b)). Below 0 where a labelled pill in large text is wider than the
/// window, and the whole width where no pill lies at the top. The app's name stands in
/// it, and Home's status on a sideways phone (plan 3S, decision 9).
double beforeTopPill(BuildContext context) {
  final beside = _besidePill(context);
  return beside - _shiftIn(context, beside);
}

/// How wide the room is after that pill: Home's Refresh and provider pill stand in it,
/// and Explore's Search, Filters and source (`PillLineEnd`).
double afterTopPill(BuildContext context) {
  final beside = _besidePill(context);
  return beside + _shiftIn(context, beside);
}

/// How much nearer to the start of its line than the middle the shell's pill stands at
/// the top of the window: 0 where a page's own pill has room after it for two signs and
/// the name of every source of Explore, as in every wide window; else what that lacks,
/// as far as the app's name leaves room before the pill. In the middle of an upright
/// tablet it cut "Movies & shows" with 120 dp free on its other side.
///
/// It is the same on all tabs and doesn't depend on what a page's pill shows, so the
/// shell's stands still as a person goes from one to the other.
///
/// 0 on a phone held sideways too: Home's status stands before the pill there, and its
/// buttons need that room more.
double topPillShift(BuildContext context) =>
    _shiftIn(context, _besidePill(context));

double _shiftIn(BuildContext context, double beside) {
  final style = _styleOf(context);
  if (style == null || style == NfTopPillStyle.landscape) return 0;
  final l10n = AppLocalizations.of(context)!;
  final sides = ShellInsets.sidesOf(context);
  final gutter = context.nf.spacing.gutter;
  final spare = beside - sides.start - gutter - Wordmark.widthOf(context);
  if (spare <= 0) return 0;
  final needs = [
    for (final name in [
      l10n.exploreSourceMovies,
      l10n.anime,
      l10n.stremioAddons,
    ])
      NfPagePill.namedWidthOf(context, actions: 2, name: name, style: style),
  ].reduce(math.max);
  final lacks = needs + sides.end + gutter + pillLineAirOf(context) - beside;
  return lacks.clamp(0, spare);
}

/// What stays free between the shell's pill and a page's own beside it, over the 8 dp
/// that both have: 8 dp, and nothing on a phone, which has none to spare.
double pillLineAirOf(BuildContext context) =>
    context.nf.device == DeviceClass.phone ? 0 : context.nf.spacing.s8;

/// Whether the window of [context] has the shell's landscape pill at its top and
/// is hardly wider than a phone held upright, as half of its split screen is.
/// Beside the pill there is no room for a control then, so a page has the header
/// it has on an upright phone, under the pill. The narrowest phone held sideways
/// is 568 dp wide.
bool narrowUnderPill(BuildContext context) =>
    FormFactor.of(context).navChrome == NavChrome.landscapeTopPill &&
    MediaQuery.sizeOf(context).width < 560;

/// How far down the page of [context] the app's name ends that the shell has at the
/// start of its pill's line, in the pill's middle (`ShellWordmark`): 0 where it has
/// none, with no pill at the top, or with no room beside it for the name. A hero
/// that lies under it keeps a shade there (`NfHero.wordsAboveFoot`).
double shellNameFootOf(BuildContext context) {
  final sizes = context.nf.sizes;
  final pill = switch (FormFactor.of(context).navChrome) {
    NavChrome.landscapeTopPill || NavChrome.iconTopPill => sizes.topPillIcon,
    NavChrome.labelledTopPill => sizes.topPillLabelled,
    NavChrome.bottomPill || NavChrome.tvRail => null,
  };
  final start = ShellInsets.sidesOf(context).start + context.nf.spacing.gutter;
  // Nothing without the shell, which draws it.
  final chrome = ShellInsets.of(context).top;
  if (pill == null ||
      chrome == 0 ||
      beforeTopPill(context) - start < Wordmark.widthOf(context)) {
    return 0;
  }
  return chrome - (pill - Wordmark.nameHeight) / 2;
}

/// The style of the shell's pill at the top of the window of [context], or null where
/// none lies there.
NfTopPillStyle? _styleOf(BuildContext context) =>
    switch (FormFactor.of(context).navChrome) {
      NavChrome.landscapeTopPill => NfTopPillStyle.landscape,
      NavChrome.iconTopPill => NfTopPillStyle.icon,
      NavChrome.labelledTopPill => NfTopPillStyle.labelled,
      NavChrome.bottomPill || NavChrome.tvRail => null,
    };

/// The room on each side of the shell's pill in the middle of its line, to 8 dp short of
/// it.
double _besidePill(BuildContext context) {
  final window = MediaQuery.sizeOf(context).width;
  final style = _styleOf(context);
  if (style == null) return window;
  final l10n = AppLocalizations.of(context)!;
  // The pill's own width, as the kit lays it out for the shell's items (Ruling
  // 3E-43(a)): for the four destinations and Search 249 dp under a finger, and
  // 231 under a mouse.
  final pill = NfTopPill.widthOf(
    context,
    items: [
      for (final destination in AppDestination.values)
        if (destination != AppDestination.search) _itemOf(destination, l10n),
    ],
    search: _itemOf(AppDestination.search, l10n),
    style: style,
  );
  return (window - pill) / 2 - context.nf.spacing.s8;
}

/// [destination]'s item in the shell's top pill, as the shell makes it: every
/// destination but Search lies in the pill in their order, and Search after
/// them, each named by its tab's name, with its glyph (the shell's `navOrder`
/// for a top pill, and its `DestinationUi`). A feature reaches nothing of
/// `lib/app/`, so the same items are made here, and the case over the real shell,
/// "the header's Refresh, provider pill and status lie clear of the shell's
/// pill, …" (`home_screen_test.dart`), holds the two widths together.
/// An icon pill draws no label and one glyph size, so how many items it holds is
/// what reaches its width; a labelled one is as wide as its labels too.
NfNavItem _itemOf(AppDestination destination, AppLocalizations l10n) =>
    switch (destination) {
      AppDestination.home => NfNavItem(
        id: destination.name,
        icon: NfIcons.home,
        label: l10n.home,
      ),
      AppDestination.search => NfNavItem(
        id: destination.name,
        icon: NfIcons.search,
        label: l10n.search,
      ),
      AppDestination.explore => NfNavItem(
        id: destination.name,
        icon: NfIcons.explore,
        label: l10n.explore,
      ),
      AppDestination.library => NfNavItem(
        id: destination.name,
        icon: NfIcons.library,
        label: l10n.library,
      ),
      AppDestination.settings => NfNavItem(
        id: destination.name,
        icon: NfIcons.settings,
        label: l10n.settings,
      ),
    };
