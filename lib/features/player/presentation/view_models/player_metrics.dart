import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, immutable, listEquals;
import 'package:flutter/painting.dart'
    show
        Color,
        EdgeInsets,
        FontFeature,
        FontWeight,
        Offset,
        Rect,
        Size,
        TextScaler,
        TextStyle,
        EdgeInsetsDirectional;
import 'package:flutter/widgets.dart' show Orientation;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        NavChrome,
        NfColors,
        NfOverArt,
        NfSizes,
        NfType,
        WindowClass,
        tvPx;

import '../../../../common/widgets/scaled_line_height.dart';
import '../../domain/subtitle_style.dart' show LinesRoom;

// Whoever fills the models or draws them needs these two as well.
export 'package:nightfall/nightfall.dart' show DeviceClass, NfColors;

/// Where the player's bars stand in a window, how large they are, their colours
/// and their type. Flutter's widgets and mpv's own window both draw from it, so
/// the player looks the same in either.
///
/// The bars are the title at the top, the seek bar and the buttons at the
/// bottom, and on a phone or a tablet the three discs in the middle of the
/// picture. All lengths are dp; those read off the TV's board are written in its
/// px ([tvPx]), and hold for a screen 960 dp wide.
///
/// Both sides are always alike, so nothing here depends on the direction of the
/// script.
@immutable
final class PlayerMetrics {
  const PlayerMetrics({
    required this.device,
    required this.window,
    this.safeArea = EdgeInsets.zero,
    this.textScaler = TextScaler.noScaling,
    this.colors = const NfColors(),
  });

  final DeviceClass device;

  /// The size of the player's window.
  final Size window;

  /// What a notch, rounded corners and the system's bars take of it.
  final EdgeInsets safeArea;

  /// The viewer's text size. The title's band grows with it, and its scrim.
  final TextScaler textScaler;

  final NfColors colors;

  bool get _tv => device == DeviceClass.tv;
  bool get _phone => device == DeviceClass.phone;
  bool get _touch => _phone || device == DeviceClass.tablet;
  NfSizes get _sizes => NfSizes.forDevice(device);
  NfType get _type => NfType.forDevice(device);

  // Places.

  /// Whether the buttons after the clock have a row of their own, below it: on
  /// an upright phone.
  bool get twoRows => _phone && window.height > window.width;

  /// How far in from both sides the seek bar starts and ends. With a notch on
  /// one side both keep clear of it, so the bars stay in the middle.
  ///
  /// It grows with the window, a twentieth of it, and never by a step: pulled
  /// wider, a window would lose a button there.
  double get side {
    final own = (window.width / 20).clamp(20.0, _touch ? 40.0 : 48.0);
    return math.max(own, math.max(safeArea.left, safeArea.right));
  }

  /// What a button's box reaches out beyond what is drawn in it.
  double get _reach => (button - (_tv ? face : glyph)) / 2;

  /// How far in from both sides what the buttons stand on starts and ends. That
  /// is a little further out than the seek bar, whose thumb goes that far too.
  double get _groundSide => _tv ? side : side - 4;

  /// The round Back button and the two lines of the title: the name, and below it
  /// the episode. On a TV, which has no Back button, the lines alone.
  ///
  /// Back stands where it does on the app's own pages in a window like this one
  /// ([NfSizes.barMiddle], [NfSizes.barSide]), so that it stays under the finger
  /// from a title's page to its film. Each side keeps clear of what the system
  /// takes there, as those pages do, and not of the other side's notch.
  ///
  /// In a narrow window, where those pages have the pill at the bottom, it stands
  /// over the start of the seek bar instead ([side]): the margins of the pages are
  /// wider than the player's there.
  Rect get titleBand {
    final lines = _titleLines;
    if (_tv) {
      final top = math.max(safeArea.top, tvPx(54));
      return Rect.fromLTRB(side, top, window.width - side, top + lines);
    }
    final height = math.max(button, lines);
    final top = math.max(safeArea.top, _backMiddle - height / 2);
    final chrome = _page.navChrome;
    double from(double safe) =>
        (chrome == NavChrome.bottomPill
            ? side
            : _sizes.barSide(chrome, gutter: side, safe: safe)) +
        groundOver(1, high: face);
    return Rect.fromLTRB(
      from(safeArea.left),
      top,
      window.width - from(safeArea.right),
      top + height,
    );
  }

  /// How far under the top of [titleBand] Back's box is. In large text the two
  /// lines are higher than it, and it stays where it is all the same.
  double get backInset => _backMiddle - button / 2 - titleBand.top;

  double get _backMiddle =>
      safeArea.top + _sizes.barMiddle(_page.navChrome, safe: safeArea.top);

