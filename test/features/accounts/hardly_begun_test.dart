/// What Trakt was told the start of, it is told the end of, also of a play that was
/// left within the first percent (plan 6E, task 6E-9). It shows a play as on until
/// its length is over, and refuses a stop under 1 %.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart'
    show kTrackerBreath;

import 'support/reports_rig.dart';

/// 20 seconds of two hours.
const double _early = 0.003;

void main() {
  /// Everything that was told has been answered, and what follows from it too.
  void rest(ReportsRig rig) => rig.wait(const Duration(seconds: 5));

  pacedTest('a film that is left after a moment is on no more, and leaves no '
      'place', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    expect(rig.services.on, 'tt9');

    rig
      ..wait(const Duration(seconds: 20))
      ..stopped(filmOf(), null, _early);
    expect(rig.services.on, isNull);
    rest(rig);
    expect(rig.services.told, ['trakt start 0 tt9', 'trakt stop 1 tt9']);
    expect(rig.services.paused, isEmpty);
    expect(rig.waiting, isEmpty);
    expect(rig.disk, isNull);

    // The start, the stop, and the place to forget: Trakt takes one a second.
    expect(rig.services.traktToldAt, hasLength(3));
    final [_, stop, forget] = rig.services.traktToldAt;
    expect(forget.difference(stop), greaterThanOrEqualTo(kTrackerBreath));
  });

  pacedTest('the next source that is tried is told a second later at the '
      'earliest', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig
      ..wait(const Duration(seconds: 20))
      ..stopped(filmOf(), null, _early)
      ..wait(kTrackerBreath);
    rig.tracker.scrobbleStart(filmOf(), null, 0).ignore();
    rest(rig);
    expect(rig.services.on, 'tt9');
    final [..., forget, start] = rig.services.traktToldAt;
    expect(start.difference(forget), greaterThanOrEqualTo(kTrackerBreath));
  });

  reportsTest('so is an episode, and the place of another one stays', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.stopped(showOf(), episodeAt(1, 3), 0.4);
    rig.started(showOf(), episodeAt(1, 4), 0);
    rig.stopped(showOf(), episodeAt(1, 4), _early);
    rest(rig);
    expect(rig.services.on, isNull);
    expect([for (final place in rig.services.paused) place['progress']], [40]);
  });

  reportsTest('one that is paused first is told as paused, and forgotten once '
      'it is left', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig.done(rig.tracker.scrobblePause(filmOf(), null, _early));
    expect(rig.services.on, isNull);
    rest(rig);
    expect(rig.services.paused, hasLength(1), reason: 'they may go on');

    rig.stopped(filmOf(), null, _early);
    rest(rig);
    expect(rig.services.told, [
      'trakt start 0 tt9',
      'trakt pause 1 tt9',
      'trakt stop 1 tt9',
    ]);
    expect(rig.services.paused, isEmpty);
  });

  // The start would have removed that place. Without one it is still good.
  reportsTest("a play whose start never got there costs nobody's place", (rig) {
    rig.signIn([Tracker.trakt]);
    rig.services.paused.add(pausedFilm(9, 50, rigStart));
    rig.services.down.add(Asked.trakt);
    rig.started(filmOf(tmdbId: 9), null, 0);
    rig.services.down.clear();
    rig.done(rig.tracker.scrobblePause(filmOf(tmdbId: 9), null, _early));
    rig.stopped(filmOf(tmdbId: 9), null, _early);
    rest(rig);
    expect(rig.services.told, isEmpty);
    expect(rig.waiting, isEmpty);

    // Nor when it is left while the start is still on its way.
    final held = rig.services.hold(Asked.trakt);
    rig.tracker.scrobbleStart(filmOf(tmdbId: 9), null, 0).ignore();
    rig
      ..settle()
      ..stopped(filmOf(tmdbId: 9), null, _early);
    rig.services.reply(Asked.trakt, status: 503);
    held.letGo();
    rest(rig);
    expect(rig.services.told, isEmpty);
    expect(rig.services.paused.single['progress'], 50);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('without a network the end waits, over a launch too', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig.services.cut.add(Asked.trakt);
    rig.stopped(filmOf(), null, _early);
    expect(rig.waiting, ['stopped tt9 snullenull: trakt']);
    expect(rig.services.on, 'tt9');

    rig
      ..launch()
      ..signIn([Tracker.trakt]);
    rig.services.cut.clear();
    rig.wait(const Duration(minutes: 5));
    expect(rig.services.on, isNull);
    expect(rig.services.paused, isEmpty);
    expect(rig.waiting, isEmpty);
  });

  reportsTest(
    'an end that comes after the film was started again ends nothing',
    (rig) {
      rig.signIn([Tracker.trakt]);
      rig.started(filmOf(), null, 0);
      rig.services.cut.add(Asked.trakt);
      rig.stopped(filmOf(), null, _early);
      rig.services.cut.clear();
      rig.wait(const Duration(seconds: 5));
      rig.started(filmOf(), null, 0);
      rig
        ..online()
        ..wait(const Duration(minutes: 5));
      expect(rig.services.on, 'tt9');
      expect(rig.services.told, everyElement(startsWith('trakt start')));
      expect(rig.waiting, isEmpty);
    },
  );

  reportsTest('a place that cannot be taken away is left, and the end is not '
      'told again', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    final held = rig.services.hold(Asked.trakt);
    rig.stopped(filmOf(), null, _early);
    rig.services.down.add(Asked.places);
    held.letGo();
    rig.wait(const Duration(minutes: 5));
    expect(rig.services.told, ['trakt start 0 tt9', 'trakt stop 1 tt9']);
    expect(rig.waiting, isEmpty);
  });

  pacedTest('a place that another device makes in the second after the end '
      'stays', (rig) {
    rig.signIn([Tracker.trakt]);
    rig
      ..started(filmOf(), null, 0)
      ..wait(const Duration(seconds: 20))
      ..stopped(filmOf(), null, _early);
    rig.services.paused.single['progress'] = 40;
    rest(rig);
    expect(rig.services.paused, hasLength(1));
    expect(rig.services.traktToldAt, hasLength(2));
  });

  // Each has a film at 50 % there. The start would have taken that place away, so
  // it says that Trakt never heard of the start.
  group('a good place stays', () {
    final film = filmOf(tmdbId: 9);

    void expectPlace(ReportsRig rig, int progress) {
      expect(
        [for (final place in rig.services.paused) place['progress']],
        [progress],
      );
      expect(rig.waiting, isEmpty);
    }

    reportsTest('when Trakt wanted quiet as the film started', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.paused.add(pausedFilm(9, 50, rigStart));
      rig.services.reply(
        Asked.trakt,
        status: 429,
        headers: {
          'retry-after': ['10'],
        },
      );
      rig
        ..started(filmOf(imdbId: 'tt8'), null, 0)
        ..started(film, null, 0)
        ..wait(const Duration(seconds: 20))
        ..stopped(film, null, _early);
      rest(rig);
      expect(rig.services.told, isEmpty);
      expectPlace(rig, 50);
    });

    reportsTest('when the app ended while the start was on its way', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.paused.add(pausedFilm(9, 50, rigStart));
      rig.services.hold(Asked.trakt);
      rig.tracker.scrobbleStart(film, null, 0).ignore();
      rig
        ..settle()
        ..stopped(film, null, _early)
        ..launch()
        ..signIn([Tracker.trakt])
        ..wait(const Duration(minutes: 5));
      expect(rig.services.told, isEmpty);
      expectPlace(rig, 50);
    });

    reportsTest('when it was made elsewhere while the end waited', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.started(film, null, 0);
      rig.services.cut.add(Asked.trakt);
      rig
        ..stopped(film, null, _early)
        ..wait(const Duration(minutes: 40));
      rig.services.paused.add(pausedFilm(9, 40, rigStart));
      rig.services.cut.clear();
      rig
        ..online()
        ..wait(const Duration(minutes: 5));
      expect(rig.services.told, ['trakt start 0 tt9']);
      expectPlace(rig, 40);
    });

    pacedTest('when the app was ended before it could forget its own', (rig) {
      rig.signIn([Tracker.trakt]);
      rig
        ..started(film, null, 0)
        ..wait(const Duration(seconds: 20))
        ..stopped(film, null, _early);
      rig.services.paused
        ..clear()
        ..add(pausedFilm(9, 40, rigStart));
      rig
        ..launch()
        ..signIn([Tracker.trakt])
        ..wait(const Duration(minutes: 5));
      expect(rig.services.told, ['trakt start 0 tt9', 'trakt stop 1 tt9']);
      expectPlace(rig, 40);
    });

    reportsTest('when it still waits, and a pause that follows is not sent', (
      rig,
    ) {
      rig.signIn([Tracker.trakt]);
      rig.services.cut.add(Asked.trakt);
      rig
        ..stopped(film, null, 0.5)
        ..wait(const Duration(seconds: 5));
      rig.services.cut.clear();
      final held = rig.services.hold(Asked.trakt);
      rig.services.reply(Asked.trakt, status: 503);
      rig.tracker.scrobbleStart(film, null, 0).ignore();
      rig.settle();
      rig.tracker.scrobblePause(film, null, _early).ignore();
      rig.settle();
      held.letGo();
      rig.wait(const Duration(minutes: 5));
      expect(rig.services.told, ['trakt stop 50 tt9']);
      expectPlace(rig, 50);
    });
  });

  reportsTest('a pause after a start that failed leaves the end that waits', (
    rig,
  ) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig.services.cut.add(Asked.trakt);
    rig
      ..stopped(filmOf(), null, 0.5)
      ..wait(const Duration(seconds: 5))
      ..started(filmOf(), null, 0)
      ..wait(const Duration(seconds: 5));
    rig.services.cut.clear();
    rig.done(rig.tracker.scrobblePause(filmOf(), null, _early));
    rig
      ..online()
      ..wait(const Duration(minutes: 5));
    expect(rig.services.told, ['trakt start 0 tt9', 'trakt stop 50 tt9']);
    expect(rig.services.paused.single['progress'], 50);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('while nobody can tell whether there is a place, the end waits', (
    rig,
  ) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig.services.down.add(Asked.places);
    rig.stopped(filmOf(), null, _early);
    rest(rig);
    expect(rig.waiting, ['stopped tt9 snullenull: trakt']);

    rig.services.down.clear();
    rig.wait(const Duration(minutes: 5));
    expect(rig.services.told, ['trakt start 0 tt9', 'trakt stop 1 tt9']);
    expect(rig.services.paused, isEmpty);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('a next start that fails leaves the end of the one before it', (
    rig,
  ) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig.services.down.add(Asked.trakt);
    rig
      ..stopped(filmOf(), null, _early)
      ..started(filmOf(imdbId: 'tt8'), null, 0);
    expect(rig.services.on, 'tt9');

    rig.services.down.clear();
    rig.wait(const Duration(minutes: 5));
    expect(rig.services.on, isNull);
    expect(rig.services.told, ['trakt start 0 tt9', 'trakt stop 1 tt9']);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('so does one of an episode that Trakt does not know', (rig) {
    rig.services.traktSeasons['tt9'] = [4];
    rig.signIn([Tracker.trakt]);
    final held = rig.services.hold(Asked.trakt);
    rig.tracker.scrobbleStart(showOf(), episodeAt(1, 4), 0).ignore();
    rig
      ..wait(const Duration(seconds: 3))
      ..stopped(showOf(), episodeAt(1, 4), _early);
    rig.tracker.scrobbleStart(showOf(), episodeAt(1, 5), 0).ignore();
    rig.wait(const Duration(seconds: 1));
    held.letGo();
    rig.wait(const Duration(minutes: 5));
    expect(rig.services.on, isNull);
    expect(rig.services.told, [
      'trakt start 0 tt9 s1e4',
      'trakt stop 1 tt9 s1e4',
    ]);
  });

  reportsTest('one that gets there ends the play before it, whose own end is '
      'not told any more', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig.services.cut.add(Asked.trakt);
    rig
      ..stopped(filmOf(), null, _early)
      ..wait(const Duration(seconds: 5));
    rig.services.cut.clear();
    rig
      ..started(filmOf(imdbId: 'tt8'), null, 0)
      ..online()
      ..wait(const Duration(minutes: 5));
    expect(rig.services.on, 'tt8');
    expect(rig.services.told, ['trakt start 0 tt9', 'trakt start 0 tt8']);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('nobody is told the end of what somebody else has started', (
    rig,
  ) {
    rig.signInAs(1, [Tracker.trakt]);
    rig.started(filmOf(), null, 0);
    rig
      ..signOut(Tracker.trakt)
      ..signInAs(2, [Tracker.trakt])
      ..stopped(filmOf(), null, _early);
    rest(rig);
    expect(rig.services.told, ['trakt start 0 tt9']);
    expect(rig.waiting, isEmpty);
  });
}
