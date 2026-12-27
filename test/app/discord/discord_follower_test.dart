// When friends on Discord see a film: from its first picture on, as long as it is
// watched, and not a moment longer.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/discord/discord_follower.dart';
import 'package:skystream/app/discord/discord_line.dart';
import 'package:skystream/app/discord/discord_status.dart';
import 'package:skystream/app/discord/discord_titles.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/playback/running_film.dart';

import '../../support/fake_running_film.dart';
import '../support/test_preferences.dart';
import 'support/stand_in_discord.dart';

class _Startup extends AppStartup {
  @override
  StartupPhase build() => const StartupReady();
}

MultimediaItem _titled(String title) => MultimediaItem(
  title: title,
  url: 'https://made.up/$title',
  posterUrl: '',
  contentType: MultimediaContentType.series,
);

Episode _episode(int number) => Episode(
  name: '',
  url: 'https://made.up/$number',
  season: 1,
  episode: number,
);

/// The app's part of it, with a Discord beside it.
class _Rig {
  _Rig(this.tester, this.app);

  final WidgetTester tester;
  final ProviderContainer app;

  static Future<_Rig> open(
    WidgetTester tester, {
    bool isOn = true,
    bool isDesktop = true,
  }) async {
    final preferences = await testPreferences();
    if (isOn) await preferences.set(PrefKeys.discordStatus, true);
    late final _Rig rig;
    final app = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        appStartupProvider.overrideWith(_Startup.new),
        deviceFactsProvider.overrideWithValue(
          DeviceFacts(
            isTv: false,
            isDesktopOs: isDesktop,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 8192,
          ),
        ),
        discordTitleCheckProvider.overrideWithValue((item) => rig.check(item)),
        discordFinderProvider.overrideWithValue((isWanted) {
          rig.isWanted = isWanted;
          return rig.find();
        }),
      ],
    );
    rig = _Rig(tester, app);
    addTearDown(app.dispose);
    app.listen(discordFollowerProvider, (_, _) {});
    await tester.pump(Duration.zero);
    return rig;
  }

  /// Whether a Discord runs.
  bool isThere = true;
  final discord = StandInDiscord();

  /// One for each time it was looked for and found.
  final pipes = <PipeToStandIn>[];
  int looked = 0;

  /// What a search waits for, or null.
  Completer<void>? holds;

  /// What the last search was given to ask.
  bool Function() isWanted = () => false;

  Future<bool> Function(MultimediaItem item) check = (_) async => true;

  Future<DiscordLine?> find() async {
    looked++;
    final isThere = this.isThere;
    await holds?.future;
    if (!isThere) return null;
    final pipe = PipeToStandIn(discord);
    pipes.add(pipe);
    return DiscordLine.open(pipe, '42');
  }

  FakeRunningFilm? film;

  Future<FakeRunningFilm> plays(
    String title, {
    int? episode,
    FilmStage stage = FilmStage.ready,
  }) async {
    final next = film = FakeRunningFilm(
      FilmNow(
        item: _titled(title),
        episode: episode == null ? null : _episode(episode),
        length: const Duration(hours: 1),
      ),
    )..turns(stage: stage);
    app.read(runningFilmProvider).came(next);
    await settle();
    return next;
  }

  Future<void> closes() async {
    app.read(runningFilmProvider).went(film!);
    await settle();
  }

  Future<void> settle([Duration time = Duration.zero]) async {
    await tester.pump(time);
    await tester.pump(Duration.zero);
  }

  /// What was shown, one after the other: the title, its line, and whether there
  /// was a time.
  List<String> get shown => [
    for (final it in discord.shown)
      it == null
          ? 'nothing'
          : [
              it['details'],
              ?it['state'],
              if (it.containsKey('timestamps')) 'time',
            ].join(', '),
  ];

  bool get isConnected => pipes.any((pipe) => !pipe.isClosed);
}