  /// A page of the app in this window.
  FormFactor get _page => FormFactor(
    device: device,
    window: WindowClass.forWidth(window.width),
    windowSize: window,
    orientation: window.width > window.height
        ? Orientation.landscape
        : Orientation.portrait,
    hasPointer: device == DeviceClass.desktop,
  );

  /// How high the title's two lines are.
  double get _titleLines =>
      scaledLineHeight(textScaler, title) +
      titleGap +
      scaledLineHeight(textScaler, episode);

  /// The rows of buttons, the upper one first: one, or two ([twoRows]). Each is as
  /// wide as what its buttons stand on.
  List<Rect> get rows {
    final below = switch (device) {
      // Its pills end 27 dp above the edge: some TVs cut off so much.
      DeviceClass.tv => math.max(safeArea.bottom, tvPx(50)),
      // A button's glyph keeps clear of the room of a phone's home bar, and what
      // it stands on of the line that is drawn there. The box round them needn't:
      // nobody drags there.
      _ => math.max(safeArea.bottom - _reach, _phone && !twoRows ? 4.0 : 8.0),
    };
    Rect row(int fromBelow) => Rect.fromLTWH(
      _groundSide,
      window.height - below - button * (fromBelow + 1),
      window.width - 2 * _groundSide,
      button,
    );
    return [if (twoRows) row(1), row(0)];
  }

  /// Where a press, a drag or the wheel is the seek bar's.
  Rect get seekTarget {
    final (above, height) = switch (device) {
      DeviceClass.phone || DeviceClass.tablet => (0.0, _sizes.touchTarget),
      // No higher: a click beside it plays or pauses.
      DeviceClass.desktop => (0.0, 26.0),
      DeviceClass.tv => (tvPx(14), tvPx(32)),
    };
    final left = side - _reach;
    return Rect.fromLTWH(
      left,
      rows.first.top - above - height,
      window.width - 2 * left,
      height,
    );
  }

  /// The line of the seek bar itself. It stands low in [seekTarget], close to the
  /// buttons: who misses it with a finger or a mouse does so above it, where only
  /// the picture is. On a TV it is in the middle.
  Rect get seekTrack {
    const height = 4.0;
    final target = seekTarget;
    final middle = _tv ? target.center.dy : target.bottom - (_touch ? 12 : 9);
    return Rect.fromLTWH(
      side,
      middle - height / 2,
      window.width - 2 * side,
      height,
    );
  }

  // Sizes.

  /// The box one presses: 48 dp for a finger. The buttons stand box beside box.
  double get button => _tv ? tvPx(80) : _sizes.touchTarget;

  /// The disc under a round button that stands alone, such as Back.
  double get face => _tv ? tvPx(72) : _sizes.buttonM;

  /// How high the pills are on which the buttons after the clock stand together,
  /// and the clock. A finger's target is as high as [button] there too.
  double get pillOnBar => _phone ? 36 : face;

  /// How far what [count] buttons stand on, [high] dp high, reaches out beyond
  /// their boxes: a pill beyond the first and the last of them, but a disc under
  /// one alone lies within its box. So do the ends of a pill in a narrow window
  /// ([_ease]). A TV's ends with their boxes: under the focus those are pills as
  /// high as it ([named]).
  double groundOver(int count, {double? high}) {
    final disc = ((high ?? pillOnBar) - button) / 2;
    if (count == 1) return disc;
    return _tv ? 0 : disc + (4 - disc) * _ease;
  }

  /// How much room there is for the ends of the pills: from nothing to spare in a
  /// window of 640 dp, so that they cost no button there, to all they want from
  /// 840 dp on. Between the two they grow more slowly than the window does. Two
  /// rows have room enough.
  double get _ease =>
      _tv || twoRows ? 1 : ((window.width - 640) / 200).clamp(0, 1);

  double get glyph => _tv ? tvPx(36) : _sizes.iconGlyphM;

  /// The glyph beside words on the bar: in the [offer] and in a [named] button.
  double get glyphInWords => glyph - 1;

  /// How wide the pill is that offers another place, with [words] so wide: the
  /// room before its glyph, between that and them, and after them. It is as high
  /// as the clock's.
  double offer(double words) =>
      offerInsets.start + glyphInWords + offerGap + words + offerInsets.end;
  EdgeInsetsDirectional get offerInsets => _tv
      ? EdgeInsetsDirectional.only(start: tvPx(24), end: tvPx(30))
      : const EdgeInsetsDirectional.only(start: 12, end: 15);
  double get offerGap => 7;

