// A whole watch party, from "come in" to "leave" (batch 1, part 5): several devices
// in one room that stands in for the server, each with its own extensions and its own
// player. The film comes to everybody, opens when the party begins, and stays with
// the others through episodes, breaks and a closed player.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, PlayerLaunch;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/party/application/party_course.dart';
import 'package:skystream/features/party/application/party_driver.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

import '../../support/fake_running_film.dart';
import 'support/party_fakes.dart';

const _film = SharedTitle(name: 'Glass Harbor', isFilm: true, year: 2021);
const _other = SharedTitle(name: 'Salt Road', isFilm: true, year: 2019);

SharedTitle _pier(int episode, {int season = 2}) => SharedTitle(
  name: 'Pier Nine',
  isFilm: false,
  season: season,
  episode: episode,
  episodeName: 'Pier $episode',
);

/// One viewer's device.
final class _Device {
  _Device(this.time, FakePartyServer server, String name, {bool isHost = false})
    : _name = name {
    course = PartyCourse(
      lineOf: (onNow) => PartyLine(
        connect: server.connect,
        seal: const PlainSeal(),
        pass: PartyPass.make(isHost: isHost),
        me: PartyPerson(name),
        makes: isHost,
        onNow: onNow,
        onNo: (no) {
          refusedByRoom.add(no);
          course.refused(no);
        },
      ),
      films: films,
      playerUp: playerUp,
      find: (title, {required until}) {
        searches.add(title);
        until.whenComplete(() => ended.add(title)).ignore();
        return (_find = Completer<OwnFilm?>()).future;
      },
      play: (launch) {
        launches.add(launch);
        if (!opens) return Future.value();
        open(launch.item, episode: launch.episode, at: launch.start!.at);
        return (_closes = Completer<void>()).future;
      },
      onChange: states.add,
      onRefused: refused.add,
    )..begin();
    settle();
  }

  final FakeAsync time;
  final String _name;
  late final PartyCourse course;
  final films = ValueNotifier<RunningFilm?>(null);
  final playerUp = ValueNotifier<bool>(false);
  final searches = <SharedTitle>[], ended = <SharedTitle>[];
  final launches = <PlayerLaunch>[];
  final states = <PartyState>[];
  final refused = <PartyRefusal>[];
  final refusedByRoom = <PartyNo>[];

  /// Whether the player comes up when it is asked to.
  bool opens = true;
  Completer<OwnFilm?>? _find;
  Completer<void>? _closes;
  FakeRunningFilm? film;

  PartyState get state => course.state;
  PartyMember get me => state.room!.me!;

  void settle([num seconds = 1]) =>
      time.elapse(Duration(milliseconds: (seconds * 1000).round()));

  /// A provider here has it, under an address of its own.
  OwnFilm has(SharedTitle title) => OwnFilm(
    title,
    launch: PlayerLaunch(
      item: itemOf(title),
      videoUrl: 'links',
      episode: title.isFilm
          ? null
          : itemOf(title).episodes!
                .firstWhere((it) => it.episode == title.episode),
    ),
  );

  /// This device's extension has each season as a title of its own.
  MultimediaItem itemOf(SharedTitle title) => MultimediaItem(
    title: title.name,
    url: '$_name ${title.name}',
    posterUrl: '',
    episodes: title.isFilm
        ? null
        : [
            for (var i = 1; i < 4; i++)
              Episode(
                name: 'Pier $i',
                url: '$_name e$i',
                season: 1,
                episode: i,
              ),
          ],
  );

  void finds(OwnFilm? film) {
    _find!.complete(film);
    settle();
  }

  /// A player comes up with it, and has loaded it.
  void open(
    MultimediaItem item, {
    Episode? episode,
    Duration at = Duration.zero,
    bool isLoading = true,
  }) {
    playerUp.value = true;
    film = FakeRunningFilm(FilmNow(item: item, episode: episode))
      ..turns(
        stage: isLoading ? FilmStage.loading : FilmStage.ready,
        plays: true,
        place: at,
      );
    films.value = film;
  }

  void loads() {
    film!.turns(stage: FilmStage.ready);
    settle();
  }

