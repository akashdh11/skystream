import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_player_mpv/osd.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../screen/player_bar_button.dart' show barGlyph;
import '../screen/player_clock_view.dart' show clockRoom;
import '../view_models/player_bar.dart';
import '../view_models/player_bar_places.dart';
import '../view_models/player_clock.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_prompts.dart' show PlaceHint, PlaceHintFace;
import '../view_models/player_seek_bar.dart';
import '../view_models/player_stops.dart';
import 'osd_look.dart';
import 'osd_parts.dart';

/// What the pointer hits between the parts of the title, and between the buttons.
/// A click there isn't one on the picture.
const osdTitleGround = 'ground.title';
const osdBarGround = 'ground.bar';

/// The black behind the title and behind the seek bar, and the ground these
/// stand on.
OsdScene scrimsScene(OsdLook look, {required bool title}) {
  final metrics = look.metrics;
  return OsdScene([
    if (title) ...titleGround(look),
    ...look.scrim(metrics.bottomScrim, fromTop: false),
    look.target(
      osdBarGround,
      Rect.fromLTRB(
        0,
        metrics.seekTarget.top,
        metrics.window.width,
        metrics.window.height,
      ),
    ),
  ]);
}

/// What the title stands on: all that is right under the window's own buttons,
/// where the player keeps clear of those.
List<OsdPart> titleGround(OsdLook look) {
  final PlayerMetrics(:titleBand, :safeArea, :window, :topScrim) = look.metrics;
  return [
    ...look.scrim(topScrim, fromTop: true),
    look.target(
      osdTitleGround,
      safeArea.top == 0
          ? titleBand
          : Rect.fromLTRB(0, safeArea.top, window.width, titleBand.bottom),
    ),
  ];
}

/// Back, and the film's name with the episode under it. Something else may stand in
/// the [corner] above the seek bar's end: in the lowest window the episode gives
/// way to that.
OsdScene titleScene(
  OsdLook look,
  PlayerHeading heading, {
  OsdTouch touch = const OsdTouch(),
  Rect? corner,
}) {
  final metrics = look.metrics;
  final band = metrics.titleBand;
  final (:title, :rest) = heading;
  final back = backPlace(look);
  final before = back == null ? 0.0 : metrics.button + metrics.backGap;

  final titleHeight = look.lineHeight(metrics.title);
  final under = rest == null
      ? 0.0
      : metrics.titleGap + look.lineHeight(metrics.episode);
  final top = band.center.dy - (titleHeight + under) / 2;
  final x = look.mirrored ? band.right - before : band.left + before;
  OsdText line(String text, TextStyle style, double y) => look.text(
    look.own(text),
    style,
    at: Offset(x, y),
    align: look.mirrored ? OsdAlign.right : OsdAlign.left,
    width: band.width - before,
    direction: look.direction,
  );

  return OsdScene([
    if (back != null)
      ..._round(
        look,
        PlayerStop.back.name,
        back,
        glyph: NfIcons.back,
        size: metrics.glyph,
        disc: true,
        touch: touch,
      ),
    line(title, metrics.title, top),
    if (rest != null && (corner == null || corner.top >= band.bottom))
      line(rest, metrics.episode, top + titleHeight + metrics.titleGap),
  ]);
}

/// The box of the round Back button, which a TV's layout doesn't have.
Rect? backPlace(OsdLook look) {
  final metrics = look.metrics;
  if (metrics.device == DeviceClass.tv) return null;
  final band = metrics.titleBand;
  return Rect.fromLTWH(
    look.mirrored ? band.right - metrics.button : band.left,
    band.top + metrics.backInset,
    metrics.button,
    metrics.button,
  );
}

