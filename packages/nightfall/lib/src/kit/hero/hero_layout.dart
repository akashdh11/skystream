import 'dart:math' as math;
import 'dart:ui' show Size, TextDirection;

import 'package:flutter/foundation.dart'
    show immutable, precisionErrorTolerance;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Directionality,
        EdgeInsets,
        FontWeight,
        MediaQuery,
        TextScaler;

import '../../adaptive/adaptive_types.dart' show DeviceClass, WindowClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../text/nf_label_width.dart' show nfTextHeightOf;
import 'nf_hero_queue.dart' show NfHeroQueue;

/// Under this window height, in dp, the hero is a [HeroFrame.short] one,
/// whatever the window's width (R3-16).
const double _shortWindow = 480;

/// The logo's box, as every board draws it: 300 × 140 dp at most.
const Size _logoBox = Size(300, 140);

/// A badge's room above and below its label, as `NfCardBadge` draws it: 2 dp,
/// and on a TV the board's 3 px.
const double _badgeDown = 2;

/// How much the title grows with the person's text size at the most: it is the
/// largest text of the page already, and larger still it would be cut. Android
/// scales large text less by itself, and so do the titles of iOS.
const double _titleGrows = 1.3;

/// What a low window shows under the hero in large text at the least, so that
/// what follows is seen to follow. In one that is narrow too the pause's distance
/// from the buttons goes off it.
const double _peek = 24;

/// The least room between the words' box and the queue beside it (H10).
const double _besideWords = 24;

/// The gap between a slide's poster and the queue under it, whose panel takes a
/// part of it.
const double _overQueue = 24;

/// The least height a poster is worth showing at, beside the words.
const double _leastPoster = 120;

/// The widest a backdrop is drawn, in heights of the art: at 3.2 a picture of
/// 16:9 shows more than half of its height. A large window's hero is as high as
/// that asks for, up to 60 % of the window ([HeroFrame._heightOn]).
const double _widest = 3.2;

/// The most a poster beside the words is high: larger, it would be drawn beyond
/// what most of them hold.
const double _mostPoster = 480;

/// The geometry of the dashes: the current one's width and the others', how
/// high each is, and the gap between two.
typedef HeroDashes = ({
  double current,
  double other,
  double height,
  double gap,
});

/// Where the art draws a slide's picture, as [HeroLayout.places] works it out:
/// the [art]'s own box, which a poster fills or its light does; the [backdrop]'s,
/// at the art's end, as wide as the art but in a window that is wide and low; and
/// the poster's own, [card], [end] in from the art's end and [top] down it, or
/// null where it fills the art or has no room beside the words.
typedef HeroPlaces = ({
  Size art,
  Size backdrop,
  bool posterFills,
  ({Size size, double end, double top})? card,
});

/// The hero's frames (plan 3S, decision 1), with what their boards measure:
/// the window's size and the device pick one ([HeroFrame.of]). Every length is
/// in dp, and a TV's are its board's px, halved.
///
/// Internal to the hero: the barrel does not export it.
enum HeroFrame {
  /// A TV: a card 280 dp tall, a gutter in from each side of the width its
  /// parent gives it. It has no buttons (decision 6).
  tv(
    width: 550,
    bottom: 26,
    metaGap: 9,
    actionsGap: 0,
    dashesGap: 9,
    dashes: (current: 28, other: 6, height: 3, gap: 4.5),
  ),

  /// A window under 480 dp tall, whatever its width: a phone held sideways.
  short(
    width: 420,
    bottom: 24,
    metaGap: 10,
    actionsGap: 10,
    dashesGap: 10,
    dashes: (current: 22, other: 6, height: 4, gap: 6),
  ),

  /// Compact: a phone held upright, and any window as narrow. The words take
  /// all the width between their insets.
  compact(
    bottom: 24,
    metaGap: 12,
    actionsGap: 16,
    dashesGap: 18,
    dashes: (current: 22, other: 6, height: 4, gap: 6),
  ),