  /// How wide the button with the focus is on a TV, which says its name beside its
  /// glyph, with [words] so wide. The others of its pill move along.
  double named(double words) =>
      namedInsets.start + glyphInWords + namedGap + words + namedInsets.end;
  EdgeInsetsDirectional get namedInsets =>
      EdgeInsetsDirectional.only(start: tvPx(20), end: tvPx(24));
  double get namedGap => tvPx(12);

  /// How wide such a name gets at most. A longer one ends in an ellipsis.
  double get nameMost => tvPx(400);

  /// The dot on a button that is on, and how far it is set in from the top and
  /// the end of the face. The colour alone wouldn't tell: the accent is nearly
  /// the white of the other glyphs until somebody picks another.
  double get onDot => _sizes.badgeDot;
  double get onDotInset => _sizes.badgeDotInset - (face - pillOnBar) / 2;

  /// Between what the clock stands on and what the buttons beside it do.
  double get groupGap => _tv ? tvPx(18) : 8;

  /// The room on each side of the time on its pill.
  double get clockInset => _tv ? tvPx(20) : 8 + (_phone ? 6 : 8) * _ease;

  /// LIVE, in the clock's place: the room round its word, the dot before the
  /// word, and the room between them and after the badge.
  EdgeInsets get badgeInsets => _tv
      ? EdgeInsets.symmetric(horizontal: tvPx(14), vertical: tvPx(6))
      : const EdgeInsets.symmetric(horizontal: 8, vertical: 4);

  /// How high the badge is, and how far it is in from the end and the edges of
  /// the clock's pill, which follows its round ends.
  double get badgeHeight =>
      badgeInsets.vertical +
      scaledLineHeight(textScaler, liveWord(atEdge: true));
  double get badgeInset => math.max(2, (pillOnBar - badgeHeight) / 2);

  /// How high the clock's pill is. In large type the badge needs more than the
  /// buttons' pill has.
  double clockPill({required bool live}) => live
      ? math.min(button, badgeHeight + 2 * badgeInset)
      : math.max(
          pillOnBar,
          math.min(button, scaledLineHeight(textScaler, clock)),
        );
  double get badgeDot => _tv ? tvPx(12) : 6;
  double get badgeDotGap => _tv ? tvPx(10) : 5;
  double get badgeGap => _tv ? tvPx(16) : 8;

  /// Between Back's box and the title, 16 dp from its disc, and between the
  /// title's two lines.
  double get backGap => 16 + groundOver(1, high: face);
  double get titleGap => 1;

  /// The disc of Play/Pause in the middle of the picture, those of the two
  /// steps beside it, and the room between them.
  double get playFace => _phone ? 72 : 88;
  double get middleFace => _phone ? 52 : 60;
  double get middleGap => _phone && !twoRows ? 48 : 40;
  double get playGlyph => _phone ? 30 : 37;
  double get middleGlyph => 30;

  /// Where the three discs are. In every language the step back is on the left:
  /// they follow the film.
  Rect get playDisc => _disc(0, playFace);
  Rect get backDisc =>
      _disc(-(playFace + middleFace) / 2 - middleGap, middleFace);
  Rect get forwardDisc =>
      _disc((playFace + middleFace) / 2 + middleGap, middleFace);

  Rect _disc(double fromMiddle, double face) => Rect.fromCenter(
    center: window.center(Offset(fromMiddle, 0)),
    width: face,
    height: face,
  );

  /// All of them, on a device that is touched. What stands over the picture for
  /// a while keeps clear of them while they are up.
  List<Rect> get discs => _touch ? [backDisc, playDisc, forwardDisc] : const [];

  /// How near a card comes to one of them.
  double get discGap => 8;

  /// What the discs leave the lines of the film while they are up: from as high
  /// as the seek bar's thumb is while a finger holds it. Nobody touches a line, so
  /// it may lie on the rest of [seekTarget]. Null where there are no discs.
  LinesRoom? get linesRoom => _touch
      ? (low: _overThumb, high: window.height - playDisc.bottom - discGap)
      : null;

  /// How high the seek bar's thumb is while a finger holds it.
  double get _overThumb =>
      window.height - seekTrack.center.dy + thumbHeld.height / 2;

  /// The seek bar's thumb at rest.
  Size get thumb => Size.square(_tv ? tvPx(24) : 13);

  /// The thumb while somebody drags it: a bar, which marks one place and hides
  /// none.
  Size get thumbHeld => const Size(3, 18);

  /// The thumb with the focus. A ring stands round it, [ringGap] of black away. All
  /// of it stays clear of the buttons below.
  Size get thumbFocused => Size.square(_tv ? tvPx(36) : 16);
  double get ringGap => _sizes.ringGap;
  double get ringWidth => _sizes.ringWidth;

