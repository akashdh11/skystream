import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfSectionHeader,
        NfSkeleton,
        NfTags;
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/domain/title_texts.dart';
import 'package:skystream/features/title/presentation/scroll_place.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart'
    show TitleSizes;
import 'package:skystream/features/title/presentation/title_detail_words.dart'
    show TitleCredit;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of Read more.
const String _moreStop = 'title-read-more';

/// How far a small button's label lies from its own start.
const double _labelInset = 12;

/// What the title is about, under its heading, and its tags (plan 4B, Task
/// 4B-5). It has [gutter] at its sides.
///
/// A text that is longer than its lines ([TitleSizes.textLines]) is cut there
/// and has Read more under it, which opens it in place, still, and closes it
/// again; so does a tap on the text. Whether it is cut is known in the layout
/// that draws it. Closed from far down, the page scrolls back to its heading.
///
/// A title without a text says so. The text and the tags are read once, when
/// [item] lands.
class TitleSynopsis extends StatefulWidget {
  const TitleSynopsis({
    super.key,
    required this.item,
    required this.sizes,
    required this.gutter,
    this.credits = const [],
    this.textWidth = plainWidth,
  });

  /// How wide the text is at the most, where nobody says otherwise.
  static const double plainWidth = 700;

  final MultimediaItem item;

  /// Who made it, a line for each, between the text and the tags: "Director: Jane
  /// Roe".
  final List<TitleCredit> credits;
  final TitleSizes sizes;
  final EdgeInsetsDirectional gutter;

  /// How wide the text is at the most.
  final double textWidth;

  @override
  State<TitleSynopsis> createState() => _TitleSynopsisState();
}

class _TitleSynopsisState extends State<TitleSynopsis> {
  final _textKey = GlobalKey();

  late String? _text;
  late List<String> _tags;

  bool _isOpen = false;

  /// Whether the text has more lines than it shows closed, as last laid out.
  bool _isLong = false;

  @override
  void initState() {
    super.initState();
    _readItem();
  }

  @override
  void didUpdateWidget(TitleSynopsis oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.item, oldWidget.item)) return;
    _readItem();
  }

  void _readItem() {
    _text = synopsisOf(widget.item.description);
    _tags = tagsOf(widget.item.tags);
  }

  void _toggle() {
    if (_isOpen) _goToHeading();
    setState(() => _isOpen = !_isOpen);
  }

  /// Scrolls to the heading when the text begins above what is in sight: closed
  /// there, it would leave the person somewhere further down the page.
  void _goToHeading() {
    final position = Scrollable.maybeOf(context)?.position;
    final text = scrollOffsetOf(_textKey.currentContext?.findRenderObject());
    final heading = scrollOffsetOf(context.findRenderObject());
    if (position == null || text == null || heading == null) return;
    if (text >= position.pixels) return;
    position.jumpTo(math.max(position.minScrollExtent, heading));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final gutter = widget.gutter;
    final text = _text;
    final style = tokens.typography.body.copyWith(color: tokens.colors.text2);
    final hasTags = _tags.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          // The header has the page's gutter, and not the room at the sides of
          // a window that is cut.
          padding: gutter.subtract(
            EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
          ),
          child: NfSectionHeader(title: l10n.synopsis),
        ),
        SizedBox(height: spacing.s8),
        Padding(
          padding: gutter,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.textWidth),
              child: text == null
                  ? Text(
                      l10n.noDescription,
                      style: style.copyWith(color: tokens.colors.text3),
                    )
                  : _textOf(text, style, hasTags: hasTags, l10n: l10n),
            ),
          ),
        ),
        for (final credit in widget.credits)
          Padding(
            padding: gutter.add(EdgeInsets.only(top: spacing.s4)),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.textWidth),
                child: Text(
                  credit.lineOn(l10n),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.label.copyWith(
                    color: tokens.colors.text1,
                  ),
                ),
              ),
            ),
          ),
        if (hasTags)
          Padding(
            padding: gutter.add(
              EdgeInsetsDirectional.only(
                top: widget.credits.isEmpty ? spacing.s4 : spacing.s8,
              ),
            ),
            child: NfTags(_tags),
          ),
      ],
    );
  }

  Widget _textOf(
    String text,
    TextStyle style, {
    required bool hasTags,
    required AppLocalizations l10n,
  }) {
    final lines = widget.sizes.textLines;
    // Read here too: with another text size what stands under the text is laid
    // out again, and only then does it know whether that is cut.
    final line = scaledLineHeight(MediaQuery.textScalerOf(context), style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          excludeFromSemantics: true,
          onTap: () {
            if (_isLong) _toggle();
          },
          child: Text(
            linesInOwnDirection(
              context,
              _isOpen ? text : startOfSynopsis(text),
            ),
            key: _textKey,
            maxLines: _isOpen ? null : lines,
            // An ellipsis without a number of lines cuts at the first one.
            overflow: _isOpen ? TextOverflow.clip : TextOverflow.ellipsis,
            style: style,
          ),
        ),
        // Laid out after the text, in the same layout.
        LayoutBuilder(
          builder: (context, _) {
            _isLong = _isCut(text, line, lines);
            if (!_isLong) {
              return SizedBox(height: hasTags ? context.nf.spacing.s8 : 0);
            }
            return Transform.translate(
              offset: switch (Directionality.of(context)) {
                TextDirection.ltr => const Offset(-_labelInset, 0),
                TextDirection.rtl => const Offset(_labelInset, 0),
              },
              child: NfButton(
                label: _isOpen ? l10n.showLess : l10n.showMore,
                style: NfButtonStyle.text,
                size: NfButtonSize.s,
                onPressed: _toggle,
                stopId: _moreStop,
                order: -2,
              ),
            );
          },
        ),
      ],
    );
  }

  /// Whether [text] has more than [lines] lines, by the layout it has just had.
  bool _isCut(String text, double line, int lines) {
    final drawn = _textKey.currentContext?.findRenderObject();
    if (drawn is! RenderParagraph) return false;
    if (!_isOpen) {
      return startOfSynopsis(text).length < text.length ||
          drawn.didExceedMaxLines;
    }
    return drawn.size.height > lines * line + 1;
  }
}

