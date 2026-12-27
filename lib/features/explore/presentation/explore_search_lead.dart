/// The first result of Explore's search in a wide window: a wide card (the owner,
/// 27 December 2026).
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfCardMore,
        NfContext,
        NfFact,
        NfFactsRow,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfOverArt,
        NfRingPlacement;
import 'package:sky_core/sky_core.dart' show TmdbTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/metadata/explore_items.dart'
    show exploreTypeWordOf;
import 'package:skystream/common/widgets/label_width.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/explore/application/explore_search_logo.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How much of the card's width its words take at the most, from its start.
const double _wordsShare = .6;

/// How high a logo's place is, and how wide it is at the most.
const double _logoHeight = 64;
const double _logoWidth = 260;

/// How far the words lie in from the card's edges, and the parts of them apart.
const double _inset = 22;
const double _gap = 12;

/// How high the drawn button is at the least, and how much it has round its words.
const double _buttonHeight = 40;
const double _buttonSide = 16;

/// The wide card of [item], the best match, over three of the grid's columns
/// (`NfPosterGrid.lead`): its wide picture, and on it at the start its logo or its
/// name, its kind, year and score, and "More info".
///
/// It is one stop, as every card is: a tap anywhere on it opens the title, and the
/// button is drawn alone, to say so. Its menu is every poster's.
///
/// The name shows at once. The logo comes over it, at the name's place, once its
/// picture is there, and moves nothing: the place is one size for both. A title that
/// brings no logo of its own has it asked for once the results stand still
/// ([exploreSearchLogoProvider]), TMDB's alone.
///
/// In large text the name has what the other parts leave, a line at the least; where
/// that is too little, in height or for the button's words, the drawn button goes
/// first, and then the facts.
class ExploreSearchLead extends ConsumerStatefulWidget {
  const ExploreSearchLead({
    super.key,
    required this.item,
    required this.width,
    required this.height,
    required this.rests,
    required this.onOpen,
    required this.onOptions,
    required this.stopId,
  });

  final BrowseItem item;
  final double width;
  final double height;

  /// Whether the results are those of the text in the field, and no key waits for
  /// others.
  final ProviderListenable<bool> rests;

  final VoidCallback onOpen;
  final void Function(Offset? at) onOptions;
  final String stopId;

  @override
  ConsumerState<ExploreSearchLead> createState() => _ExploreSearchLeadState();
}

class _ExploreSearchLeadState extends ConsumerState<ExploreSearchLead> {
  /// The logo found, which stays as the person types on.
  String? _found;

  /// The address of the logo whose picture is there, or null.
  String? _drawn;

  @override
  void didUpdateWidget(ExploreSearchLead oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A list loaded again can have another title first.
    if (widget.item.target != oldWidget.item.target) _found = null;
  }

