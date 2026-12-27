/// Search's status line (plan 3I, decisions 8 and 10; SRCH-11): how many
/// providers a search asks and how far they have come, in front of the chips,
/// on their line where there is room for both, else on a line of its own above
/// them ([SearchHead]); and, while one provider alone is asked, how far that
/// one has come, over its titles ([SearchOneLine]).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show Unicode, immutable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonSize,
        NfContext,
        NfIcons,
        NfLettersFeet,
        NfTokens,
        RevealPolicy;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/search/search_summary.dart';
import 'package:skystream/common/widgets/label_width.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/text_size.dart' show textLinesOf;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_chips.dart';
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchSectionGapOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the status line says of [summary] in [l10n]'s words, read in
/// [direction]: the providers and those that answered, then at most one part
/// more, the ones at a site's check, else the ones that failed:
/// - "8 providers · 3 answered", as they search;
/// - "8 providers · 7 answered · 1 site check";
/// - "8 providers · 7 answered · 1 failed";
/// - "8 providers · all answered".
String searchStatusOf(
  AppLocalizations l10n,
  SearchSummary summary,
  TextDirection direction,
) {
  final SearchSummary(:providers, :answered, :failed, :atCheck) = summary;
  return _joined([
    l10n.searchStatusProviders(providers),
    if (summary.allAnswered)
      l10n.searchStatusAllAnswered(providers)
    else
      l10n.searchStatusAnswered(answered),
    if (atCheck > 0)
      l10n.searchStatusSiteChecks(atCheck)
    else if (failed > 0)
      l10n.searchStatusFailed(failed),
  ], direction);
}

/// [parts] on one line. Read from right to left, each part keeps a direction of
/// its own: its figure would else part from its word where the word is in Latin
/// letters, as a language with no words of its own for it shows.
String _joined(List<String> parts, TextDirection direction) => [
  for (final part in parts)
    direction == TextDirection.rtl ? '${Unicode.FSI}$part${Unicode.PDI}' : part,
].join(' · ');

