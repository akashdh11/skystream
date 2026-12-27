import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineCapabilities, VideoFit;

import '../../../../l10n/generated/app_localizations.dart';
import 'figure.dart';
import 'player_metrics.dart';
import 'player_stops.dart';

/// The glyph of a button. Each drawing has its own picture for it.
enum BarIcon {
  play,
  pause,
  previous,
  next,
  people,
  options,
  volume,
  volumeOff,
  torrentFiles,
  speed,
  lock,
  pip,
  torrentStats,
  rotate,
  resize,
  fullscreen,
  exitFullscreen,
  more,
}

/// One button of the player's bar.
@immutable
final class BarButton {
  const BarButton({
    required this.id,
    required this.icon,
    required this.label,
    String? name,
    this.on = false,
    this.held,
  }) : name = name ?? label;

  final PlayerStop id;
  final BarIcon icon;

  /// Its name and, where it has one, the state it is in: "Speed: 1.25x". It is
  /// the tooltip, the row in "More" and what a screen reader says.
  final String label;

  /// What stands on it while it has the focus of a remote: [label], or less where
  /// that says what somebody finds out by a press.
  final String name;

  /// Whether something is on that the viewer may want to end: drawn in the
  /// accent, with a dot.
  final bool on;

  /// For a button that stays pressed until it is pressed again: whether it is,
  /// for a screen reader. Null for one that isn't a switch.
  final bool? held;

  /// [label] with what [held] says, for a screen reader that is given nothing but
  /// words.
  String spoken(AppLocalizations l10n) => switch (held) {
    null => label,
    final held => l10n.playerNameAndState(label, held ? l10n.on : l10n.off),
  };

  List<Object?> get _fields => [id, icon, label, name, on, held];

  @override
  bool operator ==(Object other) =>
      other is BarButton && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// The six switches in Settings. A button that is switched off is gone, from
/// "More" too.
@immutable
final class BarSwitches {
  const BarSwitches({
    this.episodes = true,
    this.volume = true,
    this.speed = true,
    this.pip = true,
    this.rotate = true,
    this.resize = true,
  });

  /// Previous and Next.
  final bool episodes;

  /// Not asked on a TV, which always has its Volume button: a remote's volume
  /// keys are the set's own.
  final bool volume;
  final bool speed;
  final bool pip;
  final bool rotate;
  final bool resize;

  List<Object?> get _fields => [episodes, volume, speed, pip, rotate, resize];

  @override
  bool operator ==(Object other) =>
      other is BarSwitches && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// All the player's bar depends on.
@immutable
final class BarFacts {
  const BarFacts({
    required this.device,
    required this.engine,
    this.switches = const BarSwitches(),
    this.hasPrevious = false,
    this.hasNext = false,
    this.live = false,
    this.torrent = false,
    this.torrentFiles = 0,
    this.party,
    this.devicePip = false,
    this.inPip = false,
    this.canRotate = false,
    this.canFullscreen = false,
    this.canLock = true,
    this.hasVolume = true,
    this.playing = false,
    this.paused = false,
    this.muted = false,
    this.rate = 1,
    this.fit = VideoFit.fit,
    this.subtitle,
    this.statsShown = false,
    this.rotationHeld = false,
    this.fullscreen = false,
  });

  /// The layout: a desktop in "Full screen mode" is a TV here, and says that it
  /// can leave full screen with [canFullscreen].
  final DeviceClass device;
  final EngineCapabilities engine;
  final BarSwitches switches;

  // What plays.

  /// Whether there is an episode before this one, and one after it.
  final bool hasPrevious;
  final bool hasNext;
  final bool live;
  final bool torrent;

  /// How many videos the torrent has.
  final int torrentFiles;

  /// Whether people watch it together now. Null where they can't.
  final bool? party;

  // What the device can do beside the engine.

  /// Whether the app itself can go into a small window, as on Android.
  final bool devicePip;

  /// Whether the picture is in a small window already, which stands beside the
  /// app.
  final bool inPip;
  final bool canRotate;
  final bool canFullscreen;

  /// Whether a device that is touched has its lock. Not before one knows that it
  /// is touched: a device that isn't known yet has a phone's layout.
  final bool canLock;

