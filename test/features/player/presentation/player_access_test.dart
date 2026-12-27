// What a screen reader gets of the whole player, on each kind of device and with
// each thing that can lie over a film: every name with its state, in the order in
// which it is read, how large each target is, and that nothing is offered that
// can't be seen. The list of each scene is in [_scenes].
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/app_in_pip.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/whole_player.dart';
import '../vlc_screen_harness.dart';

final _l10n = AppLocalizationsEn();

const _touch = [Seat.phone, Seat.uprightPhone, Seat.tablet];
const _all = [..._touch, Seat.desktop];

final _torrent = TorrentStatus(
  title: 'Harbour Lights 1080p',
  status: 'Torrent working',
  downloadSpeed: 2500000,
  uploadSpeed: 0,
  seeds: 142,
  peers: 180,
  totalSize: 1000000000,
  bytesRead: 3000000,
  loadedBytes: 250000000,
  data: const {},
);

/// Something that can be skipped for the first twenty minutes.
final _intro = SkipSegment(startTime: 0, endTime: 1200, type: SkipType.intro);

/// One thing over a film, and what is read of it.
final class _Scene {
  const _Scene(
    this.name, {
    required this.read,
    this.seats = _all,
    this.episode,
    this.segments = const [],
    this.leftAt = false,
    this.plays = true,
    this.arrange,
  });

  final String name;

  /// What is read, from the first to the last, with ` | ` between two stops:
  /// `[a name]` can be pressed, `[a name: on]` has a state, `[a name = a value]`
  /// moves up and down, `a text` only says something, and `!` is read by itself
  /// as it comes. A ` / ` is a line of its own.
  final Map<Seat, String> read;
  final List<Seat> seats;
  final Episode? episode;
  final List<SkipSegment> segments;
  final bool leftAt;
  final bool plays;

  /// Brings it about, once the film plays with its bars up.
  final Future<void> Function(WidgetTester tester, WholePlayer player)? arrange;
}

Future<void> _lock(WidgetTester tester, WholePlayer player) async {
  filmControls(tester).press(PlayerStop.lock);
  await settle(tester);
}

Future<void> _lockAndWait(WidgetTester tester, WholePlayer player) async {
  await _lock(tester, player);
  await player.hide(tester);
}

/// The lock stays from one episode to the next, which has no picture yet.
Future<void> _lockAndGoOn(WidgetTester tester, WholePlayer player) async {
  await _lock(tester, player);
  player.session(tester).next();
  await settle(tester);
  playerHooks(tester).debugChrome.poke();
  await settle(tester);
  expect(player.view(tester).pictureUp, isFalse);
}

const _film = '[Back] | Player, Harbour Lights';
const _episode = '[Back] | Player, Hollow Peak · S1 E2 · The Hollow';
const _firstEpisode = '[Back] | Player, Hollow Peak · S1 E1 · Whiteout';
const _steps = '[Rewind 10 seconds] | [Pause] | [Forward 10 seconds]';
const _start = '1 second of 1 hour 30 minutes';
const _late = '1 hour 29 minutes 46 seconds of 1 hour 30 minutes';
const _left = '31 minutes of 1 hour 30 minutes';
const _choices = '[Options] | [Volume] | [Speed: 1x]';
const _onTouch =
    '$_choices | [Lock] | [Picture-in-picture] | [Rotate: off] | [Resize: Fit]';
const _onDesktop =
    '$_choices | [Picture-in-picture] | [Resize: Fit] | [Fullscreen]';
const _figures =
    'Torrent stats | Harbour Lights 1080p | 2.5 MB/s / Speed | '
    '142 / 180 / Seeds / peers | 250.0 MB / 1.0 GB | 25%';
const _upNext =
    '!Up next: S1 E2 · The Hollow / Starts by itself after 15 seconds | '
    '[Play now] | [Cancel]';
const _hint = '![Start over / Paused at 31:00]';
// In the order that the bars have it in: the source stands over the name.
const _opening = '[Back] | Player, Harbour Lights | !Trying One';
const _twoLinks =
    'Sources / 1 of 2 | [One, Opening…, Unknown] | [Two, Unknown]';

/// What is the same wherever there is a finger.
Map<Seat, String> _touched(String read) => {
  for (final seat in _touch) seat: read,
};

Map<Seat, String> _everywhere(String read) => {
  for (final seat in _all) seat: read,
};

