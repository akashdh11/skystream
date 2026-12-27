/// A watch party on a device, over the party's own server: the real app, its real
/// player, and a friend, who is a [PartyLine] of the app's own in this process with
/// a connection of their own. What the friend sees is what the server told them.
///
/// 1. **The app's party.** SkyStream's template is installed, and its title opened.
///    The title page's "…" starts a party there, the friend comes in by its code and
///    is told the title, and "Start together" opens the player at once. Both are at
///    the same place then. The friend pauses and goes on, and the app's player does;
///    the viewer jumps, and the friend is told. A message of the friend's stands over
///    the film, the answer goes out from the panel, and the next episode comes to
///    both. Back leaves the player, not the party, and "Leave the party" ends it for
///    this device: the friend is the host from then on.
/// 2. **Begun in the player.** Play on the title page, a jump, and "Watch together"
///    on the player's bars begins a party where the film is; it plays on. The friend
///    comes in by its code, and stops loading then: the film stands here too, says
///    for whom it waits, and goes on by itself after 30 s.
///    On Windows and Linux the panel stands in the film's own window, and is used by
///    mpv's keys and mouse. It stands beside the film, so the app's window is made
///    wide enough before. There the open profile's name is in the line "Your name",
///    another one is typed for once, and the party begins under that: the profile
///    keeps its own.
/// 3. **The friend's party.** They picked the same title. "Join with a code" in
///    Settings comes in, the app finds the title in its own extension, and as the
///    friend starts, the player opens by itself where the film is.
/// 4. **The phone out of sight,** with `PARTY_HOME` only, see below.
/// 5. **Nobody here has it.** The friend goes on to a film that no extension has: the
///    player closes, the friend is told and plays on alone, and the party says how to
///    look by hand. Back at the first title, the player opens again.
/// 6. **The host goes.** The friend leaves, and this device leads: the film plays on,
///    and a jump of its own counts.
///
/// It prints one line, pass or fail, with null for what wasn't reached: how long it
/// took from the press to the player up (`start`, `join`), how far the app's film was
/// from the room's place (`apart`), how long the film stood for a friend who loads
/// (`wait`), and how long until the friend was told that nobody has the film here
/// (`missing`), that the phone is out of sight (`home`: `away`), and until it was with
/// them again (`back`). All in ms:
///
/// ```
/// PARTY {"start":{"ms":…,"apart":…},"pause":{"ms":…},"jump":{"ms":…},"next":{"ms":…},"player":{"apart":…},"wait":{"ms":…},"join":{"ms":…,"apart":…},"home":{"away":…,"back":…},"missing":{"ms":…},"host":{"ms":…}}
/// ```
///
/// A run makes three rooms, and the server lets one address make six a day: a server
/// on the Mac forgets that as it starts anew.
///
/// **Running it,** on a fresh install of the preview app as for the core loop, with
/// the party's server on the Mac. An Android emulator has the Mac at `10.0.2.2`:
///
/// ```
/// flutter test integration_test/party/party_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true \
///   --dart-define=SKYSTREAM_SERVER=http://127.0.0.1:8799
/// ```
///
/// Without `SKYSTREAM_SERVER` it is skipped, saying so.
///
/// **The Home key.** Nothing in the app can press it, so whoever runs the test does.
/// With `--dart-define=PARTY_HOME=true` the test prints `PARTY_HOME away` and waits a
/// minute for the app to go, then `PARTY_HOME back`, 20 s after it went, and waits for
/// it to come. Beside the run, with its output in `party.log`:
///
/// ```
/// until grep -q 'PARTY_HOME away' party.log; do sleep 1; done
/// adb shell input keyevent KEYCODE_HOME
/// until grep -q 'PARTY_HOME back' party.log; do sleep 1; done
/// adb shell am start -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity
/// ```
///
/// On an iPhone's simulator another app comes in front instead: `xcrun simctl launch
/// UDID com.apple.Preferences`, then `dev.akash.skystream.preview`. A computer has no
/// such step: a hidden window plays on.
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FormFactor, NfMenuRow;
import 'package:sky_core/sky_core.dart' show AppDestination, SettingsPage;
import 'package:sky_data/sky_data.dart' show PrefKeys, Profile;
import 'package:sky_data/seal.dart' show kPartyCodeLetters, newCode, showCode;
import 'package:sky_net/sky_net.dart' show kSyncServer;
import 'package:sky_test/sky_test.dart' show TestHttpServer, findStop, press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/browse/shared_title.dart' show SharedTitle;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/common/playback/running_film.dart'
    show RunningFilm, runningFilmProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show ProfileOpened, profileStoreProvider, profilesProvider;