  /// Medium and expanded: a tablet, either way up.
  medium(
    width: 520,
    bottom: 28,
    metaGap: 12,
    actionsGap: 16,
    dashesGap: 18,
    dashes: (current: 24, other: 6, height: 4, gap: 6),
  ),

  /// Large: a desktop's window.
  large(
    width: 580,
    bottom: 40,
    metaGap: 14,
    actionsGap: 18,
    dashesGap: 20,
    dashes: (current: 28, other: 8, height: 4, gap: 6),
  );

  const HeroFrame({
    this.width = double.infinity,
    required this.bottom,
    required this.metaGap,
    required this.actionsGap,
    required this.dashesGap,
    required this.dashes,
  });

  /// The widest the words are.
  final double width;

  /// How far the dashes lie above the art's bottom.
  final double bottom;

  /// The gaps down the words: from the title to the meta row, from there to the
  /// buttons, and from the buttons, on a TV the meta row, to the dashes.
  final double metaGap;
  final double actionsGap;
  final double dashesGap;

  /// The dashes.
  final HeroDashes dashes;

  /// The frame on the layout of [context]. Off a TV it reads the window's
  /// size; on a TV, nothing but the device.
  static HeroFrame of(BuildContext context) {
    if (context.nf.device == DeviceClass.tv) return tv;
    final window = MediaQuery.sizeOf(context);
    if (window.height < _shortWindow) return short;
    return switch (WindowClass.forWidth(window.width)) {
      WindowClass.compact => compact,
      WindowClass.medium || WindowClass.expanded => medium,
      WindowClass.large => large,
    };
  }

  /// The hero's height on the layout of [context]: the boards' heights on the
  /// boards' windows, and a share of any other. A TV's reads no window. On a
  /// monitor larger than the board's, 640 dp would be a strip, so there it grows
  /// with the window's width as long as three fifths of its height hold it.
  double _heightOn(BuildContext context) {
    late final window = MediaQuery.sizeOf(context);
    late final height = window.height;
    return switch (this) {
      tv => tvPx(560),
      short => height * 70 / 100,
      compact => math.min(500, height * 60 / 100),
      medium => math.min(620, height * 65 / 100),
      large => math.min(
        height * 72 / 100,
        math.max(640, math.min(window.width / _widest, height * 60 / 100)),
      ),
    };
  }
}

/// What the hero lays out on one layout (plan 3S, decisions 1 to 3), worked
/// out from the window, the device and the text scale before anything is built,
/// and never measured.
///
/// The words are laid from the art's bottom up: the dashes, the buttons, which
/// a TV has none of, the meta row, and the title or the logo, over which there
/// is only picture. This says how much room each is given at its tallest, for the
/// whole hero, which decides what goes when they don't fit. A slide's own words may
/// take less, and then they, and the shade behind them, start lower.
///
/// Internal to the hero: the barrel does not export it.
@immutable
class HeroLayout {
  const HeroLayout._({
    required this.frame,
    required this.size,
    required this.art,
    required this.artStart,
    required this.radius,
    required this.start,
    required this.end,
    required this.width,
    required this.lift,
    required this.titleScaler,
    required this.titleLines,
    required this.title,
    required this.logo,
    required this.meta,
    required this.metaRow,
    required this.actionRow,
    required this.queue,
    required this._queueHeights,
    required this.places,
  });