final _scenes = <_Scene>[
  _Scene(
    'the bars of a film',
    read: {
      ..._touched(
        '$_film | $_steps | [Seek bar = $_start] | [$_start, Show time left] | $_onTouch',
      ),
      Seat.desktop:
          '$_film | [Seek bar = $_start] | [Pause] | [$_start, Show time left] | $_onDesktop',
    },
  ),
  _Scene(
    'the clock that counts down',
    arrange: (tester, player) async {
      filmControls(tester).press(PlayerStop.clock);
      await settle(tester);
    },
    read: {
      ..._touched(
        '$_film | $_steps | [Seek bar = $_start] | '
        '[1 hour 29 minutes 58 seconds left of 1 hour 30 minutes, '
        'Show time played] | $_onTouch',
      ),
      Seat.desktop:
          '$_film | [Seek bar = $_start] | [Pause] | '
          '[1 hour 29 minutes 58 seconds left of 1 hour 30 minutes, '
          'Show time played] | '
          '$_onDesktop',
    },
  ),
  _Scene(
    'the bars of an episode from a torrent, with its card',
    episode: secondEpisode,
    arrange: (tester, player) async {
      await player.seeds(tester, _torrent);
      filmControls(tester).press(PlayerStop.torrentStats);
      await settle(tester);
    },
    read: {
      Seat.phone:
          '$_episode | $_steps | $_figures | [Seek bar = $_start] | '
          '[Previous] | [$_start, Show time left] | $_choices | [Lock] | '
          '[Picture-in-picture] | [Torrent stats: on] | [Rotate: off] | '
          '[Resize: Fit]',
      Seat.uprightPhone:
          '$_episode | $_figures | $_steps | [Seek bar = $_start] | '
          '[Previous] | [$_start, Show time left] | $_choices | [Lock] | '
          '[Picture-in-picture] | [Rotate: off] | [More]',
      Seat.tablet:
          '$_episode | $_figures | $_steps | [Seek bar = $_start] | '
          '[Previous] | [$_start, Show time left] | $_choices | [Lock] | '
          '[Picture-in-picture] | [Torrent stats: on] | [Rotate: off] | '
          '[Resize: Fit]',
      Seat.desktop:
          '$_episode | $_figures | [Seek bar = $_start] | [Pause] | '
          '[Previous] | [$_start, Show time left] | $_choices | [Picture-in-picture] | '
          '[Torrent stats: on] | [Resize: Fit] | [Fullscreen]',
    },
  ),
  _Scene(
    'no controls',
    arrange: (tester, player) => player.hide(tester),
    read: _everywhere('[Show controls]'),
  ),
  _Scene(
    'the lock, with its chip',
    seats: _touch,
    arrange: _lock,
    read: _touched('[Unlock]'),
  ),
  _Scene(
    'the lock, once its chip has gone',
    seats: _touch,
    arrange: _lockAndWait,
    read: _touched('[Show controls]'),
  ),
  _Scene(
    'the card of the next episode',
    episode: firstEpisode,
    arrange: (tester, player) async {
      await player.nearTheEnd(tester);
      await player.hide(tester);
    },
    read: {..._everywhere('[Show controls] | $_upNext')},
  ),
  _Scene(
    'the card of the next episode over the bars',
    episode: firstEpisode,
    arrange: (tester, player) => player.nearTheEnd(tester),
    read: {
      ..._touched(
        '$_firstEpisode | $_steps | $_upNext | [Seek bar = $_late] | [Next] | '
        '[$_late, Show time left] | $_onTouch',
      ),
      Seat.desktop:
          '$_firstEpisode | $_upNext | [Seek bar = $_late] | [Pause] | '
          '[Next] | [$_late, Show time left] | $_onDesktop',
    },
  ),
  _Scene(
    'the skip chip over the bars',
    episode: secondEpisode,
    segments: [_intro],
    read: {
      ..._touched(
        '$_episode | $_steps | ![${_l10n.skipIntro}] | [Seek bar = $_start] | '
        '[Previous] | [$_start, Show time left] | $_onTouch',
      ),
      Seat.desktop:
          '$_episode | ![${_l10n.skipIntro}] | [Seek bar = $_start] | [Pause] | '
          '[Previous] | [$_start, Show time left] | $_onDesktop',
    },
  ),
  _Scene(
    'the skip chip alone',
    episode: secondEpisode,
    segments: [_intro],
    arrange: (tester, player) => player.hide(tester),
    read: _everywhere('[Show controls] | ![${_l10n.skipIntro}]'),
  ),
  const _Scene(
    'the hint to start over',
    leftAt: true,
    read: {
      Seat.phone:
          '$_film | $_steps | $_hint | [Seek bar = $_left] | [$_left, Show time left] | '
          '$_onTouch',
      Seat.uprightPhone:
          '$_film | $_steps | $_hint | [Seek bar = $_left] | [$_left, Show time left] | '
          '$_onTouch',
      Seat.tablet:
          '$_film | $_steps | [Seek bar = $_left] | [$_left, Show time left] | $_hint | '
          '$_onTouch',
      Seat.desktop:
          '$_film | [Seek bar = $_left] | [Pause] | [$_left, Show time left] | $_hint | '
          '$_onDesktop',
    },
  ),
  _Scene(
    'the end of a film',
    arrange: (tester, player) => player.end(tester),
    read: _everywhere(
      "!You've finished Harbour Lights | [Close] | [${_l10n.startOver}]",
    ),
  ),
  _Scene(
    'the end of an episode',
    episode: firstEpisode,
    arrange: (tester, player) async {
      await player.nearTheEnd(tester);
      filmControls(tester).press(PlayerStop.notNext);
      await player.end(tester);
    },
    read: _everywhere(
      "Hollow Peak | !You've finished Whiteout | [Next S1 E2] | "
      '[Close] | [${_l10n.startOver}]',
    ),
  ),
  _Scene(
    'before the first picture',
    plays: false,
    read: _everywhere('$_opening | $_twoLinks'),
  ),
  // The chip stays for as long as there is no picture.
  _Scene(
    'before the first picture, locked',
    seats: _touch,
    episode: firstEpisode,
    arrange: _lockAndGoOn,
    read: _touched(
      'Player, Hollow Peak · S1 E2 · The Hollow | !Trying Video · Remote | '
      '[Unlock]',
    ),
  ),
  _Scene(
    'a window too small for the bars',
    arrange: (tester, player) async {
      player.resize(tester, const Size(260, 180));
      await tester.pump();
      await tester.pump(AppInPip.apart);
      playerHooks(tester).debugChrome.poke();
      await settle(tester);
    },
    read: _everywhere('[Back] | [Pause]'),
  ),
  _Scene(
    'the picture in a window beside the page',
    seats: _touch,
    arrange: (tester, player) async {
      player.engine.send(const PipChanged(true));
      await settle(tester);
    },
    read: _touched(
      '$_film | Playing in picture-in-picture | $_steps | '
      '[Seek bar = $_start] | [$_start, Show time left] | $_choices | [Lock] | '
      '[Rotate: off] | [Resize: Fit]',
    ),
  ),
];

