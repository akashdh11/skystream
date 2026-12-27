import 'dart:math' as math;

import 'package:flutter/foundation.dart' show VoidCallback, immutable;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        BorderRadius,
        EdgeInsetsDirectional,
        FontWeight,
        TextOverflow,
        TextPainter,
        TextScaler,
        TextSpan,
        TextStyle;
import 'package:flutter/widgets.dart'
    show
        Align,
        BoxConstraints,
        BuildContext,
        Center,
        ClipRRect,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        Directionality,
        ExcludeSemantics,
        Expanded,
        Flexible,
        LayoutBuilder,
        MainAxisSize,
        MediaQuery,
        OverflowBox,
        Padding,
        Row,
        Semantics,
        SizedBox,
        StatelessWidget,
        Text,
        TextDirection,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../adaptive/form_factor.dart' show FormFactor;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../controls/nf_button.dart' show NfButton, NfButtonSize;
import '../controls/nf_icon_button.dart' show NfIconButton, NfIconButtonStyle;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_own_way.dart' show NfOwnWay;
import '../text/nf_whole_words.dart' show NfWholeWords;

/// One of the things at the end of an [NfPageHeader], and what of it is drawn.
///
/// The header sets what a person sees on its gutter and apart from the title,
/// and off a TV an icon button is seen smaller than it is: its disc lies in a
/// box that takes a finger's tap. No header can tell that from every widget it
/// is given, since one may build the button in its turn, so the page says it
/// here, by the constructor. A button that the header can see asserts in the
/// wrong one. How wide that room is stays the kit's to know.
@immutable
class NfPageHeaderPart {
  /// Anything that is drawn from one edge of its box to the other: a labelled
  /// button, a word. An icon button is not: it has
  /// [NfPageHeaderPart.iconButton].
  const NfPageHeaderPart(this.child)
    : assert(
        child is! NfIconButton,
        'an icon button is drawn smaller than its box, and the header makes up '
        'for that: give it with NfPageHeaderPart.iconButton',
      ),
      _disc = false;

  /// An icon button of size m, or a widget that builds one.
  const NfPageHeaderPart.iconButton(this.child)
    : assert(
        child is! NfButton,
        'a labelled button is drawn from one edge of its box to the other: '
        'give it with NfPageHeaderPart(...), not with .iconButton',
      ),
      _disc = true;

  /// What stands there.
  final Widget child;

  /// Whether [child] is a disc in its touch target.
  final bool _disc;
}