  /// Whether there is any volume to choose: a TV whose engine makes nothing
  /// louder has none, since below 100 % it is the set's own.
  final bool hasVolume;

  // What is on.

  final bool playing;

  /// Whether somebody has paused it. What opens, or has failed, neither plays nor
  /// is paused.
  final bool paused;
  final bool muted;
  final double rate;
  final VideoFit fit;

  /// The subtitles that are on, by the name they have in the options panel,
  /// "Off" included. Null when the film has none to choose from.
  final String? subtitle;
  final bool statsShown;
  final bool rotationHeld;
  final bool fullscreen;

  List<Object?> get _fields => [
    device,
    engine,
    switches,
    hasPrevious,
    hasNext,
    live,
    torrent,
    torrentFiles,
    party,
    devicePip,
    inPip,
    canRotate,
    canFullscreen,
    canLock,
    hasVolume,
    playing,
    paused,
    muted,
    rate,
    fit,
    subtitle,
    statsShown,
    rotationHeld,
    fullscreen,
  ];

  @override
  bool operator ==(Object other) =>
      other is BarFacts && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// What stands at the top: the film's name, and quieter below it the season, the
/// episode and its name (`rest`).
typedef PlayerHeading = ({String title, String? rest});

/// The speed as the viewer reads it: "1x", "1.25x".
String speedText(double rate) {
  final digits = rate.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '${digits}x';
}

/// The name of a picture size: "Fit".
String videoFitName(VideoFit fit, AppLocalizations l10n) => switch (fit) {
  VideoFit.fit => l10n.fit,
  VideoFit.crop => l10n.zoom,
  VideoFit.stretch => l10n.stretch,
  VideoFit.original => l10n.original,
};

/// The picture sizes [engine] can show, in the order they are gone through. The
/// original one isn't offered.
List<VideoFit> offeredFits(EngineCapabilities engine) => [
  for (final fit in const [VideoFit.fit, VideoFit.crop, VideoFit.stretch])
    if (engine.videoFits.contains(fit)) fit,
];

/// The buttons there are for what plays on this device, before anybody asks
/// whether they fit ([fitBar]).
@immutable
final class PlayerBar {
  const PlayerBar({
    required this.start,
    required this.end,
    required this.moreButton,
  });

  factory PlayerBar.of(BarFacts facts, AppLocalizations l10n) {
    final BarFacts(:device, :engine, :switches) = facts;
    final tv = device == DeviceClass.tv;
    // On these Play/Pause is in the middle of the picture.
    final touch = device == DeviceClass.phone || device == DeviceClass.tablet;
    final speed = speedText(facts.rate);

    return PlayerBar(
      start: [
        if (!touch)
          BarButton(
            id: PlayerStop.playPause,
            icon: facts.playing ? BarIcon.pause : BarIcon.play,
            label: facts.playing ? l10n.pause : l10n.play,
          ),
        if (switches.episodes && facts.hasPrevious)
          BarButton(
            id: PlayerStop.previous,
            icon: BarIcon.previous,
            label: l10n.previous,
          ),
        if (switches.episodes && facts.hasNext)
          BarButton(id: PlayerStop.next, icon: BarIcon.next, label: l10n.next),
      ],
      end: [
        if (facts.party case final isOn?)
          BarButton(
            id: PlayerStop.people,
            icon: BarIcon.people,
            label: l10n.watchParty,
            on: isOn,
          ),
        BarButton(
          id: PlayerStop.options,
          icon: BarIcon.options,
          label: switch (facts.subtitle) {
            final track? => l10n.playerOptionsSubtitles(track),
            null => l10n.options,
          },
          name: l10n.options,
        ),
        if (facts.hasVolume && (switches.volume || tv))
          BarButton(
            id: PlayerStop.volume,
            icon: facts.muted ? BarIcon.volumeOff : BarIcon.volume,
            label: facts.muted
                ? l10n.playerNameAndState(l10n.volume, l10n.off)
                : l10n.volume,
          ),
        if (facts.torrentFiles > 1)
          BarButton(
            id: PlayerStop.torrentFiles,
            icon: BarIcon.torrentFiles,
            label: l10n.torrentFiles,
          ),
        // A live channel can't be hurried.
        if (switches.speed && !facts.live && engine.maxRate > engine.minRate)
          BarButton(
            id: PlayerStop.speed,
            icon: BarIcon.speed,
            label: l10n.playerNameAndState(l10n.speed, figure(speed, l10n)),
            on: speed != speedText(1),
          ),
        if (touch && facts.canLock)
          BarButton(id: PlayerStop.lock, icon: BarIcon.lock, label: l10n.lock),
        if (switches.pip &&
            !tv &&
            !facts.inPip &&
            (engine.pip || facts.devicePip))
          BarButton(
            id: PlayerStop.pip,
            icon: BarIcon.pip,
            label: l10n.playerPictureInPicture,
          ),
        if (facts.torrent)
          BarButton(
            id: PlayerStop.torrentStats,
            icon: BarIcon.torrentStats,
            label: l10n.torrentStats,
            on: facts.statsShown,
            held: facts.statsShown,
          ),
        if (switches.rotate && facts.canRotate)
          BarButton(
            id: PlayerStop.rotate,
            icon: BarIcon.rotate,
            label: l10n.rotate,
            on: facts.rotationHeld,
            held: facts.rotationHeld,
          ),
        if (switches.resize && offeredFits(engine).length > 1)
          BarButton(
            id: PlayerStop.resize,
            icon: BarIcon.resize,
            label: l10n.playerNameAndState(
              l10n.resize,
              videoFitName(facts.fit, l10n),
            ),
          ),
        if (facts.canFullscreen)
          BarButton(
            id: PlayerStop.fullscreen,
            icon: facts.fullscreen
                ? BarIcon.exitFullscreen
                : BarIcon.fullscreen,
            label: facts.fullscreen ? l10n.windowed : l10n.fullscreen,
          ),
      ],
      moreButton: BarButton(
        id: PlayerStop.more,
        icon: BarIcon.more,
        label: l10n.extensionSheetMore,
      ),
    );
  }