  /// The layout at [context]. [logo] and [meta] say whether any slide has a logo
  /// and a meta row, [topInset] how far down the art something lies over it that
  /// the words keep clear of (`NfHero.contentTopInset`), [tvWidth] is the width a
  /// TV's hero is given, the window's when null, and [next] how many slides a
  /// queue has to show, 0 for no queue.
  ///
  /// Where the words don't fit, parts of them go until they do, in decision
  /// 3's order: the logo's box shrinks from 140 dp to two title lines, the meta
  /// row goes, and the title keeps one line, the logo's box with it. A short
  /// window gives up the title's second line first of all, and the logo's box goes
  /// on to that one line before the meta row goes, so one slide's logo costs the
  /// others nothing. The buttons and
  /// the dashes never go: the hero is never lower than they, one title line and
  /// what lies over its top need. In a short window it is as high as the meta
  /// row needs too, where three quarters of the window hold it: a toolbar under
  /// the navigation pill would take that row on most phones held sideways.
  ///
  /// **In large text** (`NfType.isLarge`, never on a TV) a line of the title
  /// holds a word or two, so it has three lines, two in a short window. It keeps
  /// two for as long as it can: the third goes first of all, and the meta row
  /// before the second.
  /// The hero gets as high as the most of this needs that three quarters of the
  /// window hold, or in a short one all of it but [_peek]. At any size the title
  /// grows [_titleGrows] times at the most.
  ///
  /// Of the [titles] it is asked how high their lines are: in Hindi, Kannada or
  /// Arabic the letters come from another font than the digits and the spaces,
  /// and a line is up to a fifth higher. What has no room under such lines goes,
  /// as above. The hero's height doesn't hang on them, so it is as high before
  /// its slides are there.
  factory HeroLayout.of(
    BuildContext context, {
    bool logo = false,
    bool meta = false,
    Iterable<String> titles = const [],
    double topInset = 0,
    double? tvWidth,
    int next = 0,
  }) {
    final tokens = context.nf;
    final type = tokens.typography;
    final frame = HeroFrame.of(context);
    final tv = frame == HeroFrame.tv;
    final short = frame == HeroFrame.short;
    final scaler = MediaQuery.textScalerOf(context);

    final titleScaler = scaler.clamp(maxScaleFactor: _titleGrows);
    final titleLine = scaledLineHeight(titleScaler, type.display);
    final large = !tv && type.isLarge(scaler);
    final titleStyle = type.display.copyWith(fontWeight: FontWeight.w700);
    final titleHigh = [
      titleLine,
      if (large)
        for (final title in titles)
          nfTextHeightOf(
            context,
            title,
            titleStyle,
            width: double.infinity,
            maxLines: 1,
            scaler: titleScaler,
            isName: true,
          ),
    ].reduce(math.max);
    // A label's line with a little room over and under it, as much as a caption's
    // line and a badge's own: the slide's words and all under it stand by this.
    final metaRow = math.max(
      scaledLineHeight(scaler, type.caption) + 2 * (tv ? tvPx(3) : _badgeDown),
      scaledLineHeight(scaler, type.label),
    );
    // A TV's hero is one stop, with no buttons (decision 6).
    final actionRow = tv ? 0.0 : tokens.sizes.buttonL;
    // The art lies `inset` in from each side of the hero, which is as wide as
    // the window, and a TV's as its parent makes it (R3-16).
    final (:inset, :radius) = artFrameOf(context);
    final width = (tv ? tvWidth : null) ?? MediaQuery.sizeOf(context).width;

    // The words start on the line that the page's rows do, the gutter in from
    // the side, and clear of a cutout by it, on the side it is on (H12). In a
    // TV's card, which starts on that line itself, they lie the board's 64 px
    // in from its sides.
    final gutter = tv ? tvPx(64) : tokens.spacing.gutter;
    final cutouts = tv ? EdgeInsets.zero : MediaQuery.viewPaddingOf(context);
    final ltr = tv || Directionality.of(context) == TextDirection.ltr;
    final start = gutter + (ltr ? cutouts.left : cutouts.right);
    final end = gutter + (ltr ? cutouts.right : cutouts.left);
    final room = width - 2 * inset - start - end;
    final words = math.min(frame.width, room);

    // In a low window that is narrow too, half a phone's, the buttons reach the
    // pause at the art's end, and keep a narrow window's distance from it.
    final isTight = short && words > room - tokens.sizes.touchTarget;
    final spread = isTight
        ? HeroFrame.compact.dashesGap - frame.dashesGap
        : 0.0;
    final lift = frame.bottom + frame.dashes.height + frame.dashesGap + spread;
    double heightWith(int lines, {bool meta = false}) =>
        topInset +
        lines * titleLine +
        (meta ? frame.metaGap + metaRow : 0) +
        frame.actionsGap +
        actionRow +
        lift;
    final window = MediaQuery.sizeOf(context).height;
    // The pause's distance comes on top of the three quarters: it costs no line.
    final most = (short && large ? window - _peek : window * 3 / 4) + spread;
    // What the hero gets higher for, the first that the window holds.
    final wanted = [
      if (large && !short) heightWith(3, meta: true),
      if (large) ...[heightWith(2, meta: true), heightWith(2)],
      if (short) heightWith(1, meta: true),
    ].where((height) => height <= most);
    final height = [
      frame._heightOn(context),
      heightWith(1),
      ?wanted.firstOrNull,
    ].reduce(math.max);
    final art = Size(width - 2 * inset, height);

    // What goes, in order, until the rest fits.
    var titleLines = large && !short ? 3 : 2;
    var showMeta = meta;
    var logoHeight = logo ? _logoBox.height : 0.0;
    double titleRoom() => math.max(titleLines * titleHigh, logoHeight);
    bool overflows() =>
        titleRoom() +
            (showMeta ? frame.metaGap + metaRow : 0) +
            frame.actionsGap +
            actionRow -
            (art.height - lift - topInset) >
        precisionErrorTolerance;
    void smallLogo() => logoHeight = math.min(logoHeight, 2 * titleLine);
    void oneLine() {
      titleLines = 1;
      logoHeight = math.min(logoHeight, titleLine);
    }

    for (final give in [
      if (short && !large) () => titleLines = 1,
      if (short || !large) smallLogo,
      if (short && !large) oneLine,
      if (!short && large) ...[() => titleLines = 2, smallLogo],
      () => showMeta = false,
      oneLine,
    ]) {
      if (!overflows()) break;
      give();
    }

    // The queue stands beside the words' box, however long a title in it is:
    // it gives up thumbnails until it fits there, and goes when not even two
    // do, or when it reaches what lies over the art's top.
    final queueHeights = NfHeroQueue.heightsOf(context);
    final beside = art.width - start - words - _besideWords - end;
    final queued =
        frame == HeroFrame.large &&
        queueHeights.height <= art.height - frame.bottom - topInset;
    final shown = queued ? math.min(next, NfHeroQueue.fitting(beside)) : 0;

    // A poster stands over what is at the art's end: the queue, or the pause,
    // which a TV has none of.
    final under =
        frame.bottom +
        (tv
            ? 0
            : shown > 0
            ? queueHeights.height + _overQueue
            : (frame.dashes.height + tokens.sizes.touchTarget) / 2);
    final posterHeight = [
      art.height - under - math.max(topInset, frame.bottom),
      beside * 3 / 2,
      _mostPoster,
    ].reduce(math.min);
    return HeroLayout._(
      frame: frame,
      size: Size(width, art.height),
      art: art,
      artStart: inset,
      radius: radius,
      start: start,
      end: end,
      width: words,
      lift: lift,
      titleScaler: titleScaler,
      titleLines: titleLines,
      title: titleRoom(),
      logo: Size(math.min(_logoBox.width, words), logoHeight),
      meta: showMeta,
      metaRow: metaRow,
      actionRow: actionRow,
      queue: shown,
      queueHeights: queueHeights,
      places: (
        art: art,
        // Drawn over all of a low window that is four times as wide, a backdrop
        // would be cropped to a strip of itself, and blown up.
        backdrop:
            frame == HeroFrame.large && art.width > art.height * _widest + 1
            ? Size(art.height * _widest, art.height)
            : art,
        posterFills: frame == HeroFrame.compact,
        card: frame == HeroFrame.compact || posterHeight < _leastPoster
            ? null
            : (
                size: Size(posterHeight * 2 / 3, posterHeight),
                end: end,
                top: art.height - under - posterHeight,
              ),
      ),
    );
  }