/// The words' style: the caption's in text-2, its figures all of one width, so
/// no count that goes up moves the words after it.
TextStyle _styleOf(NfTokens tokens) => tokens.typography.caption.copyWith(
  color: tokens.colors.text2,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// The longest texts that the line can say while a search asks [providers], in
/// the words of [context], and whether the search may have ended then, with the
/// check glyph before them: that all have answered, and that some have and others
/// have failed or are at a check, which leaves none ended. Each count is the
/// widest by itself: of 10 to 19, that is a figure more than any two make
/// together.
///
/// The figures are of one width, so two counts of as many digits in the same
/// form of the word are one text to it: it lays out a handful, however many
/// providers there are.
List<({String text, bool ended})> _longestOf(
  BuildContext context,
  int providers,
) {
  final tokens = context.nf;
  final l10n = AppLocalizations.of(context)!;
  final direction = Directionality.of(context);
  final style = _styleOf(tokens);
  double widthOf(List<String> parts) =>
      labelWidthOf(context, _joined(parts, direction), style);
  String widest(Iterable<String> texts) {
    final shapes = {for (final text in texts) text.replaceAll(_digit, '0')};
    var found = shapes.first;
    var most = widthOf([found]);
    for (final shape in shapes.skip(1)) {
      final width = widthOf([shape]);
      if (width > most) (found, most) = (shape, width);
    }
    return found;
  }

  final asked = l10n.searchStatusProviders(providers).replaceAll(_digit, '0');
  final counts = [for (var count = 0; count <= providers; count++) count];
  final answered = widest(
    counts.take(providers).map(l10n.searchStatusAnswered),
  );
  final failed = widest(counts.skip(1).map(l10n.searchStatusFailed));
  final atChecks = widest(counts.skip(1).map(l10n.searchStatusSiteChecks));
  return [
    (
      text: _joined([
        asked,
        l10n.searchStatusAllAnswered(providers),
      ], direction),
      ended: true,
    ),
    (text: _joined([asked, answered, failed], direction), ended: true),
    (text: _joined([asked, answered, atChecks], direction), ended: false),
  ];
}

/// The room of the check glyph before the words.
double _glyphRoomOf(BuildContext context) =>
    _glyphOf(context) + context.nf.spacing.s4;

/// How wide the line is at its widest with one of the texts [longest], with the
/// check glyph.
double _widestOf(
  BuildContext context,
  List<({String text, bool ended})> longest,
) {
  final style = _styleOf(context.nf);
  return _glyphRoomOf(context) +
      longest
          .map((it) => labelWidthOf(context, it.text, style))
          .reduce(math.max);
}

/// How many lines the longest of the texts [longest] takes in [width], with the
/// check glyph: [_linesMost] at most.
int _linesIn(
  BuildContext context,
  List<({String text, bool ended})> longest,
  double width,
) {
  final style = _styleOf(context.nf);
  double roomOf({required bool ended}) =>
      math.max(0, width - (ended ? _glyphRoomOf(context) : 0));
  return math.min(
    _linesMost,
    longest
        .map(
          (it) => textLinesOf(context, it.text, style, roomOf(ended: it.ended)),
        )
        .reduce(math.max),
  );
}

/// The most lines that the status has in large text.
const int _linesMost = 3;

final RegExp _digit = RegExp(r'\d');

/// The check glyph's size: the words', at the page's text scale.
double _glyphOf(BuildContext context) =>
    MediaQuery.textScalerOf(context)
        .scale(context.nf.typography.caption.fontSize!);

/// Where the status line and the chips lie, and how high they are together: by
/// the room there is, the number of providers and the text scale, never by what
/// they say, so nothing under them moves as answers land (rule 5).
///
/// They share one line where the chips keep at least [_chipsLeast] beside the
/// status at its widest; its place then keeps that width, so no chip moves as
/// the words change (plan 3I, decision 8). Elsewhere, as on an upright phone or
/// in large text, the status has a line of its own above the chips, and so it
/// has in a TV's results column, which is narrow and read from afar. In large
/// text (`NfType.isLarge`) it has as many lines there as its longest words take,
/// so none is cut (plan 7C).
@immutable
final class SearchHeadLayout {
  const SearchHeadLayout._({
    required this.beside,
    required this.lines,
    required this.line,
    required this.chipsStart,
    required this.extent,
  });

  /// The layout for a search of [providers], [width] wide, clear of the chrome,
  /// on the page of [context]. It measures the words, so the list reads it once
  /// for a number of providers and a width.
  factory SearchHeadLayout.of(
    BuildContext context, {
    required int providers,
    required double width,
  }) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final band = SearchChipsBand.extentOf(context);
    var lines = 1;
    final line = _lineOf(context);
    if (tokens.device != DeviceClass.tv) {
      final longest = _longestOf(context, providers);
      final beside = _widestOf(context, longest);
      final across = width - 2 * spacing.gutter;
      if (across - beside - spacing.s12 >= _chipsLeast) {
        return SearchHeadLayout._(
          beside: beside,
          lines: 1,
          line: line,
          chipsStart: _ringRoomOf(tokens),
          extent: band + _underOf(context),
        );
      }
      if (tokens.typography.isLarge(MediaQuery.textScalerOf(context))) {
        lines = _linesIn(context, longest, across);
      }
    }
    return SearchHeadLayout._(
      beside: null,
      lines: lines,
      line: line,
      chipsStart: spacing.gutter,
      extent: lines * line + spacing.s4 + band + _underOf(context),
    );
  }

  /// The least room the chips keep beside the status.
  static const double _chipsLeast = 240;

  /// How wide the status's place is on the line it shares with the chips, or
  /// null where it has a line of its own.
  final double? beside;

  /// How many lines the status has, and how high one of them is.
  final int lines;
  final double line;

  /// Where the first chip starts at rest, from the start of the chips' room: on
  /// a line of their own the page's gutter, else the room of a chip's focus
  /// ring, which the status's edge would else cut.
  final double chipsStart;

  /// How high they are together, with what of the room under them is theirs:
  /// the section or the box of site checks that follows has the rest above it
  /// ([searchSectionGapOf]).
  final double extent;

  @override
  bool operator ==(Object other) =>
      other is SearchHeadLayout &&
      other.beside == beside &&
      other.lines == lines &&
      other.line == line &&
      other.chipsStart == chipsStart &&
      other.extent == extent;

  @override
  int get hashCode => Object.hash(beside, lines, line, chipsStart, extent);
}

/// The room of a chip's focus ring.
double _ringRoomOf(NfTokens tokens) =>
    tokens.sizes.ringGap + tokens.sizes.ringWidth;

/// One line of the status at the page's text scale, in whole dp.
double _lineOf(BuildContext context) => scaledLineHeight(
  MediaQuery.textScalerOf(context),
  context.nf.typography.caption,
);

/// The room under the chips that isn't what follows' own: 16 dp together.
double _underOf(BuildContext context) =>
    context.nf.spacing.s16 - searchSectionGapOf(context);

