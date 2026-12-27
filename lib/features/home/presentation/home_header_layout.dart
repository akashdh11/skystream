/// Where Home's header lies on each device (plan 3S, decision 9): worked out
/// from the window, the shell's chrome, the text scale and the language before
/// anything is built, and never measured.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        NavChrome,
        NfButton,
        NfButtonSize,
        NfContext,
        NfHero,
        NfPagePill,
        NfPickerPill,
        NfTokens,
        tvPx;
import 'package:skystream/common/navigation/landscape_pill.dart';
import 'package:skystream/common/navigation/pill_line_end.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/features/profiles/profiles.dart' show ProfilePicture;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How far a TV's header lies under the top, and how far down the hero's card
/// starts: the board's 56 and 152 px, as Explore's.
final double _tvTop = tvPx(56);
final double _tvBand = tvPx(152);

/// How much of the status's line shows beside the hero's words at the least, in
/// em of its text: ten letters.
const double _lineLeast = 6;

/// The forms of Home's header, by how the shell's navigation lies over the page
/// (`NavChrome`).
enum HomeHeaderForm {
  /// A compact window, as a phone held upright: the wordmark at the start and
  /// the provider pill at the end of a line under the status bar, and the
  /// status on a line of its own under them, at the end. A window as narrow that
  /// is under 480 dp high, as half of a phone's split screen, has all of it under
  /// the shell's pill ([narrowUnderPill]).
  title,

  /// A wider window under 480 dp high, as a phone held sideways: Refresh, Search and the
  /// provider in a pill of the page's own at the end of the shell's pill's line
  /// ([PillLineEnd]), and the status at its start. Both hide with the shell's pill.
  sideways,

  /// Any larger window, as a tablet's and a desktop's: Refresh, Search and the provider in a
  /// pill of the page's own at the end of the shell's pill's line ([PillLineEnd]),
  /// whose start the shell keeps for its wordmark; and the status on the line under
  /// it, which goes with the page.
  wide,

  /// A TV: a row of its own above the hero's card, the status at its start, and
  /// Refresh, Search and the provider pill at its end.
  tv;

  /// The form on the page of [context].
  static HomeHeaderForm of(BuildContext context) => switch (FormFactor.of(
    context,
  ).navChrome) {
    NavChrome.bottomPill => title,
    NavChrome.landscapeTopPill => narrowUnderPill(context) ? title : sideways,
    NavChrome.iconTopPill || NavChrome.labelledTopPill => wide,
    NavChrome.tvRail => tv,
  };
}

/// Where Home's header lies on one layout, down from the page's top. The header
/// draws itself by it, and the hero and its skeleton keep their room under it by
/// it, so they can't come apart.
///
/// Nothing in it depends on what the header shows: a status that comes or goes,
/// or another provider's name, moves nothing on the page (rule 5).
@immutable
class HomeHeaderLayout {
  const HomeHeaderLayout._({
    required this.form,
    this.place,
    required this.sides,
    required this.line,
    required this.top,
    required this.controlsMost,
    required this.statusTop,
    required this.statusMost,
    required this.extent,
    required this.stateExtent,
    this.contentTopInset = 0,
    this.wordsAboveFoot = 0,
    this.stays = false,
    this.pictureRoom = 0,
  });