  /// With Back; or, [byLink], as a link into the app takes the player away: whoever
  /// opened it isn't told.
  void close({bool byLink = false}) {
    films.value = null;
    playerUp.value = false;
    if (!byLink) _closes?.complete();
    _closes = null;
    settle();
  }

  double get place => film!.place.inMilliseconds / 1000;
}

void _run(void Function(FakeAsync time, FakePartyServer server) body) =>
    fakeAsync((time) => body(time, FakePartyServer()));

/// The host and one guest, both with [title] in the player.
(_Device, _Device) _bothWatch(
  FakeAsync time,
  FakePartyServer server,
  SharedTitle title,
) {
  final host = _Device(time, server, 'Mira', isHost: true);
  final guest = _Device(time, server, 'Ravi');
  host.course.pick(host.has(title));
  host.settle();
  guest.finds(guest.has(title));
  host.course.playTogether();
  host.settle();
  host.loads();
  guest.loads();
  return (host, guest);
}

void main() {
  test('one picks, the other finds it, and both begin together', () {
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true);
      expect(host.state.own, PartyOwn.nothing);
      host.course.pick(host.has(_film));
      host.settle();
      expect(host.state.own, PartyOwn.found);
      expect(host.me.hasFound, isTrue);

      final guest = _Device(time, server, 'Ravi');
      expect(guest.state.own, PartyOwn.looking);
      expect(guest.state.title, _film);
      expect(guest.searches, [_film]);
      guest.finds(guest.has(_film));
      expect(guest.me.hasFound, isTrue);
      expect(
        [...host.launches, ...guest.launches],
        isEmpty,
        reason: 'nobody has said "together" yet',
      );

      host.course.playTogether();
      host.settle();
      expect(host.launches.single.item.url, 'Mira Glass Harbor');
      expect(guest.launches.single.item.url, 'Ravi Glass Harbor');
      expect(host.state.isUp && guest.state.isUp, isTrue);

      // The host waits for the guest.
      host.loads();
      host.settle(5);
      expect(host.film!.pace.value.plays, isFalse);
      guest.loads();
      host.settle(10);
      expect(host.film!.pace.value.plays, isTrue);
      expect(host.place, closeTo(guest.place, .2));
      expect(host.place, greaterThan(8));
    });
  });

  test('who comes later comes in where the others are', () {
    _run((time, server) {
      final (host, _) = _bothWatch(time, server, _film);
      host.settle(600);
      host.film!.done.clear();
      final late = _Device(time, server, 'Noor');
      late.finds(late.has(_film));
      expect(late.launches.single.start!.at.inSeconds, closeTo(601, 3));
      late.loads();
      late.settle(5);
      expect(late.place, closeTo(host.place, 1.5), reason: 'and catches up');
      expect(host.film!.done, isEmpty, reason: 'nobody waited');
    });
  });

  test('what is picked without a source here is looked for here too', () {
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true);
      host.course.pick(const OwnFilm(_film));
      host.settle();
      expect((host.state.own, host.searches.length), (PartyOwn.looking, 1));
      host.finds(host.has(_film));
      expect(host.state.own, PartyOwn.found);
      host.course.playTogether();
      host.settle();
      expect(host.launches, hasLength(1));
    });
    // But not what plays already.
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true);
      host.open(host.itemOf(_film), isLoading: false);
      host.settle();
      host.course.pick(const OwnFilm(_film), plays: true);
      host.settle();
      expect(host.searches, isEmpty);
      expect(host.state.isUp, isTrue);
    });
  });

  test(
    'a film that the server takes no more is said, and what plays goes on',
    () {
      _run((time, server) {
        final (host, guest) = _bothWatch(time, server, _film);
        server.takesFilms = false;
        host.course.pick(host.has(_other), plays: true);
        host.settle(5);
        expect(host.refused, [PartyRefusal.film]);
        expect((host.state.title, guest.state.title), (_film, _film));
        expect(host.film!.pace.value.plays, isTrue);
        server.takesFilms = true;
        guest.course.leave();
        host.settle(5);
        expect(host.state.title, _film, reason: 'it is not picked later');
      });
    },
  );

  test('without a source nobody waits; by hand it comes in all the same', () {
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true);
      final guest = _Device(time, server, 'Ravi');
      host.course.pick(host.has(_film));
      host.settle();
      guest.finds(null);
      expect(guest.state.own, PartyOwn.missing);
      expect(guest.me.hasNone, isTrue);
      host.course.playTogether();
      host.settle();
      host.loads();
      host.settle(60);
      expect(guest.launches, isEmpty);
      expect(host.place, greaterThan(58));

      // From another extension, under a name that says the same.
      guest.open(
        MultimediaItem(title: 'Glass  Harbor', url: 'elsewhere', posterUrl: ''),
      );
      guest.loads();
      guest.settle(5);
      expect(guest.state.isUp, isTrue);
      expect(guest.place, closeTo(host.place, .6));
      expect(guest.me.hasNone, isFalse);
    });
  });

  test('what else is in the player stays, and the party’s film follows it', () {
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true);
      final guest = _Device(time, server, 'Ravi');
      guest.open(guest.itemOf(_other), isLoading: false);
      host.course.pick(host.has(_film));
      host.settle();
      guest.finds(guest.has(_film));
      host.course.playTogether();
      host.settle(5);
      expect(guest.launches, isEmpty);
      expect(guest.film!.done, isEmpty, reason: 'it is not the party’s');
      guest.close();
      expect(guest.launches.single.item.url, 'Ravi Glass Harbor');
    });
  });

  test('the next episode begins for everybody, whatever each calls it', () {
    _run((time, server) {
      final (host, guest) = _bothWatch(time, server, _pier(1));
      host.film!.next();
      expect(host.film!.done, isNot(contains('next')));
      final next = host.film!.now.value.item.episodes![1];
      expect(host.film!.holder!.may(EpisodeAct(next)), isFalse);
      host.settle();
      expect(host.film!.done.last, 'episode 1x2');
      expect(guest.film!.done.last, 'episode 1x2');
      expect(server.media, 2);
      expect(guest.state.title, _pier(2), reason: 'season 2 stays season 2');
      expect(guest.searches, [_pier(1)], reason: 'it is in the same show');
      expect([host.launches.length, guest.launches.length], [1, 1]);
      host.loads();
      guest.loads();
      guest.settle(10);
      expect(guest.place, closeTo(host.place, .3));
      expect(guest.place, greaterThan(8));
    });
  });

  test('an episode that the extension lacks is looked for elsewhere', () {
    _run((time, server) {
      final (host, guest) = _bothWatch(time, server, _pier(3));
      final film = guest.film!;
      host.course.pick(
        OwnFilm(_pier(4), launch: host.has(_pier(1)).launch),
        plays: true,
      );
      host.settle();
      expect(film.done.last, 'leave');
      expect(guest.state.own, PartyOwn.looking);
      guest.close();
      expect(guest.state.hasLeft, isFalse, reason: 'they closed nothing');
      guest.finds(guest.has(_pier(2)));
      expect(guest.launches, hasLength(2));
    });
  });

  test('another film closes the one in the player, and never adds one', () {
    _run((time, server) {
      final (host, guest) = _bothWatch(time, server, _film);
      final before = guest.film!;
      host.course.pick(host.has(_other), plays: true);
      host.settle();
      expect(before.done.last, 'leave');
      expect(before.holder, isNull);
      guest.finds(guest.has(_other));
      expect(guest.launches, hasLength(1), reason: 'the first is still there');
      guest.close();
      expect(guest.launches, hasLength(2));
      expect(guest.launches.last.item.url, 'Ravi Salt Road');
    });
  });

  test(
    'whoever closes the film stays, isn’t waited for, and can come back',
    () {
      _run((time, server) {
        final (host, guest) = _bothWatch(time, server, _film);
        guest.close();
        expect(guest.state.hasLeft, isTrue);
        expect(guest.me.isAway, isTrue);
        host.settle(60);
        expect(guest.launches, hasLength(1));
        expect(host.film!.pace.value.plays, isTrue);
        guest.course.comeBack();
        guest.settle();
        expect(guest.launches, hasLength(2));
        expect(guest.launches.last.start!.at.inSeconds, closeTo(63, 5));
        expect(guest.me.isAway, isFalse);
        expect(guest.state.hasLeft, isFalse);
      });
    },
  );

  for (final isHost in [true, false]) {
    test('${isHost ? 'a host' : 'a guest'} whom a link took away from it comes '
        'back to it, each time', () {
      _run((time, server) {
        final (host, guest) = _bothWatch(time, server, _film);
        final device = isHost ? host : guest;
        for (var opened = 1; opened < 3; opened++) {
          device.close(byLink: true);
          expect(device.state.hasLeft, isTrue);
          device.settle(5);
          expect(device.launches, hasLength(opened), reason: 'nobody asked');
          isHost ? device.course.playTogether() : device.course.comeBack();
          device
            ..settle()
            ..loads();
          expect(device.launches, hasLength(opened + 1));
          expect(device.state.isUp, isTrue);
          // Near enough to catch up unseen.
          expect(device.place, closeTo((isHost ? guest : host).place, 2.5));
        }
      });
    });
  }

  test('a player that doesn’t come up is tried once, and then by hand', () {
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true)..opens = false;
      host.course
        ..pick(host.has(_film))
        ..playTogether();
      host.settle();
      host.course.playTogether();
      host.settle(60);
      expect(host.launches, hasLength(1));
      expect(host.state.hasLeft, isTrue);
      host
        ..opens = true
        ..course.comeBack();
      expect(host.launches, hasLength(2));
      expect(host.state.isUp, isTrue);
    });
  });

  test('out of sight a phone is away, and comes back to where they are', () {
    _run((time, server) {
      final (host, guest) = _bothWatch(time, server, _film);
      guest.course.isShown = false;
      guest.settle();
      expect(host.state.room!.memberOf(guest.state.room!.you)!.isAway, isTrue);
      guest.film!.pause();
      guest.settle(120);
      expect(host.film!.pace.value.plays, isTrue);
      guest.course.isShown = true;
      guest.settle(3);
      expect(guest.me.isAway, isFalse);
      expect(guest.film!.pace.value.plays, isTrue);
      expect(guest.place, closeTo(host.place, .6));
    });
  });

  test('what a broken connection swallowed is said when it is back', () {
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true);
      server
        ..isReachable = false
        ..breakOff();
      host.settle();
      expect(host.state.now.link, PartyLink.lost);
      host.course.pick(host.has(_film));
      host.settle(5);
      expect(server.media, 0);
      server.isReachable = true;
      host.settle(20);
      expect(server.media, 1);
      expect(host.state.own, PartyOwn.found);
      expect(host.me.hasFound, isTrue);
    });
  });

  test('what a dead connection swallowed is said again on the next', () {
    for (final hasIt in [true, false]) {
      _run((time, server) {
        final host = _Device(time, server, 'Mira', isHost: true);
        final guest = _Device(time, server, 'Ravi');
        host.course.pick(host.has(_film));
        host.settle();
        final id = guest.state.room!.you;
        server.swallows(id);
        guest.finds(hasIt ? guest.has(_film) : null);
        PartyMember there() => host.state.room!.memberOf(id)!;
        expect((there().hasFound, there().hasNone), (false, false));
        server.breakOff(only: id);
        guest.settle(3);
        expect((there().hasFound, there().hasNone), (hasIt, !hasIt));
      });
    }
  });

  test('a film picked in a break is dropped where another leads by then', () {
    _run((time, server) {
      final (host, guest) = _bothWatch(time, server, _film);
      host.course.isShown = false;
      host.settle();
      expect(guest.state.room!.mayLead, isTrue);
      server
        ..isReachable = false
        ..breakOff(only: guest.state.room!.you);
      guest.settle();
      guest.course.pick(guest.has(_other));
      host.course.isShown = true;
      host.settle();
      server.isReachable = true;
      guest.settle(20);
      expect(guest.refused, [PartyRefusal.episode]);
      expect(server.media, 1);
      // Nor does it come out of the blue once this one may choose again.
      host.course.isShown = false;
      host.settle(10);
      expect(guest.state.room!.mayLead, isTrue);
      expect(server.media, 1);
    });
  });

  for (final (code, said) in const [
    ('closed', [PartyRefusal.film]),
    ('big', [PartyRefusal.film]),
    ('fast', [PartyRefusal.film]),
    ('rights', [PartyRefusal.episode]),
    // The party has gone on to something else at the same moment.
    ('late', <PartyRefusal>[]),
  ]) {
    test(
      'a film the room refuses is said once and not picked later: $code',
      () {
        _run((time, server) {
          final (host, guest) = _bothWatch(time, server, _film);
          server.refusesFilm = code;
          host.course.pick(host.has(_other), plays: true);
          host.settle(5);
          expect(host.refused, said);
          server.refusesFilm = null;
          guest.course.leave();
          host.settle(5);
          expect((server.media, host.state.title), (1, _film));
          // The next press counts again.
          host.course.pick(host.has(_other), plays: true);
          host.settle();
          expect((server.media, host.state.title), (2, _other));
        });
      },
    );
  }

  test('a later title ends the search for the one before', () {
    _run((time, server) {
      final host = _Device(time, server, 'Mira', isHost: true);
      final guest = _Device(time, server, 'Ravi');
      host.course.pick(host.has(_film));
      host.settle();
      final first = guest._find!;
      host.course.pick(host.has(_other));
      host.settle();
      expect(guest.ended, [_film]);
      first.complete(guest.has(_film));
      guest.settle();
      expect(guest.state.own, PartyOwn.looking);
      guest.finds(guest.has(_other));
      expect(guest.state.title, _other);
    });
  });

  test('who leaves keeps their film, and hears nothing more', () {
    _run((time, server) {
      final (host, guest) = _bothWatch(time, server, _film);
      final film = guest.film!;
      guest.course.leave();
      guest.settle();
      expect(guest.state.isOver, isTrue);
      expect(guest.state.now.end, PartyEnd.left);
      expect(guest.state.isUp, isFalse);
      expect(film.done.last, 'let go');
      host.film!.pause();
      host.settle(5);
      expect(film.done.last, 'let go');
      expect(host.state.room!.members, hasLength(1));
      guest.close();
      expect(guest.launches, hasLength(1));
    });
  });

  group('what plays is the party’s', () {
    FilmNow now(MultimediaItem item, [Episode? episode]) =>
        FilmNow(item: item, episode: episode);
    MultimediaItem item(String title, {int? tmdbId}) =>
        MultimediaItem(title: title, url: 'x', posterUrl: '', tmdbId: tmdbId);

    test('by its ids before its name', () {
      const film = OwnFilm(
        SharedTitle(
          name: 'Glass Harbor',
          originalName: 'Port de verre',
          isFilm: true,
          tmdbId: 7,
        ),
      );
      expect(film.isIn(now(item('Something', tmdbId: 7))), isTrue);
      expect(film.isIn(now(item('Glass Harbor', tmdbId: 8))), isFalse);
      expect(film.isIn(now(item('glass-harbor'))), isTrue);
      expect(film.isIn(now(item('Port de Verre'))), isTrue);
      expect(film.isIn(now(item('Glass Harbor 2'))), isFalse);
    });

    test('by the episode’s numbers, or by its name where it has none', () {
      Episode episode(int season, int number, [String name = '']) =>
          Episode(name: name, url: 'e', season: season, episode: number);
      final film = OwnFilm(_pier(3));
      final show = item('Pier Nine');
      expect(film.isIn(now(show)), isFalse);
      expect(film.isIn(now(show, episode(2, 3))), isTrue);
      expect(film.isIn(now(show, episode(0, 3))), isTrue);
      expect(film.isIn(now(show, episode(1, 3))), isFalse);
      expect(film.isIn(now(show, episode(2, 4))), isFalse);
      const special = OwnFilm(
        SharedTitle(name: 'Pier Nine', isFilm: false, episodeName: 'Low tide'),
      );
      expect(special.isIn(now(show, episode(0, 0, 'Low Tide'))), isTrue);
      expect(special.isIn(now(show, episode(0, 0, 'High tide'))), isFalse);
    });
  });
}
