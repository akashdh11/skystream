/// Where Explore's header and chips lie on each device (plan 3S, decisions 10
/// to 12): worked out from the window, the shell's chrome, the text scale and how
/// long the sources' names are in the app's language, before anything is built.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, FormFactor, NavChrome, NfContext, NfPickerTitle, tvPx;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/landscape_pill.dart';
import 'package:skystream/common/navigation/pill_line_end.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/explore/presentation/explore_source_picker.dart'
    show exploreSourceOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of Filters, `explore-filters`: where a chip's × sends focus once no
/// chip with a × is left (Ruling 3F-15).
const String exploreFiltersStop = 'explore-filters';

/// How far a TV's header lies under the top, and how far down the hero's card
/// starts: the board's 56 and 152 px, as Home's.
final double _tvTop = tvPx(56);
final double _tvBand = tvPx(152);

/// The forms of Explore's header, one for each way the shell's navigation lies
/// over the page (`NavChrome`).
enum ExploreHeaderForm {
  /// A compact window, as a phone held upright: the source as the page's title,
  /// then Filters and Search as discs, under the status bar. The row stays at
  /// the top as the page scrolls (decision 11); the chips have a line of their
  /// own under it, which scrolls away. A window as narrow that is under 480 dp
  /// high, as half of a phone's split screen, has all of it under the shell's
  /// pill ([narrowUnderPill]), and the row scrolls away with the page.
  title,

  /// A wider window under 480 dp high, as a phone held sideways: as [wide], but the pill
  /// hides with the shell's, and the chips show whenever there is one.
  sideways,

  /// Any larger window, as a tablet's and a desktop's: Search, Filters and the source in
  /// a pill of the page's own at the end of the shell's pill's line, where Home has
  /// Refresh and its provider ([PillLineEnd]); and, while a filter is set, the chips on a
  /// line of their own under it.
  wide,

  /// A TV: the source, Search and Filters in a row of their own above the
  /// hero's card, and no chips (decision 12).
  tv;

  /// The form on the page of [context].
  static ExploreHeaderForm of(BuildContext context) => switch (FormFactor.of(
    context,
  ).navChrome) {
    NavChrome.bottomPill => title,
    NavChrome.landscapeTopPill => narrowUnderPill(context) ? title : sideways,
    NavChrome.iconTopPill || NavChrome.labelledTopPill => wide,
    NavChrome.tvRail => tv,
  };
}

/// Where Explore's header and its chips lie on one layout, down from the page's
/// top. The header draws itself by it, and the page counts its slivers and the
/// room over the hero's words by it, so the two can't come apart.
@immutable
class ExploreHeaderLayout {
  const ExploreHeaderLayout._({
    required this.form,
    required this.top,
    required this.line,
    required this.extent,
    required this.chipsTop,
    required this.chipsLine,
    this.place,
    this.titleLines = 1,
    this.wordsAboveFoot = 0,
    this.smallWordsAboveFoot = 0,
    this.stays = false,
  });