/// One stop of a screen reader.
final class _Heard {
  _Heard(this.node) : data = node.getSemanticsData();

  final SemanticsNode node;
  final SemanticsData data;

  bool get isLive => data.flagsCollection.isLiveRegion;

  bool get canPress =>
      data.hasAction(SemanticsAction.tap) ||
      data.hasAction(SemanticsAction.longPress) ||
      data.hasAction(SemanticsAction.increase) ||
      data.hasAction(SemanticsAction.decrease);

  /// The words of it. A tooltip is read where there is no label.
  String get name => data.label.isEmpty ? data.tooltip : data.label;

  /// Where it is in the window, in dp.
  Rect rectIn(WidgetTester tester) {
    var rect = node.rect;
    for (SemanticsNode? at = node; at != null; at = at.parent) {
      if (at.transform case final transform?) {
        rect = MatrixUtils.transformRect(transform, rect);
      }
    }
    final ratio = tester.view.devicePixelRatio;
    return Rect.fromLTRB(
      rect.left / ratio,
      rect.top / ratio,
      rect.right / ratio,
      rect.bottom / ratio,
    );
  }

  /// See [_Scene.read].
  @override
  String toString() {
    final said = name.replaceAll('\n', ' / ');
    final state = switch (data.flagsCollection.isToggled) {
      Tristate.isTrue => ': on',
      Tristate.isFalse => ': off',
      Tristate.none => '',
    };
    final value = data.value.isEmpty ? '' : ' = ${data.value}';
    final all = '$said$state$value';
    final pressed = canPress
        ? '[$all]'
        : data.flagsCollection.isButton
        ? '[$all: dead]'
        : all;
    return isLive ? '!$pressed' : pressed;
  }
}

