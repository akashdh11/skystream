// Where the focus can stop on the player's bars, where it comes in and where a
// key takes it: the walks of a remote and of a keyboard.
import 'dart:ui' show TextDirection;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

const _tvRow = [
  PlayerStop.playPause,
  PlayerStop.previous,
  PlayerStop.next,
  PlayerStop.options,
  PlayerStop.volume,
  PlayerStop.speed,
];
const _desktopRow = [
  PlayerStop.playPause,
  PlayerStop.previous,
  PlayerStop.next,
  PlayerStop.clock,
  PlayerStop.options,
  PlayerStop.more,
  PlayerStop.fullscreen,
];
const _phoneRow = [PlayerStop.clock, PlayerStop.options, PlayerStop.lock];

PlayerStops _tv({
  bool controls = true,
  bool startOver = false,
  bool skip = false,
  bool seekable = true,
  List<PlayerStop> row = _tvRow,
}) => PlayerStops(
  device: DeviceClass.tv,
  rows: [row],
  controls: controls,
  startOver: startOver,
  skip: skip,
  seekable: seekable,
);

PlayerStops _desktop({bool controls = true, bool skip = false}) => PlayerStops(
  device: DeviceClass.desktop,
  rows: const [_desktopRow],
  controls: controls,
  skip: skip,
);

PlayerStops _phone({
  bool skip = false,
  List<List<PlayerStop>> rows = const [_phoneRow],
}) => PlayerStops(device: DeviceClass.phone, rows: rows, skip: skip);

/// The bands from top to bottom, a line each.
List<String> _lines(PlayerStops stops) => [
  for (final band in stops.bands.values)
    band.map((stop) => stop.name).join(' '),
];

const _left = StopMove.left;
const _right = StopMove.right;
const _up = StopMove.up;
const _down = StopMove.down;
const _tab = StopMove.tab;
const _shiftTab = StopMove.shiftTab;

/// Where the focus goes with each of [keys], from [start] on.
String _walk(
  PlayerStops stops,
  PlayerStop start,
  List<StopMove> keys, {
  TextDirection direction = TextDirection.ltr,
}) {
  var focus = StopFocus(start);
  return [
    for (final key in keys)
      (focus = stops.move(focus, key, direction: direction)).stop.name,
  ].join(' ');
}

