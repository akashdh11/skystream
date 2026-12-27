/// How subtitles look, from the viewer's settings.
///
/// Two renderers read these. The engine draws the tracks inside a video, and is
/// told by `engine_settings.dart`. SkyStream draws subtitle files itself, from
/// the same numbers, so a file and an embedded track look alike.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show SubtitleStyle;

import '../../settings/settings.dart'
    show PlayerSettings, SubtitleFont, SubtitleOutline;

/// The app's size for subtitles, turned into a share of the picture: a line is
/// roughly `videoHeight / relativeSize` high, so a smaller number is larger
/// text.
///
/// [PlayerSettings.subtitleSize] is a Flutter font size in logical pixels,
/// defaulting to 22, which this numerator makes a twenty-fourth of the picture.
/// It is a calibration, not a derivation.
const double _kRelativeSizeNumerator = 528;

/// The relative size of [size], the app's own font size: what both renderers
/// draw from. Every step of the setting is a size of its own, between 80's 6.6
/// and 60.
double subtitleRelativeSize(double size) => size <= 0
    ? 24
    : (_kRelativeSizeNumerator / size).clamp(
        _kRelativeSizeNumerator / 80,
        60.0,
      );

/// How SkyStream's own subtitle lines look, beside their size, their outline's
/// width and whether they are bold.
typedef SideCarLook = ({
  String? fontFamily,
  Color color,
  Color? backgroundColor,
  Color outlineColor,
});

/// The look [settings] give a subtitle file: the same font and colours as the
/// engine is given for a track inside the video.
SideCarLook sideCarLookFrom(PlayerSettings settings) {
  // The stored colour's own alpha is discarded, so opacity 0 is the only way
  // to ask for no box at all.
  final background = Color(settings.subtitleBackgroundColor)
      .withValues(alpha: settings.subtitleBackgroundOpacity.clamp(0.0, 1.0));
  return (
    fontFamily: subtitleFontFamily(settings.subtitleFont),
    // The text opacity takes the place of the stored colour's own alpha.
    color: Color(settings.subtitleColor)
        .withValues(alpha: settings.subtitleTextOpacity.clamp(0.0, 1.0)),
    backgroundColor: background.a == 0 ? null : background,
    outlineColor: const Color(0xFF000000),
  );
}

/// The stroke SkyStream outlines its own subtitles with for [outline], in
/// logical pixels: thin is the 2 every install had before this was a setting,
/// and the heavier two step up from it.
double subtitleOutlineWidth(SubtitleOutline outline) => switch (outline) {
  SubtitleOutline.none => 0,
  SubtitleOutline.thin => 2,
  SubtitleOutline.normal => 3.5,
  SubtitleOutline.thick => 5,
};

/// The family both renderers draw [font] in on [platform] - the one the app
/// runs on unless told - or null for [SubtitleFont.standard], each renderer's
/// own. One table for both, so a subtitle file and a track inside the video
/// ask for the same family.
String? subtitleFontFamily(SubtitleFont font, {TargetPlatform? platform}) {
  final on = platform ?? defaultTargetPlatform;
  return switch (font) {
    SubtitleFont.standard => null,
    SubtitleFont.serif => switch (on) {
      TargetPlatform.iOS ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => 'Times New Roman',
      TargetPlatform.android ||
      TargetPlatform.linux ||
      TargetPlatform.fuchsia => 'serif',
    },
    SubtitleFont.monospace => switch (on) {
      TargetPlatform.iOS || TargetPlatform.macOS => 'Menlo',
      TargetPlatform.windows => 'Consolas',
      TargetPlatform.android ||
      TargetPlatform.linux ||
      TargetPlatform.fuchsia => 'monospace',
    },
  };
}

/// How heavy SkyStream draws a line of its own, in the player and in the preview
/// in Settings: regular or bold, as the engines draw theirs. A system's serif
/// and monospace have no other weight.
FontWeight subtitleWeight(PlayerSettings settings) =>
    settings.subtitleBold ? FontWeight.w700 : FontWeight.w400;