List<_Heard> _hear(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    _Heard(node),
];

/// Whether a finger on the middle of [heard] gets it, and nothing that lies over
/// it.
bool _isOnTop(WidgetTester tester, _Heard heard) {
  final hit = tester.hitTestOnBinding(heard.rectIn(tester).center);
  return hit.path.any(
    (entry) => switch (entry.target) {
      final RenderObject target => target.debugSemantics?.id == heard.node.id,
      _ => false,
    },
  );
}

extension on Rect {
  Rect copyWithTop(double top) => Rect.fromLTRB(left, top, right, bottom);
}

/// What holds in every scene.
void _expectUsable(WidgetTester tester, Seat seat, List<_Heard> all) {
  final window = Offset.zero & tester.view.physicalSize;
  // WCAG 2.2, 2.5.8, asks for 24 where there is a mouse.
  final least = seat.isTouch ? 48.0 : 24.0;
  final targets = [
    for (final heard in all)
      if (heard.canPress) heard,
  ];
  for (final heard in all) {
    if (heard.data.flagsCollection.isButton) {
      expect(heard.canPress, isTrue, reason: '$heard is a button of nothing');
    }
  }
  for (final heard in targets) {
    expect(
      heard.name,
      matches(RegExp(r'\p{L}{2}', unicode: true)),
      reason: '$heard has no name in words',
    );
    final rect = heard.rectIn(tester);
    expect(
      window.inflate(0.01).expandToInclude(rect),
      window.inflate(0.01),
      reason: '$heard is outside of the window',
    );
    final whole = heard.data.flagsCollection.isSlider
        ? tester.getRect(find.byKey(PlayerKeys.seekBar))
        : rect;
    expect(
      whole.shortestSide,
      greaterThanOrEqualTo(least - 0.01),
      reason: '$heard is $whole',
    );
    // What is asked above the seek bar lies on a part of its place. Beside that a
    // finger has all of it, and a screen reader finds it in the whole of the rest.
    if (rect != whole) {
      expect(rect, whole.copyWithTop(rect.top), reason: '$heard');
      expect(
        [for (final other in all) other.rectIn(tester).bottom],
        contains(moreOrLessEquals(rect.top)),
        reason: '$heard begins at ${rect.top}',
      );
      expect(rect.height, greaterThanOrEqualTo(22), reason: '$heard');
    }
    // The picture is under all of them.
    if (rect.size == window.size) continue;
    expect(_isOnTop(tester, heard), isTrue, reason: '$heard is covered');
  }
  final names = [for (final heard in targets) heard.name];
  expect(names.toSet(), hasLength(names.length), reason: '$names');
  // No target takes the touches of another.
  for (final (i, one) in targets.indexed) {
    for (final other in targets.skip(i + 1)) {
      final a = one.rectIn(tester);
      final b = other.rectIn(tester);
      if (a.size == window.size || b.size == window.size) continue;
      expect(
        a.deflate(0.01).overlaps(b.deflate(0.01)),
        isFalse,
        reason: '$one lies on $other',
      );
    }
  }
}

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  for (final scene in _scenes) {
    for (final seat in scene.seats) {
      playerTest(
        '${scene.name}: ${seat.name}',
        () => WholePlayer(
          seat,
          episode: scene.episode,
          segments: scene.segments,
          leftAt: scene.leftAt,
        ),
        plays: scene.plays,
        platform: scene.name.contains('beside the page')
            ? TargetPlatform.iOS
            : null,
        (tester, player) async {
          await scene.arrange?.call(tester, player);
          final heard = _hear(tester);
          expect([
            for (final one in heard) '$one',
          ], scene.read[seat]!.split(' | '));
          _expectUsable(tester, seat, heard);

          // What is read by itself is a live region or an announcement, on
          // Android and on Apple alike. Neither may count the time.
          Set<String> alone() => {
            for (final one in _hear(tester))
              if (one.isLive) one.name,
          };
          final before = alone();
          final episode = player.view(tester).episode;
          tester.takeAnnouncements();
          for (var second = 0; second < 10; second++) {
            await playFor(tester, const Duration(seconds: 1));
            // The card has counted to its end. That the next episode opens is
            // said once.
            if (player.view(tester).episode != episode) break;
            expect(alone().difference(before), isEmpty, reason: '$second s');
          }
          expect(tester.takeAnnouncements(), isEmpty);
        },
      );
    }
  }
}
