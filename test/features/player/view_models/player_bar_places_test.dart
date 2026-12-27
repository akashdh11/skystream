// Where the player's buttons and its clock stand, and on what: beside each other,
// inside the window, a little further out than the seek bar on both sides, and
// mirrored in Arabic.

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar_places.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

const _clock = 120.0;

const _upright = PlayerMetrics(
  device: DeviceClass.phone,
  window: Size(390, 844),
);
const _desktop = PlayerMetrics(
  device: DeviceClass.desktop,
  window: Size(1440, 810),
);
const _phone = PlayerMetrics(device: DeviceClass.phone, window: Size(915, 412));
const _tv = PlayerMetrics(device: DeviceClass.tv, window: Size(960, 540));

List<BarButton> _buttons(List<PlayerStop> stops) => [
  for (final stop in stops)
    BarButton(id: stop, icon: BarIcon.play, label: stop.name),
];

const _start = [PlayerStop.playPause, PlayerStop.previous, PlayerStop.next];

FittedBar _bar(
  PlayerMetrics metrics, {
  List<PlayerStop> start = _start,
  List<PlayerStop> end = const [
    PlayerStop.options,
    PlayerStop.volume,
    PlayerStop.fullscreen,
  ],
}) => FittedBar(
  start: _buttons(start),
  end: _buttons(end),
  more: const [],
  twoRows: metrics.twoRows,
);

BarPlaces _places(
  PlayerMetrics metrics, {
  FittedBar? bar,
  TextDirection direction = TextDirection.ltr,
}) => BarPlaces(
  bar ?? _bar(metrics),
  metrics: metrics,
  clockWidth: _clock,
  direction: direction,
);

/// The buttons from left to right.
List<PlayerStop> _drawn(BarPlaces places) {
  final sorted = places.buttons.entries.toList()
    ..sort((a, b) => a.value.left.compareTo(b.value.left));
  return [for (final entry in sorted) entry.key];
}