/// Which buttons stand on the bar, and where they, the clock and the offer of
/// another place do.
final class BarsLayout {
  /// [hint] is what is offered, and [corner] where something else stands above the
  /// end of the seek bar. While the thumb is [dragged], pictures stand above it
  /// that somebody looks for a place by. [focused] is the part that the keys are
  /// at, which says its name in a TV's layout.
  factory BarsLayout(
    OsdLook look, {
    required BarFacts facts,
    required PlayerClock clock,
    required AppLocalizations l10n,
    PlaceHint? hint,
    Rect? corner,
    bool dragged = false,
    String? focused,
  }) {
    final metrics = look.metrics;
    final letters = OsdLetters(look);
    final isTv = metrics.device == DeviceClass.tv;
    final all = PlayerBar.of(facts, l10n);
    final widestName = !isTv
        ? null
        : [
            for (final button in [...all.start, ...all.end, all.moreButton])
              letters.room(button.name, metrics.name),
          ].reduce(math.max);
    FittedBar fitted(double clockWidth) => fitBar(
      metrics.rows.first.width,
      all,
      metrics: metrics,
      clockWidth: clockWidth,
      widestName: widestName,
    );
    var clockWidth = clockRoom(clock, metrics);
    var bar = fitted(clockWidth);
    // In a very narrow window with large type.
    final short = !bar.fits;
    if (short) {
      clockWidth = clockRoom(clock, metrics, short: true);
      bar = fitted(clockWidth);
    }
    final named = !isTv
        ? null
        : [
            ...bar.start,
            ...bar.end,
          ].where((button) => button.id.name == focused).firstOrNull;
    final places = BarPlaces(
      bar,
      metrics: metrics,
      clockWidth: clockWidth,
      clockNow: _clockWidth(look, clock, isShort: short),
      offer: hint == null
          ? null
          : metrics.offer(letters.room(hint.face(l10n).title, metrics.name)),
      chip: corner,
      named: named == null
          ? null
          : (
              id: named.id,
              words: math.min(
                letters.room(named.name, metrics.name),
                metrics.nameMost,
              ),
            ),
      direction: look.direction,
    );
    return BarsLayout._(
      bar,
      places,
      isClockShort: short,
      named: named?.id,
      offer: switch (places.offer) {
        final place? when places.offersInRow || !dragged => (
          place: place,
          face: hint!.face(l10n),
        ),
        _ => null,
      },
    );
  }

  const BarsLayout._(
    this.bar,
    this.places, {
    required this.isClockShort,
    required this.named,
    required this.offer,
  });

  final FittedBar bar;
  final BarPlaces places;

  /// The button that says its name.
  final PlayerStop? named;

  /// What is offered, and the box of it. Null where there is no room for it.
  final ({Rect place, PlaceHintFace face})? offer;

  /// Whether the clock has no room for the film's length, or for how far one is
  /// behind live.
  final bool isClockShort;
}

/// The buttons, and what is offered beside the clock. Under them is where a press
/// is the seek bar's: what is offered above that may lie on a part of it.
OsdScene buttonsScene(
  OsdLook look,
  BarsLayout layout, {
  OsdTouch touch = const OsdTouch(),
}) {
  final metrics = look.metrics;
  final BarsLayout(:bar, :places) = layout;
  return OsdScene([
    look.target(PlayerStop.seekBar.name, metrics.seekTarget),
    for (final ground in places.grounds) _ground(look, ground),
    ..._offer(look, layout, touch),
    for (final button in [...bar.start, ...bar.end])
      ..._round(
        look,
        button.id.name,
        places.buttons[button.id]!,
        glyph: barGlyph(button.icon),
        size: metrics.glyph,
        name: button.id == layout.named ? button.name : null,
        on: button.on,
        touch: touch,
      ),
  ]);
}

/// The pill that offers another place, as high as the clock's.
List<OsdPart> _offer(OsdLook look, BarsLayout layout, OsdTouch touch) {
  final offer = layout.offer;
  if (offer == null) return const [];
  final metrics = look.metrics;
  final (:place, :face) = offer;
  final id = PlayerStop.startOver.name;
  final isLit = metrics.device == DeviceClass.tv && touch.focused == id;
  final color = isLit ? metrics.focusGlyph : metrics.icon;
  final height = metrics.clockPill(live: false);
  return pressable(
    look,
    id,
    target: place,
    face: look.rect(
      Rect.fromCenter(center: place.center, width: place.width, height: height),
    ),
    radius: height / 2 * look.scale,
    fill: isLit
        ? _litFill(metrics, isPressed: touch.pressed == id)
        : layout.places.offersInRow
        ? metrics.ground
        : metrics.plate,
    ink: color,
    touch: touch,
    content: [
      ..._glyphAndWords(
        look,
        place,
        glyph: face.glyph,
        words: face.title,
        color: color,
        insets: metrics.offerInsets,
        gap: metrics.offerGap,
      ),
    ],
  );
}