  /// [NfHero.artFrameOf]: how far the art lies in from each side of the hero,
  /// and its corners' radius. A TV's is a card that starts and ends on the
  /// page's gutters (R3-16); any other's runs from edge to edge, with no
  /// corners.
  static ({double inset, double radius}) artFrameOf(BuildContext context) =>
      context.nf.device == DeviceClass.tv
      ? (inset: context.nf.spacing.gutter, radius: tvPx(32))
      : const (inset: 0, radius: 0);

  /// The frame, whose measures the hero lays its words out by.
  final HeroFrame frame;

  /// The hero's box.
  final Size size;

  /// The art's box, which the backdrops decode for, and how far it lies from
  /// the hero's start edge.
  final Size art;
  final double artStart;

  /// Where the art draws a slide's picture.
  final HeroPlaces places;

  /// The art's corners.
  final double radius;

  /// How far the words lie in from the art's start edge, and how far what
  /// stands at its end lies in from there.
  final double start;
  final double end;

  /// How wide the words' box is.
  final double width;

  /// How wide the row of buttons may be: as wide as the words, and over them up to
  /// what stands beside, a poster or the art's end. The queue leaves it no more.
  double get actionsWidth {
    if (queue > 0) return width;
    final beside = switch (places.card) {
      null => 0.0,
      (:final size, end: _, top: _) => size.width + _besideWords / 2,
    };
    return math.max(width, art.width - start - end - beside);
  }

