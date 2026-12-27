// The phone and the device it steers, both whole and over real sockets on this
// machine: they pair, the phone hears what plays and steers it, sends a title,
// and finds the device again after either was gone. Only the home network's
// announcing, the player and the screens are made up.
import 'dart:async';
import 'dart:io' show InternetAddress, ServerSocket;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show SecureKeys;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/remote/play_on.dart';
import 'package:skystream/features/remote/application/remote_pairings_store.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/data/remote_dial.dart';
import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/data/remote_wire.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';

import '../../support/fake_running_film.dart';
import '../../support/memory_secure_store.dart';
import 'support/remote_home.dart';

final _episodes = [
  for (final (index, name) in ['The Pier', 'Low Tide'].indexed)
    Episode(name: name, url: 'e$index', season: 2, episode: 4 + index),
];

FakeRunningFilm _film() => FakeRunningFilm(
  FilmNow(
    item: MultimediaItem(
      title: 'Glass Harbor',
      url: '',
      posterUrl: '',
      episodes: _episodes,
    ),
    episode: _episodes.first,
    length: const Duration(minutes: 40),
    hasNext: true,
  ),
  tracks: const FilmTracks(
    subtitles: [
      FilmTrack(id: 'https://subs.test/private', name: 'English', isOn: true),
      FilmTrack(id: 'b', name: 'Hindi'),
    ],
    audio: [FilmTrack(id: 'c', name: 'Kannada', isOn: true)],
  ),
);

/// The way to a device, with how often it was tried.
final class _CountedDial implements RemoteDial {
  int count = 0;

  @override
  Future<RemoteWire?> wire(
    String address,
    int port, {
    Duration within = const Duration(seconds: 3),
  }) {
    count++;
    return const HomeDial(takesOwn: true).wire(address, port, within: within);
  }
}