  /// Before the clock, and after it.
  final List<BarButton> start;
  final List<BarButton> end;

  /// "More", which [fitBar] puts on the bar when something is in it.
  final BarButton moreButton;

  /// The button for [stop], wherever it stands. Null for one there is none of.
  BarButton? button(PlayerStop stop) => [
    ...start,
    ...end,
    moreButton,
  ].where((button) => button.id == stop).firstOrNull;

  @override
  bool operator ==(Object other) =>
      other is PlayerBar &&
      listEquals(other.start, start) &&
      listEquals(other.end, end) &&
      other.moreButton == moreButton;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(start), Object.hashAll(end), moreButton);
}

/// The bar as it stands in a window.
@immutable
final class FittedBar {
  const FittedBar({
    required this.start,
    required this.end,
    required this.more,
    required this.twoRows,
    this.fits = true,
    this.nameRoom = 0,
  });

  /// Before the clock.
  final List<BarButton> start;

  /// After the clock, with "More" in its place when there is something in it.
  final List<BarButton> end;

  /// What "More" opens, in the order of the bar. Empty when all of it fits.
  final List<BarButton> more;

  /// Whether [end] stands on a row of its own.
  final bool twoRows;

  /// Whether it is all on the bar. Where it isn't, though every button that may
  /// go has gone, the clock is to be asked for again without the film's length
  /// (`PlayerClock.widestShort`).
  final bool fits;

  /// How much wider the button with the focus may be than the others, on a TV:
  /// its name stands in it. The row keeps this room whichever has it, so that no
  /// button goes into "More" as the focus moves.
  final double nameRoom;

  /// The rows as focus stops, for [PlayerStops]. [clock] is the stop the clock
  /// is, when it is one. [offers] is whether another place is offered in the row,
  /// after the clock (`BarPlaces.offersInRow`).
  List<List<PlayerStop>> stops({PlayerStop? clock, bool offers = false}) {
    final first = [
      for (final button in start) button.id,
      ?clock,
      if (offers) PlayerStop.startOver,
    ];
    final last = [for (final button in end) button.id];
    return twoRows
        ? [first, last]
        : [
            [...first, ...last],
          ];
  }