/// The header of a pushed page: View all, a catalog, a title's page (AA §3;
/// R3-50, R3-51).
///
/// ## Off a TV
///
/// A floating Back, `NfIconButton(icon: NfIcons.back, style: floating, size:
/// m)`: a 40 dp `#141414` disc with a hairline, its disc on the gutter. Then,
/// 12 dp from the disc, the [title] in the type ramp's `titleL`, text-1, on
/// one line, or on [titleLines] at the most, ending in an ellipsis where it is
/// too long (in large text it is drawn smaller first), and under it the [subtitle], if there is one, in `body`, text-2:
/// the add-on of a catalog, say (SRCH-23). The subtitle wraps where it must.
/// The Back and the text are centred on each other, and the header ends on the
/// gutter at the other side.
///
/// The Back lies in its 48 dp touch target, whose 4 dp of room at each side
/// of the disc the header takes off the gutter and the gap, so the disc
/// itself lines up with the gutter, as the boards draw it. It is named
/// [backLabel], its tooltip and what a screen reader calls it, calls [onBack]
/// for a tap, a click or an activation key, and registers the stop
/// [backStopId]. A header given no [onBack] has no Back, and its title sits on
/// the gutter.
///
/// ## As the bar at the window's top
///
/// With [isBar] the header is the bar of a page that is alone in its window, off
/// a TV: 56 dp high, right under the status bar on a phone held upright, and on
/// the navigation pill's line in every other window, with the Back and the text
/// in its middle (`NfSizes.barMiddle`). In those the Back is 32 dp from the
/// window's side and not on the gutter (`NfSizes.barSide`). The page keeps what
/// the system has at the top and the sides clear, and adds nothing of its own.
///
/// A title too long for its line is drawn smaller there, down to the ramp's
/// `titleM`, before it wraps or is cut: "CloudStream Extensions" beside a button
/// on a phone made its bar higher than the others' (27 December 2026).
///
/// ## A page inside another
///
/// Where a page stands beside the list it belongs to, as in Settings' panes, its
/// header shows the way to it (plan 6A, Task 6A-7): the [parents], outermost
/// first, in text-3, each with an arrow after it, and then the title, "App Data
/// & Developer › Developer options". While that is too long for one line, the
/// outermost parents give way to an "…", and when no parent has room the title
/// stands alone, on as many lines as it may have. A screen reader hears every
/// name, whatever is drawn.
///
/// ## With something after the title
///
/// A [titleEnd] stands 12 dp after the title, on the title's own line, such as
/// the switch of what the page is about (the extension pages, 26 December 2026).
/// The title gives way to it, over more lines or cut as it would be anyhow, and
/// it never goes over the header's end. The subtitle stays under both. A screen
/// reader comes to it after the title.
///
/// ## On a TV
///
/// No Back: the remote has one. The title is `titleL` (20 dp on 24, the
/// board's 40 px on 48) with its top 28 dp from the top of the header (the
/// board's 56 px), on the gutter, and the subtitle is under it. The header has
/// no stop.
///
/// ## With an icon
///
/// A [subtitleIcon] goes before the subtitle: an add-on's before its name, as
/// its catalog has it (SRCH-23; plan 3S). The two are then a line of their own
/// size, the ramp's `label` in the regular weight, text-2, which ends in an
/// ellipsis where it is too long. On a phone the line is under the title. On a
/// larger device and a TV it follows the title on the title's own line, 12 dp
/// from it. On a line too short for both, one that takes less than its share
/// leaves the rest to the other: seven tenths for the title, three for the
/// icon and the subtitle.
///
/// The icon is a square of 16 dp on a phone, 20 on a larger device and 15 on
/// a TV, its corners round, and a screen reader hears nothing of it.
///
/// ## What stands at the end
///
/// The parts of [end], one or a few icon buttons of size m say, end on the
/// gutter: the last one's disc off a TV, whose touch target reaches past it as
/// the Back's does. They are 8 dp apart, or `NfSpacing.tvControlGap` on a TV,
/// and 12 dp from the title, from what is drawn to what is drawn. The title
/// gives way to them, never they to it.
///
/// Off a TV they are centred on the text, as the Back is. On a TV they stand on
/// the title's own line, which stays where it is without them, and they are the
/// header's only stops. What of them only the page can see to is said at [end].
///
/// ## Both
///
/// The title is a heading to a screen reader, unless [titleIsHeading] is false.
/// Every rule is in start and end
/// terms: in right-to-left the Back is at the right, its arrow mirrored, and
/// the title to its left. In every language a screen reader goes from the Back
/// to the title, the subtitle and the [end]; Tab and the arrow keys go from the
/// Back to the [end]. The text is styled in full, with explicit colours, as the
/// section header's is (1C Ruling 62).
///
/// In large text a title that may wrap is set smaller where one of its words is
/// wider than the line, as "CloudStream" at 200 % on a phone 360 dp wide, but
/// never smaller than at 100 % (`NfWholeWords`). The header measures the room it
/// gets for that, so it can't stand in an `IntrinsicHeight` or an
/// `IntrinsicWidth`.
///
/// Nothing animates at rest.
class NfPageHeader extends StatelessWidget {
  /// A header that says [title], with [subtitle] under it, or beside it with
  /// [subtitleIcon], and off a TV a Back named [backLabel] that calls
  /// [onBack], registered as [backStopId]. [end] stands at its end.
  ///
  /// Off a TV, [onBack] needs [backLabel].
  const NfPageHeader({
    super.key,
    required this.title,
    this.parents = const [],
    this.titleLines = 1,
    this.titleIsHeading = true,
    this.titleEnd,
    this.subtitle,
    this.subtitleIcon,
    this.onBack,
    this.backLabel,
    this.backStopId,
    this.end = const [],
    this.isBar = false,
  }) : assert(
         title != null || subtitle == null,
         'a subtitle stands under a title',
       ),
       assert(
         title != null || titleEnd == null,
         'what stands after the title needs one',
       );

  /// What the page is: its title, on one line unless [titleLines] says more.
  /// It is a parameter because the kit holds no strings. Null, which has no
  /// [subtitle] either, says nothing there: a title's page has its name on its
  /// picture, and the header only once that has scrolled away (plan 4B, 4B-R5).
  final String? title;

  /// The names of the pages that lead to this one, outermost first, or none for
  /// a page whose header says only what it is.
  final List<String> parents;