  /// The layout on the page of [context], with the picture of the open profile at
  /// the line's end where it [hasPicture] (`showsProfilePicture`).
  factory HomeHeaderLayout.of(BuildContext context, {bool hasPicture = false}) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final form = HomeHeaderForm.of(context);
    // Clear of the chrome and the view's padding at the sides (Task 3F-13c).
    // The view's padding, not the media's (1E Ruling 31).
    final edges = ShellInsets.sidesOf(context);
    final sides = EdgeInsetsDirectional.only(
      start: edges.start + spacing.gutter,
      end: edges.end + spacing.gutter,
    );
    final across = math.max(
      0.0,
      MediaQuery.sizeOf(context).width - sides.start - sides.end,
    );
    final safe = MediaQuery.viewPaddingOf(context).top;
    final line = controlsLineOf(context);
    final pictureRoom = hasPicture ? ProfilePicture.extentOf(context) : 0.0;
    switch (form) {
      case HomeHeaderForm.title:
        // The shell's chrome mostly lies at the bottom, and its footprint there
        // follows a rising keyboard, so it is read only where it lies at the top
        // (Ruling 3F-81).
        final under = narrowUnderPill(context);
        final start = under
            ? math.max(ShellInsets.of(context).top, safe)
            : safe;
        // The line stands in the middle of the bar that every page has there, and
        // 8 under the shell's pill, where it isn't the bar.
        final bar = tokens.sizes.barHeightOf(line);
        final top = start + (under ? spacing.s8 : (bar - line) / 2);
        final foot = under ? top + line : start + bar;
        return HomeHeaderLayout._(
          form: form,
          sides: sides,
          line: line,
          top: top,
          controlsMost: math.max(0, across - pictureRoom),
          statusTop: foot,
          statusMost: across,
          extent: foot + line,
          stateExtent: foot,
          contentTopInset: foot + line,
          wordsAboveFoot: top + (line + Wordmark.nameHeight) / 2,
          stays: bandMayStay(context, foot + line),
          pictureRoom: pictureRoom,
        );
      case HomeHeaderForm.sideways:
        final place = PillLineEnd.of(context, actions: 1, after: pictureRoom);
        return HomeHeaderLayout._(
          form: form,
          place: place,
          sides: sides,
          line: line,
          top: place.lineTop,
          controlsMost: place.most,
          statusTop: place.lineTop + (place.height - line) / 2,
          statusMost: math.max(0, beforeTopPill(context) - sides.start),
          extent: place.foot,
          stateExtent: place.foot,
          contentTopInset: place.foot,
          wordsAboveFoot: shellNameFootOf(context),
          pictureRoom: pictureRoom,
        );
      case HomeHeaderForm.wide:
        final place = PillLineEnd.of(context, actions: 1, after: pictureRoom);
        final under = place.under;
        final foot = under + line;
        // The status lies beside the hero's words where the window is wide
        // enough for it, so a low hero keeps them all; else they keep clear of
        // its line, whether or not one shows.
        final clear = NfHero.clearEndOf(context, contentTopInset: under);
        final aside =
            clear.width >= homeStatusLeastOf(context) &&
            clear.foot >= foot + spacing.s8;
        return HomeHeaderLayout._(
          form: form,
          place: place,
          sides: sides,
          line: line,
          top: place.top,
          controlsMost: place.most,
          statusTop: under,
          statusMost: aside ? clear.width : across,
          extent: foot,
          stateExtent: under + spacing.s8,
          contentTopInset: aside ? under : foot + spacing.s8,
          wordsAboveFoot: shellNameFootOf(context),
          pictureRoom: pictureRoom,
        );
      case HomeHeaderForm.tv:
        // Down to the card; with very large text the line takes the room.
        final foot = math.max(_tvBand, _tvTop + line);
        return HomeHeaderLayout._(
          form: form,
          sides: sides,
          line: line,
          top: _tvTop,
          controlsMost: math.max(0, across - pictureRoom),
          statusTop: _tvTop,
          statusMost: math.max(0, across - pictureRoom),
          extent: foot,
          stateExtent: foot,
          pictureRoom: pictureRoom,
        );
    }
  }

  /// The form.
  final HomeHeaderForm form;

  /// Where the page's own pill stands, which holds Refresh, Search and the provider beside
  /// the shell's; null in the forms that have them in no pill. It stands there for one
  /// sign at the least ([signsFor]).
  final PillLineEnd? place;

  /// How far in from each side of the window the header starts and ends: the
  /// page's own line, clear of the chrome and of a cutout.
  final EdgeInsetsDirectional sides;

  /// How high each of its lines is: the pill's box, a button's and a line of
  /// text at the page's text scale, whichever is most.
  final double line;

  /// How far down the page the line of the provider pill and its signs starts, the
  /// wordmark's too, and how wide those may be together at its end, or before the
  /// profile's picture there.
  final double top;
  final double controlsMost;

  /// How much of that line the picture of the open profile takes at its end
  /// ([ProfilePicture.extentOf]); 0 without one.
  final double pictureRoom;

  /// Whether the picture stands there.
  bool get hasPicture => pictureRoom > 0;

  /// How far down the page the status's line starts, and how wide the status
  /// may be on it. Where it is the controls' own line ([sharesLine]) the status
  /// has what they leave.
  final double statusTop;
  final double statusMost;

  /// How far down the page the header reaches over the hero; on a TV, where the
  /// hero's card starts.
  final double extent;

  /// How far down the page a state starts, which has no status over it.
  final double stateExtent;

  /// How far down the hero its words keep clear of what lies over it
  /// (`NfHero.contentTopInset`). 0 on a TV.
  final double contentTopInset;

  /// How far down the hero the app's name ends, which lies over it with no ground
  /// of its own (`NfHero.wordsAboveFoot`): the header's on an upright phone, else
  /// the shell's.
  final double wordsAboveFoot;

  /// Whether the header stays at the window's top, on the page's colour, as the page
  /// scrolls under it (the owner, 26 December 2026): an upright phone's, and that of a
  /// computer's window as narrow, where it leaves the page room enough with a status's
  /// line in it ([bandMayStay]). So a status that comes or goes changes nothing in it.
  /// A page's own pill ([place]) stays in every window, on no ground but its own.
  final bool stays;

  /// How far down the page the header reaches over the hero, with a [status] or
  /// without. One that [stays] has no more ground than what it shows needs.
  double extentWith({required bool status}) =>
      stays && !status ? stateExtent : extent;

  /// How far the page scrolls until the header that [stays] has its whole
  /// ground: before a word of the hero gets under it, with a status or without.
  double fadeOf(BuildContext context) =>
      bandFadeOf(context, extent: extent, contentTopInset: contentTopInset);

  /// Whether the header lies over the hero, which starts at the page's top
  /// under it. A TV's has its room above the hero's card.
  bool get overHero => form != HomeHeaderForm.tv;

  /// Whether the status stands at the start of the line that Refresh and the
  /// provider pill end.
  bool get sharesLine => form == HomeHeaderForm.tv;

  /// Whether the status stands at its line's start, else at its end.
  bool get statusAtStart => sharesLine || form == HomeHeaderForm.sideways;

  /// Whether the header has the Refresh button, given the room. A phone held upright
  /// has none, as on the board: a finger pulls the page down there. A window as narrow
  /// on a desktop has it, where nothing pulls.
  static bool hasRefresh(BuildContext context) =>
      HomeHeaderForm.of(context) != HomeHeaderForm.title ||
      context.nf.device == DeviceClass.desktop;

  /// Which signs stand before the provider called [name], so that its name loses no
  /// letter by them (the owner, 28 December 2026): Refresh where the window
  /// [hasRefresh], and Search after it. On an upright phone the wordmark has given up
  /// its own name first.
  ///
  /// Where both don't fit, Refresh goes where a finger does the same by pulling the
  /// page down, and Search has its place. Where nothing pulls, or there is no Refresh,
  /// Search goes, once the name would be cut by it: in large text the name is drawn
  /// smaller first.
  HomeSigns signsFor(BuildContext context, String name) {
    final refresh = hasRefresh(context);
    final device = context.nf.device;
    final pulls = device == DeviceClass.phone || device == DeviceClass.tablet;
    final all = (refresh: refresh, search: true);
    bool fitAll({required bool least}) {
      if (place case final place?) {
        return NfPagePill.namedWidthOf(
              context,
              actions: refresh ? 2 : 1,
              name: name,
              style: place.style,
              least: least,
            ) <=
            place.most;
      }
      final mark = form == HomeHeaderForm.title
          ? Wordmark.markWidth + context.nf.spacing.s8
          : 0;
      return mark + controlsOf(context, name, all, least: least) <=
          controlsMost;
    }

    return refresh && pulls
        ? (refresh: fitAll(least: false), search: true)
        : (refresh: refresh, search: fitAll(least: true));
  }

  /// Whether Search stands in the pill of the provider, directly before its name, where
  /// that is no pill of the page's own ([place]): everywhere but on a TV, whose remote
  /// goes to a disc of its own (the owner, 28 December 2026).
  bool get searchIsInPill => form != HomeHeaderForm.tv;

  /// How wide the pill of the provider called [name] is with [signs] in it and before
  /// it, where it is no pill of the page's own ([place]). With [least] it is how narrow
  /// they may be for the name to keep all its letters.
  double controlsOf(
    BuildContext context,
    String name,
    HomeSigns signs, {
    bool least = false,
  }) {
    final isInPill = signs.search && searchIsInPill;
    return controlsDiscsOf(
          context,
          discs: (signs.refresh ? 1 : 0) + (signs.search && !isInPill ? 1 : 0),
        ) +
        NfPickerPill.widthOf(context, name, withAction: isInPill, least: least);
  }
}