/// A glyph with words after it, in a pill as wide as [place].
List<OsdPart> _glyphAndWords(
  OsdLook look,
  Rect place, {
  required IconData glyph,
  required String words,
  required Color color,
  required EdgeInsetsDirectional insets,
  required double gap,
}) {
  final metrics = look.metrics;
  final size = metrics.glyphInWords;
  final before = insets.start + size + gap;
  double x(double from) =>
      look.mirrored ? place.right - from : place.left + from;
  return [
    look.icon(
      glyph,
      center: Offset(x(insets.start + size / 2), place.center.dy),
      size: size,
      color: color,
    ),
    look.text(
      words,
      metrics.name.copyWith(color: color),
      at: Offset(
        x(before),
        place.center.dy - look.lineHeight(metrics.name) / 2,
      ),
      align: look.mirrored ? OsdAlign.right : OsdAlign.left,
      width: place.width - before - insets.end,
    ),
  ];
}

/// What buttons or the clock stand on: round at its ends.
OsdBox _ground(OsdLook look, Rect place) =>
    look.box(place, fill: look.metrics.ground, radius: place.height / 2);

/// A round button in its box, [place]. It stands on a [disc] of its own where it
/// is alone. In a TV's layout it is white under the focus, and then says its
/// [name] beside its glyph.
List<OsdPart> _round(
  OsdLook look,
  String id,
  Rect place, {
  required IconData glyph,
  required double size,
  required OsdTouch touch,
  String? name,
  bool disc = false,
  bool on = false,
}) {
  final metrics = look.metrics;
  final side = disc ? metrics.face : metrics.pillOnBar;
  final isLit = metrics.device == DeviceClass.tv && touch.focused == id;
  final color = isLit
      ? metrics.focusGlyph
      : on
      ? metrics.on
      : metrics.icon;
  final sign = name == null ? size : metrics.glyphInWords;
  final face = name == null
      ? look.square(place.center, side)
      : look.rect(
          Rect.fromCenter(
            center: place.center,
            width: place.width,
            height: side,
          ),
        );
  final inPill = metrics.namedInsets.start + sign / 2;
  final center = name == null
      ? place.center
      : Offset(
          look.mirrored ? place.right - inPill : place.left + inPill,
          place.center.dy,
        );
  // As far from the glyph's own end on either face.
  final toDot =
      (sign - metrics.glyph + side - metrics.onDot) / 2 - metrics.onDotInset;
  return pressable(
    look,
    id,
    target: place,
    face: face,
    radius: face.height / 2,
    fill: isLit
        ? _litFill(metrics, isPressed: touch.pressed == id)
        : disc
        ? metrics.backFill
        : null,
    ink: metrics.icon,
    touch: touch,
    content: [
      if (name == null)
        look.icon(glyph, center: center, size: size, color: color)
      else
        ..._glyphAndWords(
          look,
          place,
          glyph: glyph,
          words: name,
          color: color,
          insets: metrics.namedInsets,
          gap: metrics.namedGap,
        ),
      if (on)
        look.disc(
          center + Offset(look.mirrored ? -toDot : toDot, -toDot),
          metrics.onDot,
          color,
        ),
    ],
  );
}

/// What a remote's focus stands on.
Color _litFill(PlayerMetrics metrics, {required bool isPressed}) =>
    isPressed ? metrics.colors.whitePressed : metrics.focusFill;

/// What moves with the film: the seek bar, and the clock where the [layout] has
/// it, unless the bar is up alone.
OsdScene timesScene(
  OsdLook look, {
  required SeekBarModel bar,
  required AppLocalizations l10n,
  required PlayerClock clock,
  required BarsLayout? layout,
  OsdTouch touch = const OsdTouch(),
  double? pointer,
}) => OsdScene([
  if (layout != null)
    ...switch (clock) {
      final FilmClock clock => _filmClock(look, clock, layout, touch),
      final LiveClock clock => _liveClock(look, clock, layout, touch),
    },
  ..._seekBar(
    look,
    bar,
    l10n,
    pointer: pointer,
    focused: touch.focused == PlayerStop.seekBar.name,
    timed: layout == null,
  ),
]);