  /// The most lines the title takes: one, unless the page's names are long. Null
  /// is as many as it needs, as a settings page has it: "App Data & Developer"
  /// needs two on a phone, and four at a large text size in some languages (plan
  /// 6A).
  final int? titleLines;

  /// Whether the [title] is the page's heading to a screen reader. It is not
  /// where the page has its name as a heading elsewhere, and shows it here only
  /// while that is scrolled away: a page has one.
  final bool titleIsHeading;

  /// What stands right after the title, or null for nothing: see "With
  /// something after the title". It says what it is about by itself, for a screen
  /// reader may come to it without the title.
  final Widget? titleEnd;

  /// The line under the title, if there is one: the add-on a catalog comes
  /// from, say.
  final String? subtitle;

  /// What goes before the [subtitle], filling the square it is given, or null
  /// for nothing: see "With an icon". It is drawn only with a subtitle.
  final Widget? subtitleIcon;

  /// Called when the Back is chosen, off a TV. Null for no Back. A TV has none
  /// whatever this is.
  final VoidCallback? onBack;

  /// The Back's name: its tooltip, and what a screen reader calls it ("Back").
  /// Off a TV a header with [onBack] has one.
  final String? backLabel;

  /// The id of the Back's `FocusStop`, or null to register none.
  final String? backStopId;

  /// What stands at the header's end, from the title on: none, as a rule.
  ///
  /// Three things about them only the page can see to:
  ///
  /// - **A part that comes and goes has a key,** on its widget. Without one it
  ///   takes the focus of the part after it: an "Install all" that appears in
  ///   front of a focused "Refresh" then has the focus, and the next OK
  ///   installs all.
  /// - **A part that builds nothing is left out.** Its gap would stay, and the
  ///   last button would end short of the gutter. What isn't known yet can
  ///   stand there as a disabled button: once it is known nothing moves, and
  ///   the focus stays.
  /// - **A labelled button belongs in the page on a phone.** Beside one the
  ///   title has no room left there at large text, and the parts then run over
  ///   the edge.
  final List<NfPageHeaderPart> end;