  /// How high the piece of the line is that a mouse rests on, and the one whose
  /// thumb is dragged. A remote does neither.
  double get trackAimed => _tv ? seekTrack.height : 6;
  double get trackHeld => _tv ? seekTrack.height : 12;

  /// How wide the line is that marks a mouse's place on the seek bar.
  double get pointerLine => 2;

  /// Between two pieces of the seek bar: the film and a part to skip.
  double get pieceGap => 3;

  /// The bubble with the time over the thumb or the mouse: its height, the room
  /// on each side of the time, its corners, and how far its lower edge is above
  /// the middle of the line.
  double get bubble =>
      (_tv ? tvPx(48) : 28) +
      scaledLineHeight(textScaler, figures) -
      scaledLineHeight(TextScaler.noScaling, figures);
  double get bubbleInset => _tv ? tvPx(16) : 10;
  double get bubbleRadius => _tv ? tvPx(24) : 8;
  double get bubbleAbove => _tv ? tvPx(38) : 17;

  /// How near the bubble and the picture come to the sides of the window. They
  /// stay over the thumb until then.
  double get bubbleMargin => 8;

  /// The picture of the film over the bubble while a finger drags the thumb:
  /// 16 : 9. Smaller in a low window, so that it stays below the top, and none
  /// where nobody could see what is on it.
  Size get picture {
    const least = 96.0;
    final top = math.max(safeArea.top, bubbleMargin);
    final high = seekTrack.center.dy - bubbleAbove - bubble - pictureGap - top;
    final width = [
      240.0,
      high * 16 / 9,
      window.width - safeArea.horizontal - 2 * bubbleMargin,
    ].reduce(math.min);
    return width < least ? Size.zero : Size(width, width * 9 / 16);
  }

  double get pictureGap => 8;
  double get pictureRadius => 8;

  /// What the player says for a moment: a pill as high as this at least, with
  /// room at each side of its glyph and its words, and a glyph of this size.
  double get pill => _tv ? tvPx(80) : 40;
  double get pillInset => _tv ? tvPx(32) : 16;
  double get pillGlyph => _tv ? tvPx(36) : 18;

  /// How high it is with one line of words.
  double get pillHeight =>
      math.max(pill, pillInset + scaledLineHeight(textScaler, said));

  /// Where the pill starts: at the top, below the title while that is up
  /// ([titleUp]). Further down it would lie on the subtitles or under a finger.
  double pillTop({required bool titleUp}) =>
      (titleUp ? titleBand.bottom : titleBand.top) + 8;

  /// How much of the lower edge a toast keeps clear of while the bars are up:
  /// the bars, and in a window so low that it would lie on the discs over them,
  /// the discs as well while they are up too ([discsUp]). A tap on Play would
  /// miss there. [toast] is how high it is: in large text one has as many lines as
  /// its words need.
  double toastBottom({required bool discsUp, required double toast}) {
    final bars = window.height - seekTarget.top;
    if (!discsUp || discs.isEmpty) return bars;
    final over = playDisc.bottom + discGap;
    return seekTarget.top - _toastGap - toast >= over
        ? bars
        : window.height - playDisc.top + discGap - _toastGap;
  }

  /// How much of the lower edge a toast keeps clear of where it would lie on what
  /// is asked in the [corner], the chip that skips or the card of the next
  /// episode: nothing more than the [bars] where there is room beside that, or
  /// below a chip that has gone up out of the way of the lines. [toast] is as
  /// large as it may get. It stands in the middle, and on a TV in that corner.
  double toastOver(
    Rect corner, {
    required double bars,
    required Size toast,
    required bool discsUp,
  }) {
    Rect at(double bottom) => Rect.fromLTWH(
      (window.width - toast.width) / 2,
      window.height - bottom - _toastGap - toast.height,
      toast.width,
      toast.height,
    );
    final middle = at(bars);
    if (!_tv &&
        (middle.right <= corner.left ||
            middle.left >= corner.right ||
            middle.top >= corner.bottom)) {
      return bars;
    }
    final over = math.max(bars, window.height - corner.top);
    return !discsUp || clearsDiscs(at(over))
        ? over
        : math.max(over, window.height - playDisc.top + discGap - _toastGap);
  }

  /// What the kit leaves between a toast and what it keeps clear of.
  double get _toastGap => 12;