void main() {
  group('the bands, top to bottom:', () {
    final table = <String, (PlayerStops, List<String>)>{
      'TV': (
        _tv(),
        ['seekBar', 'playPause previous next options volume speed'],
      ),
      // Where the row has no room for that, or else it is one of the row's.
      'TV, with the offer to start over above the seek bar, and the skip chip':
          (
            _tv(startOver: true, skip: true),
            [
              'startOver',
              'skip',
              'seekBar',
              'playPause previous next options volume speed',
            ],
          ),
      // LIVE is a button when there is a window to go back in.
      'TV, a live channel one can go back in': (
        _tv(row: const [PlayerStop.playPause, PlayerStop.goLive]),
        ['seekBar', 'playPause goLive'],
      ),
      'TV, a live channel without a window': (
        _tv(row: const [PlayerStop.playPause], seekable: false),
        ['playPause'],
      ),
      'desktop': (
        _desktop(skip: true),
        [
          'back',
          'skip',
          'seekBar',
          'playPause previous next clock options more fullscreen',
        ],
      ),
      // Its Play/Pause and its two steps are in the middle of the picture, and
      // no stops.
      'phone on its side': (
        _phone(),
        ['back', 'seekBar', 'clock options lock'],
      ),
      'upright phone': (
        _phone(
          rows: const [
            [PlayerStop.previous, PlayerStop.next, PlayerStop.clock],
            [PlayerStop.options, PlayerStop.lock],
          ],
        ),
        ['back', 'seekBar', 'previous next clock', 'options lock'],
      ),
      // A film's clock is no stop before its length is known.
      'upright phone with nothing in its first row': (
        _phone(
          rows: const [
            [],
            [PlayerStop.options, PlayerStop.lock],
          ],
        ),
        ['back', 'seekBar', 'options lock'],
      ),
      'the controls hidden': (_tv(controls: false, startOver: true), []),
      'the controls hidden, the skip chip up': (
        _tv(controls: false, startOver: true, skip: true),
        ['skip'],
      ),
    };
    table.forEach((name, row) {
      test(name, () => expect(_lines(row.$1), row.$2));
    });
  });

  group('the focus comes in', () {
    final table = <String, (PlayerStops, WayIn, PlayerStop?)>{
      'on Play/Pause with OK': (_tv(), WayIn.ok, PlayerStop.playPause),
      'on Play/Pause with OK, also while the skip chip shows': (
        _tv(skip: true),
        WayIn.ok,
        PlayerStop.playPause,
      ),
      'on Play/Pause with Up or Down': (
        _tv(startOver: true),
        WayIn.upOrDown,
        PlayerStop.playPause,
      ),
      'on the skip chip with Up or Down while it shows': (
        _tv(startOver: true, skip: true),
        WayIn.upOrDown,
        PlayerStop.skip,
      ),
      'on Back with Tab': (_desktop(), WayIn.tab, PlayerStop.back),
      'on the last button with Shift+Tab': (
        _desktop(),
        WayIn.shiftTab,
        PlayerStop.fullscreen,
      ),
      'on the first there is with Tab on a TV': (
        _tv(startOver: true),
        WayIn.tab,
        PlayerStop.startOver,
      ),
      'nowhere with Tab while nothing is up': (
        _desktop(controls: false),
        WayIn.tab,
        null,
      ),
      // On Back, the next OK would leave the film.
      'nowhere with OK on a phone, so the next OK plays or pauses too': (
        _phone(),
        WayIn.ok,
        null,
      ),
      // With the focus on a button, the arrows would go from it to the next.
      "nowhere with a keyboard's Play/Pause on a desktop, so the arrows seek": (
        _desktop(),
        WayIn.ok,
        null,
      ),
      'nowhere with Up or Down on a desktop, which are the volume': (
        _desktop(skip: true),
        WayIn.upOrDown,
        null,
      ),
      'on the skip chip as it appears, the controls hidden on a TV': (
        _tv(controls: false, skip: true),
        WayIn.appearing,
        PlayerStop.skip,
      ),
      'nowhere as it appears while the controls are up': (
        _tv(skip: true),
        WayIn.appearing,
        null,
      ),
      'nowhere as it appears on a desktop': (
        _desktop(controls: false, skip: true),
        WayIn.appearing,
        null,
      ),
      'nowhere as the controls or the start-over hint appear': (
        _tv(startOver: true),
        WayIn.appearing,
        null,
      ),
    };
    table.forEach((name, row) {
      final (stops, way, stop) = row;
      test(name, () => expect(stops.first(way), stop));
    });
  });

  group('a remote', () {
    final stops = _tv(startOver: true, skip: true);

    test('goes from band to band with Up and Down, and stays at the ends', () {
      expect(
        _walk(stops, PlayerStop.playPause, [_up, _up, _up, _up]),
        'seekBar skip startOver startOver',
      );
      expect(
        _walk(stops, PlayerStop.startOver, [_down, _down, _down, _down]),
        'skip seekBar playPause playPause',
      );
    });

    test(
      'goes along the buttons with Left and Right, and stays at the ends',
      () {
        expect(
          _walk(stops, PlayerStop.playPause, [_left, _right, _right, _right]),
          'playPause previous next options',
        );
        expect(
          _walk(stops, PlayerStop.volume, [_right, _right]),
          'speed speed',
        );
      },
    );

    test('comes back to the button it left', () {
      expect(
        _walk(stops, PlayerStop.options, [_right, _up, _up, _down, _down]),
        'volume seekBar skip seekBar volume',
      );
      expect(
        _walk(stops, PlayerStop.startOver, [_right, _down, _up]),
        'startOver skip startOver',
      );
    });

    test('comes back to Play/Pause when that button has gone', () {
      final focus = stops.move(
        stops.move(const StopFocus(PlayerStop.options), _left),
        _up,
      );
      expect(focus.stop, PlayerStop.seekBar);
      // The last episode began meanwhile: it has no Next.
      final last = _tv(
        row: const [
          PlayerStop.playPause,
          PlayerStop.previous,
          PlayerStop.options,
        ],
      );
      expect(last.move(focus, _down).stop, PlayerStop.playPause);
    });

    test('stays on the seek bar with Left and Right, which seek there', () {
      expect(
        _walk(stops, PlayerStop.seekBar, [_left, _right]),
        'seekBar seekBar',
      );
    });
  });

  group('a keyboard', () {
    test('goes to each stop with Tab, and round', () {
      expect(
        _walk(_desktop(skip: true), PlayerStop.back, List.filled(10, _tab)),
        'skip seekBar playPause previous next clock options more fullscreen '
        'back',
      );
      expect(
        _walk(_desktop(), PlayerStop.playPause, [
          _shiftTab,
          _shiftTab,
          _shiftTab,
          _shiftTab,
        ]),
        'seekBar back fullscreen more',
      );
    });

    test('goes between the stops with the arrows after Tab', () {
      expect(
        _walk(_phone(skip: true), PlayerStop.back, [
          _down,
          _down,
          _down,
          _right,
          _up,
          _down,
        ]),
        'skip seekBar clock options seekBar options',
      );
    });

    test('keeps the way back when Tab left a band', () {
      expect(
        _walk(_desktop(), PlayerStop.previous, [_right, _shiftTab, _up, _down]),
        'next previous seekBar previous',
      );
    });
  });

  group('in Arabic the arrows follow what is drawn:', () {
    const rtl = TextDirection.rtl;

    test('the row runs from the right, but Previous stays left of Next', () {
      // Drawn from the left: fullscreen more options clock, then the transport
      // buttons as in every language: playPause previous next.
      expect(
        _walk(
          _desktop(),
          PlayerStop.fullscreen,
          List.filled(7, _right),
          direction: rtl,
        ),
        'more options clock playPause previous next next',
      );
      expect(
        _walk(_desktop(), PlayerStop.playPause, [
          _left,
          _left,
          _left,
          _left,
          _left,
        ], direction: rtl),
        'clock options more fullscreen fullscreen',
      );
    });

    test('the offer to start over is on the other side of the clock', () {
      const row = [
        PlayerStop.playPause,
        PlayerStop.clock,
        PlayerStop.startOver,
        PlayerStop.options,
      ];
      expect(
        _walk(_tv(row: row), PlayerStop.clock, [
          _left,
          _left,
          _right,
        ], direction: rtl),
        'startOver options startOver',
      );
    });

    test('Tab goes as it is read, from Play/Pause on', () {
      expect(
        _walk(_desktop(), PlayerStop.seekBar, [
          _tab,
          _tab,
          _tab,
          _tab,
          _tab,
        ], direction: rtl),
        'playPause previous next clock options',
      );
    });
  });

  group('when the button with the focus goes', () {
    final table = <String, (PlayerStops, PlayerStop, PlayerStop?)>{
      'it stays while the button is there': (
        _tv(skip: true),
        PlayerStop.skip,
        PlayerStop.skip,
      ),
      'it goes to Play/Pause on a TV': (
        _tv(),
        PlayerStop.skip,
        PlayerStop.playPause,
      ),
      'nothing has it on a TV with the controls hidden': (
        _tv(controls: false),
        PlayerStop.skip,
        null,
      ),
      'nothing has it on a desktop, so Space plays and pauses again': (
        _desktop(),
        PlayerStop.skip,
        null,
      ),
    };
    table.forEach((name, row) {
      final (stops, had, has) = row;
      test(name, () => expect(stops.keep(had), has));
    });
  });

  test('on a locked screen the chip is the only one', () {
    final chip = PlayerStops(
      device: DeviceClass.tablet,
      rows: const [_phoneRow],
      controls: false,
      unlock: true,
    );
    expect(_lines(chip), ['unlock']);
    expect(chip.first(WayIn.tab), PlayerStop.unlock);
  });

  group('a card that asks something', () {
    const answers = [
      PlayerStop.playNext,
      PlayerStop.close,
      PlayerStop.startAgain,
    ];
    final stops = PlayerStops(
      device: DeviceClass.desktop,
      rows: const [_phoneRow],
      answers: answers,
    );
    List<PlayerStop> way(StopMove key, {bool mirrored = false}) {
      final gone = [answers[1]];
      for (var i = 0; i < 2; i++) {
        final to = stops.move(
          StopFocus(gone.last),
          key,
          direction: mirrored ? TextDirection.rtl : TextDirection.ltr,
        );
        gone.add(to.stop);
      }
      return gone.skip(1).toList();
    }

    test('goes before the bars, but for an OK, which is the film\'s', () {
      for (final key in [
        WayIn.asked,
        WayIn.tab,
        WayIn.shiftTab,
        WayIn.upOrDown,
      ]) {
        expect(stops.first(key), PlayerStop.playNext, reason: '$key');
      }
      expect(stops.first(WayIn.ok), isNull);
      expect(stops.first(WayIn.appearing), isNull);
    });

    test('keeps every key that moves, and has two ends', () {
      const next = PlayerStop.playNext, last = PlayerStop.startAgain;
      for (final key in [StopMove.up, StopMove.left, StopMove.shiftTab]) {
        expect(way(key), [next, next], reason: '$key');
      }
      for (final key in [StopMove.down, StopMove.right, StopMove.tab]) {
        expect(way(key), [last, last], reason: '$key');
      }
      expect(way(StopMove.left, mirrored: true), [last, last]);
      expect(way(StopMove.right, mirrored: true), [next, next]);
      expect(way(StopMove.tab, mirrored: true), [last, last]);
    });

    test('is on no way from the bars', () {
      var at = const StopFocus(PlayerStop.back);
      for (var i = 0; i < 12; i++) {
        at = stops.move(at, StopMove.tab);
        expect(at.stop.onCard, isFalse);
      }
      expect(
        stops,
        isNot(
          PlayerStops(device: DeviceClass.desktop, rows: const [_phoneRow]),
        ),
      );
    });
  });

  test('is equal by value', () {
    expect(_tv(), _tv());
    expect(_tv().hashCode, _tv().hashCode);
    expect({
      _tv(),
      _tv(skip: true),
      _tv(startOver: true),
      _tv(seekable: false),
      _tv(row: const [PlayerStop.playPause]),
      _tv(controls: false, skip: true),
      _desktop(),
      _desktop(controls: false, skip: true),
    }, hasLength(8));

    StopFocus there() => _tv().move(const StopFocus(PlayerStop.next), _up);
    expect(there(), there());
    expect(there().hashCode, there().hashCode);
    expect(there(), isNot(const StopFocus(PlayerStop.seekBar)));
  });
}