/// Where a press is the [clock]'s: as wide as its pill, which is as wide as what
/// it says and stands where the line starts in the room the bar keeps for it.
Rect clockTarget(OsdLook look, PlayerClock clock, BarsLayout layout) {
  final room = layout.places.clock;
  final width = _clockWidth(look, clock, isShort: layout.isClockShort);
  return Rect.fromLTWH(
    look.mirrored ? room.right - width : room.left,
    room.top,
    width,
    room.height,
  );
}

/// How wide the pill of the [clock] is with what it says now.
double _clockWidth(OsdLook look, PlayerClock clock, {required bool isShort}) {
  final metrics = look.metrics;
  return switch (clock) {
    final FilmClock clock =>
      2 * metrics.clockInset +
          look.widthOf(
            '${clock.time}${_total(clock, isShort: isShort)}',
            metrics.clock,
          ),
    final LiveClock clock =>
      metrics.badgeInset +
          _badgeWidth(look, clock) +
          switch (_behind(clock, isShort: isShort)) {
            final behind? =>
              metrics.badgeGap +
                  look.widthOf(behind, metrics.clock) +
                  metrics.clockInset,
            null => metrics.badgeInset,
          },
  };
}

String _total(FilmClock clock, {required bool isShort}) =>
    isShort ? '' : ' / ${clock.total}';

String? _behind(LiveClock clock, {required bool isShort}) =>
    isShort ? null : clock.behind;

double _badgeWidth(OsdLook look, LiveClock clock) {
  final metrics = look.metrics;
  return metrics.badgeInsets.horizontal +
      metrics.badgeDot +
      metrics.badgeDotGap +
      look.widthOf(clock.live, metrics.liveWord(atEdge: clock.atEdge));
}

/// The pill of the [clock] with [said] on it: a button where a press there does
/// something.
List<OsdPart> _clockPill(
  OsdLook look,
  PlayerClock clock,
  BarsLayout layout,
  OsdTouch touch,
  List<OsdPart> said,
) {
  final metrics = look.metrics;
  final target = clockTarget(look, clock, layout);
  final height = metrics.clockPill(live: clock is LiveClock);
  final pill = Rect.fromCenter(
    center: target.center,
    width: target.width,
    height: height,
  );
  final stop = clock.stopOn(metrics.device);
  if (stop == null) return [_ground(look, pill), ...said];
  return pressable(
    look,
    stop.name,
    target: target,
    face: look.rect(pill),
    radius: height / 2 * look.scale,
    fill: metrics.ground,
    ink: metrics.icon,
    touch: touch,
    content: said,
  );
}

List<OsdPart> _filmClock(
  OsdLook look,
  FilmClock clock,
  BarsLayout layout,
  OsdTouch touch,
) {
  final metrics = look.metrics;
  final place = layout.places.clock;
  final inset = metrics.clockInset;
  final total = _total(clock, isShort: layout.isClockShort);
  return _clockPill(look, clock, layout, touch, [
    look.text(
      clock.time,
      metrics.clock,
      at: Offset(
        look.mirrored ? place.right - inset : place.left + inset,
        place.center.dy - look.lineHeight(metrics.clock) / 2,
      ),
      align: look.mirrored ? OsdAlign.right : OsdAlign.left,
      more: [if (total.isNotEmpty) (total, metrics.clockTotal)],
      direction: PlayerClock.direction,
    ),
  ]);
}