/// Until [isSo], a moment at a time; [what] says what never came.
Future<void> _until(bool Function() isSo, {String what = 'it'}) async {
  final end = DateTime.now().add(const Duration(seconds: 20));
  while (!isSo()) {
    if (DateTime.now().isAfter(end)) fail('$what never came');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<NearbyHost> _found(HomeNetwork home) async =>
    (await home.nearby.find().firstWhere((hosts) => hosts.isNotEmpty)).single;

/// [phone] and [tv], paired, with the remote open on the phone.
Future<void> _join(HomeNetwork home, TestTv tv, TestPhone phone) async {
  await tv.open();
  final letGo = phone.session.hold();
  addTearDown(letGo);
  final refusal = await phone.session.pair(
    await _found(home),
    tv.state.digits!,
  );
  expect(refusal, isNull);
  await phone.until((now) => now.isOn);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a phone that has paired has its line, and both know each other by '
      'name', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    expect(phone.state.device!.name, 'Living room TV');
    await phone.until((now) => now.device!.isTv);
    await _until(
      () =>
          tv.container.read(pairingsStoreProvider).value!.phones.single.name ==
          'My phone',
    );
    expect(tv.state.connected, hasLength(1));
    expect(tv.state.hasHadAPhone, isTrue);
    // The secret is in the store of each, and in nothing that is written out.
    final kept = phone.store.entries[SecureKeys.remotePairings]!;
    expect(kept.contains('Living room TV'), isTrue, reason: 'the store');
    expect('${phone.state}', isNot(contains('Living room')));
  });

  test('wrong digits pair nobody, and say so', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await tv.open();
    final wrong = tv.state.digits == '111111' ? '222222' : '111111';
    expect(
      await phone.session.pair(await _found(home), wrong),
      RemoteRefusal.digits,
    );
    expect(phone.state.device, isNull);
    tv.control.showDigits(isOpen: false);
    expect(
      await phone.session.pair(await _found(home), wrong),
      RemoteRefusal.closed,
    );
  });

  test('it hears what plays, and its presses reach the film', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    expect(phone.state.film, isNull);

    final film = _film();
    tv.films.came(film);
    var now = await phone.until(
      (now) => now.film != null && now.tracks.subtitles.isNotEmpty,
    );
    expect(now.film!.name, 'Glass Harbor');
    expect(now.film!.line, 'S2 E4 · The Pier');
    expect(now.film!.length, const Duration(minutes: 40));
    expect(now.film!.hasNext, isTrue);
    expect(
      [for (final track in now.tracks.subtitles) (track.name, track.isOn)],
      [('English', true), ('Hindi', false)],
    );
    expect(
      now.tracks.subtitles.any((track) => track.id.contains('subs.test')),
      isFalse,
      reason: 'a track is an address at times, which stays on the TV',
    );

    final [_, hindi] = now.tracks.subtitles;
    phone.session
      ..send(const FilmActOrder(FilmOrder.pause))
      ..send(const JumpByOrder(Duration(seconds: 10)))
      ..send(const JumpToOrder(Duration(minutes: 5)))
      ..send(SubtitleOrder(hindi.id))
      ..send(const SubtitleOrder(null))
      ..send(const FilmActOrder(FilmOrder.next));
    await _until(() => film.done.contains('next'));
    expect(film.done.first, 'pause');
    expect(film.done, containsAllInOrder(['jump 300000', 'subtitle b']));
    expect(film.done, contains('subtitle off'));

    film.turns(place: const Duration(minutes: 7), plays: false);
    now = await phone.until(
      (now) => now.pace.place == const Duration(minutes: 7) && !now.pace.plays,
    );
    expect(now.placeNow, const Duration(minutes: 7));

    tv.films.went(film);
    await phone.until((now) => now.film == null);
  });

  test('Back leaves the player, and Home and Search are tabs', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    final keys = <(Type, LogicalKeyboardKey)>[];
    bool heard(KeyEvent event) {
      keys.add((event.runtimeType, event.logicalKey));
      return true;
    }

    HardwareKeyboard.instance.addHandler(heard);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(heard));

    phone.session
      ..send(const KeyOrder(RemoteKey.down, isDown: true))
      ..send(const KeyOrder(RemoteKey.down, isDown: false))
      ..send(const KeyOrder(RemoteKey.ok, isDown: true))
      ..send(const KeyOrder(RemoteKey.ok, isDown: false))
      ..send(const ButtonOrder(RemoteButton.back))
      ..send(const ButtonOrder(RemoteButton.home))
      ..send(const ButtonOrder(RemoteButton.search));
    await _until(() => tv.navigator.tabs.length == 2);
    expect(tv.navigator.tabs, [AppDestination.home, AppDestination.search]);
    expect(
      [
        for (final (type, key) in keys)
          if (type == KeyDownEvent) key,
      ],
      [
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.escape,
      ],
    );
    expect(HardwareKeyboard.instance.logicalKeysPressed, isEmpty);

    tv.films.came(_film());
    phone.session.send(const ButtonOrder(RemoteButton.back));
    await _until(() => tv.app.done.isNotEmpty);
    expect(tv.app.done, ['leave player']);
  });

  test("a key that is held comes up when the phone's line ends", () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    phone.session.send(const KeyOrder(RemoteKey.right, isDown: true));
    await _until(
      () => HardwareKeyboard.instance.logicalKeysPressed.contains(
        LogicalKeyboardKey.arrowRight,
      ),
      what: 'the key down',
    );
    await phone.session.forget(phone.state.device!);
    await _until(
      () => HardwareKeyboard.instance.logicalKeysPressed.isEmpty,
      what: 'the key up',
    );
    await _until(() => tv.state.connected.isEmpty, what: 'the end of the line');
  });

  test('an order that fails ends nothing', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    final film = _film();
    tv.films.came(film);
    await phone.until((now) => now.film != null);
    tv.app.takes = false;
    phone.session
      ..send(const ButtonOrder(RemoteButton.back))
      ..send(const VolumeOrder(20));
    await _until(() => tv.sound.level == 20);
    expect(phone.state.isOn, isTrue);
  });

  test('two titles at once are each answered', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    final play = phone.container.read(remotePlayOnProvider)!.play;
    expect(
      await Future.wait([
        play(const SharedTitle(name: 'Glass Harbor', isFilm: true, tmdbId: 7)),
        // Longer than what a device takes from a stranger.
        play(SharedTitle(name: 'ವಿಸ್ತರಣೆ ' * 100, isFilm: true, tmdbId: 8)),
      ]),
      [PlayOnResult.sent, PlayOnResult.sent],
    );
  });

  test('two changes at once are both kept', () async {
    final phone = TestPhone(HomeNetwork());
    final store = phone.container.read(pairingsStoreProvider.notifier);
    PairedDevice device(String id) => PairedDevice(
      id: id,
      name: id,
      address: '192.168.1.20',
      port: 1,
      key: Uint8List(32),
    );
    await Future.wait([
      store.change((now) => now.withDevice(device('a'))),
      store.change((now) => now.withDevice(device('b'))),
    ]);
    final kept = await phone.container.read(pairingsStoreProvider.future);
    expect({for (final one in kept.devices) one.id}, {'a', 'b'});
  });

  test('a store that did not say what it holds is not written over', () async {
    final home = HomeNetwork();
    final store = MemorySecureStore({SecureKeys.remotePairings: 'kept'})
      ..failReads = true;
    final tv = TestTv(home, store: store);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    expect(
      tv.container.read(pairingsStoreProvider).value!.phones,
      hasLength(1),
    );
    expect(store.writes, 0);
  });

  test("the TV's volume is the phone's too", () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    await phone.until((now) => now.volume.level == 30);
    phone.session.send(const VolumeOrder(45));
    expect(phone.state.volume.level, 45, reason: 'at once');
    await _until(() => tv.sound.level == 45);
    tv.sound.turn(12);
    await phone.until((now) => now.volume.level == 12);
  });

  test('a title that is sent arrives, whether the remote is open or '
      'not', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    const title = SharedTitle(name: 'Glass Harbor', isFilm: true, tmdbId: 77);
    expect(
      phone.container.read(remotePlayOnProvider),
      isNull,
      reason: 'no device yet',
    );
    await tv.open();
    await phone.session.pair(await _found(home), tv.state.digits!);

    final there = phone.container.read(remotePlayOnProvider)!;
    expect(there.deviceName, 'Living room TV');
    expect(await there.play(title), PlayOnResult.sent);
    expect(tv.app.titles, [title]);
    expect(tv.app.lefts, [null]);
    expect(phone.state.isOn, isFalse, reason: 'nobody holds the line');

    // Left on the phone two hours ago, and so it is by the TV's own clock.
    final then = clock.now().millisecondsSinceEpoch - 7200 * 1000;
    const place = Duration(minutes: 31, milliseconds: 250);
    expect(
      await there.play(title, left: (place: place, atMs: then)),
      PlayOnResult.sent,
    );
    expect(tv.app.lefts.last!.place, place);
    expect(tv.app.lefts.last!.atMs, closeTo(then, 5000));
    tv.app.titles.removeLast();

    await tv.control.switchTo(isOn: false);
    expect(await there.play(title), PlayOnResult.notReached);
    await tv.control.switchTo(isOn: true);
    final id = tv.container.read(pairingsStoreProvider).value!.phones.single.id;
    await tv.control.forget(id);
    expect(await there.play(title), PlayOnResult.refused);
    expect(tv.app.titles, [title]);
  });

  test('a TV without a network opens and closes all the same', () async {
    final home = HomeNetwork();
    final network = Completer<void>();
    home.answers = network.future;
    final tv = TestTv(home);
    await tv.open();
    await tv.control.switchTo(isOn: false).timeout(const Duration(seconds: 5));
    expect(tv.state.isOpen, isFalse);
    network.complete();
  });

  test('a line that is lost comes back, on another port too', () async {
    final home = HomeNetwork();
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = free.port;
    await free.close();
    final tv = TestTv(home, port: port);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    expect(tv.state.port, port);

    await tv.control.switchTo(isOn: false);
    await phone.until((now) => !now.isOn);
    // Somebody else has the port by now.
    final other = TestTv(home, port: port);
    await other.open();
    expect(other.state.port, port);
    await tv.control.switchTo(isOn: true);
    final now = await phone.until((now) => now.isOn);
    expect(now.device!.port, tv.state.port);
    expect(now.device!.port, isNot(port));
    expect(other.state.hasHadAPhone, isFalse);
  });

  test('one that is tried again by itself goes on saying why, and a press '
      'says that it is tried', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    // Nobody is found, and so each try is over at once.
    home.fault = NearbyFault.unavailable;
    await tv.control.switchTo(isOn: false);
    await phone.until((now) => now.link == RemoteLink.lost);

    final links = <RemoteLink>[];
    phone.container.listen(
      remoteSessionProvider,
      (_, now) => links.add(now.link),
    );
    await _until(() => links.length > 1);
    expect(links, everyElement(RemoteLink.lost));
    links.clear();
    phone.session.again();
    expect(links, [RemoteLink.connecting]);
  });

  group('what plays on the device, while the remote is closed:', () {
    const soon = Duration(milliseconds: 400);
    const late = Duration(seconds: 30);

    /// The app of [phone] goes to the background, or comes back.
    void goes({required bool isBack}) {
      const away = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      final states = isBack
          ? [...away.reversed.skip(1), AppLifecycleState.resumed]
          : away;
      for (final state in states) {
        TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
          state,
        );
      }
    }

    /// A TV, and a phone that knows it, with its remote closed again.
    Future<(TestTv, TestPhone)> apart(
      HomeNetwork home, {
      required Duration asks,
      required Duration withoutFilm,
      RemoteDial dial = const HomeDial(takesOwn: true),
    }) async {
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      final tv = TestTv(home);
      final phone = TestPhone(
        home,
        watches: (asks: asks, withoutFilm: withoutFilm),
        dial: dial,
      );
      await tv.open();
      final letGo = phone.session.hold();
      expect(
        await phone.session.pair(await _found(home), tv.state.digits!),
        isNull,
      );
      await phone.until((now) => now.isOn);
      letGo();
      expect(phone.state.link, RemoteLink.off);
      await _until(() => tv.state.connected.isEmpty, what: 'the end');
      return (tv, phone);
    }

    test('the line stands for as long as something plays, and goes a while '
        'after', () async {
      final (tv, phone) = await apart(
        HomeNetwork(),
        asks: late,
        withoutFilm: soon,
      );
      final film = _film();
      tv.films.came(film);
      phone.session.watchFilm();
      await phone.until((now) => now.film?.name == 'Glass Harbor');
      await Future<void>.delayed(soon * 2);
      expect(phone.state.isOn, isTrue, reason: 'it plays');

      // The next one comes before that while is over.
      tv.films.went(film);
      await phone.until((now) => now.film == null);
      final next = _film();
      tv.films.came(next);
      await phone.until((now) => now.film != null);
      await Future<void>.delayed(soon * 2);
      expect(phone.state.isOn, isTrue, reason: 'the next one plays');

      tv.films.went(next);
      await phone.until((now) => now.link == RemoteLink.off);
      await _until(() => tv.state.connected.isEmpty, what: 'the end');
    });

    test('a device where nothing plays is asked once', () async {
      final (tv, phone) = await apart(
        HomeNetwork(),
        asks: soon,
        withoutFilm: late,
      );
      phone.session.watchFilm();
      await phone.until((now) => now.isOn);
      await phone.until((now) => now.link == RemoteLink.off);
      await _until(() => tv.state.connected.isEmpty, what: 'the end');
    });

    test('and so is one that is off', () async {
      final home = HomeNetwork();
      final dial = _CountedDial();
      final (tv, phone) = await apart(
        home,
        asks: late,
        withoutFilm: late,
        dial: dial,
      );
      home.fault = NearbyFault.unavailable;
      await tv.control.switchTo(isOn: false);
      dial.count = 0;
      phone.session.watchFilm();
      await _until(() => dial.count > 0, what: 'a try');
      // A line that is held is tried again after one second.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(dial.count, 1);
      expect(phone.state.link, RemoteLink.off);
    });

    test('a title that was sent is waited for', () async {
      final (tv, phone) = await apart(
        HomeNetwork(),
        asks: soon,
        withoutFilm: late,
      );
      phone.session.watchFilm();
      await phone.until((now) => now.isOn);
      await phone.until((now) => now.link == RemoteLink.off);

      expect(
        await phone.session.play(
          const SharedTitle(name: 'Glass Harbor', isFilm: true),
        ),
        PlayOnResult.sent,
      );
      // The TV looks for it first.
      await Future<void>.delayed(soon * 2);
      expect(phone.state.isOn, isTrue);
      tv.films.came(_film());
      await phone.until((now) => now.film?.name == 'Glass Harbor');
    });

    test('nothing stands in the background, and it is asked again in '
        'front', () async {
      final (tv, phone) = await apart(
        HomeNetwork(),
        asks: late,
        withoutFilm: late,
      );
      tv.films.came(_film());
      phone.session.watchFilm();
      await phone.until((now) => now.film != null);

      goes(isBack: false);
      expect(phone.state.film, isNull);
      expect(phone.state.link, RemoteLink.off);
      await _until(() => tv.state.connected.isEmpty, what: 'the end');

      goes(isBack: true);
      await phone.until((now) => now.film?.name == 'Glass Harbor');
    });

    test('a phone that nobody told to watch has no line of its own', () async {
      final (tv, phone) = await apart(
        HomeNetwork(),
        asks: late,
        withoutFilm: late,
      );
      tv.films.came(_film());
      goes(isBack: false);
      goes(isBack: true);
      await Future<void>.delayed(soon);
      expect(phone.state.link, RemoteLink.off);
      expect(tv.state.connected, isEmpty);
    });
  });

  test('a text that no field waits for opens Search, once', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    phone.session
      ..send(const TextOrder('gl'))
      ..send(const TextOrder('glass'));
    await _until(() => tv.app.done.isNotEmpty);
    phone.session.send(const TextOrder('glass', isDone: true));
    await phone.session.play(
      const SharedTitle(name: 'Glass Harbor', isFilm: true),
    );
    expect(tv.app.done, ['search field']);
  });

  test('what was typed for a hidden field goes nowhere else', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    phone.session.send(const TextOrder('a password', isDone: true, only: 4));
    await phone.session.play(
      const SharedTitle(name: 'Glass Harbor', isFilm: true),
    );
    expect(tv.app.titles, hasLength(1));
    expect(tv.app.done, isEmpty);
  });

  test('a phone that the TV has forgotten is told so, and tries no '
      'more', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    final id = tv.container.read(pairingsStoreProvider).value!.phones.single.id;
    await tv.control.forget(id);
    final now = await phone.until((now) => now.link == RemoteLink.lost);
    expect(now.why, RemoteRefusal.unknown);
    expect(tv.state.connected, isEmpty);
    expect(
      tv.store.entries[SecureKeys.remotePairings]!.contains(id),
      isFalse,
      reason: 'the store',
    );
  });

  test('both still know each other when the apps start anew', () async {
    final home = HomeNetwork();
    final tv = TestTv(home);
    final phone = TestPhone(home);
    await _join(home, tv, phone);
    await phone.until((now) => now.device!.isTv);
    tv.container.dispose();
    phone.container.dispose();

    final tvAgain = TestTv(home, store: tv.store);
    final phoneAgain = TestPhone(home, store: phone.store);
    await tvAgain.open(showsDigits: false);
    addTearDown(phoneAgain.session.hold());
    final now = await phoneAgain.until((now) => now.isOn);
    expect(now.device!.name, 'Living room TV');
    expect(tvAgain.state.digits, isNull);
  });
}