  /// The rail of the volume or the brightness: how far in from its side, the
  /// size of its line, and the room round it. The line is shorter in a low
  /// window.
  double get railSide => side + (_tv ? tvPx(24) : 12);
  Size get railLine => _tv
      ? Size(tvPx(12), tvPx(264))
      : Size(6, math.min(132, window.height * 0.35));
  EdgeInsets get railInsets => _tv
      ? EdgeInsets.symmetric(horizontal: tvPx(24), vertical: tvPx(32))
      : const EdgeInsets.symmetric(horizontal: 12, vertical: 16);
  double get railGap => _tv ? tvPx(20) : 10;
  double get railGlyph => _tv ? tvPx(40) : 20;

  /// The disc that tells of a seek by steps, and how far its middle is from the
  /// side of the window it points to.
  double get burst => _tv ? tvPx(224) : 112;
  double get burstIn => math.max(side + burst / 2, window.width * 0.18);
  double get burstGlyph => _tv ? tvPx(64) : 32;

  // Prompts.

  /// How far from the lower edge stands what the player asks in the corner at the
  /// end of the seek bar, a chip or the card of the next episode: over the line of
  /// the seek bar while that is up ([bars]), and else as far in as from the side.
  /// On an upright phone it stays there, below the picture.
  ///
  /// So it lies on a part of [seekTarget], and a press on it is its own.
  double askBottom({required bool bars}) => bars || twoRows
      ? window.height - seekTrack.center.dy + askGap
      : math.max(side, safeArea.bottom);

  /// How far over the middle of the seek bar's line that stands: as far as what
  /// the buttons stand on begins below it.
  double get askGap =>
      rows.first.center.dy - pillOnBar / 2 - seekTrack.center.dy;

  /// The same in a low window, where a disc is in the way there: right over the
  /// line. A press on it is its own, also where it would be the seek bar's.
  double get askLowest => window.height - seekTrack.center.dy + 8;

  /// Where a card over the film has room: between the title and the seek bar,
  /// whether they are up or not. A tap for the bars mustn't move it. In a window
  /// too small for one it is empty.
  Rect get cardRoom {
    final top = titleBand.bottom + 8;
    return Rect.fromLTWH(
      side,
      top,
      math.max(0, window.width - 2 * side),
      math.max(0, seekTarget.top - 12 - top),
    );
  }

  /// Its width, and the room round what it says.
  double get cardWidth =>
      math.min(_phone ? 300 : (_tv ? tvPx(600) : 340), cardRoom.width);
  double get cardInset => _tv ? tvPx(28) : 12;

  /// How high one of its answers is, with what one presses round it.
  double get answer => _touch ? _sizes.touchTarget : _sizes.buttonM;
  double get cardRadius => _tv ? tvPx(32) : 16;

  /// The card of the next episode in its corner: its width where nothing takes it
  /// more or less, the picture on it, the room round and between its parts, and
  /// its corners. On a phone held sideways it is small, so that it stands beside
  /// the discs.
  bool get _nextIsSmall => _phone && !twoRows;
  double get nextWidth => _nextIsSmall
      ? 236
      : twoRows
      ? math.min(420, window.width - 2 * side)
      : _tv
      ? tvPx(680)
      : 372;
  Size get nextPicture => _nextIsSmall
      ? const Size(84, 47)
      : _tv || twoRows
      ? const Size(128, 72)
      : const Size(144, 81);
  double get nextInset => _nextIsTight ? 10 : 12;

  /// Whether every dp of its height counts: on a phone held sideways, and in the
  /// room below the discs of a short one.
  bool get _nextIsTight => _phone && (!twoRows || window.height <= 640);

  /// Between two lines on it, and whether it has room for a third one.
  double get nextLine => 2;
  bool get saysNextFacts => !_nextIsSmall;
  double get nextRadius => 14;

  /// How high its answers are drawn. A finger's target is as high as [button].
  double get nextAnswer => _tv
      ? tvPx(72)
      : _nextIsTight
      ? 36
      : 40;

  /// The room on each side of what an answer says, between its glyph and that, and
  /// between the two answers.
  double get nextAnswerInset => 12;
  double get nextAnswerGlyph => 18;
  double get nextAnswerGap => 5;
  double get nextBetween => 8;

  /// How far what one presses of an answer reaches out over what is drawn of it,
  /// above and below. Where one is under the other, neither lies on the other's.
  double get nextReach => math.max(0, (button - nextAnswer) / 2);
  double get nextPiled => math.max(nextBetween, 2 * nextReach);

  /// The chip that skips, and the hint.
  double get chip => _touch ? 48 : 40;
  double get chipInset => _tv ? tvPx(36) : 18;
  double get chipGlyph => _tv ? tvPx(36) : 20;

  /// How far from the lower edge the chip that unlocks the screen stands.
  double get unlockBottom => math.max(safeArea.bottom, 0) + 32;