/// In a TV's layout its word is white under the focus, as the buttons are.
List<OsdPart> _liveClock(
  OsdLook look,
  LiveClock clock,
  BarsLayout layout,
  OsdTouch touch,
) {
  final metrics = look.metrics;
  final place = layout.places.clock;
  final id = clock.stopOn(metrics.device)?.name;
  final isLit =
      id != null && metrics.device == DeviceClass.tv && touch.focused == id;
  final plain = metrics.liveWord(atEdge: clock.atEdge);
  final word = isLit ? plain.copyWith(color: metrics.focusGlyph) : plain;
  final insets = metrics.badgeInsets;
  final wordHeight = look.lineHeight(word);
  final dotAndGap = metrics.badgeDot + metrics.badgeDotGap;
  final width = _badgeWidth(look, clock);
  final height = insets.vertical + wordHeight;
  final top = place.center.dy - height / 2;
  final before = metrics.badgeInset;
  // From where the badge starts, on the right in a mirrored script.
  double x(double from) =>
      look.mirrored ? place.right - before - from : place.left + before + from;
  final align = look.mirrored ? OsdAlign.right : OsdAlign.left;
  final behind = _behind(clock, isShort: layout.isClockShort);
  return _clockPill(look, clock, layout, touch, [
    look.box(
      Rect.fromPoints(Offset(x(0), top), Offset(x(width), top + height)),
      fill: isLit
          ? _litFill(metrics, isPressed: touch.pressed == id)
          : clock.atEdge
          ? metrics.live
          : metrics.liveBehind,
      radius: height / 2,
    ),
    look.disc(
      Offset(x(insets.left + metrics.badgeDot / 2), place.center.dy),
      metrics.badgeDot,
      word.color!,
    ),
    look.text(
      clock.live,
      word,
      at: Offset(x(insets.left + dotAndGap), top + insets.top),
      align: align,
    ),
    if (behind != null)
      look.text(
        behind,
        metrics.clock,
        at: Offset(
          x(width + metrics.badgeGap),
          place.center.dy - look.lineHeight(metrics.clock) / 2,
        ),
        align: align,
        direction: PlayerClock.direction,
      ),
  ]);
}

List<OsdPart> _seekBar(
  OsdLook look,
  SeekBarModel bar,
  AppLocalizations l10n, {
  required double? pointer,
  required bool focused,
  required bool timed,
}) {
  final metrics = look.metrics;
  final shapes = SeekBarShapes(
    bar,
    metrics,
    pointer: pointer,
    focused: focused,
    timed: timed,
  );
  return [
    // With the buttons it is under those.
    if (timed) look.target(PlayerStop.seekBar.name, metrics.seekTarget),
    for (final run in shapes.runs) ...[
      look.box(
        run.line,
        fill: run.skip ? metrics.segment : metrics.track,
        radius: run.line.height / 2,
      ),
      for (final loaded in run.loaded)
        _part(look, loaded, run.line, metrics.buffered),
      if (run.played case final played?)
        _part(
          look,
          played,
          run.line,
          run.skip ? metrics.segmentPlayed : metrics.played,
        ),
    ],
    if (shapes.line case final line?)
      OsdBox(look.rect(line), fill: shapes.lineColor),
    if (shapes.thumb case final thumb?) ..._thumb(look, shapes, thumb),
    if (shapes.told case final told?)
      ..._bubble(look, shapes, bar.labelAt(told, l10n)),
  ];
}

/// A disc, which the focus puts a ring round, or a bar while it is moved.
List<OsdPart> _thumb(OsdLook look, SeekBarShapes shapes, Rect thumb) {
  final metrics = look.metrics;
  if (thumb.width != thumb.height) {
    return [look.box(thumb, fill: metrics.icon, radius: thumb.width / 2)];
  }
  final toRing = thumb.width + 2 * metrics.ringGap;
  return [
    if (shapes.ringed) ...[
      look.disc(thumb.center, toRing + 2 * metrics.ringWidth, metrics.icon),
      look.disc(thumb.center, toRing, metrics.gap),
    ],
    look.disc(thumb.center, thumb.width, metrics.icon),
  ];
}

/// [part] of a [line] with round ends: round where it reaches one of them.
OsdBox _part(OsdLook look, Rect part, Rect line, Color color) {
  final round = Radius.circular(line.height / 2 * look.scale);
  return OsdBox(
    look.rect(part),
    fill: color,
    radius: BorderRadius.horizontal(
      left: part.left <= line.left ? round : Radius.zero,
      right: part.right >= line.right ? round : Radius.zero,
    ),
  );
}

List<OsdPart> _bubble(OsdLook look, SeekBarShapes shapes, String time) {
  final metrics = look.metrics;
  final bubble = shapes.bubble(look.widthOf(time, metrics.figures));
  return [
    look.box(bubble, fill: metrics.plate, radius: metrics.bubbleRadius),
    look.text(
      time,
      metrics.figures,
      at: Offset(
        bubble.center.dx,
        bubble.center.dy - look.lineHeight(metrics.figures) / 2,
      ),
      align: OsdAlign.center,
      direction: PlayerClock.direction,
    ),
  ];
}