  @override
  bool operator ==(Object other) =>
      other is FittedBar &&
      listEquals(other.start, start) &&
      listEquals(other.end, end) &&
      listEquals(other.more, more) &&
      other.twoRows == twoRows &&
      other.fits == fits &&
      other.nameRoom == nameRoom;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(start),
    Object.hashAll(end),
    Object.hashAll(more),
    twoRows,
    fits,
    nameRoom,
  );
}

/// What goes into "More" when the bar is too narrow, the first first. What isn't
/// here never does.
const _leaving = [
  PlayerStop.torrentStats,
  PlayerStop.resize,
  PlayerStop.rotate,
  PlayerStop.volume,
  PlayerStop.pip,
  PlayerStop.speed,
  PlayerStop.torrentFiles,
  PlayerStop.people,
  PlayerStop.previous,
  PlayerStop.next,
];

/// Which buttons of [bar] stand on a row [width] dp wide, one of [metrics]'
/// rows, and which go into "More": as few as it takes. In a row that is too
/// narrow all the same, everything that may go has gone.
///
/// [clockWidth] is the room of the clock's pill at its widest
/// (`PlayerClock.widest`), with the LIVE badge of a channel. The row is mirrored
/// in Arabic, and as wide, so the answer is the same in both directions.
///
/// [widestName] is the room of the widest name of a button in letters, on a TV
/// ([PlayerMetrics.named]). An offer isn't asked for: it takes what is left, and
/// no button goes for it.
FittedBar fitBar(
  double width,
  PlayerBar bar, {
  required PlayerMetrics metrics,
  required double clockWidth,
  double? widestName,
}) {
  final PlayerBar(:start, :end) = bar;
  final nameRoom = widestName == null
      ? 0.0
      : math.max(
          0.0,
          metrics.named(math.min(widestName, metrics.nameMost)) -
              metrics.button,
        );
  // What so many buttons stand on.
  double ground(int buttons, {double? over}) =>
      buttons * metrics.button + 2 * (over ?? metrics.groundOver(buttons));

  // The buttons before the clock and the clock.
  double first(Set<PlayerStop> moved) {
    final buttons = start.where((button) => !moved.contains(button.id)).length;
    return (buttons == 0 ? 0 : ground(buttons) + metrics.groupGap) +
        clockWidth +
        nameRoom;
  }

  // The buttons after it, "More" among them once something has [moved].
  double last(Set<PlayerStop> moved) {
    final stay = end.where((button) => !moved.contains(button.id)).length;
    final buttons = stay + (moved.isEmpty ? 0 : 1);
    if (buttons == 0) return 0;
    // On a row of their own they may stand as near its ends as one alone.
    return ground(
      buttons,
      over: metrics.twoRows ? metrics.groundOver(1) : null,
    );
  }

  // The fewest of [buttons] with which [needed] is no more than the width.
  Set<PlayerStop> fewest(
    List<BarButton> buttons,
    double Function(Set<PlayerStop> moved) needed,
  ) {
    final ids = {for (final button in buttons) button.id};
    final leaving = _leaving.where(ids.contains).toList();
    var best = <PlayerStop>{};
    for (var count = 0; count <= leaving.length; count++) {
      final moved = leaving.take(count).toSet();
      if (needed(moved) <= width) return moved;
      if (needed(moved) < needed(best)) best = moved;
    }
    return best;
  }

  double both(Set<PlayerStop> moved) =>
      first(moved) + metrics.groupGap + last(moved);

  final Set<PlayerStop> moved;
  if (metrics.twoRows) {
    final above = fewest(start, first);
    moved = {
      ...above,
      ...fewest(end, (moved) => last({...above, ...moved})),
    };
  } else {
    moved = fewest([...start, ...end], both);
  }

  bool stays(BarButton button) => !moved.contains(button.id);
  bool corner(BarButton button) => button.id == PlayerStop.fullscreen;
  return FittedBar(
    start: start.where(stays).toList(),
    end: [
      ...end.where((button) => stays(button) && !corner(button)),
      if (moved.isNotEmpty) bar.moreButton,
      // Full screen keeps the corner, where everybody looks for it.
      ...end.where(corner),
    ],
    more: [...start, ...end].where((button) => !stays(button)).toList(),
    twoRows: metrics.twoRows,
    fits: (metrics.twoRows ? first(moved) : both(moved)) <= width,
    nameRoom: nameRoom,
  );
}