  /// How much of the lower edge a line of the film and a toast keep clear of
  /// while it is up.
  double get unlockRoom => unlockBottom + chip;

  /// How far what the start-up view says and lists stays from the upper and the
  /// lower edge.
  double get startupEdge => _tv ? tvPx(54) : 24;

  /// Whether nothing of [card] is so near one of the [discs] that a tap on that
  /// would miss.
  bool clearsDiscs(Rect card) =>
      !discs.any((disc) => disc.inflate(discGap).overlaps(card));

  /// The figures of a torrent: below the title, at the end of its line. On a
  /// phone held sideways that is less than about 820 dp wide they would lie on
  /// the step forward there, and aren't drawn while that is up.
  double get statsTop => titleBand.bottom + (_tv ? tvPx(24) : 12);
  double get statsWidth {
    final beside = window.width - side - discGap - forwardDisc.right;
    // A little narrower where that is all it takes to stand beside them.
    if (_phone && beside >= 228) return math.min(240, beside);
    return math.min(
      _phone ? 240 : (_tv ? tvPx(560) : 300),
      math.max(0, window.width - 2 * side),
    );
  }

  double get statsLine => _tv ? tvPx(8) : 4;

  // Colours. What is read over the picture is white, or nearly: the kit's grey
  // for quiet text is too dark there. No word, sign or line has an outline or a
  // shadow: the black it stands on is dark enough to read it over a white
  // picture. For small words that takes 56 % of it, and 60 % for quiet ones
  // ([_quietOverPicture], on [page] and on the clock's pill). On a card or a chip
  // quiet is [_quiet].

  Color get _quiet => const Color(0xCCFFFFFF);
  Color get _quietOverPicture => const Color(0xE6FFFFFF);

  /// Under the buttons on the bars and the clock, over the shade that lies there
  /// too ([bottomScrim]).
  Color get ground => const Color(0x4D000000);

  /// Under Back: as on a title's page, whose picture it stands on there.
  Color get backFill => NfOverArt.control;

  /// Every glyph, and the seek bar's thumb.
  Color get icon => colors.text1;

  /// The glyph of a button that is on, and its dot.
  Color get on => colors.accent;

  /// The button with the focus on a TV.
  Color get focusFill => colors.text1;
  Color get focusGlyph => colors.onWhite1;

  /// Under what comes up alone over the picture: the time over the seek bar, a
  /// chip. Black that lets a little of the film through; on a TV it is solid. It
  /// has no edge.
  Color get plate => _tv ? colors.surface4 : sayFill;

  /// LIVE at the edge, and what is written on it.
  Color get live => colors.danger;
  Color get onLive => colors.liveText;

  /// LIVE behind the edge.
  Color get liveBehind => _tv ? plate : const Color(0x29FFFFFF);

  /// The discs in the middle, where there is no scrim.
  Color get middleFill => const Color(0x80000000);

  /// The sign that the film waits, on such a disc and of the colour of their
  /// glyphs: most accents can't be told from a grey ground.
  Color get waits => icon;

  /// Under what the player says, where there is no scrim either. Nearly black:
  /// its words are small.
  Color get sayFill => colors.base.withValues(alpha: 0.72);

  /// The volume past 100 %, which is made louder and not just let through.
  Color get boost => colors.skip;

  /// Nearly white. A darker accent would need a ground of its own to be told from
  /// the shade over a bright picture.
  Color get played => colors.accent;

  /// The edge of a card and of the film's picture over the seek bar, and the
  /// black between the thumb and its ring.
  Color get edge => colors.hairline;
  Color get gap => colors.base;

  /// Under a card.
  Color get card => colors.surface2;

  /// The card of the next episode, and its quieter answer. The other one is grey,
  /// and white as far as its time has gone; the same darker on a TV, where white
  /// alone is the focus.
  Color get nextCard => colors.surface2;
  Color get nextQuiet => colors.surface4;
  Color get nextToCome => const Color(0xFFB9B9B9);
  Color get nextGone => colors.text1;
  Color get nextGoneQuiet => const Color(0xFF454545);

  /// Under a mark on a card.
  Color get mark => colors.surface4;

  /// Over the whole of a picture that words and buttons stand on: the title's
  /// while its film opens, and the film's last one once it is over.
  Color get page => const Color(0x99000000);

  /// Under the chip that skips, and what is written on it: as the first answer on
  /// the card of the next episode, which comes in its place. On a TV white alone
  /// is the focus ([lit]).
  Color chipFill({required bool lit, required bool pressed}) => _tv && !lit
      ? colors.surface2
      : lit && pressed
      ? colors.whitePressed
      : focusFill;
  Color chipInk({required bool lit}) => _tv && !lit ? icon : focusGlyph;