void main() {
  testWidgets('nothing is looked for while the switch is off, nor on a phone', (
    tester,
  ) async {
    final off = await _Rig.open(tester, isOn: false);
    await off.plays('Harbour Lights');
    expect(off.looked, 0);
    final phone = await _Rig.open(tester, isDesktop: false);
    await phone.plays('Harbour Lights');
    expect(phone.looked, 0);
  });

  testWidgets('a film shows from its first picture until its player closes', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    expect(rig.looked, 0);
    final film = await rig.plays('Harbour Lights', stage: FilmStage.loading);
    expect(rig.shown, isEmpty);
    film.turns(stage: FilmStage.ready);
    await rig.settle();
    expect(rig.shown, ['Harbour Lights, time']);
    await rig.closes();
    expect(rig.shown, ['Harbour Lights, time', 'nothing']);
    expect(rig.isConnected, isFalse);
  });

  for (final stage in [FilmStage.ended, FilmStage.failed]) {
    testWidgets('it goes at once when the film has ${stage.name}', (
      tester,
    ) async {
      final rig = await _Rig.open(tester);
      final film = await rig.plays('Harbour Lights');
      film.turns(stage: stage);
      await rig.settle();
      expect(rig.shown.last, 'nothing');
    });
  }

  testWidgets('it goes at once with the switch, and comes with it', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    await rig.plays('Harbour Lights');
    final preferences = rig.app.read(preferencesProvider);
    await preferences.set(PrefKeys.discordStatus, false);
    await rig.settle();
    expect(rig.shown.last, 'nothing');
    expect(rig.isConnected, isFalse);
    rig.film!.turns(plays: false);
    await rig.settle(DiscordStatus.gap);
    expect(rig.shown, hasLength(2));

    await preferences.set(PrefKeys.discordStatus, true);
    await rig.settle();
    expect(rig.shown.last, 'Harbour Lights, Paused');
  });

  testWidgets('it goes at once when the profile changes', (tester) async {
    final rig = await _Rig.open(tester);
    await rig.plays('Harbour Lights');
    rig.app.dispose();
    expect(rig.shown.last, 'nothing');
    expect(rig.isConnected, isFalse);
  });

  testWidgets('paused: no time, and gone after five minutes until it plays', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    final film = await rig.plays('Harbour Lights');
    await rig.settle(DiscordStatus.gap);
    film.pause();
    await rig.settle();
    expect(rig.shown.last, 'Harbour Lights, Paused');
    await rig.settle(DiscordStatus.longestPause - const Duration(seconds: 1));
    expect(rig.shown.last, 'Harbour Lights, Paused');
    await rig.settle(const Duration(seconds: 2));
    expect(rig.shown.last, 'nothing');
    // A jump while it stands doesn't bring it back.
    film.jumpBy(const Duration(minutes: 1));
    await rig.settle(DiscordStatus.gap);
    expect(rig.shown.last, 'nothing');
    film.play();
    await rig.settle();
    expect(rig.shown.last, 'Harbour Lights, time');
    expect(rig.looked, 1);
  });

  testWidgets('no more often than Discord takes it, and then as it is', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    final film = await rig.plays('Harbour Lights');
    for (var i = 0; i < 20; i++) {
      film
        ..pause()
        ..play()
        ..jumpBy(const Duration(minutes: 1));
      await rig.settle(const Duration(milliseconds: 100));
    }
    expect(rig.shown, hasLength(1));
    await rig.settle(DiscordStatus.gap);
    expect(rig.shown, hasLength(2));
    final times =
        rig.discord.shown.last!['timestamps']! as Map<String, Object?>;
    expect(
      times['end'],
      closeTo(
        film.pace.value.readAt
            .add(const Duration(hours: 1) - film.pace.value.place)
            .millisecondsSinceEpoch,
        1000,
      ),
    );
    // A short pause that is over in time isn't told at all.
    await rig.settle(const Duration(seconds: 1));
    film.pause();
    await rig.settle(const Duration(seconds: 1));
    film.play();
    await rig.settle(DiscordStatus.gap);
    expect(rig.shown, everyElement('Harbour Lights, time'));
  });

  testWidgets('the next episode goes on over the same line', (tester) async {
    final rig = await _Rig.open(tester);
    final film = await rig.plays('Harbour Lights', episode: 4);
    await rig.settle(DiscordStatus.gap);
    film
      ..turns(stage: FilmStage.loading, place: Duration.zero)
      ..now.value = FilmNow(item: film.now.value.item, episode: _episode(5));
    await rig.settle(const Duration(seconds: 1));
    expect(rig.shown, ['Harbour Lights, S1 E4, time']);
    await rig.settle(DiscordStatus.shortest);
    expect(rig.shown, ['Harbour Lights, S1 E4, time', 'Harbour Lights, S1 E5']);
    film
      ..now.value = FilmNow(
        item: film.now.value.item,
        episode: _episode(5),
        length: const Duration(hours: 1),
      )
      ..turns(stage: FilmStage.ready);
    await rig.settle(DiscordStatus.gap);
    expect(rig.shown.last, 'Harbour Lights, S1 E5, time');
    expect(rig.looked, 1);
  });

  testWidgets('without a Discord it is looked for at the next episode only', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    rig.isThere = false;
    final film = await rig.plays('Harbour Lights', episode: 4);
    film.pause();
    await rig.settle(const Duration(minutes: 10));
    film.play();
    await rig.settle(const Duration(minutes: 10));
    expect(rig.looked, 1);

    rig.isThere = true;
    film.now.value = FilmNow(
      item: film.now.value.item,
      episode: _episode(5),
      length: const Duration(hours: 1),
    );
    await rig.settle();
    expect(rig.looked, 2);
    expect(rig.shown, ['Harbour Lights, S1 E5, time']);
  });

  testWidgets(
    'an episode that begins during a search that finds nothing has it '
    'looked for once more',
    (tester) async {
      final rig = await _Rig.open(tester);
      final held = rig.holds = Completer<void>();
      rig.isThere = false;
      final film = await rig.plays('Harbour Lights', episode: 4);
      for (final number in [5, 6]) {
        film.now.value = FilmNow(
          item: film.now.value.item,
          episode: _episode(number),
          length: const Duration(hours: 1),
        );
        await rig.settle();
      }
      expect(rig.looked, 1, reason: 'one search at a time');
      rig.isThere = true;
      held.complete();
      await rig.settle();
      expect(rig.looked, 2);
      expect(rig.shown, ['Harbour Lights, S1 E6, time']);
    },
  );

  testWidgets('an episode of a search that found it needs no other', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    final held = rig.holds = Completer<void>();
    final film = await rig.plays('Harbour Lights', episode: 4);
    film.now.value = FilmNow(
      item: film.now.value.item,
      episode: _episode(5),
      length: const Duration(hours: 1),
    );
    await rig.settle();
    held.complete();
    await rig.settle();
    expect(rig.looked, 1);
    expect(rig.shown, ['Harbour Lights, S1 E5, time']);
  });

  testWidgets('a Discord that is quit is let go, and found at the next film', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    final film = await rig.plays('Harbour Lights');
    rig.pipes.single.breaks();
    await rig.settle();
    film.pause();
    await rig.settle(const Duration(minutes: 1));
    expect(rig.looked, 1);
    expect(rig.shown, hasLength(1));
    await rig.closes();
    await rig.plays('Low Tide');
    await rig.settle(DiscordStatus.gap);
    expect(rig.looked, 2);
    expect(rig.shown.last, 'Low Tide, time');
  });

  testWidgets('a title that may not be shown, or where nobody can say it', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    rig.check = (_) async => false;
    await rig.plays('Harbour Lights');
    rig.check = (_) async => throw StateError('unreadable');
    await rig.closes();
    await rig.plays('Low Tide');
    expect(rig.looked, 0);
    expect(rig.discord.told, isEmpty);
  });

  testWidgets('another title in the same player is asked about anew', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    rig.check = (item) async => item.title == 'Harbour Lights';
    final film = await rig.plays('Harbour Lights');
    film.now.value = FilmNow(
      item: _titled('Low Tide'),
      length: const Duration(hours: 1),
    );
    await rig.settle(DiscordStatus.gap);
    expect(rig.shown, ['Harbour Lights, time', 'nothing']);
    expect(rig.isConnected, isFalse);
  });

  testWidgets('an answer that comes after the film has gone shows nothing', (
    tester,
  ) async {
    final rig = await _Rig.open(tester);
    final answers = <Completer<bool>>[];
    rig.check = (_) {
      answers.add(Completer());
      return answers.last.future;
    };
    await rig.plays('Harbour Lights');
    await rig.closes();
    await rig.plays('Low Tide');
    answers.first.complete(true);
    await rig.settle();
    expect(rig.looked, 0);
    answers.last.complete(true);
    await rig.settle();
    expect(rig.shown, ['Low Tide, time']);
    expect(rig.isWanted(), isTrue);

    // And a Discord that is found too late is left again.
    final late = Completer<bool>();
    rig.check = (_) => late.future;
    await rig.closes();
    expect(rig.isWanted(), isFalse, reason: 'a search would end here');
    await rig.plays('High Water');
    late.complete(true);
    await rig.app.read(preferencesProvider).set(PrefKeys.discordStatus, false);
    await rig.settle();
    expect(rig.shown.last, 'nothing');
    expect(rig.isConnected, isFalse);
  });
}