  /// Whether this is the bar at the window's top, and stands where every page
  /// has it: see "As the bar at the window's top". A TV has none, and nothing
  /// changes there.
  final bool isBar;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final type = tokens.typography;
    final sizes = tokens.sizes;
    final gutter = tokens.spacing.gutter;
    final tv = tokens.device == DeviceClass.tv;
    final bar = isBar && !tv ? FormFactor.of(context).navChrome : null;
    final onBack = tv ? null : this.onBack;
    assert(
      onBack == null || backLabel != null,
      "off a TV a page header's Back is named by backLabel: a header with "
      'onBack has one',
    );
    assert(
      end.every(
        (part) => switch (part.child) {
          NfIconButton(:final size) => size == NfButtonSize.m,
          _ => true,
        },
      ),
      'an icon button at the end of a page header is of NfButtonSize.m, whose '
      'disc the gutter and the gaps are made for',
    );
    final title = this.title;
    assert(
      title != null || parents.isEmpty,
      'the way to a page stands before its title',
    );
    final style = type.titleL.copyWith(color: colors.text1);
    final name = title == null
        ? const SizedBox.shrink()
        : Semantics(
            // A node of its own. A header without a Back would lend its words to
            // whatever it stands in: Settings' title was a heading round the first
            // group too, and a screen reader framed both.
            container: true,
            header: titleIsHeading,
            headingLevel: titleIsHeading ? 1 : null,
            label: parents.isEmpty ? null : [...parents, title].join(', '),
            child: parents.isEmpty
                ? bar == null
                      ? _titleOf(context, title, titleLines, style)
                      : _BarTitle(title: title, lines: titleLines)
                : ExcludeSemantics(
                    child: _Way(
                      parents: parents,
                      title: title,
                      titleLines: titleLines,
                      style: style,
                    ),
                  ),
          );
    final heading = titleEnd == null
        ? name
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: name),
              SizedBox(width: tokens.spacing.s12),
              titleEnd!,
            ],
          );
    final subtitle = this.subtitle;
    final icon = subtitleIcon;
    final Widget text;
    if (subtitle == null) {
      text = heading;
    } else {
      // One node to a screen reader's order, which is Back, title, subtitle
      // in every language. Each by itself was ordered by where its box lay
      // beside the Back's: a subtitle came before a title wider than itself,
      // and a title before the Back over a subtitle of four lines or more.
      text = Semantics(
        container: true,
        explicitChildNodes: true,
        child: icon != null && tokens.device != DeviceClass.phone
            ? LayoutBuilder(
                builder: (context, constraints) {
                  final gap = tokens.spacing.s12;
                  final room = math.max(0.0, constraints.maxWidth - gap);
                  final (size, _, between) = _iconLook(tokens);
                  final name =
                      size +
                      between +
                      nfLabelWidthOf(context, subtitle, _nameStyle(tokens));
                  return Row(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.max(room * .7, room - name),
                        ),
                        child: heading,
                      ),
                      SizedBox(width: gap),
                      Flexible(
                        child: _iconLine(context, tokens, icon, subtitle),
                      ),
                    ],
                  );
                },
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading,
                  if (icon == null)
                    Text(
                      subtitle,
                      // A bar has room for a small line under the title.
                      style: bar == null
                          ? type.body.copyWith(color: colors.text2)
                          : _nameStyle(tokens),
                    )
                  else
                    _iconLine(context, tokens, icon, subtitle),
                ],
              ),
      );
    }
    // In the bar's middle. The bar is higher only for what is, as in large text.
    Widget placed(Widget header) => bar == null
        ? header
        : Padding(
            padding: EdgeInsetsDirectional.only(
              top: sizes.barTop(
                bar,
                safe: MediaQuery.viewPaddingOf(context).top,
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: sizes.barHeight),
              child: Center(heightFactor: 1, child: header),
            ),
          );
    if (onBack == null && end.isEmpty) {
      return placed(
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: gutter,
            end: gutter,
            top: tv ? tvPx(56) : 0,
          ),
          // As wide as its row, and as high as the text.
          child: Align(
            alignment: AlignmentDirectional.topStart,
            heightFactor: 1,
            child: text,
          ),
        ),
      );
    }
    // The room the touch target leaves round the disc at each side, which the
    // gutter and the gap take back, so the disc lies on the gutter and 12 dp
    // from the title.
    final room = NfTouchTarget.applies(tokens, sizes.buttonM, onDesktop: true)
        ? (sizes.touchTarget - sizes.buttonM) / 2
        : 0.0;
    double roomOf(NfPageHeaderPart part) => part._disc ? room : 0;
    final between = tv ? tokens.spacing.tvControlGap : tokens.spacing.s8;
    final parts = [
      for (final (i, part) in end.indexed) ...[
        SizedBox(
          width: i == 0
              ? tokens.spacing.s12 - roomOf(part)
              : between - roomOf(end[i - 1]) - roomOf(part),
        ),
        part.child,
      ],
    ];
    if (tv) {
      // The parts' middle is the title's. A button is higher than the title's
      // line, so it begins above it, and the title stays where it is.
      final line = scaledLineHeight(
        MediaQuery.textScalerOf(context),
        type.titleL,
      );
      final height = math.max(sizes.buttonM, line);
      final above = (height - line) / 2;
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: gutter,
          end: gutter,
          top: tvPx(56) - above,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(top: above),
                child: text,
              ),
            ),
            SizedBox(
              height: height,
              child: Row(mainAxisSize: MainAxisSize.min, children: parts),
            ),
          ],
        ),
      );
    }
    var side = gutter;
    if (bar != null) {
      // The view's padding, not the media's: the page has kept it clear.
      final view = MediaQuery.viewPaddingOf(context);
      final safe = Directionality.of(context) == TextDirection.ltr
          ? view.left
          : view.right;
      side = sizes.barSide(bar, gutter: gutter, safe: safe) - safe;
    }
    // Beside a phone's notch the disc stands at the header's very start, and the
    // room of its touch target reaches past that.
    final past = math.max(0.0, room - side);
    Widget disc(Widget back) => past == 0
        ? back
        : SizedBox(
            width: sizes.touchTarget - past,
            height: sizes.touchTarget,
            child: OverflowBox(
              alignment: AlignmentDirectional.centerEnd,
              maxWidth: sizes.touchTarget,
              child: back,
            ),
          );
    return placed(
      Padding(
        padding: EdgeInsetsDirectional.only(
          start: onBack == null ? gutter : math.max(0, side - room),
          end: end.isEmpty ? gutter : gutter - roomOf(end.last),
        ),
        child: Row(
          children: [
            if (onBack != null) ...[
              disc(
                NfIconButton(
                  icon: NfIcons.back,
                  tooltip: backLabel ?? '',
                  onPressed: onBack,
                  style: NfIconButtonStyle.floating,
                  size: NfButtonSize.m,
                  stopId: backStopId,
                ),
              ),
              SizedBox(
                width:
                    (bar == null ? tokens.spacing.s12 : sizes.barGap(bar)) -
                    room,
              ),
            ],
            Expanded(child: text),
            ...parts,
          ],
        ),
      ),
    );
  }

  /// The icon's side, its corners' radius and the gap to the subtitle.
  static (double, double, double) _iconLook(NfTokens tokens) =>
      switch (tokens.device) {
        DeviceClass.phone => (16, 4, 6),
        DeviceClass.tv => (tvPx(30), tvPx(9), tvPx(8)),
        _ => (20, 6, 8),
      };

  /// The style of a subtitle with an icon.
  static TextStyle _nameStyle(NfTokens tokens) => tokens.typography.label
      .copyWith(color: tokens.colors.text2, fontWeight: FontWeight.w400);

  /// [subtitle] after its [icon], on one line.
  static Widget _iconLine(
    BuildContext context,
    NfTokens tokens,
    Widget icon,
    String subtitle,
  ) {
    final (size, radius, gap) = _iconLook(tokens);
    final way = NfOwnWay.of(context, subtitle);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: SizedBox.square(dimension: size, child: icon),
          ),
        ),
        SizedBox(width: gap),
        Flexible(
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: way.textDirection,
            textAlign: way.textAlign,
            style: _nameStyle(tokens),
          ),
        ),
      ],
    );
  }
}