/// The status line and the [chips], laid out as [layout] says.
///
/// On a shared line the chips scroll in the room behind the status and are cut
/// at its edge alone: a chip's ring and its growth show whole above and below,
/// and past the line's end they run on under the chrome, as a rail's cards do.
class SearchHead extends StatelessWidget {
  const SearchHead({super.key, required this.layout, required this.chips});

  final SearchHeadLayout layout;

  /// The chips' band, which starts its first chip at
  /// [SearchHeadLayout.chipsStart].
  final Widget chips;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final beside = layout.beside;
    return SizedBox(
      height: layout.extent,
      child: Padding(
        padding: EdgeInsetsDirectional.only(bottom: _underOf(context)),
        child: beside == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: spacing.gutter,
                    ),
                    child: SizedBox(
                      height: layout.lines * layout.line,
                      child: SearchStatusLine(
                        lines: layout.lines,
                        line: layout.line,
                      ),
                    ),
                  ),
                  SizedBox(height: spacing.s4),
                  chips,
                ],
              )
            : Row(
                children: [
                  SizedBox(width: spacing.gutter),
                  SizedBox(width: beside, child: const SearchStatusLine()),
                  SizedBox(width: spacing.s12 - _ringRoomOf(tokens)),
                  Expanded(
                    child: ClipRect(
                      clipper: _StartEdge(Directionality.of(context)),
                      child: chips,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Cuts at the start's edge, and nowhere else.
class _StartEdge extends CustomClipper<Rect> {
  const _StartEdge(this.direction);

  final TextDirection direction;

  /// Past any window's edge.
  static const double _far = 10000;

  @override
  Rect getClip(Size size) => switch (direction) {
    TextDirection.ltr => const Rect.fromLTRB(0, -_far, _far, _far),
    TextDirection.rtl => Rect.fromLTRB(-_far, -_far, size.width, _far),
  };

  @override
  bool shouldReclip(_StartEdge oldClipper) => oldClipper.direction != direction;
}

/// The words of [searchStatusOf], on [lines] lines at the page's text scale, cut
/// with an ellipsis where they are too long for them, with the kit's check glyph
/// in front once the search has ended ([SearchSummary.ended]). It is no stop.
///
/// Nothing in it moves by itself: it has no spinner, and draws again only as a
/// count changes (spec §6).
///
/// ## What is heard
///
/// A screen reader that comes to it hears it as it stands, and no change. That
/// the search has ended the results say themselves, wherever they stand
/// (`SearchResultsView`): a line that spoke up by itself (a live region) would
/// be heard again each time it is built anew, and not at all while it is
/// scrolled away.
class SearchStatusLine extends ConsumerWidget {
  const SearchStatusLine({super.key, this.lines = 1, this.line});

  /// How many lines it has at most.
  final int lines;

  /// How high one of them is, or null for as high as the style says.
  final double? line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(
      searchScreenControllerProvider.select((state) => state.summary),
    );
    return _Words(
      searchStatusOf(
        AppLocalizations.of(context)!,
        summary,
        Directionality.of(context),
      ),
      ended: summary.ended,
      lines: lines,
      line: line,
    );
  }
}

/// [text] on [lines] lines at the page's text scale, cut with an ellipsis where
/// it is too long for them, with the kit's check glyph in front of the first one
/// once it has [ended].
class _Words extends StatelessWidget {
  const _Words(this.text, {required this.ended, this.lines = 1, this.line});

  final String text;
  final bool ended;
  final int lines;
  final double? line;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final isOne = lines == 1;
    final check = Icon(
      NfIcons.check,
      size: _glyphOf(context),
      color: tokens.colors.text2,
    );
    return Semantics(
      container: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: isOne
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          if (ended) ...[
            isOne
                ? check
                : SizedBox(height: line ?? _lineOf(context), child: check),
            SizedBox(width: tokens.spacing.s4),
          ],
          Flexible(
            child: NfLettersFeet(
              child: Text(
                text,
                maxLines: lines,
                softWrap: !isOne,
                overflow: TextOverflow.ellipsis,
                style: _styleOf(tokens),
                strutStyle: lineStrut(_styleOf(tokens)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The group of [SearchOneLine]'s one stop, its Retry.
const String searchOneLineGroup = 'search-one-line';

/// The stop of [SearchOneLine]'s Retry.
const String searchOneRetryStop = '$searchOneLineGroup.retry';

/// The id of the section that [SearchOneLine]'s Retry runs again: the chosen
/// provider's, cut short with some titles, unless the provider is away, when
/// running it again would ask nothing. Null for no Retry. A search that ended
/// with none has its Retry in the state below.
String? searchOneRetryOf(SearchViewState state) {
  final section = state.sections.firstOrNull;
  return section != null &&
          section.status == SearchSectionStatus.cutShort &&
          section.hits.isNotEmpty &&
          !state.away.contains(section.provider.id)
      ? section.provider.id
      : null;
}

/// What [SearchOneLine] says: its [text], and whether the search [ended] whole.
typedef SearchOneStatus = ({String text, bool ended});

/// Where the search of the one provider chosen stands, in [l10n]'s words, or
/// null while a state says it in its place (`searchStateShows`):
/// - "Searching…";
/// - "Waiting for a site check";
/// - "24 results", ended;
/// - "9 results so far", of a search cut short that can run again
///   ([searchOneRetryOf]); else nothing more can come, and it reads as ended.
SearchOneStatus? searchOneStatusOf(
  AppLocalizations l10n,
  SearchViewState state,
) {
  final section = state.sections.firstOrNull;
  if (section == null) {
    return state.phase == SearchPhase.searching
        ? (text: l10n.searchOneSearching, ended: false)
        : null;
  }
  final count = section.hits.length;
  return switch (section.status) {
    _ when state.atCheck.contains(section.provider.id) => (
      text: l10n.searchOneSiteCheck,
      ended: false,
    ),
    _ when searchOneRetryOf(state) != null => (
      text: l10n.searchOneSoFar(count),
      ended: false,
    ),
    SearchSectionStatus.results || SearchSectionStatus.cutShort
        when count > 0 =>
      (text: l10n.searchSectionResults(count), ended: true),
    // It ended with no titles, and the device is asked whether it is offline
    // before the state shows; or it still searches.
    _ when state.phase == SearchPhase.searching => (
      text: l10n.searchOneSearching,
      ended: false,
    ),
    _ => null,
  };
}

/// The status line of a search that asks one provider alone (plan 3I, decision
/// 10): where it stands ([searchOneStatusOf]), and Retry after the words while
/// a search cut short can run again. The pill above names the provider, so the
/// line doesn't.
///
/// Its height is one, [extentOf], whatever it says, with room for the button
/// and its tap target, so nothing under it moves as an answer lands (rule 5).
/// Nothing in it moves by itself, and it is heard as [SearchStatusLine] is.
///
/// Retry is the one stop of the group [searchOneLineGroup]. On a TV the page
/// goes to its top with it.
class SearchOneLine extends ConsumerWidget {
  const SearchOneLine({super.key, required this.onRetry});

  /// Runs the section keyed by its id again.
  final void Function(String sectionId) onRetry;

  /// How high the line is on the page of [context]: the button's tap target, or
  /// the button with the room of its focus ring, or of its growth on a TV.
  static double extentOf(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final targeted =
        tokens.device == DeviceClass.phone ||
        tokens.device == DeviceClass.tablet;
    return math.max(
      _lineOf(context),
      targeted
          ? math.max(sizes.buttonS, sizes.touchTarget)
          : sizes.buttonS + 2 * _ringRoomOf(tokens),
    );
  }

  /// The room between the line and what follows it: with what the line keeps
  /// under its own words, 16 dp from the words.
  static double restOf(BuildContext context) => math.max(
    0,
    context.nf.spacing.s16 - (extentOf(context) - _lineOf(context)) / 2,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final (:status, :retry) = ref.watch(
      searchScreenControllerProvider.select(
        (state) => (
          status: searchOneStatusOf(l10n, state),
          retry: searchOneRetryOf(state),
        ),
      ),
    );
    final extent = extentOf(context);
    if (status == null) return SizedBox(height: extent);
    final tokens = context.nf;
    final words = _Words(status.text, ended: status.ended);
    return SizedBox(
      height: extent,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: switch (retry) {
          null => words,
          // The button takes two thirds at most, so a long word for "Retry" in
          // large text leaves the words their room.
          final id => LayoutBuilder(
            builder: (context, box) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: words),
                SizedBox(width: tokens.spacing.s12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.max(
                      0,
                      (box.maxWidth - tokens.spacing.s12) * 2 / 3,
                    ),
                  ),
                  child: FocusGroup(
                    id: searchOneLineGroup,
                    kind: FocusGroupKind.row,
                    bandReveal: tokens.device == DeviceClass.tv
                        ? const RevealPolicy.pageStart()
                        : null,
                    child: NfButton(
                      label: l10n.retry,
                      size: NfButtonSize.s,
                      onPressed: () => onRetry(id),
                      stopId: searchOneRetryStop,
                    ),
                  ),
                ),
              ],
            ),
          ),
        },
      ),
    );
  }
}