  /// How far above the art's bottom the buttons end, or the last line of a TV's
  /// words.
  final double lift;

  /// How the title grows with the person's text size, and how many lines it
  /// takes at most.
  final TextScaler titleScaler;
  final int titleLines;

  /// The room the title is given: its lines', or the logo's box where some
  /// slide has a logo and that is taller.
  final double title;

  /// The logo's box.
  final Size logo;

  /// Whether the meta row shows, and how high it is.
  final bool meta;
  final double metaRow;

  /// How high the buttons are, and 0 on a TV.
  final double actionRow;

  /// How many thumbnails the queue shows, and 0 where there is no queue.
  final int queue;
  final ({double height, double heading, double line}) _queueHeights;

  /// How far above the art's bottom the middle of the queue's heading is, where
  /// the pause toggle stands at its end.
  double get queueHeading =>
      frame.bottom + _queueHeights.height - _queueHeights.heading / 2;

  /// How far down the art the queue's heading starts, its line of words and not
  /// its box, or null with no queue.
  double? get queueTop =>
      queue == 0 ? null : art.height - queueHeading - _queueHeights.line / 2;

  /// The room at the art's end that neither the words nor the queue reach
  /// (`NfHero.clearEndOf`): how wide it is, up to the end inset, and how far down
  /// the art it goes.
  ({double width, double foot}) get clearEnd => (
    width: math.max(0, art.width - start - width - _besideWords - end),
    foot: queue == 0
        ? art.height
        : math.max(0, art.height - frame.bottom - _queueHeights.height),
  );

  /// How far down the art the top of each line is with every line as tall as
  /// it can be: the meta row's, null where it doesn't show, and the title's.
  double? get metaTop => meta ? wordsFoot - metaRow : null;
  double get titleTop => switch (metaTop) {
    null => wordsFoot - title,
    final below => below - frame.metaGap - title,
  };

  /// How far down the art the last of the words' lines ends, over the buttons.
  double get wordsFoot => _actionsTop - frame.actionsGap;

  double get _actionsTop => art.height - lift - actionRow;
}