/// A bar's title: on one line as large as fits, down to the size of `titleM`, and
/// else in `titleM` on at most [lines] lines.
class _BarTitle extends StatelessWidget {
  const _BarTitle({required this.title, required this.lines});

  final String title;
  final int? lines;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final style = tokens.typography.titleL.copyWith(color: tokens.colors.text1);
    final small = tokens.typography.titleM.copyWith(color: tokens.colors.text1);
    final scaler = MediaQuery.textScalerOf(context);
    final least = scaler.scale(small.fontSize!) / scaler.scale(style.fontSize!);
    final width = nfLabelWidthOf(context, title, style, isName: true);
    final way = NfOwnWay.ofName(context, title);
    return LayoutBuilder(
      builder: (context, constraints) => width * least <= constraints.maxWidth
          ? NfFitLine(
              least: least,
              child: NfLettersFeet(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: way.textDirection,
                  textAlign: way.textAlign,
                  style: style,
                ),
              ),
            )
          : _titleOf(context, title, lines, small),
    );
  }
}

/// The title of a page inside another, after the names of its [parents], on one
/// line: with as many of them as fit, the nearest first.
class _Way extends StatelessWidget {
  const _Way({
    required this.parents,
    required this.title,
    required this.titleLines,
    required this.style,
  });

  final List<String> parents;
  final String title;
  final int? titleLines;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final dim = TextStyle(color: context.nf.colors.text3);
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    // Flutter mirrors the arrow in a right-to-left line.
    TextSpan way(Iterable<String> before) => TextSpan(
      style: style,
      children: [
        for (final name in before) TextSpan(text: '$name › ', style: dim),
        TextSpan(text: title),
      ],
    );
    bool fits(TextSpan span, double width) {
      final painter = TextPainter(
        text: span,
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final fits = painter.width <= width;
      painter.dispose();
      return fits;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final ways = [
          way(parents),
          for (var left = 1; left <= parents.length; left++)
            way(['…', ...parents.skip(left)]),
        ];
        for (final span in ways) {
          if (fits(span, constraints.maxWidth)) return Text.rich(span);
        }
        return _titleOf(context, title, titleLines, style);
      },
    );
  }
}

/// [title] on [lines] lines at most. In large text one that may wrap keeps its
/// words whole, and one that may not is drawn smaller before it is cut. A name that
/// goes the other way than the page is cut at its own end ([NfOwnWay]).
Widget _titleOf(
  BuildContext context,
  String title,
  int? lines,
  TextStyle style,
) {
  final way = NfOwnWay.ofName(context, title);
  Widget text([TextScaler? scaler]) => Text(
    title,
    maxLines: lines,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    textDirection: way.textDirection,
    textAlign: way.textAlign,
    style: style,
    textScaler: scaler,
  );
  return lines == 1
      ? NfFitLine.label(context, style, text())
      : NfWholeWords(texts: [(title, style)], isName: true, builder: text);
}