void main() {
  test('one row: the start group and the clock at one side, the rest at the '
      'other', () {
    final places = _places(_desktop);
    final row = _desktop.rows.single;
    expect(_drawn(places), [
      PlayerStop.playPause,
      PlayerStop.previous,
      PlayerStop.next,
      PlayerStop.options,
      PlayerStop.volume,
      PlayerStop.fullscreen,
    ]);
    final [start, end] = places.grounds;
    expect((start.left, end.right), (row.left, row.right));
    expect(
      places.clock,
      Rect.fromLTWH(
        start.right + _desktop.groupGap,
        row.top,
        _clock,
        row.height,
      ),
    );
    for (final place in places.buttons.values) {
      expect(place.size, Size.square(_desktop.button));
    }
  });

  test('without a button before it the clock starts where a button would', () {
    final places = _places(_phone, bar: _bar(_phone, start: const []));
    expect(places.clock.left, _phone.rows.single.left);
    expect(places.clock.left, lessThan(_phone.seekTrack.left));
    // Its figures stand a little further in than the seek bar.
    expect(
      places.clock.left + _phone.clockInset,
      greaterThan(_phone.seekTrack.left),
    );
  });

  test('several buttons stand on one pill, and one alone on a disc', () {
    for (final (metrics, high) in const [
      (_phone, 36.0),
      (_upright, 36.0),
      (_desktop, 40.0),
    ]) {
      final places = _places(
        metrics,
        bar: _bar(metrics, start: const [PlayerStop.playPause]),
      );
      final [disc, pill] = places.grounds;
      expect(disc.size, Size.square(high));
      expect(disc.center, places.buttons[PlayerStop.playPause]!.center);
      expect(pill.height, high);
      expect(pill.center.dy, metrics.rows.last.center.dy);
      // Round its ends the first and the last keep their glyph clear of them.
      final first = places.buttons[PlayerStop.options]!;
      final last = places.buttons[PlayerStop.fullscreen]!;
      expect(first.center.dx - pill.left, closeTo(28, 0.001));
      expect(pill.right - last.center.dx, closeTo(28, 0.001));
      // A finger or a mouse has more than the pill to press.
      expect(first.height, 48);
    }
    // A TV's buttons are 40 dp high boxes, and the pill ends with them: the
    // one with the focus fills it to its round end.
    final [first, second] = _places(_tv).grounds;
    expect((first.height, second.height), (36, 36));
    expect(first.left, _places(_tv).buttons[PlayerStop.playPause]!.left);
    expect(second.right, _places(_tv).buttons[PlayerStop.fullscreen]!.right);
    // Without a button there is nothing to stand on.
    final none = _bar(_phone, start: const [], end: const []);
    expect(_places(_phone, bar: none).grounds, isEmpty);
  });

  test('a small upright phone has seven buttons on its second row', () {
    const small = PlayerMetrics(
      device: DeviceClass.phone,
      window: Size(360, 780),
    );
    final seven = PlayerStop.values.sublist(10, 17);
    final places = _places(small, bar: _bar(small, end: seven));
    final row = small.rows.last;
    final pill = places.grounds.last;
    expect((pill.left, pill.right), (row.left, row.right));
    expect(places.buttons[seven.first]!.left, greaterThanOrEqualTo(0));
    for (var i = 1; i < seven.length; i++) {
      expect(
        places.buttons[seven[i]]!.left,
        greaterThanOrEqualTo(places.buttons[seven[i - 1]]!.right),
      );
    }
  });

  test('an upright phone: the second row goes from side to side', () {
    final places = _places(_upright);
    final [first, second] = _upright.rows;
    expect(places.clock.top, first.top);
    expect(places.buttons[PlayerStop.playPause]!.top, first.top);
    final options = places.buttons[PlayerStop.options]!;
    final volume = places.buttons[PlayerStop.volume]!;
    final last = places.buttons[PlayerStop.fullscreen]!;
    final pill = places.grounds.last;
    expect((pill.left, pill.right), (second.left, second.right));
    expect(options.top, second.top);
    expect(options.left - pill.left, closeTo(pill.right - last.right, 0.001));
    expect(
      volume.left - options.right,
      closeTo(last.left - volume.right, 0.001),
    );
    // A single one stands at the start.
    final one = _places(
      _upright,
      bar: _bar(_upright, end: const [PlayerStop.options]),
    );
    expect(one.grounds.last.left, second.left);
  });

  test('more than there is room for never overlaps on two rows', () {
    final places = _places(
      _upright,
      bar: _bar(_upright, end: PlayerStop.values.sublist(10, 20)),
    );
    final sorted = [
      for (final stop in PlayerStop.values.sublist(10, 20))
        places.buttons[stop]!,
    ];
    for (var i = 1; i < sorted.length; i++) {
      expect(sorted[i].left, greaterThanOrEqualTo(sorted[i - 1].right));
    }
  });

  test('Arabic is mirrored, but Previous stays to the left of Next', () {
    for (final metrics in const [_desktop, _tv]) {
      final places = _places(metrics, direction: TextDirection.rtl);
      expect(_drawn(places), [
        PlayerStop.fullscreen,
        PlayerStop.volume,
        PlayerStop.options,
        PlayerStop.playPause,
        PlayerStop.previous,
        PlayerStop.next,
      ]);
      final row = metrics.rows.single;
      final over = metrics.groundOver(3);
      final next = places.buttons[PlayerStop.next]!;
      expect(next.right + over, closeTo(row.right, 0.001));
      final corner = places.buttons[PlayerStop.fullscreen]!;
      expect(corner.left - over, closeTo(row.left, 0.001));
      expect(
        places.clock.right,
        closeTo(
          places.buttons[PlayerStop.playPause]!.left - over - metrics.groupGap,
          0.001,
        ),
      );
    }
  });

  group('the offer of another place', () {
    BarPlaces offering(
      PlayerMetrics metrics, {
      double offer = 118,
      double clockNow = 100,
      Rect? chip,
      NamedButton? named,
      TextDirection direction = TextDirection.ltr,
    }) => BarPlaces(
      // The clock has the first of two rows for itself.
      _bar(metrics, start: metrics.twoRows ? const [] : _start),
      metrics: metrics,
      clockWidth: _clock,
      clockNow: clockNow,
      offer: offer,
      chip: chip,
      named: named,
      direction: direction,
    );

    test('stands after what the clock says now, and moves nothing', () {
      for (final metrics in const [_phone, _upright, _desktop, _tv]) {
        for (final direction in TextDirection.values) {
          final before = _places(
            metrics,
            bar: _bar(metrics, start: metrics.twoRows ? const [] : _start),
            direction: direction,
          );
          final places = offering(metrics, direction: direction);
          expect(places.offersInRow, isTrue);
          expect(places.buttons, before.buttons);
          expect(places.clock, before.clock);
          expect(places.grounds, before.grounds);
          final offer = places.offer!;
          expect(offer.size, Size(118, metrics.button));
          expect(offer.top, places.clock.top);
          final apart = direction == TextDirection.ltr
              ? offer.left - places.clock.left
              : places.clock.right - offer.right;
          expect(apart, closeTo(100 + metrics.groupGap, 0.001));
        }
      }
    });

    test('stands above the seek bar, at its start, where the row has no room '
        'for it', () {
      for (final metrics in const [_phone, _upright, _desktop, _tv]) {
        for (final direction in TextDirection.values) {
          final places = offering(metrics, offer: 1400, direction: direction);
          expect(places.offersInRow, isFalse);
          final offer = places.offer!;
          // As wide as the seek bar at most.
          final line = metrics.seekTrack;
          expect(
            direction == TextDirection.ltr ? offer.left : offer.right,
            closeTo(direction == TextDirection.ltr ? line.left : line.right, 1),
          );
          expect(offer.width, lessThanOrEqualTo(line.width));
          // What is drawn of it is as far over the line as what the buttons
          // stand on is below it.
          final drawn = metrics.clockPill(live: false);
          expect(
            line.center.dy - (offer.center.dy + drawn / 2),
            closeTo(metrics.askGap, 0.001),
          );
          expect(offer.bottom, lessThan(line.top));
          expect(metrics.clearsDiscs(offer), isTrue);
        }
      }
    });

    test(
      'goes over what is asked in the other corner where they would meet',
      () {
        final line = _upright.seekTrack;
        Rect chip(double width) => Rect.fromLTRB(
          line.right - width,
          600,
          line.right,
          line.center.dy - 18,
        );
        expect(
          offering(_upright, offer: 260, chip: chip(60)).offer,
          offering(_upright, offer: 260).offer,
        );
        final card = chip(line.width);
        final offer = offering(_upright, offer: 260, chip: card).offer!;
        expect(offer.bottom, closeTo(card.top - _upright.discGap, 0.001));
        // Over the card of the next episode in a low window it has no room.
        expect(
          offering(
            _desktop,
            offer: 1400,
            chip: Rect.fromLTRB(100, 60, 1392, _desktop.seekTrack.top - 16),
          ).offer,
          isNull,
        );
      },
    );
  });

  group("a TV's button with the focus", () {
    BarPlaces named(
      PlayerStop id, {
      double words = 60,
      TextDirection direction = TextDirection.ltr,
    }) => BarPlaces(
      FittedBar(
        start: _bar(_tv).start,
        end: _bar(_tv).end,
        more: const [],
        twoRows: false,
        nameRoom: 200,
      ),
      metrics: _tv,
      clockWidth: _clock,
      named: (id: id, words: words),
      direction: direction,
    );

    test('has room for its name, and the others of its pill move along', () {
      for (final direction in TextDirection.values) {
        final before = _places(_tv, direction: direction);
        for (final id in before.buttons.keys) {
          final places = named(id, direction: direction);
          expect(places.buttons[id]!.width, _tv.named(60));
          final row = _tv.rows.single;
          final drawn = _drawn(places);
          expect(drawn, _drawn(before));
          var last = row.left - 0.001;
          for (final stop in drawn) {
            final box = places.buttons[stop]!;
            expect(box.left, greaterThanOrEqualTo(last), reason: '$id, $stop');
            expect(box.height, _tv.button);
            last = box.right - 0.001;
          }
          expect(last, lessThanOrEqualTo(row.right));
          // Its pill is as much wider.
          final wider = _tv.named(60) - _tv.button;
          expect(
            places.grounds.fold(0.0, (sum, ground) => sum + ground.width),
            closeTo(
              before.grounds.fold(wider, (sum, ground) => sum + ground.width),
              0.001,
            ),
          );
        }
      }
    });

    test('is no wider than the bar has kept room for', () {
      final long = named(PlayerStop.options, words: 900);
      expect(long.buttons[PlayerStop.options]!.width, _tv.button + 200);
    });
  });

  test('two that are alike are equal', () {
    expect(_places(_tv), _places(_tv));
    expect(_places(_tv).hashCode, _places(_tv).hashCode);
    expect(_places(_tv), isNot(_places(_tv, direction: TextDirection.rtl)));
  });
}