/// Still grey shapes in the text's place while the title loads.
///
/// They are as high as a text that is cut, with Read more and a row of tags
/// under it, which most titles have ([heightOf]), so what stands under them
/// stays where it is when the title lands.
class SynopsisSkeleton extends StatelessWidget {
  const SynopsisSkeleton({
    super.key,
    required this.sizes,
    this.hasCredits = false,
    this.textWidth = TitleSynopsis.plainWidth,
  });

  final TitleSizes sizes;

  /// How wide it is at the most, as the text will be.
  final double textWidth;

  /// Whether a title of this kind has a line of credits, most of the time.
  final bool hasCredits;

  /// How high it is, and a closed [TitleSynopsis] with Read more and one row of
  /// tags, and with a line of credits where it [hasCredits].
  static double heightOf(
    BuildContext context,
    TitleSizes sizes, {
    bool hasCredits = false,
  }) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final scaler = MediaQuery.textScalerOf(context);
    final more = [
      tokens.sizes.buttonS,
      tokens.sizes.touchTarget,
      scaledLineHeight(scaler, tokens.typography.buttonS),
    ].reduce(math.max);
    return scaledLineHeight(scaler, tokens.typography.titleM) +
        spacing.s8 +
        sizes.textLines * scaledLineHeight(scaler, tokens.typography.body) +
        more +
        (hasCredits
            ? spacing.s4 +
                  scaledLineHeight(scaler, tokens.typography.label) +
                  spacing.s8
            : spacing.s4) +
        NfTags.heightOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final lines = sizes.textLines;
    final scaler = MediaQuery.textScalerOf(context);
    final line = scaledLineHeight(scaler, tokens.typography.body);
    return SizedBox(
      height: heightOf(context, sizes, hasCredits: hasCredits),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: textWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height:
                    scaledLineHeight(scaler, tokens.typography.titleM) +
                    tokens.spacing.s8,
              ),
              for (var at = 1; at <= lines; at++)
                SizedBox(
                  height: line,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: at == lines ? .6 : 1,
                      child: const NfSkeleton.text(width: double.infinity),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
