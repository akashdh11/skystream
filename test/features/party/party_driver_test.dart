// What keeps the film in the player with its party (batch 1, part 5): it goes to
// where the others are, tells the room how it goes here, lets the host's film lead,
// and asks the room for what the viewer does.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/party/application/party_driver.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

import '../../support/fake_running_film.dart';
import 'support/party_fakes.dart';

const _ahead = 1798430000000;
const _length = Duration(minutes: 40);

Episode _episode(int number) =>
    Episode(name: 'Pier $number', url: 'e$number', season: 1, episode: number);

/// A film that a nudge has brought further than its pace tells, as the player's does.
final class _Film extends FakeRunningFilm {
  _Film(super.now);

  Duration further = Duration.zero;

  @override
  Duration get place => super.place + further;
}

/// This device, "me", in a room with one other. Where the film [begins] it has no
/// picture yet, and would open at that place, in seconds.
final class _Party {
  _Party(
    this.time, {
    bool isHost = false,
    bool everyone = true,
    bool isLoading = false,
    bool isReady = false,
    bool plays = true,
    double pos = 100,
    double? begins,
    bool isShown = true,
  }) {
    line = PartyLine(
      connect: (_) async => wire,
      seal: const PlainSeal(),
      pass: PartyPass.make(isHost: isHost),
      me: const PartyPerson('Mira'),
      makes: false,
      onNow: (_) {},
      onNo: (_) {},
    );
    unawaited(line.open());
    time.flushMicrotasks();
    answers();
    room(
      isHost: isHost,
      everyone: everyone,
      isReady: isReady,
      plays: plays,
      pos: pos,
    );
    film = _Film(
      FilmNow(
        item: MultimediaItem(
          title: 'Glass Harbor',
          url: 'a',
          posterUrl: '',
          episodes: [_episode(1), _episode(2)],
        ),
        episode: _episode(1),
        length: begins == null ? _length : Duration.zero,
        hasNext: true,
      ),
    );
    film.turns(
      stage: isLoading || begins != null ? FilmStage.loading : FilmStage.ready,
      plays: plays,
      place: Duration(milliseconds: ((begins ?? pos) * 1000).round()),
    );
    driver = PartyDriver(
      line: line,
      film: film,
      media: 1,
      onRefused: refused.add,
      onEpisode: picked.add,
      onStopped: ({required isStopped}) => stops.add(isStopped),
      isShown: isShown,
    );
    wire.said.removeWhere((it) => it['t'] == 'time');
  }

  final FakeAsync time;
  FakePartyWire wire = FakePartyWire();
  late final PartyLine line;
  late final _Film film;
  late final PartyDriver driver;
  final refused = <PartyRefusal>[];
  final picked = <EpisodeAct>[];
  final stops = <bool>[];
  int _seq = 0;

  int get serverNow => line.serverNow!;

  void room({
    bool isHost = false,
    bool everyone = true,
    bool isReady = true,
    bool isWaitedFor = false,
    bool otherIsWaitedFor = false,
    bool hasNone = false,
    bool plays = true,
    double pos = 100,
    int media = 1,
  }) {
    wire.tell({
      't': 'room',
      'seq': ++_seq,
      'you': 'me',
      'host': isHost ? 'me' : 'other',
      'everyone': everyone,
      'm': media,
      'playing': plays,
      'pos': pos,
      'at': serverNow,
      'members': [
        {'id': 'me', 'ready': isReady, 'waiting': isWaitedFor, 'none': hasNone},
        {'id': 'other', 'ready': true, 'waiting': otherIsWaitedFor},
      ],
    });
    time.flushMicrotasks();
  }

  /// The server says what time it is.
  void answers() {
    final look = wire.all('time').last['c']! as int;
    wire.tell({'t': 'time', 'c': look, 's': _ahead + look});
    time.flushMicrotasks();
  }