/// The signs that stand before the provider's name on Home ([HomeHeaderLayout.signsFor]).
typedef HomeSigns = ({bool refresh, bool search});

/// How high the status's line of text is on the page of [context], in whole dp.
double homeStatusLineOf(BuildContext context) => scaledLineHeight(
  MediaQuery.textScalerOf(context),
  context.nf.typography.body,
);

/// The least the status needs with both of its buttons for its line to say
/// something.
double homeStatusLeastOf(BuildContext context) {
  final tokens = context.nf;
  return homeStatusButtonsWidthOf(context, verify: true) +
      homeStatusGapOf(tokens) +
      homeStatusPadding(tokens) +
      _lineLeast * _emOf(context, tokens.typography.body);
}

/// How wide the status's buttons are side by side: Retry, after Verify with
/// [verify].
double homeStatusButtonsWidthOf(BuildContext context, {required bool verify}) {
  final l10n = AppLocalizations.of(context)!;
  double widthOf(String label) =>
      NfButton.widthOf(context, label, size: NfButtonSize.s);
  return widthOf(l10n.retry) +
      (verify
          ? widthOf(l10n.clearanceVerify) + homeStatusGapOf(context.nf)
          : 0);
}

/// The room between the status's line and its buttons, and between those.
double homeStatusGapOf(NfTokens tokens) => tokens.device == DeviceClass.tv
    ? tokens.spacing.tvControlGap
    : tokens.spacing.s8;

/// What the ground of the status's line takes at its two ends together, over a
/// picture.
double homeStatusPadding(NfTokens tokens) => 2 * tokens.spacing.s12;

double _emOf(BuildContext context, TextStyle style) =>
    MediaQuery.textScalerOf(context).scale(style.fontSize!);