/// Height of the video frame subtitles are scaled against.
///
/// Playback is landscape, so the frame is as tall as the *short* edge of the
/// window no matter which way it is held. On a television the window is
/// already landscape and this is simply its height.
double subtitleFrameHeight(Size window) =>
    math.min(window.width, window.height);

/// The font size [settings] draw subtitles at in a player [area] big: the frame
/// height over the relative size ([subtitleRelativeSize]).
double subtitleFontSize(PlayerSettings settings, Size area) =>
    subtitleFrameHeight(area) / subtitleRelativeSize(settings.subtitleSize);

/// How far from the edges of a player [area] big a subtitle stays.
double subtitleEdge(Size area) => subtitleFrameHeight(area) * .06;

/// How far from the lower edge one stands that has nothing to make room for:
/// Settings may raise it.
double subtitleRest(PlayerSettings settings, Size area) =>
    subtitleEdge(area) + _raise(settings) * subtitleFrameHeight(area);

double _raise(PlayerSettings settings) => settings.subtitleRaise.clamp(0.0, .5);

/// The share of the player's height that an engine's own subtitles keep free
/// below them.
double engineSubtitleOffset(PlayerSettings settings) =>
    const SubtitleStyle().bottomOffsetFraction + _raise(settings);

/// How much larger an engine draws its own than at the setting's usual size: by
/// the rule of [subtitleRelativeSize], which also bounds a stored size.
double engineSubtitleScale(PlayerSettings settings) =>
    subtitleRelativeSize(_kUsualSize) /
    subtitleRelativeSize(settings.subtitleSize);

/// What [PlayerSettings.subtitleSize] is in a fresh installation.
const double _kUsualSize = 22;

/// The subtitles that are on: how they are to look, and whether it is the engine
/// that draws them and not the app.
typedef SubtitlesOn = ({PlayerSettings settings, bool byEngine});

/// What is left for the lines between the discs that one touches and the thumb of
/// the seek bar: how far from the lower edge of the player they end at least
/// ([low]), and how far they reach up at most ([high]).
typedef LinesRoom = ({double low, double high});

/// Where a cue of two full lines stands: how far from the lower edge of the
/// player it ends ([bottom]), how large it is ([cue]), and the size of its
/// letters as who draws it is told ([size]): in logical pixels, and Android's
/// engine as a multiple of its own.
typedef LinesPlace = ({double bottom, double size, Size cue});

/// The part of the player that a cue of two full lines takes, for who draws one,
/// and for what comes over the picture for a while and keeps clear of it.
///
/// Whoever draws one has a rule of their own for how large it is and where it
/// stands: the app goes by the shorter side of the player ([SubtitleRoom.app]),
/// mpv by its height ([SubtitleRoom.mpv]), and on Android the letters are as large
/// in every window ([SubtitleRoom.android]).
@immutable
final class SubtitleRoom {
  SubtitleRoom.app(PlayerSettings settings, this._area)
    : _rest = subtitleRest(settings, _area),
      _overBars = subtitleEdge(_area) / 2,
      _size = subtitleFontSize(settings, _area),
      _letters = _asTheyAre,
      _line = 1.2,
      _rimBeside = true;

  /// [textScaler] is the system's: Android goes by it for these as well.
  SubtitleRoom.android(
    PlayerSettings settings,
    this._area,
    TextScaler textScaler,
  ) : _rest = engineSubtitleOffset(settings) * _area.height,
      _overBars = 0,
      _size = engineSubtitleScale(settings),
      // `SubtitleLook.kt`, and `SubtitlePlaces.kt` for a small window.
      _letters = ((scale) =>
          textScaler.scale(25 * scale) * math.min(1, _area.shortestSide / 320)),
      _line = 1.2,
      _rimBeside = false;

  /// Also for a file's, which the app draws there as mpv would.
  SubtitleRoom.mpv(PlayerSettings settings, this._area)
    : _rest = engineSubtitleOffset(settings) * _area.height,
      _overBars = null,
      _size = _area.height / subtitleRelativeSize(settings.subtitleSize),
      _letters = _asTheyAre,
      _line = 1.34,
      _rimBeside = true;