  /// The layout on the page of [context].
  factory ExploreHeaderLayout.of(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final l10n = AppLocalizations.of(context)!;
    final form = ExploreHeaderForm.of(context);
    final chip = _chipOf(context);
    final chipsLine = exploreLineOf(context, chip);
    // The view's padding, not the media's (1E Ruling 31). An upright phone's
    // chrome lies at the bottom, and its footprint there follows a rising
    // keyboard, so that form doesn't read it (Ruling 3F-81).
    final safe = MediaQuery.viewPaddingOf(context).top;
    // An upright phone's line is the title's, a tap target high at the least: so
    // its discs stand where Home's do. In large text it has the lines that the
    // longest of the sources needs, so the header is as high over each.
    final titleLines = form == ExploreHeaderForm.title
        ? NfPickerTitle.linesOf(context, [
            for (final mode in ExploreMode.values)
              exploreSourceOf(mode, l10n).label,
          ], room: _titleRoomOf(context))
        : 1;
    final line = switch (form) {
      ExploreHeaderForm.title => NfPickerTitle.heightOf(
        context,
        eyebrow: titleLines == 1,
        lines: titleLines,
      ),
      _ => exploreLineOf(context, sizes.buttonM),
    };
    switch (form) {
      case ExploreHeaderForm.title:
        final under = narrowUnderPill(context);
        final start = under
            ? math.max(ShellInsets.of(context).top, safe)
            : safe;
        // The line stands in the middle of the bar that every page has there, and
        // 8 under the shell's pill, where it isn't the bar.
        final bar = sizes.barHeightOf(line);
        final top = start + (under ? tokens.spacing.s8 : (bar - line) / 2);
        final foot = under ? top + line : start + bar;
        final wordsFoot =
            top +
            NfPickerTitle.wordsFootOf(
              context,
              eyebrow: titleLines == 1,
              lines: titleLines,
            );
        return ExploreHeaderLayout._(
          form: form,
          top: top,
          line: line,
          extent: foot,
          chipsTop: _chipsUnder(
            context,
            foot,
            foot - top - (line + sizes.buttonM) / 2,
            chipsLine,
            chip,
          ),
          chipsLine: chipsLine,
          titleLines: titleLines,
          // On two lines the title is so large that a lighter shade does.
          wordsAboveFoot: wordsFoot,
          smallWordsAboveFoot: titleLines == 1 ? wordsFoot : 0,
          stays: !under,
        );
      case ExploreHeaderForm.sideways:
      case ExploreHeaderForm.wide:
        final place = PillLineEnd.of(context, actions: 2);
        final foot = place.foot;
        return ExploreHeaderLayout._(
          form: form,
          place: place,
          top: place.top,
          line: place.height,
          extent: foot,
          // Under the pill. Sideways there is no air to spare.
          chipsTop: form == ExploreHeaderForm.sideways
              ? foot
              : _chipsUnder(context, foot, 0, chipsLine, chip),
          chipsLine: chipsLine,
          wordsAboveFoot: shellNameFootOf(context),
        );
      case ExploreHeaderForm.tv:
        return ExploreHeaderLayout._(
          form: form,
          top: _tvTop,
          line: sizes.buttonM,
          extent: math.max(_tvTop + sizes.buttonM, _tvBand),
          chipsTop: 0,
          chipsLine: 0,
        );
    }
  }

  /// The form.
  final ExploreHeaderForm form;

  /// Where the page's own pill stands, which holds Search, Filters and the source beside
  /// the shell's; null in the forms that have them in no pill.
  final PillLineEnd? place;

  /// How far down the page the header's line starts, the one with the source.
  final double top;

  /// How high that line is.
  final double line;

  /// How far down the page the header reaches, without the chips' own line: past
  /// the shell's pill where it stands beside that. On a TV that is where the
  /// hero's card starts.
  final double extent;

  /// How many lines the title may have on an upright phone; 1 in every other
  /// form.
  final int titleLines;

  /// Whether the small "EXPLORE" stands over an upright phone's title. Over one
  /// that has more lines it is left out: the hero needs the room, and the shell's
  /// bar says where one is.
  bool get hasEyebrow => titleLines == 1;

  /// How far down the page the chips' line starts, and how high it is. Both are
  /// 0 on a TV, which has no chips.
  final double chipsTop;
  final double chipsLine;

  /// How far down the hero the words end that lie over it with no ground of their
  /// own (`NfHero.wordsAboveFoot`), and how far the small ones among them: an upright
  /// phone's title, small but in large text; else the app's name, which the shell has
  /// there.
  final double wordsAboveFoot;
  final double smallWordsAboveFoot;

  /// Whether the header lies over the hero, which starts at the page's top
  /// under it. A TV's has its room above the hero's card.
  bool get overHero => form != ExploreHeaderForm.tv;

  /// Whether the header stays at the page's top, on the page's colour, as the page
  /// scrolls (decision 11): an upright phone's, but not under the shell's pill, where it
  /// would keep a third of a low window. A page's own pill ([place]) stays in every
  /// window, on no ground but its own.
  final bool stays;

  /// Whether the page shows the chips of a view that has [any], with a filter set
  /// or not ([filtered]): a wide window does only for a filter's, and a TV has
  /// none (decision 12).
  bool showsChips({required bool any, required bool filtered}) =>
      switch (form) {
        ExploreHeaderForm.title || ExploreHeaderForm.sideways => any,
        ExploreHeaderForm.wide => any && filtered,
        ExploreHeaderForm.tv => false,
      };

