// The app's one watch party (batch 1, part 5): how it begins, how somebody comes in,
// what is found and opened for it, and that nothing of it is left when it goes.
import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Provider, ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/seal.dart' show kPartyCodeLetters, readCode;
import 'package:sky_data/sky_data.dart' show PrefKeys, Profile;
import 'package:skystream/common/browse/shared_title.dart' show SharedTitle;
import 'package:skystream/common/playback/running_film.dart' show FilmStage;
import 'package:skystream/common/profiles/profiles.dart' show profilesProvider;
import 'package:skystream/common/sync/server_in_use.dart'
    show ownServerProvider, serverInUseProvider;
import 'package:skystream/features/party/application/party_course.dart';
import 'package:skystream/features/party/application/party_driver.dart'
    show PartyRefusal;
import 'package:skystream/features/party/application/party_me.dart';
import 'package:skystream/features/party/application/party_session.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

import 'support/party_stage.dart';

const _me = PartyPerson('Mira');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  void test_(
    String what,
    void Function(PartyStage stage, _App app, FakeAsync time) body,
  ) => test(
    what,
    () => fakeAsync((time) {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final stage = PartyStage();
      final app = _App(stage, time);
      body(stage, app, time);
      app.container.dispose();
      stage.end();
      time.elapse(const Duration(seconds: 5));
      expect(time.pendingTimers, isEmpty, reason: 'a timer is left');
    }),
  );

  test_('there is none until somebody asks for one', (stage, app, time) {
    expect(app.going, isNull);
    expect(stage.codes, isEmpty);
  });

  test_('one that begins has a new code, a room and its film', (
    stage,
    app,
    time,
  ) {
    app.session.begin(const OwnFilm(film), me: _me);
    expect(app.going!.isMine, isTrue);
    expect(app.going!.room, isNull);
    app.settles();
    final code = stage.codes.single;
    expect(readCode(code, kPartyCodeLetters), code);
    expect(app.going!.code, code);
    expect(
      app.going!.shownCode,
      '${code.substring(0, 4)} ${code.substring(4)}',
    );
    expect(app.going!.room!.isHost, isTrue);
    expect(app.going!.now.title, film);
    expect('${app.going}', isNot(contains(code)));
    expect(stage.server.isThere, isTrue);
  });

  test_("a code that is somebody else's gives way to another", (
    stage,
    app,
    time,
  ) {
    stage.taken = 2;
    app.session.begin(const OwnFilm(film), me: _me);
    app.settles();
    expect(stage.codes, hasLength(3));
    expect({...stage.codes}, hasLength(3));
    expect(app.going!.code, stage.codes.last);
    expect(app.going!.now.link, PartyLink.there);
  });

  test_('but not for ever', (stage, app, time) {
    stage.taken = 99;
    app.session.begin(const OwnFilm(film), me: _me);
    app.settles();
    expect(stage.codes, hasLength(4));
    expect(app.going!.now.end, PartyEnd.taken);
    app.session.leave();
    expect(app.going, isNull);
  });

  test_('a code nobody has ends at once, and another can be tried', (
    stage,
    app,
    time,
  ) {
    app.session.join('AAAA2222', me: _me);
    app.settles();
    expect(app.going!.now.end, PartyEnd.notThere);
    stage.friend('Ravi', isHost: true);
    app.session.join('AAAA3333', me: _me);
    app.settles();
    expect(app.going!.now.link, PartyLink.there);
    expect(app.going!.isMine, isFalse);
    expect(app.going!.room!.isHost, isFalse);
  });

  test_("a friend's server is this party's alone", (stage, app, time) {
    stage.friend('Ravi', isHost: true);
    app.settles();
    app.session.join('AAAA3333', me: _me, at: own);
    expect(app.going!.server, own);
    app.settles();
    expect(app.going!.now.link, PartyLink.there);
    expect(stage.servers, [own]);
    expect(app.going!.invitation!.code, 'AAAA3333');
    expect(app.going!.invitation!.server, own);
    expect(app.container.read(ownServerProvider), isNull);
    app.session.leave();
    app.session.join('AAAA3333', me: _me);
    app.settles();
    expect(stage.servers, [own, ours], reason: 'not the way to the other one');
    expect(app.going!.server, isNull);
    expect(app.going!.invitation, isNull);
  });

  test_('a party stays on its server when this device takes another', (
    stage,
    app,
    time,
  ) {
    app.session.begin(const OwnFilm(film), me: _me);
    app.settles();
    unawaited(app.container.read(serverInUseProvider.notifier).use(own));
    app.settles();
    expect(app.going!.room!.isHost, isTrue);
    expect(app.going!.server, isNull);
    app.session.leave();
    app.settles();
    // The one of these tests is both servers, and has a single room.
    stage.server.isThere = false;
    app.session.begin(const OwnFilm(film), me: _me);
    app.settles();
    expect(stage.servers, [ours, own]);
    expect(app.going!.server, own);
  });

  test_('without a server parties are offered while one runs', (
    stage,
    app,
    time,
  ) {
    unawaited(app.container.read(serverInUseProvider.notifier).use(null));
    expect(app.container.read(partyOfferedProvider), isTrue);
    final bare = ProviderContainer(
      overrides: stage.overridesOf(hasServer: false),
    );
    addTearDown(bare.dispose);
    expect(bare.read(partyOfferedProvider), isFalse);
    stage.friend('Ravi', isHost: true);
    time.flushMicrotasks();
    bare.read(partySessionProvider.notifier).join('AAAA3333', me: _me, at: own);
    time.flushMicrotasks();
    expect(bare.read(partyOfferedProvider), isTrue);
    bare.read(partySessionProvider.notifier).leave();
    expect(bare.read(partyOfferedProvider), isFalse);
  });

  /// What the app does about a party as it ends, and whether it is done with that.
  bool Function() ends(_App app) {
    final hook = Provider(
      (ref) =>
          () => leavePartyWithApp(ref),
    );
    var isOver = false;
    unawaited(app.container.read(hook)().whenComplete(() => isOver = true));
    return () => isOver;
  }

  test_('the others hear at once that the app has ended', (stage, app, time) {
    app.comesTo(film);
    expect(app.host.now.room!.members, hasLength(2));
    final isOver = ends(app);
    // The app has half a second for all it does at its end.
    time.elapse(const Duration(milliseconds: 400));
    expect(isOver(), isTrue);
    expect(app.going, isNull);
    expect(app.host.now.room!.members, hasLength(1));
  });

  test_('an app without a party ends without a wait', (stage, app, time) {
    final isOver = ends(app);
    time.flushMicrotasks();
    expect(isOver(), isTrue);
  });

  test_('without a key there is no party, and the app goes on', (
    stage,
    app,
    time,
  ) {
    stage.hasNoKey = true;
    app.session.join('AAAA2222', me: _me);
    app.settles();
    expect(app.going!.now.end, PartyEnd.closed);
    // One that failed is made again.
    stage.hasNoKey = false;
    app.session.join('AAAA2222', me: _me);
    app.settles();
    expect(stage.codes, ['AAAA2222', 'AAAA2222']);
    expect(app.going!.now.end, PartyEnd.notThere);
  });

  test_('the slow key of a code is made once, until the viewer leaves', (
    stage,
    app,
    time,
  ) {
    app.session.join('AAAA2222', me: _me);
    app.settles();
    expect(app.going!.state.isOver, isTrue, reason: 'nobody is there');
    app.session.join('AAAA2222', me: _me);
    app.settles();
    expect(stage.codes, ['AAAA2222']);
    app.session.join('BBBB3333', me: _me);
    app.settles();
    expect(stage.codes, ['AAAA2222', 'BBBB3333']);
    app.session.leave();
    app.session.join('BBBB3333', me: _me);
    app.settles();
    expect(stage.codes, ['AAAA2222', 'BBBB3333', 'BBBB3333']);
  });

  test_('a key that comes after the viewer left opens nothing', (
    stage,
    app,
    time,
  ) {
    final door = stage.holdsDoor = Completer<void>();
    app.session.begin(const OwnFilm(film), me: _me);
    app.settles();
    app.session.leave();
    door.complete();
    app.settles();
    expect(app.going, isNull);
    expect(stage.server.isThere, isFalse);
  });

  test_("a provider's title opens by itself as the party begins", (
    stage,
    app,
    time,
  ) {
    app.comesTo(film);
    expect(stage.finder.asked, [film]);
    expect(app.going!.state.own, PartyOwn.looking);
    stage.finder.finds();
    app.settles();
    expect(app.going!.state.own, PartyOwn.found);
    expect(app.host.now.room!.members.last.hasFound, isTrue);
    app.host.line.move(plays: true, at: Duration.zero);
    app.settles();
    expect(stage.launches.single.item.title, 'Glass Harbor');
    expect(app.going!.state.isUp, isTrue);
  });

  test_("an add-on's title is the viewer's to choose a source for", (
    stage,
    app,
    time,
  ) {
    app.comesTo(pier);
    stage.finder.finds(byHand: true);
    app.settles();
    expect(app.going!.state.own, PartyOwn.byHand);
    final found = app.going!.state.film! as FoundFilm;
    expect(found.found.seed.isAsked, isTrue);
    expect(found.found.seed.episode, (season: 2, episode: 3));
    app.host.line.move(plays: true, at: Duration.zero);
    app.settles();
    expect(stage.launches, isEmpty);
  });

  test_('a title for adults waits for the viewer’s own press', (
    stage,
    app,
    time,
  ) {
    app.comesTo(film);
    stage.finder.finds(opensByItself: false);
    app.settles();
    expect(app.going!.state.own, PartyOwn.byHand);
    app.host.line.move(plays: true, at: Duration.zero);
    app.settles();
    expect(stage.launches, isEmpty);
  });

  test_('a long message goes in parts, and none ends inside a letter', (
    stage,
    app,
    time,
  ) {
    app.comesTo(film);
    // Eight units each: 37 of them are 296.
    const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}';
    expect(app.session.write(family * 40), family * 3);
    app.settles();
    expect(app.host.now.chats.single.text, family * 37);
    expect(app.session.write('ನಿ' * 200), 'ನಿ' * 50);
    app.settles();
    expect(app.host.now.chats.last.text, 'ನಿ' * 150);
  });

  test_('a search ends with the party, and with another film', (
    stage,
    app,
    time,
  ) {
    app.comesTo(film);
    app.host.line.pick(pier, at: Duration.zero, plays: false);
    app.settles();
    expect(stage.finder.scopes.first!.isCancelled, isTrue);
    expect(stage.finder.asked, [film, pier]);
    expect(stage.finder.scopes.last!.isCancelled, isFalse);
    app.session.leave();
    app.settles();
    expect(stage.finder.scopes.last!.isCancelled, isTrue);
  });

  test_('whoever may choose shows it another film, and a guest does not', (
    stage,
    app,
    time,
  ) {
    app.session.begin(const OwnFilm(film), me: _me);
    app.settles();
    app.session.begin(const OwnFilm(pier), me: _me);
    app.settles();
    expect(stage.codes, hasLength(1));
    expect(app.going!.now.title, pier);
  });

  test_('a guest shows it nothing', (stage, app, time) {
    app.comesTo(film);
    app.session.begin(const OwnFilm(pier), me: _me);
    app.settles();
    expect(app.going!.now.title, film);
  });

  test_('what the viewer may not do is told each time', (stage, app, time) {
    app.comesTo(film);
    stage.finder.finds();
    app.host.line
      ..letEveryone(pause: false)
      ..ready()
      ..move(plays: true, at: Duration.zero);
    app.settles();
    stage.running!.pause();
    app.settles();
    final first = app.container.read(partyNoticesProvider)!;
    expect(first.why, PartyRefusal.pause);
    expect(stage.running!.pace.value.plays, isTrue);
    stage.running!.pause();
    app.settles();
    expect(app.container.read(partyNoticesProvider), isNot(first));
  });

  group('out of sight', () {
    void goesAway() => [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(binding.handleAppLifecycleStateChanged);
    void comesBack() => [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);

    /// The film of the party plays here and at the host's.
    void plays(PartyStage stage, _App app) {
      app.comesTo(film);
      stage.finder.finds();
      app.host.line
        ..ready()
        ..move(plays: true, at: Duration.zero);
      app.settles();
      expect(app.isAway, isFalse);
    }

    test_('a phone is away for as long as its film rests', (stage, app, time) {
      plays(stage, app);
      goesAway();
      // It is to play, and does so again once somebody looks.
      stage.running!.turns(stage: FilmStage.loading);
      for (var i = 0; i < 6; i++) {
        app.settles(1);
        expect(app.isAway, isTrue, reason: 'after ${i + 1} s');
      }
      comesBack();
      stage.running!.turns(stage: FilmStage.ready);
      app.settles();
      expect(app.isAway, isFalse);
    });

    test_('one is there whose film plays on, until that stops', (
      stage,
      app,
      time,
    ) {
      plays(stage, app);
      stage.running!.turns(playsUnseen: true);
      goesAway();
      app.settles(1);
      expect(app.isAway, isFalse);
      stage.running!.turns(plays: false);
      app.settles();
      expect(app.isAway, isTrue);
      comesBack();
      app.settles();
      expect(app.isAway, isTrue, reason: 'nobody has started it again');
      stage.running!.play();
      app.settles();
      expect(app.isAway, isFalse);
    });

    test_('its small window can come a moment later, and go', (
      stage,
      app,
      time,
    ) {
      plays(stage, app);
      goesAway();
      app.settles(3);
      expect(app.isAway, isTrue);
      stage.running!.turns(playsUnseen: true);
      app.settles();
      expect(app.isAway, isFalse);
      stage.running!.turns(playsUnseen: false);
      app.settles();
      expect(app.isAway, isTrue);
    });

    test_('what stands for the others is no reason to be away', (
      stage,
      app,
      time,
    ) {
      plays(stage, app);
      stage.running!.turns(playsUnseen: true);
      goesAway();
      app.host.line.wait();
      app.settles();
      expect(stage.running!.pace.value.plays, isFalse);
      expect(app.isAway, isFalse);
      app.host.line.ready();
      app.settles();
      expect(stage.running!.pace.value.plays, isTrue, reason: 'as theirs');
      app.host.line.move(plays: false, at: const Duration(minutes: 1));
      app.settles();
      expect(app.isAway, isFalse);
      app.host.line.move(plays: true, at: const Duration(minutes: 1));
      app.settles();
      expect(stage.running!.pace.value.plays, isTrue);
    });

    test_('one that stood as the app went does not begin unseen', (
      stage,
      app,
      time,
    ) {
      plays(stage, app);
      stage.running!.turns(playsUnseen: true);
      app.host.line.move(plays: false, at: const Duration(minutes: 1));
      app.settles();
      goesAway();
      app.settles();
      expect(app.isAway, isTrue);
      app.host.line.move(plays: true, at: const Duration(minutes: 1));
      app.settles(5);
      expect(stage.running!.pace.value.plays, isFalse);
      expect(app.isAway, isTrue);
      comesBack();
      app.settles();
      expect(stage.running!.pace.value.plays, isTrue);
      expect(app.isAway, isFalse);
    });

    test_('it follows the party to its next film', (stage, app, time) {
      plays(stage, app);
      stage.running!.turns(playsUnseen: true);
      goesAway();
      app.host.line.pick(pier, at: Duration.zero, plays: true);
      app.settles();
      expect(stage.running!.done, contains('leave'));
      stage.closesPlayer();
      stage.finder.finds();
      app.settles();
      expect(stage.launches, hasLength(2));
      expect(app.isAway, isTrue, reason: 'this one rests');
      stage.running!.turns(playsUnseen: true);
      app.settles();
      expect(app.isAway, isFalse);
    });
  });

  test_('unsent words are kept for this party alone', (stage, app, time) {
    app.comesTo(film);
    app.session.draft = 'Not sent';
    app.settles();
    expect(app.session.draft, 'Not sent');
    app.session.leave();
    expect(app.session.draft, isEmpty);
    app.session
      ..draft = 'Not sent'
      ..join('AAAA2222', me: _me);
    expect(app.session.draft, isEmpty);
    app.settles();
  });

  test_('on a computer a hidden window plays on', (stage, app, time) {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    app.comesTo(film);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    app.settles(4);
    expect(app.host.now.room!.members.last.isAway, isFalse);
  });

  group('the name', () {
    test('is kept, and who gave none is asked again', () async {
      final stage = PartyStage(name: null);
      final container = ProviderContainer.test(overrides: stage.overrides);
      container.listen(partyMeProvider, (_, _) {});
      expect(container.read(partyMeProvider), isNull);
      final me = container.read(partyMeProvider.notifier);
      expect(me.take('  ').name, isEmpty);
      expect(container.read(partyMeProvider), isNull);
      expect(me.take(' Noor ').name, 'Noor');
      expect(container.read(partyMeProvider)!.name, 'Noor');
      expect(stage.preferences.peek(PrefKeys.partyName), 'Noor');
      // One that was typed on another device, and the sync brings.
      await stage.preferences.set(PrefKeys.partyName, 'Noor A.');
      await pumpEventQueue();
      expect(container.read(partyMeProvider)!.name, 'Noor A.');
    });

    test("is the profile's until another is typed, and the face is always "
        "the profile's", () async {
      final stage = PartyStage(
        name: null,
        profile: const Profile(
          id: Profile.firstId,
          position: 0,
          name: 'Akira',
          picture: 'laugh',
        ),
      );
      final container = ProviderContainer.test(overrides: stage.overrides);
      container.listen(partyMeProvider, (_, _) {});
      await container.read(profilesProvider.future);
      PartyPerson? me() => container.read(partyMeProvider);
      expect(me(), const PartyPerson('Akira', face: 'laugh'));
      final take = container.read(partyMeProvider.notifier).take;
      // The form has the name in it already: it goes on following the profile.
      expect(take('Akira'), me());
      expect(stage.preferences.peek(PrefKeys.partyName), isEmpty);
      await stage.profiles.rename(Profile.firstId, 'Aki');
      await stage.profiles.setPicture(Profile.firstId, 'wink');
      await pumpEventQueue();
      expect(me(), const PartyPerson('Aki', face: 'wink'));
      expect(take(' Noor '), const PartyPerson('Noor', face: 'wink'));
      expect(me()!.name, 'Noor');
      expect(take(''), const PartyPerson('', face: 'wink'));
    });

    test(
      'is asked for where the profile has none, and its face goes along',
      () async {
        final stage = PartyStage(
          name: null,
          profile: const Profile(
            id: Profile.firstId,
            position: 0,
            picture: 'shades',
          ),
        );
        final container = ProviderContainer.test(overrides: stage.overrides);
        container.listen(partyMeProvider, (_, _) {});
        await container.read(profilesProvider.future);
        expect(container.read(partyMeProvider), isNull);
        final me = container.read(partyMeProvider.notifier).take('');
        expect(me, const PartyPerson('', face: 'shades'));
      },
    );
  });
}

final class _App {
  _App(this.stage, this.time)
    : container = ProviderContainer(overrides: stage.overrides) {
    container.listen(partySessionProvider, (_, _) {});
  }

  final PartyStage stage;
  final FakeAsync time;
  final ProviderContainer container;
  late final Friend host;

  PartySession get session => container.read(partySessionProvider.notifier);
  PartyGoing? get going => container.read(partySessionProvider);

  /// Whether the others see this device as away.
  bool get isAway => host.now.room!.members.last.isAway;

  void settles([int seconds = 2]) => time.elapse(Duration(seconds: seconds));

  /// Comes into the party of somebody who watches [title].
  void comesTo(SharedTitle title) {
    host = stage.friend('Ravi', isHost: true);
    settles();
    host.line.pick(title, at: Duration.zero, plays: false);
    settles();
    session.join('AAAA2222', me: _me);
    settles();
  }
}