import 'package:skystream/features/party/application/party_me.dart'
    show partyMeProvider;
import 'package:skystream/features/party/application/party_session.dart'
    show PartyGoing, partySessionProvider;
import 'package:skystream/features/party/data/own_party_server.dart'
    show partyServerProvider;
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart'
    show OsdLayer;
import 'package:skystream/features/player/presentation/osd/party/party_stop.dart'
    show PartyStop;
import 'package:skystream/features/player/presentation/player_keys.dart'
    show PlayerKeys;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart'
    show PlayerStop;
import 'package:skystream/features/settings/settings.dart'
    show playerSettingsProvider;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import '../perf/support/perf_report.dart' show pollUntil;
import '../perf/support/template_steps.dart' show TemplateSteps;
import '../support/device_steps.dart' show keepAwake, pumpUntil, typeWithAction;
import '../support/film_binding.dart' show bindForFilms, filmHasItsWindow;
import '../support/film_window.dart' show FilmWindow;
import '../support/plain_app.dart'
    show expectFreshExtensionState, expectTestApp;
import '../support/player_controls.dart'
    show playerButton, playerHas, playerHasBegun;
import '../support/silent_wav.dart' show silentWav;

const _wavLength = Duration(minutes: 6);

/// The run's first film may wait on its engine (Ruling 2I-52).
const _firstOpen = Duration(minutes: 2);

/// Whether somebody presses Home as the test asks for it.
const _hasHome = bool.fromEnvironment('PARTY_HOME');

/// How long the phone stays out of sight.
const _outOfSight = Duration(seconds: 20);