  String? _logo() {
    final own = widget.item.logoUrl ?? _found;
    if (own != null) return own;
    if (widget.item.target case final TmdbTitle title) {
      final logo = exploreSearchLogoProvider(title);
      // One that is known is there at once, whatever is typed.
      final known = ref.read(logo.exists) && ref.read(logo).hasValue;
      if (ref.watch(widget.rests) || known) {
        return _found = ref.watch(logo).value;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ExploreSearchLead(:item, :width, :height, :onOptions) = widget;
    final l10n = AppLocalizations.of(context)!;
    final logo = _logo();
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(context.nf.radii.card),
    );
    final kind = exploreTypeWordOf(item.type, l10n);
    final year =
        item.years ??
        switch (item.year) {
          null || 0 => null,
          final year => '$year',
        };
    final score = switch (item.score) {
      null || 0 => null,
      final score => score.toStringAsFixed(1),
    };
    final art = Stack(
      fit: StackFit.expand,
      children: [
        NfArtwork.expand(
          url: item.backdropUrl,
          kind: ArtworkKind.backdrop,
          headers: item.artHeaders,
        ),
        const _Shade(),
        Padding(
          padding: const EdgeInsets.all(_inset),
          child: LayoutBuilder(
            builder: (context, room) =>
                _words(context, l10n, room, [?kind, ?year], score, logo),
          ),
        ),
      ],
    );
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: NfCardMore(
        label: l10n.moreOptions,
        onOptions: onOptions,
        artWidth: width,
        card: ({required pointer}) => SizedBox(
          width: width,
          height: height,
          child: NfInteractive(
            kind: NfInteractionKind.artwork,
            onTap: widget.onOpen,
            onOptions: onOptions,
            stopId: widget.stopId,
            order: 0,
            inkShape: shape,
            semanticLabel: [
              item.title,
              ?kind,
              ?year,
              if (score != null) l10n.exploreRated(score),
            ].join(', '),
            builder: (context, state) => NfFocusRing(
              visible: state.artworkRing,
              shape: shape,
              placement: NfRingPlacement.artwork,
              child: ClipRRect(
                borderRadius: shape.borderRadius,
                child: ExcludeSemantics(child: art),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _words(
    BuildContext context,
    AppLocalizations l10n,
    BoxConstraints room,
    List<String> facts,
    String? score,
    String? logo,
  ) {
    final tokens = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final nameStyle = tokens.typography.titleL.copyWith(
      color: tokens.colors.text1,
    );
    final line = scaledLineHeight(scaler, nameStyle);
    final factsLine = facts.isEmpty && score == null
        ? 0.0
        : NfFactsRow.lineHeightOf(context) + _gap;
    final button =
        math.max(
          _buttonHeight,
          scaledLineHeight(scaler, tokens.typography.buttonM) + _gap,
        ) +
        _gap;
    var left = room.maxHeight - line;
    final hasFacts = factsLine > 0 && left >= factsLine;
    if (hasFacts) left -= factsLine;
    final hasButton =
        left >= button &&
        _Button.widthOf(context, l10n.homeMoreInfo) <= room.maxWidth;
    if (hasButton) left -= button;
    // As high as the logo's place or two lines of the name, where there is room.
    final place = Size(
      room.maxWidth * _wordsShare,
      math.min(left + line, math.max(_logoHeight, 2 * line)),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox.fromSize(
          size: place,
          child: _name(
            context,
            nameStyle,
            (place.height ~/ line).clamp(1, 2),
            logo,
            place,
          ),
        ),
        if (hasFacts) ...[
          const SizedBox(height: _gap),
          SizedBox(
            height: factsLine - _gap,
            child: ClipRect(
              child: NfFactsRow(
                children: [
                  for (final fact in facts) NfFact(fact),
                  if (score != null)
                    NfFact(score, icon: NfIcons.starFilled, strong: true),
                ],
              ),
            ),
          ),
        ],
        if (hasButton) ...[
          const SizedBox(height: _gap),
          _Button(label: l10n.homeMoreInfo, height: button - _gap),
        ],
      ],
    );
  }

  /// The name on [lines] in [place], and [logo] there, whole, once that has its
  /// picture.
  Widget _name(
    BuildContext context,
    TextStyle style,
    int lines,
    String? logo,
    Size place,
  ) {
    final drawn = logo != null && logo == _drawn;
    final start = AlignmentDirectional.bottomStart.resolve(
      Directionality.of(context),
    );
    return Stack(
      children: [
        Visibility(
          visible: !drawn,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: Align(
            alignment: AlignmentDirectional.bottomStart,
            child: Text(
              inOwnDirection(context, widget.item.title),
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
              style: style,
              strutStyle: lineStrut(style),
            ),
          ),
        ),
        if (logo != null)
          PositionedDirectional(
            start: 0,
            bottom: 0,
            width: math.min(_logoWidth, place.width),
            height: math.min(_logoHeight, place.height),
            child: Visibility(
              visible: drawn,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: NfArtwork.expand(
                url: logo,
                kind: ArtworkKind.logo,
                headers: logo == widget.item.logoUrl
                    ? widget.item.artHeaders
                    : null,
                fit: BoxFit.contain,
                alignment: start,
                marksFailure: false,
                onPicture: (there) =>
                    setState(() => _drawn = there ? logo : null),
              ),
            ),
          ),
      ],
    );
  }
}

/// The shade the words stand on: from the card's start, whole under the words and
/// gone at its end, and a little at its foot.
class _Shade extends StatelessWidget {
  const _Shade();

  static const Color _black = Color(0xFF000000);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: AlignmentDirectional.centerStart,
        end: AlignmentDirectional.centerEnd,
        colors: [
          _black.withValues(alpha: NfOverArt.shade),
          _black.withValues(alpha: NfOverArt.shade),
          _black.withValues(alpha: NfOverArt.shade / 3),
          _black.withValues(alpha: 0),
        ],
        stops: const [0, .52, .82, 1],
      ),
    ),
  );
}

/// "More info" as the hero's first button looks, drawn alone: the card is the
/// button.
class _Button extends StatelessWidget {
  const _Button({required this.label, required this.height});

  final String label;
  final double height;

  /// How wide it is with [label], whole.
  static double widthOf(BuildContext context, String label) =>
      2 * _buttonSide +
      _iconSize(context) +
      context.nf.spacing.s8 +
      labelWidthOf(context, label, context.nf.typography.buttonM);

  static double _iconSize(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(18);

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final style = tokens.typography.buttonM.copyWith(
      color: tokens.colors.onWhite1,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: tokens.colors.text1,
      ),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: _buttonSide),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: tokens.spacing.s8,
            children: [
              Icon(NfIcons.info, size: _iconSize(context), color: style.color),
              Text(
                label,
                maxLines: 1,
                style: style,
                strutStyle: lineStrut(style),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