  /// Letters are drawn no smaller than these, or nobody could read them. The
  /// lowest phone, of 320, has room for them. In a window lower than that they
  /// come over the lower edge of the discs, and so they do on a short phone held
  /// upright, over the card of the next episode.
  static const double _least = 11;

  /// How much longer than a full one a line may turn out, with wide letters or
  /// bold ones, and still be reckoned right while the discs are up. One that just
  /// fitted would be broken once more, and its rows would be behind them.
  static const double _spare = 1.1;

  final Size _area;

  /// How far from the lower edge its last line ends while nothing is below it.
  final double _rest;

  /// How far over the bars it ends that come up from there. Null where it rises
  /// by as much as they are high.
  final double? _overBars;

  /// The viewer's size, as who draws it is told, and how high the letters of such
  /// a size are.
  final double _size;
  final double Function(double size) _letters;

  /// How high a line is, in letters.
  final double _line;

  /// Whether the rim that a line keeps at each side comes on top of what is
  /// covered there. Else what is covered counts as the rim, where it is wider.
  final bool _rimBeside;

  static double _asTheyAre(double size) => size;

  /// How large the cue is at the viewer's size.
  Size get cue => _cueOf(_size, _widthBeside(0, 0));

  /// Where it stands over [bars] that are so high.
  ///
  /// While the discs are up it stays [between] them and the seek bar's thumb,
  /// however high the viewer has raised it: lower than it would be, where it has
  /// to be, and with smaller letters where that isn't enough either.
  ///
  /// [left] and [right] are what is covered of the player at its sides. A line is
  /// broken in the width that is left, so it may have more rows there, and it is
  /// those that have to fit.
  LinesPlace place({
    required double bars,
    LinesRoom? between,
    double left = 0,
    double right = 0,
  }) {
    final bottom = switch (_overBars) {
      final over? => math.max(_rest, bars + over),
      null => _rest + bars,
    };
    final width = _widthBeside(left, right);
    if (between == null) {
      return (bottom: bottom, size: _size, cue: _cueOf(_size, width));
    }
    final (:low, :high) = between;
    final size = _sizeIn(Size(width, high - low));
    final height = _cueOf(size, width, spare: _spare).height;
    return (
      bottom: math.max(low, math.min(bottom, high - height)),
      size: size,
      cue: _cueOf(size, width),
    );
  }

  /// How high bars are over which it ends [bottom] from the lower edge, or higher
  /// where it does so anyway.
  double barsFor(double bottom) => math.max(0, bottom - (_overBars ?? _rest));

  /// The largest size, up to the viewer's, of which the cue is no higher than
  /// [room], as wide as that is. It is sought: a line that has to go on below makes
  /// the cue higher at one go, and Android's large text grows by less than its
  /// small one.
  double _sizeIn(Size room) {
    bool fits(double size) =>
        _letters(size) <= _least ||
        _cueOf(size, room.width, spare: _spare).height <= room.height;
    if (fits(_size)) return _size;
    var (small, large) = (0.0, _size);
    while (large - small > _size / 1000) {
      final middle = (small + large) / 2;
      if (fits(middle)) {
        small = middle;
      } else {
        large = middle;
      }
    }
    return small;
  }

  /// How wide a line may be with so much covered at the sides.
  double _widthBeside(double left, double right) {
    final rim = _area.width * .05;
    double kept(double covered) =>
        _rimBeside ? covered + rim : math.max(covered, rim);
    return math.max(0, _area.width - kept(left) - kept(right));
  }

  /// A line has 42 letters at most as a rule, and a letter is about half as wide
  /// as it is high. One too long for the [width] goes on below, and with [spare]
  /// also one that nearly is.
  Size _cueOf(double size, double width, {double spare = 1}) {
    final letters = _letters(size);
    final full = 42 / 2 * letters;
    // It is broken between two words, so none of them is quite full then.
    final rows = full * spare <= width || width <= 0
        ? 1
        : (full / (width * .85)).ceil();
    return Size(math.min(full, width), (2 * rows * _line + .25) * letters);
  }
}