  /// How far down the page the header reaches with the chips, which show when
  /// [chips].
  double extentWith({required bool chips}) =>
      chips ? chipsTop + chipsLine : extent;

  /// How far down the hero its words keep clear of what lies over it
  /// (`NfHero.contentTopInset`), with [chips] or without: the last line's foot
  /// and a little air. Sideways there is none to spare: with it most phones
  /// would lose the hero's meta row.
  double insetOf(BuildContext context, {required bool chips}) => switch (form) {
    ExploreHeaderForm.tv => 0,
    ExploreHeaderForm.sideways => extentWith(chips: chips),
    _ => extentWith(chips: chips) + context.nf.spacing.s8,
  };

  /// How far the page scrolls until the row that [stays] has its whole colour:
  /// before the first of the hero's words, or of the [chips], gets under it.
  double fadeOf(BuildContext context, {required bool chips}) {
    // A chip's pill lies at least its focus ring's room under its line's start
    // (`exploreLineOf`), in large text no more.
    if (chips) return chipsTop - extent + exploreRingOf(context);
    return bandFadeOf(
      context,
      extent: extent,
      contentTopInset: insetOf(context, chips: false),
    );
  }
}

/// How high a chip's pill is on the page of [context], or Clear beside it: its
/// board height, or its label's line where large text needs more.
double _chipOf(BuildContext context) {
  final tokens = context.nf;
  return math.max(
    math.max(tokens.sizes.chip, tokens.sizes.buttonS),
    scaledLineHeight(MediaQuery.textScalerOf(context), tokens.typography.label),
  );
}

/// Where the chips' own line starts under a header that ends at [foot], whose
/// controls end [air] over that: so that the chips' pills, [chip] high in the
/// [line], lie 12 dp under the controls. Where the lines' own room is more, one
/// starts where the other ends.
double _chipsUnder(
  BuildContext context,
  double foot,
  double air,
  double line,
  double chip,
) => foot + math.max(0, context.nf.spacing.s12 - air - (line - chip) / 2);

/// The padding at the start and the end of Explore's header and chips on the
/// page of [context]: the page's sides, the shell's chrome or the view's
/// padding at each, whichever reaches further (`ShellInsets.sidesOf`; the
/// view's padding, not the media's: 1E Ruling 31), and the page's gutter, as
/// Home's header keeps. Each row's first stop lies on this line too (Task
/// 3F-13c).
EdgeInsetsDirectional exploreSidesOf(BuildContext context) {
  final sides = ShellInsets.sidesOf(context);
  final gutter = context.nf.spacing.gutter;
  return EdgeInsetsDirectional.only(
    start: sides.start + gutter,
    end: sides.end + gutter,
  );
}

/// Where an upright phone's title starts and its last disc ends on the page of
/// [context]: the title's words stand on the page's line, and so does the disc's
/// edge, inside its tap target.
EdgeInsetsDirectional exploreTitleSidesOf(BuildContext context) {
  final sides = exploreSidesOf(context);
  final sizes = context.nf.sizes;
  return EdgeInsetsDirectional.only(
    start: sides.start - NfPickerTitle.reach,
    end: sides.end - (sizes.touchTarget - sizes.buttonM) / 2,
  );
}

/// How wide an upright phone's title may be beside Filters and Search.
double _titleRoomOf(BuildContext context) =>
    MediaQuery.sizeOf(context).width -
    exploreTitleSidesOf(context).horizontal -
    2 * context.nf.sizes.touchTarget;

/// How high a line of Explore's header or chips is on the page of [context] for
/// controls whose surface is [surface] high: the 48 dp touch target a phone and
/// a tablet give them, else the surface, and at least the focus ring's room
/// round it.
double exploreLineOf(BuildContext context, double surface) {
  final tokens = context.nf;
  final sizes = tokens.sizes;
  final targeted =
      tokens.device == DeviceClass.phone || tokens.device == DeviceClass.tablet;
  final box = targeted ? math.max(sizes.touchTarget, surface) : surface;
  return math.max(box, surface + 2 * exploreRingOf(context));
}

/// How far a control's focus ring reaches past it on the page of [context].
double exploreRingOf(BuildContext context) {
  final sizes = context.nf.sizes;
  return sizes.ringGap + sizes.ringWidth;
}