  /// Over a picture that is of another place than the thumb's. No darker than
  /// says that: nothing is read on it.
  Color get oldPicture => colors.base.withValues(alpha: 0.4);

  /// The film to come.
  Color get track => const Color(0x4DFFFFFF);

  /// What is loaded, over [track].
  Color get buffered => const Color(0x6EFFFFFF);

  /// A part that can be skipped, to come and played.
  Color get segment => colors.skip.withValues(alpha: 0.55);
  Color get segmentPlayed => colors.skip;

  // Type.

  TextStyle get title => (_tv ? _type.titleL : _type.titleM).copyWith(
    color: colors.text1,
    fontSize: _tv
        ? tvPx(46)
        : _phone
        ? 18
        : 22,
    height: 1.25,
    letterSpacing: -0.2,
  );

  /// The season, the episode and its name, below the title.
  TextStyle get episode => _type.caption.copyWith(
    color: _quietOverPicture,
    fontSize: _tv ? tvPx(28) : 14,
  );

  /// A number of the figures of the film. Its digits are equally wide, so the
  /// lines stand still.
  TextStyle get stat => _type.caption.copyWith(
    color: colors.text1,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// What stands small on a card or a chip: a length, a rating, what a figure is
  /// called. On a TV larger than the words of a button, for it is read from the
  /// other end of the room.
  TextStyle get small =>
      _type.caption.copyWith(color: _quiet, fontSize: _tv ? tvPx(24) : null);

  /// The same on [page].
  TextStyle get smallOverPicture => small.copyWith(color: _quietOverPicture);

  /// What happens in the next episode: sentences.
  TextStyle get about => (_tv ? _type.body : _type.caption).copyWith(
    color: _quiet,
    fontSize: _tv ? tvPx(28) : null,
  );

  /// Figures that count, on a ground of their own: over the seek bar, beside a
  /// rail, in a ring. The digits are equally wide, so they stand still.
  TextStyle get figures => _type.label.copyWith(
    color: colors.text1,
    fontSize: _tv ? tvPx(26) : null,
    fontWeight: FontWeight.w700,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// The clock.
  TextStyle get clock => _tv ? figures.copyWith(fontSize: tvPx(27)) : figures;

  /// LIVE, on [live] at the edge and on [liveBehind] behind it.
  TextStyle liveWord({required bool atEdge}) => _type.caption.copyWith(
    color: atEdge ? onLive : colors.text1,
    fontWeight: FontWeight.w700,
  );

  /// The film's length, after the time.
  TextStyle get clockTotal => clock.copyWith(color: _quietOverPicture);

  /// The steps of a seek so far, in their disc.
  TextStyle get burstText => figures.copyWith(fontSize: _tv ? tvPx(52) : 18);

  /// Under them: nearly black, as under all that is read.
  Color get burstFill => sayFill;

  /// The name on the card of the next episode.
  TextStyle get cardTitle =>
      name.copyWith(fontSize: title.fontSize, fontWeight: FontWeight.w700);

  /// What counts down on the card in the corner.
  TextStyle get nextCount =>
      small.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// The name of the episode there.
  TextStyle get nextTitle => name.copyWith(
    fontSize: _tv
        ? tvPx(32)
        : _nextIsSmall
        ? 14.5
        : 16,
    height: 1.25,
  );

  /// What its answers say.
  TextStyle get nextLabel => name.copyWith(
    fontSize: _tv
        ? tvPx(28)
        : _nextIsSmall
        ? 13.5
        : 14,
  );

  /// What stands in the middle once the film is over.
  TextStyle get endedTitle =>
      (_tv ? _type.display : _type.titleL).copyWith(color: colors.text1);

  /// The name above the button with the focus.
  TextStyle get name => _type.label.copyWith(color: colors.text1);

  /// What the player says and asks: a pill, a chip, a card's figures. On a TV
  /// larger than a button's name, which stands beside its glyph: these come up
  /// alone over the film.
  TextStyle get said => name.copyWith(fontSize: _tv ? tvPx(28) : null);

  // Scrims.

  /// The shade behind the title. The lower of its lines is the small one, and
  /// quiet: as far down as that it is as dark as such words take.
  PlayerScrim get topScrim => _scrim(
    [(titleBand.center.dy + _titleLines / 2, 0.6)],
    half: 2,
    none: 3.6,
  );

  /// The shade behind the window's own buttons, which stand in [safeArea] at the
  /// top on Windows and Linux, where neither the title's nor a panel is there.
  PlayerScrim get stripScrim =>
      _scrim([(safeArea.top * 0.8, 0.56)], half: 1.8, none: 2.8);

  /// The shade behind the seek bar and the buttons.
  PlayerScrim get bottomScrim => _scrim(
    [(window.height - seekTrack.center.dy, 0.52)],
    half: 1.84,
    none: 2.94,
  );

  /// Black from an edge of the picture, as dark at each distance in [read] as
  /// white takes there to be read on a white picture. It is much lighter at [half]
  /// times the last of them, and gone at [none] times. It is one soft curve, so
  /// that no line shows in the picture. But in a very low window it ends before
  /// the middle: what fades over a film is a surface of its size on some systems,
  /// and the two together must not cover all of it.
  PlayerScrim _scrim(
    List<(double, double)> read, {
    required double half,
    required double none,
  }) {
    const steps = 24;
    final bar = read.last.$1;
    final end = math.max(bar * 1.4, math.min(bar * none, window.height * 0.45));
    final between = bar + (end - bar) * (half - 1) / (none - 1);
    final curve = _curve([(0, 0.62), ...read, (between, 0.2), (end, 0)]);
    return PlayerScrim([
      for (var i = 0; i <= steps; i++)
        (
          distance: end * i / steps,
          opacity: i == steps ? 0 : curve(end * i / steps),
        ),
    ]);
  }

  /// A smooth way down through [points] that is nowhere level but at its end
  /// (Fritsch and Carlson's monotone cubic).
  static double Function(double) _curve(List<(double, double)> points) {
    double slope(int i) =>
        (points[i + 1].$2 - points[i].$2) / (points[i + 1].$1 - points[i].$1);
    final last = points.length - 1;
    final slopes = [
      for (var i = 0; i <= last; i++)
        if (i == 0)
          slope(0)
        else if (i == last)
          0.0
        else
          2 * slope(i - 1) * slope(i) / (slope(i - 1) + slope(i)),
    ];
    return (x) {
      final i = math.max(
        0,
        points.lastIndexWhere((point) => point.$1 <= x, last - 1),
      );
      final ((x0, y0), (x1, y1)) = (points[i], points[i + 1]);
      final wide = x1 - x0;
      final t = (x - x0) / wide;
      final (t2, t3) = (t * t, t * t * t);
      return y0 * (2 * t3 - 3 * t2 + 1) +
          wide * slopes[i] * (t3 - 2 * t2 + t) +
          y1 * (3 * t2 - 2 * t3) +
          wide * slopes[i + 1] * (t3 - t2);
    };
  }

  List<Object?> get _fields => [device, window, safeArea, textScaler, colors];

  @override
  bool operator ==(Object other) =>
      other is PlayerMetrics && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// Whether the TV's layout is drawn larger than on a TV where the window is: on
/// a desktop, whose "Full screen mode" has it. A real TV is 960 dp wide.
bool scalesTvLook({
  required DeviceClass device,
  required TargetPlatform platform,
}) =>
    device == DeviceClass.tv &&
    switch (platform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => false,
    };

/// How many times as large the player's layout is drawn in a [window] of this
/// size. A TV's holds for 960 x 540 dp, so on a desktop it is laid out for that
/// and drawn larger ([scalesTvLook]). Never smaller, and 1 everywhere else.
double tvLookScale(
  Size window, {
  required DeviceClass device,
  required TargetPlatform platform,
}) => scalesTvLook(device: device, platform: platform)
    ? math.max(1, math.min(window.width / 960, window.height / 540))
    : 1;

/// How much of the lower edge of a real [window] the bars take on the screen,
/// drawn larger or not ([tvLookScale]): what lies below them in the page and has
/// to stay above them, a subtitle, keeps so far from it.
double playerBarsHeight(
  Size window, {
  required DeviceClass device,
  required TargetPlatform platform,
  EdgeInsets safeArea = EdgeInsets.zero,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final scale = tvLookScale(window, device: device, platform: platform);
  final metrics = PlayerMetrics(
    device: device,
    window: window / scale,
    safeArea: safeArea / scale,
    textScaler: textScaler,
  );
  return (metrics.window.height - metrics.seekTarget.top) * scale;
}

/// A run of black from an edge of the window into the picture.
@immutable
final class PlayerScrim {
  const PlayerScrim(this.points);

  /// How black it is at each distance from the edge, the edge first and nothing
  /// left at the last. Between two points it changes evenly.
  final List<({double distance, double opacity})> points;

  double get height => points.last.distance;

  @override
  bool operator ==(Object other) =>
      other is PlayerScrim && listEquals(other.points, points);

  @override
  int get hashCode => Object.hashAll(points);
}