  /// The connection breaks, and is there again after a second.
  void breaks() {
    final broken = wire;
    wire = FakePartyWire();
    broken.breaks(1006);
    time.flushMicrotasks();
  }

  /// The film that [begins] has its first picture.
  void opens() {
    final now = film.now.value;
    film.now.value = FilmNow(
      item: now.item,
      episode: now.episode,
      length: _length,
      hasNext: now.hasNext,
    );
    film.turns(stage: FilmStage.ready);
  }

  void after(num seconds) =>
      time.elapse(Duration(milliseconds: (seconds * 1000).round()));

  List<Object?> get words => [
    for (final it in wire.said)
      if (it['t'] != 'time') it['t'],
  ];

  Map<String, Object?> get last => wire.said.last;

  /// How far the film is ahead of the party, in seconds.
  double get ahead =>
      (film.place - line.now.room!.placeAt(serverNow)).inMilliseconds / 1000;
}

void _run(void Function(FakeAsync time) body) => fakeAsync(body);

void main() {
  test('a film in step is left alone, and the room hears once that it is', () {
    _run((time) {
      final party = _Party(time);
      expect(party.words, ['ready']);
      party
        ..room()
        ..after(60);
      expect(party.film.done, isEmpty);
      expect(party.words, ['ready']);
    });
  });

  test(
    'one that is behind goes to the others and says then that it is there',
    () {
      _run((time) {
        final party = _Party(time, isLoading: true);
        party.film.turns(place: Duration.zero);
        party.after(3);
        expect(party.words, isEmpty);
        party.film.turns(stage: FilmStage.ready);
        expect(party.film.done.single, startsWith('jump 103'));
        expect(party.words, isEmpty);
        party.after(1);
        expect(party.words, ['ready']);
        expect(party.ahead.abs(), lessThan(1));
      });
    },
  );

  test(
    'one that only begins opens where they are, and not where the viewer had '
    'left it',
    () {
      _run((time) {
        final party = _Party(time, begins: 1200);
        expect(party.film.done, ['jump 100000']);
        party.after(.5);
        expect(party.film.done, hasLength(1), reason: 'it is told once');
        party
          ..opens()
          ..after(1);
        expect(party.film.done, ['jump 100000']);
        expect(party.words, ['ready']);
        expect(party.ahead.abs(), lessThan(.6));
        // What stops it later is no beginning.
        party.film.turns(stage: FilmStage.loading);
        party.after(2);
        expect(party.film.done, ['jump 100000']);
      });
    },
  );

  test('where they stand it opens at their picture', () {
    _run((time) {
      final party = _Party(time, begins: 1200, plays: false);
      expect(party.film.done, ['jump 100000']);
      party
        ..opens()
        ..after(1);
      expect(party.film.done, ['jump 100000']);
      expect(party.words, ['ready']);
    });
  });

  test('one that takes long to open goes after them from there', () {
    _run((time) {
      final party = _Party(time, begins: 1200)
        ..after(8)
        ..opens()
        ..after(1);
      expect(party.film.done, [
        'jump 100000',
        startsWith('jump 108'),
      ], reason: 'at once, for no jump has missed yet');
      expect(party.words, ['ready']);
    });
  });

  test('the others are waited for with the picture standing', () {
    _run((time) {
      final party = _Party(time, isReady: true)
        ..room(otherIsWaitedFor: true)
        ..after(1);
      expect(party.film.done, ['pause']);
      expect(party.film.isWait, isTrue, reason: 'nobody has paused it');
      party
        ..room()
        ..after(1);
      expect(party.film.done, ['pause', 'play']);
    });
  });

  test('a pause while the others wait is one, and Play waits again', () {
    _run((time) {
      final party = _Party(time, isReady: true)
        ..room(otherIsWaitedFor: true)
        ..after(1)
        ..room(otherIsWaitedFor: true, plays: false)
        ..after(1);
      expect(party.film.isWait, isFalse, reason: 'the other has paused it');
      party.film.play();
      expect(party.last, containsPair('playing', true));
      party
        ..room(otherIsWaitedFor: true)
        ..after(1);
      expect(party.film.isWait, isTrue);
      expect(party.film.done, ['pause'], reason: 'it begins with the others');
      party
        ..room()
        ..after(1);
      expect(party.film.done, ['pause', 'play']);
    });
  });

  test(
    'after four seconds without data the others wait, and are told of the end '
    'of it',
    () {
      _run((time) {
        final party = _Party(time, isReady: true);
        party.film.turns(stage: FilmStage.loading);
        party.after(3.5);
        expect(party.words, isEmpty);
        party.after(1);
        expect(party.words, ['wait']);
        party
          ..room(isWaitedFor: true, pos: 104)
          ..after(5);
        expect(party.words, ['wait']);
        party.film.turns(
          stage: FilmStage.ready,
          place: const Duration(seconds: 104),
        );
        party.after(1);
        expect(party.words, ['wait', 'ready']);
      });
    },
  );

  test('a short stall is nobody else’s, and is caught up unseen', () {
    _run((time) {
      final party = _Party(time, isReady: true);
      party.film.turns(stage: FilmStage.loading);
      party.after(1.5);
      party.film.turns(stage: FilmStage.ready);
      party.after(3);
      expect(party.words, isEmpty);
      expect(party.film.done, ['nudge 1.08']);
    });
  });

  test('a nudge ends by where the film is, which its pace doesn’t tell', () {
    _run((time) {
      final party = _Party(time, isReady: true);
      party.film.turns(place: party.film.place - const Duration(seconds: 1));
      party.after(1.5);
      expect(party.film.done, ['nudge 1.08']);
      party.film.further = const Duration(milliseconds: 750);
      party.after(1);
      expect(party.film.done, ['nudge 1.08'], reason: '250 ms are left');
      party.film.further = const Duration(milliseconds: 850);
      party.after(.6);
      expect(party.film.done, ['nudge 1.08', 'nudge 1.0']);
    });
  });

  test('a film that nothing plays says that it has none', () {
    _run((time) {
      final party = _Party(time, isLoading: true);
      party.film.turns(stage: FilmStage.failed);
      party.after(1);
      expect(party.words, ['none']);
      party
        ..room(hasNone: true, isReady: false)
        ..after(30);
      expect(party.words, ['none']);
    });
  });

  test(
    'the host’s film leads: it sets the place and never jumps by itself',
    () {
      _run((time) {
        final party = _Party(time, isHost: true, isReady: true);
        party.film.turns(stage: FilmStage.loading);
        party.after(3);
        party.film.turns(stage: FilmStage.ready);
        party.after(.5);
        expect(party.film.done, isEmpty);
        expect(party.words, ['state']);
        expect(party.last['playing'], isTrue);
        expect(party.last['pos'], closeTo(100, .6));
        expect(party.ahead.abs(), lessThan(.6));
      });
    },
  );

  group('what the viewer does', () {
    test('a pause and a jump of the host go to the room, and happen', () {
      _run((time) {
        final party = _Party(time, isHost: true, isReady: true);
        party.film.pause();
        expect(party.wire.all('state').single, {
          't': 'state',
          'm': 1,
          'playing': false,
          'pos': 100,
        });
        party.film.jumpTo(const Duration(minutes: 9)).ignore();
        time.flushMicrotasks();
        expect(party.last, containsPair('pos', 540));
        expect(party.film.done, ['pause', 'jump 540000']);
        // Nothing takes it back before the room has heard of it.
        party.after(1);
        expect(party.film.done, ['pause', 'jump 540000']);
        expect(party.refused, isEmpty);
      });
    });

    test(
      'everybody may pause where the host lets them, and nobody else jumps',
      () {
        _run((time) {
          final party = _Party(time, isReady: true);
          party.film.pause();
          expect(party.film.done, ['pause']);
          expect(party.words, ['state', 'chat']);
          party.film.play();
          party.film.jumpTo(const Duration(minutes: 9)).ignore();
          time.flushMicrotasks();
          expect(party.film.done, ['pause', 'play']);
          expect(party.refused, [PartyRefusal.jump]);
          // The host may be gone: the room looks.
          expect(party.words, ['state', 'chat', 'state', 'host']);
        });
      },
    );

    test(
      'where only the host may pause, a press asks the room and does nothing',
      () {
        _run((time) {
          final party = _Party(time, isReady: true, everyone: false);
          party.film.pause();
          party.after(2);
          expect(party.film.done, isEmpty);
          expect(party.refused, [PartyRefusal.pause]);
          expect(party.words, ['state']);
          expect(party.line.now.room!.plays, isTrue);
        });
      },
    );

    test('the next episode is the host’s to begin', () {
      _run((time) {
        final host = _Party(time, isHost: true, isReady: true);
        expect(
          host.driver.may(EpisodeAct(_episode(2), isByItself: true)),
          isFalse,
          reason: 'it begins for everybody, with the word of the room',
        );
        expect(host.picked.single.episode.episode, 2);

        final other = _Party(time, isReady: true);
        expect(
          other.driver.may(EpisodeAct(_episode(2), isByItself: true)),
          isFalse,
        );
        expect(other.refused, isEmpty);
        expect(other.driver.may(EpisodeAct(_episode(2))), isFalse);
        expect(other.refused, [PartyRefusal.episode]);
        expect(other.picked, isEmpty);
      });
    });
  });

  test(
    'a pause for everybody says whose it was, and going on says nothing',
    () {
      _run((time) {
        final party = _Party(time, isReady: true);
        party.film.pause();
        expect(party.words, ['state', 'chat']);
        party.film.play();
        expect(party.words, ['state', 'chat', 'state']);
      });
    },
  );

  test('a pause in a break stands, and is told once the party is back', () {
    _run((time) {
      final party = _Party(time, isReady: true)..breaks();
      party.film.pause();
      party.after(.6);
      expect(party.film.done.last, 'pause');
      expect(party.line.now.link, PartyLink.lost);
      party
        ..after(1)
        ..answers()
        ..room()
        ..after(.6);
      expect(party.film.done.last, 'pause', reason: 'it is not taken back');
      expect(party.words, ['chat', 'state']);
      expect(party.wire.all('state').single['playing'], isFalse);
      party.after(2);
      expect(party.film.done.last, 'pause');
      expect(party.words, ['chat', 'state']);
    });
    // Where only the host may, the party's word counts.
    _run((time) {
      final party = _Party(time, isReady: true)..breaks();
      party.film.pause();
      party
        ..after(1.5)
        ..answers()
        ..room(everyone: false)
        ..after(1);
      expect(party.film.done.last, 'play');
      expect(party.words, isNot(contains('state')));
    });
  });

  test('in a break the film is left as it runs', () {
    _run((time) {
      final party = _Party(time, isReady: true);
      party.film.turns(place: party.film.place - const Duration(seconds: 1));
      party.after(1);
      expect(party.film.done, ['nudge 1.08']);
      party
        ..breaks()
        ..after(.6);
      expect(party.film.done, ['nudge 1.08', 'nudge 1.0']);
    });
  });

  test('the word that keeps the host’s place leaves some for the viewer', () {
    _run((time) {
      final party = _Party(time, isHost: true, isReady: true);
      for (var i = 0; i < 100; i++) {
        party.film.turns(place: party.film.place + const Duration(seconds: 2));
        party.after(3);
      }
      party.wire.said.clear();
      party.film.pause();
      expect(party.words, contains('state'));
      expect(party.wire.all('state').last['playing'], isFalse);
    });
  });

  test('a film that is loaded runs on while the room waits for it alone', () {
    _run((time) {
      final party = _Party(time)..room(isReady: false, isWaitedFor: true);
      expect(party.film.done, isEmpty);
      expect(party.words, ['ready']);
      party
        ..room(isReady: false, isWaitedFor: true, otherIsWaitedFor: true)
        ..after(.6);
      expect(party.film.done, ['pause']);
    });
  });

  test('left for another app, the film stops here alone, and catches up', () {
    for (final isHost in [false, true]) {
      _run((time) {
        final party = _Party(time, isHost: isHost, isReady: true);
        party.driver.isShown = false;
        party.film.pause();
        expect(party.film.done, ['pause']);
        party.after(20);
        expect(party.words, isEmpty, reason: 'the others go on');
        party.driver.isShown = true;
        expect(party.film.done, ['pause', startsWith('jump 120'), 'play']);
        party.after(10);
        expect(party.words, isNot(contains('state')));
      });
    }
  });

  group('the device stops the film, for a call say:', () {
    test('it stands here, the others go on, and it is with them again once it '
        'plays', () {
      for (final isHost in [false, true]) {
        _run((time) {
          final party = _Party(time, isHost: isHost, isReady: true);
          party.film.turns(plays: false);
          party.after(.6);
          expect(party.stops, isEmpty, reason: 'who it was is still to come');
          party.after(20);
          expect(party.stops, [true]);
          expect(party.film.done, isEmpty);
          expect(party.words, isEmpty);
          // The viewer plays it. That is no word for the others, who play.
          party.film.play();
          expect(party.stops, [true, false]);
          expect(party.words, isNot(contains('state')));
          expect(party.film.done, ['play', startsWith('jump 12')]);
        });
      }
    });

    test('a press on the headphones is the viewer’s, though the film stands '
        'before it is heard', () {
      _run((time) {
        final party = _Party(time, isReady: true);
        party.film.turns(plays: false);
        expect(party.film.holder!.may(const PauseAct()), isTrue);
        expect(party.wire.all('state').last['playing'], isFalse);
        party.after(5);
        expect(party.stops, isEmpty);
      });
    });

    test('what the party has stand is no such stop', () {
      _run((time) {
        final party = _Party(time, isReady: true)
          ..room(plays: false)
          ..after(5);
        expect(party.film.done, ['pause']);
        party
          ..room()
          ..after(.6);
        expect(party.film.done, ['pause', 'play']);
        expect(party.stops, isEmpty);
      });
    });

    test('the next episode stands here too', () {
      _run((time) {
        final party = _Party(time, isReady: true);
        party.film.turns(plays: false);
        party
          ..after(5)
          ..room(media: 2, pos: 0);
        party.driver.playEpisode(
          EpisodeAct(_episode(2)),
          2,
          room: party.line.now.room!,
        );
        expect(party.film.done.single, contains('1x2'));
        expect(party.film.pace.value.plays, isFalse);
      });
    });

    test('nor does a look at the app start it', () {
      _run((time) {
        final party = _Party(time, isReady: true);
        party.driver.isShown = false;
        party.film.turns(plays: false);
        party.after(20);
        party.driver.isShown = true;
        party.after(5);
        expect(party.film.done, isEmpty);
      });
    });
  });

  test('while the room has another film, this one is left alone', () {
    _run((time) {
      final party = _Party(time, isReady: true)
        ..room(media: 2, pos: 0)
        ..after(5);
      expect(party.film.done, isEmpty);
      party.driver.playEpisode(
        EpisodeAct(_episode(2)),
        2,
        room: party.line.now.room!,
      );
      expect(party.film.done.single, startsWith('episode 1x2 at 5'));
    });
  });

  test('let go, the film is the viewer’s own, and nothing looks at it', () {
    _run((time) {
      final party = _Party(time, isReady: true);
      party.driver.letGo();
      party.film.turns(place: Duration.zero);
      party.after(60);
      expect(party.film.done, ['let go']);
      party.line.leave();
      expect(time.pendingTimers, isEmpty);
    });
  });
}