/// How far two devices may be apart. They leave each other alone under 0.2 s and
/// jump from 2.5 s on; between, the one behind runs a little faster.
const _together = Duration(milliseconds: 1000);

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  bindForFilms();
  if (filmHasItsWindow) FilmWindow.keep();

  testWidgets(
    'a party begun here and one joined by its code: the same film at the same '
    'moment, pause, jump, words, the next episode, a wait, and who takes over',
    (tester) async {
      final line = <String, Object?>{
        'start': null,
        'pause': null,
        'jump': null,
        'next': null,
        'player': null,
        'wait': null,
        'join': null,
        'home': null,
        'missing': null,
        'host': null,
      };
      // bootstrap()'s error capture replaces both, and the binding checks them as
      // the test body ends, before any tear-down: they are put back first.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      keepAwake();
      TemplateSteps? template;
      try {
        await expectTestApp();
        final media = await _Media.start();
        addTearDown(media.close);
        final container = await _startApp(tester);
        await expectFreshExtensionState(container);
        if (filmHasItsWindow) await FilmWindow.haveRoomBeside(tester);
        final steps = template = await TemplateSteps.serve(
          container,
          media: media.film,
        );
        await steps.install();
        final party = _Party(tester, container, line);
        final title = await party.begunHere(steps);
        await party.begunInPlayer();
        await steps.leaveTitle(tester);
        await party.joined(title);
      } finally {
        await template?.remove();
        print('PARTY ${jsonEncode(line)}');
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    skip: _isWithoutServer,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

bool get _isWithoutServer {
  if (kSyncServer.isNotEmpty) return false;
  print('PARTY_SKIP: pass --dart-define=SKYSTREAM_SERVER=<the party server>');
  return true;
}

/// The silent film that every episode plays.
final class _Media {
  _Media._(this._server);

  static Future<_Media> start() async {
    final server = await TestHttpServer.start();
    final wav = silentWav(_wavLength);
    server.route('/media/silence.wav', (request) async {
      final response = request.response
        ..headers.contentType = ContentType('audio', 'wav')
        ..headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      // A film can only be jumped in where its server gives parts of it.
      final asked = RegExp(r'^bytes=(\d+)-(\d*)$')
          .firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
      final from = int.parse(asked?[1] ?? '0').clamp(0, wav.length - 1);
      final last = int.tryParse(asked?[2] ?? '') ?? wav.length - 1;
      final end = last.clamp(from, wav.length - 1) + 1;
      if (asked != null) {
        response
          ..statusCode = HttpStatus.partialContent
          ..headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $from-${end - 1}/${wav.length}',
          );
      }
      response
        ..contentLength = end - from
        ..add(Uint8List.sublistView(wav, from, end));
      // A player that hangs up early is no fault of the server's.
      response.close().ignore();
    });
    return _Media._(server);
  }

  final TestHttpServer _server;

  Uri get film => _server.base.resolve('media/silence.wav');
  Future<void> close() => _server.close();
}

Future<ProviderContainer> _startApp(WidgetTester tester) async {
  // The root is bootstrap()'s own ProviderScope.
  // ignore: riverpod_lint/missing_provider_scope
  unawaited(bootstrap(const BootstrapDeps(run: runApp)));
  await pumpUntil(
    tester,
    () => find.byType(AppShell).evaluate().isNotEmpty,
    reason: 'the shell',
    timeout: const Duration(seconds: 60),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  final timeline = container.read(startupTimelineProvider);
  await pumpUntil(
    tester,
    () => timeline[StartupMarks.firstIdle] != null,
    reason: 'first idle',
  );
  return container;
}

/// Somebody else in the party, who always has the film and is always loaded.
final class _Friend {
  _Friend._(this.name);

  static Future<_Friend> comes(
    ProviderContainer container,
    String code, {
    required String name,
    bool makesIt = false,
  }) async {
    final door = await container.read(partyServerProvider).doorOf(code);
    final friend = _Friend._(name);
    friend.line = PartyLine(
      connect: door.connect,
      seal: door.seal,
      pass: PartyPass.make(isHost: makesIt),
      me: PartyPerson(name),
      makes: makesIt,
      onNow: friend._hear,
      onNo: friend.nos.add,
    );
    unawaited(friend.line.open());
    return friend;
  }

  final String name;
  late final PartyLine line;
  final nos = <PartyNo>[];
  int _said = 0;

  PartyNow get now => line.now;
  PartyRoom? get room => now.room;

  /// Whether it has been told what plays and what the time is there. The two come by
  /// themselves, in either order, and [place] needs both.
  bool get knows => now.title != null && line.serverNow != null;

  /// Where the room has the film at this moment.
  Duration get place => room!.placeAt(line.serverNow!);

  void _hear(PartyNow now) {
    final media = now.room?.media ?? 0;
    if (media <= _said || now.titleOf != media) return;
    _said = media;
    line
      ..found()
      ..ready();
  }

  bool hears(String text) => now.chats.any((chat) => chat.text == text);
}

final class _Party {
  _Party(this.tester, this.container, this.line)
    : l10n = AppLocalizations.of(tester.element(find.byType(AppShell)))!;

  final WidgetTester tester;
  final ProviderContainer container;

  /// The PARTY line's figures, by step.
  final Map<String, Object?> line;

  /// The app's strings, in the language it runs in.
  final AppLocalizations l10n;

  /// Where the film has a window of its own, the party's panel is drawn there, and
  /// has no widgets to tap.
  late final _window = FilmWindow(tester);

  PartyGoing? get _going => container.read(partySessionProvider);
  RunningFilm get _film => container.read(runningFilmProvider).value!;
  bool get _playerUp => container.read(playerUpProvider).value;
  bool get _playerOnTop => container.read(playerOnTopProvider).value;
  bool get _isTv =>
      FormFactor.of(tester.element(find.byType(AppShell, skipOffstage: false)))
          .isTv;

  // -- The two parties --------------------------------------------------------

  /// Gives the title as the friend was told it.
  Future<SharedTitle> begunHere(TemplateSteps template) async {
    container.read(appNavigatorProvider).goTab(AppDestination.search);
    await _until(
      () => findStop('search-field').evaluate().isNotEmpty,
      'the Search tab',
    );
    await template.search();
    await template.openFirstTitle();

    await _tapStop('title-menu');
    await _tapRow(l10n.partyStart);
    await _type('party-name', 'Mira');
    await _until(() => _going?.room != null, 'the room to be made');
    await _until(
      () => findStop('party-start').evaluate().isNotEmpty,
      '"${l10n.partyTogether}"',
    );

    final ravi = await _Friend.comes(container, _going!.code, name: 'Ravi');
    addTearDown(ravi.line.leave);
    await _until(() => ravi.knows, 'Ravi to be told the title and the time');
    final title = ravi.now.title!;
    expect((title.isFilm, title.season, title.episode), (false, 1, 1));
    await _until(
      () => find.text('Ravi').evaluate().isNotEmpty,
      'Ravi among those who are here',
    );
    expect(ravi.now.people.values.map((it) => it.name), contains('Mira'));

    final watch = Stopwatch()..start();
    await _tapStop('party-start');
    line['start'] = await _bothPlay(ravi, watch);

    await _pauses(ravi);
    await _jumps(ravi);
    await _talk(ravi);
    await _nextEpisode(ravi);

    await _closePlayer();
    expect(
      _going?.state.isOver,
      isFalse,
      reason: 'Back leaves the player only',
    );
    await _until(
      () => ravi.room!.memberOf(ravi.room!.host)?.isAway ?? false,
      'Ravi to be told that Mira left the player',
    );
    // The panel that began it stands on the page still.
    await _tapStop('party-leave');
    await _until(() => _going == null, 'the party to be left');
    await _until(
      () => ravi.room!.members.length == 1,
      'Ravi to be told that Mira has gone',
    );
    expect(ravi.room!.isHost, isTrue, reason: 'nobody else is left to lead');
    expect(ravi.nos, isEmpty);
    ravi.line.leave();
    return title;
  }

  /// Plays from the title page that is open, and begins a party from the film.
  Future<void> begunInPlayer() async {
    const from = Duration(seconds: 90);
    const own = 'Ines';
    const other = 'Juno';
    if (filmHasItsWindow) await _callProfile(own);
    await _tapStop('title-play');
    await _until(
      () => _playerUp && playerHasBegun(tester),
      'the film to play from the title page',
      within: _firstOpen,
    );
    expect(await _film.jumpTo(from), isTrue);
    await _until(
      () => _film.place >= from && _film.pace.value.isMoving,
      'the film to go on after the jump',
    );
    expect(_going, isNull);

    await _pressInPlayer(PlayerStop.people);
    if (filmHasItsWindow) {
      await _beginAs(other, own: own);
    } else {
      // The name is known since the first party.
      await _tapStop('party-start');
    }
    await _until(() => _going?.room?.media == 1, 'the room to have the film');
    final ravi = await _Friend.comes(container, _going!.code, name: 'Ravi');
    addTearDown(ravi.line.leave);
    await _until(() => ravi.knows, 'Ravi to be told the title and the time');
    if (filmHasItsWindow) {
      expect(ravi.now.people.values.map((it) => it.name), contains(other));
      expect(_profile.name, own, reason: "the other name is the party's alone");
      await _until(
        () => _panelShows(other) && _panelShows(ravi.name),
        'both among those who are here',
      );
    }
    await _until(() => ravi.room!.runs, 'the film to run for both');
    expect(ravi.place, greaterThanOrEqualTo(from));
    await _arrive(ravi);
    line['player'] = {'apart': (_film.place - ravi.place).inMilliseconds};
    expect(_playerOnTop, isTrue, reason: 'the film has not closed for it');
    await _closePanel('party-leave');
    await _waitsFor(ravi);

    await _pressInPlayer(PlayerStop.people);
    if (filmHasItsWindow) {
      await _window.click(PartyStop.faces.id);
      await _window.click(PartyStop.leave.id);
    } else {
      await _leaveInPanel();
    }
    await _until(() => _going == null, 'the party to be left');
    expect(_playerOnTop, isTrue, reason: "the film is the viewer's own again");
    ravi.line.leave();
    await _closePlayer();
  }

  Future<void> _leaveInPanel() async {
    await _tapStop('party-people');
    // On a phone that lies it stands under the panel's edge, and the list makes only
    // what is near.
    if (!_isTv) {
      await _until(
        () => findStop('party-chat').evaluate().isNotEmpty,
        'the list',
      );
      await tester.dragUntilVisible(
        findStop('party-leave'),
        find.descendant(
          of: find.byKey(PlayerKeys.party),
          matching: find.byType(ListView),
        ),
        const Offset(0, -80),
      );
    }
    await _tapStop('party-leave');
  }

  // In the film's own window.

  Profile get _profile =>
      (container.read(profilesProvider).value! as ProfileOpened).profile;

  /// Calls the profile that is open [name], with no other typed for a party yet.
  Future<void> _callProfile(String name) async {
    // As the page of the profiles does. While nobody listens, the list stands still.
    final page = container.listen(profilesProvider, (_, _) {});
    await container.read(profileStoreProvider).rename(_profile.id, name);
    await container.read(preferencesProvider).set(PrefKeys.partyName, '');
    await _until(() => _profile.name == name, 'the profile to be called $name');
    page.close();
    container.invalidate(partyMeProvider);
  }

  bool _panelShows(String words) =>
      _window.shows(words, on: OsdLayer.partyRoom);

  /// Begins the party in the panel that is open, as [name] instead of the profile's
  /// [own].
  Future<void> _beginAs(String name, {required String own}) async {
    String? line() =>
        _window.lineOf(PartyStop.ownName.id, on: OsdLayer.partyRoom);
    await _until(() => line() == own, "the profile's name in its line");
    expect(_going, isNull, reason: 'no code before the name was seen');
    final (:free, :asked) = await _window.besideFilm();
    expect(free, closeTo(asked, .01), reason: 'the picture makes room');
    await _window.click(PartyStop.ownName.id);
    await _window.press(['END', for (final _ in own.split('')) 'BS'].join(' '));
    await _until(() => line() == '', 'the line to be empty');
    await _window.type(name);
    await _until(() => line() == name, 'the other name in the line');
    await _window.click(PartyStop.start.id);
    await _until(
      // Not the code itself in what is printed.
      () => _going?.room != null && _panelShows(_going!.shownCode),
      'the code in the panel',
    );
  }

  /// [friend] stops loading, and never says that it goes on.
  Future<void> _waitsFor(_Friend friend) async {
    // Only one who had it playing is waited for.
    await _until(
      () => friend.room!.me?.isReady ?? false,
      '${friend.name} to be ready',
    );
    final watch = Stopwatch()..start();
    expect(friend.line.wait(), isTrue);
    await _until(
      () => !_film.pace.value.isMoving && _going!.room!.waitedFor.isNotEmpty,
      'the film to stand for ${friend.name}',
    );
    await _until(
      () => _isOverFilm(PlayerKeys.partySign, friend.name),
      'the sign over the film that says for whom it waits',
    );
    await _until(
      () => _film.pace.value.isMoving && _going!.room!.runs,
      'the film to go on by itself',
      within: const Duration(seconds: 45),
    );
    line['wait'] = {'ms': watch.elapsedMilliseconds};
    expect(watch.elapsed, greaterThan(const Duration(seconds: 25)));
    friend.line.ready();
    await _arrive(friend);
  }

  Future<void> joined(SharedTitle title) async {
    final code = newCode(kPartyCodeLetters);
    final noor = await _Friend.comes(
      container,
      code,
      name: 'Noor',
      makesIt: true,
    );
    addTearDown(noor.line.leave);
    if (_hasHome) {
      // The film would go along in the small window, and the phone be with the
      // others still.
      await container.read(playerSettingsProvider.notifier).setShowPip(false);
    }
    await _until(() => noor.room != null, "Noor's room");
    noor.line.pick(title, at: const Duration(minutes: 2), plays: false);
    await _until(() => noor.room!.media == 1, "Noor's film");

    container.read(appNavigatorProvider).openSettings(SettingsPage.root);
    await _until(
      () => findStop('settings-list.general').evaluate().isNotEmpty,
      'Settings',
    );
    // Beside its list on a wide window, and a page of its own on a phone.
    await _tapStop('settings-list.general');
    await _tapStop('settings-general.join');
    // As a person types it: small letters, and the gap in the middle.
    await _type('party-code', showCode(code).toLowerCase());
    await _until(
      () => noor.room!.members.length == 2,
      'Mira to come in by the code',
    );
    await _until(
      () => noor.room!.members
          .where((it) => it.id != noor.room!.you)
          .every((it) => it.hasFound),
      "Mira to find the film in the app's own extension",
      within: const Duration(seconds: 40),
    );
    expect(_playerUp, isFalse, reason: 'nobody has started it');

    final watch = Stopwatch()..start();
    noor.line.move(plays: true, at: const Duration(minutes: 2));
    line['join'] = await _bothPlay(noor, watch);
    expect(noor.place, greaterThan(const Duration(minutes: 2)));

    if (_hasHome) await _outAndBack(noor);
    await _nobodyHasIt(noor, title);
    await _takesOver(noor);
    await _closePlayer();
    // The form that came in stands on the page still.
    await _tapStop('party-leave');
    await _until(() => _going == null, 'the party to be left');
  }

  /// The app goes out of sight and comes back. No frame is drawn meanwhile, so
  /// nothing here pumps until it is there again.
  Future<void> _outAndBack(_Friend friend) async {
    PartyMember mira() =>
        friend.room!.members.firstWhere((it) => it.id != friend.room!.you);
    AppLifecycleState? stage() => WidgetsBinding.instance.lifecycleState;

    print('PARTY_HOME away');
    await pollUntil(
      () => stage() == AppLifecycleState.paused,
      within: const Duration(minutes: 1),
      what: 'somebody to press Home',
    );
    final out = Stopwatch()..start();
    await pollUntil(
      () => mira().isAway,
      within: const Duration(seconds: 15),
      what: '${friend.name} to be told that Mira is out of sight',
    );
    final away = out.elapsedMilliseconds;
    expect(friend.room!.runs, isTrue, reason: 'nobody waits for who is away');
    await pollUntil(
      () => out.elapsed >= _outOfSight,
      within: _outOfSight * 2,
      what: 'the time out of sight',
    );
    expect(
      _film.pace.value.isMoving,
      isFalse,
      reason: 'it stands out of sight',
    );

    print('PARTY_HOME back');
    await pollUntil(
      () => stage() == AppLifecycleState.resumed,
      within: const Duration(minutes: 1),
      what: 'somebody to start the app again',
    );
    final back = Stopwatch()..start();
    await _until(
      () => _film.pace.value.isMoving && !mira().isAway,
      'the film to go on with the others',
    );
    await _arrive(friend);
    line['home'] = {'away': away, 'back': back.elapsedMilliseconds};
  }

  /// [friend] goes on to a film that no extension here has, and comes back to
  /// [title].
  Future<void> _nobodyHasIt(_Friend friend, SharedTitle title) async {
    const nowhere = SharedTitle(
      name: 'Quillfeather Under the Ninth Bridge',
      isFilm: true,
      year: 1931,
      tmdbId: 987654321,
    );
    final watch = Stopwatch()..start();
    friend.line.pick(nowhere, at: Duration.zero, plays: true);
    await _until(() => friend.room!.media == 2, 'the film that nobody has');
    await _until(() => !_playerUp, 'the player to close for it');
    await _until(
      () => friend.room!.members.any((it) => it.hasNone),
      '${friend.name} to be told that Mira has no source',
      within: const Duration(seconds: 60),
    );
    line['missing'] = {'ms': watch.elapsedMilliseconds};
    await _until(() => friend.room!.runs, 'the film to run without Mira');
    await _until(
      () =>
          find.text(l10n.partyMissing).evaluate().isNotEmpty &&
          findStop('party-find').evaluate().isNotEmpty,
      'what the viewer can do about it',
    );
    expect(_playerUp, isFalse, reason: 'there is nothing to play');

    friend.line.pick(title, at: const Duration(minutes: 2), plays: true);
    await _until(() => friend.room!.media == 3, 'the first title again');
    await _bothPlay(friend, Stopwatch()..start());
  }

  /// The host goes for good, and this device is the only one left to lead.
  Future<void> _takesOver(_Friend host) async {
    const to = Duration(minutes: 4);
    expect(_going!.room!.isHost, isFalse);
    final watch = Stopwatch()..start();
    host.line.leave();
    await _until(() => _going!.room!.isHost, 'Mira to be the host');
    line['host'] = {'ms': watch.elapsedMilliseconds};
    expect(_film.pace.value.plays, isTrue, reason: 'it plays on');
    expect(await _film.jumpTo(to), isTrue);
    await _until(
      () =>
          _going!.room!.place >= to &&
          _film.place >= to &&
          _film.pace.value.isMoving,
      'a jump of its own to count',
    );
  }

  // -- What they do together --------------------------------------------------

  /// Waits until the player that the party opens plays, and both are together.
  Future<Map<String, Object?>> _bothPlay(
    _Friend friend,
    Stopwatch watch,
  ) async {
    await _until(() => _playerUp, 'the player to come up by itself');
    final figures = <String, Object?>{'ms': watch.elapsedMilliseconds};
    await _until(
      () => playerHasBegun(tester) && (friend.room?.runs ?? false),
      'the film to play for both',
      within: _firstOpen,
    );
    await _arrive(friend);
    figures['apart'] = (_film.place - friend.place).inMilliseconds;
    return figures;
  }

  /// Waits until the app's film is where the room has it.
  Future<void> _arrive(_Friend friend) => _until(
    () => (_film.place - friend.place).abs() < _together,
    'the two to be together',
  );

  Future<void> _pauses(_Friend friend) async {
    final watch = Stopwatch()..start();
    friend.line.move(plays: false, at: friend.place);
    await _until(() => !_film.pace.value.plays, "the friend's pause here");
    line['pause'] = {'ms': watch.elapsedMilliseconds};
    friend.line.move(plays: true, at: friend.place);
    await _until(() => _film.pace.value.plays, 'the film to go on here');
    // And the other way round.
    _film.togglePlay();
    // The friend can hear of it before the engine here stands, and a second press
    // would only pause again.
    await _until(
      () => !friend.room!.plays && !_film.pace.value.plays,
      'the pause here, and at the friend',
    );
    _film.togglePlay();
    await _until(() => friend.room!.runs, 'the film to go on at the friend');
    await _arrive(friend);
  }

  Future<void> _jumps(_Friend friend) async {
    const to = Duration(minutes: 3);
    final watch = Stopwatch()..start();
    expect(await _film.jumpTo(to), isTrue);
    await _until(() => friend.place >= to, 'the jump at the friend');
    line['jump'] = {'ms': watch.elapsedMilliseconds};
    await _until(() => friend.room!.runs, 'the film to go on after the jump');
    await _arrive(friend);
  }

  Future<void> _talk(_Friend friend) async {
    const word = 'What a start';
    const answer = 'Wait for it';
    expect(friend.line.write(word), isTrue);
    await _until(
      () => _going!.now.chats.any((chat) => chat.text == word),
      "the friend's words here",
    );
    await _until(
      () => _isOverFilm(PlayerKeys.partyMessages, word),
      'the words over the film',
    );
    await _pressInPlayer(PlayerStop.people);
    if (filmHasItsWindow) {
      await _until(() => _panelShows(word), 'the words in the panel');
      await _window.click(PartyStop.message.id);
      await _window.type(answer);
      await _window.press('ENTER');
    } else {
      await _type('party-message', answer, TextInputAction.send);
    }
    await _until(() => friend.hears(answer), 'the answer at the friend');
    await _closePanel('party-message');
  }

  /// Whether [words] stand over the film, in what has [key] where that is a widget.
  bool _isOverFilm(Key key, String words) => filmHasItsWindow
      ? _window.shows(words, on: OsdLayer.party)
      : find
            .descendant(
              of: find.byKey(key),
              matching: find.textContaining(words),
            )
            .evaluate()
            .isNotEmpty;

  /// Closes the player's panel, which shows [stop] while it is there. A TV's has no
  /// button for it: Back closes it.
  Future<void> _closePanel(String stop) async {
    if (filmHasItsWindow) {
      await _window.click(PartyStop.close.id);
      await _until(
        () => !_window.has(OsdLayer.partyRoom),
        'the panel to close',
      );
      final (:free, asked: _) = await _window.besideFilm();
      expect(free, 0, reason: 'the picture has the window again');
      expect(_playerOnTop, isTrue, reason: 'only the panel closes');
      return;
    }
    if (_isTv) {
      await press(tester, 'B');
    } else {
      // The keyboard comes a moment after the words went out. Over it a phone that
      // lies has no room for the button, and an iPhone's has no key that puts it
      // away: a tap on the film beside the panel does, and only that.
      await tester.pump(const Duration(seconds: 1));
      if (findStop('party-close').evaluate().isEmpty) {
        await tester.tapAt(const Offset(80, 60));
        await _until(
          () => findStop('party-close').evaluate().isNotEmpty,
          'the keyboard to go, and the panel to stay',
        );
      }
      await _tapStop('party-close');
    }
    await _until(() => findStop(stop).evaluate().isEmpty, 'the panel to close');
    expect(_playerOnTop, isTrue, reason: 'only the panel closes');
  }

  Future<void> _nextEpisode(_Friend friend) async {
    final watch = Stopwatch()..start();
    _film.next();
    await _until(
      () => friend.room!.media == 2 && friend.now.titleOf == 2,
      'the friend to be told the next episode',
    );
    expect((friend.now.title!.season, friend.now.title!.episode), (1, 2));
    line['next'] = {'ms': watch.elapsedMilliseconds};
    await _until(
      () => playerHasBegun(tester) && friend.room!.runs,
      'the next episode to play for both',
      within: const Duration(seconds: 60),
    );
    await _arrive(friend);
  }

  // -- Driving ----------------------------------------------------------------

  /// Presses the player's own button, its bars shown first by a tap on the picture,
  /// or by the mouse.
  Future<void> _pressInPlayer(PlayerStop stop) async {
    await _until(() => playerHas(tester, stop), 'the player\'s "${stop.name}"');
    if (filmHasItsWindow) return _window.click(stop.name);
    final button = playerButton(stop);
    if (button.hitTestable().evaluate().isEmpty) {
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(size.center(Offset.zero));
      await tester.pump();
    }
    await _tap(button, 'the player\'s "${stop.name}"');
  }

  /// Types [text] into the field [stop] as a person does, and ends it with the
  /// keyboard's own key. On a TV the field opens the system's entry.
  Future<void> _type(
    String stop,
    String text, [
    TextInputAction action = TextInputAction.done,
  ]) async {
    var field = findStop(stop);
    await _tapStop(stop);
    if (_isTv) {
      field = findStop('ime.field');
      await _until(() => field.evaluate().isNotEmpty, "the system's entry");
    }
    final editable = find.descendant(
      of: field,
      matching: find.byType(EditableText),
    );
    await _until(
      () =>
          editable.evaluate().isNotEmpty &&
          tester.widget<EditableText>(editable).focusNode.hasFocus,
      'the field $stop to take the focus',
    );
    await typeWithAction(tester, editable, text, action);
  }

  Future<void> _tapStop(String id) async {
    final stop = findStop(id);
    await _until(() => stop.evaluate().isNotEmpty, 'the stop $id');
    await tester.ensureVisible(stop);
    await tester.pump();
    await _tap(stop, 'the stop $id');
  }

  /// Taps the row of a menu that says [label]. The row takes the tap: its text lies
  /// under what does.
  Future<void> _tapRow(String label) =>
      _tap(find.widgetWithText(NfMenuRow, label), 'the row "$label"');

  /// Taps [target] once a tap at its centre reaches it and it stands still: a menu
  /// that slides in is somewhere else by the time the tap comes.
  Future<void> _tap(Finder target, String what) async {
    Offset? last;
    await _until(() {
      final there = target.hitTestable();
      final at = there.evaluate().isEmpty
          ? null
          : tester.getCenter(there.first);
      final standsStill = at != null && at == last;
      last = at;
      return standsStill;
    }, '$what to take a tap');
    await tester.tap(target.hitTestable().first);
    await tester.pump();
  }

  /// On a TV the first Back may put the player's bars away.
  Future<void> _closePlayer() async {
    for (var presses = 0; presses < 4 && _playerOnTop; presses++) {
      await press(tester, 'B');
      final since = Stopwatch()..start();
      while (_playerOnTop && since.elapsed < const Duration(seconds: 2)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    await _until(() => !_playerUp, 'the player to close on Back');
  }

  Future<void> _until(
    bool Function() done,
    String what, {
    Duration within = const Duration(seconds: 30),
  }) async {
    try {
      await pumpUntil(tester, done, reason: what, timeout: within);
    } on TestFailure {
      print('PARTY_STOOD ${_standing()}');
      rethrow;
    }
  }

  /// Where the film and the room stood as something didn't come.
  String _standing() {
    final pace = container.read(runningFilmProvider).value?.pace.value;
    final room = _going?.state.room;
    return 'film ${pace?.stage.name}, plays ${pace?.plays}, '
        'moves ${pace?.isMoving}, at ${pace?.placeNow}; '
        'room ${_going?.state.now.link.name}, plays ${room?.plays}, '
        'at ${room?.place}, '
        '${[for (final it in room?.members ?? const <PartyMember>[]) 'ready ${it.isReady} waited ${it.isWaitedFor} away ${it.isAway}']}';
  }
}
