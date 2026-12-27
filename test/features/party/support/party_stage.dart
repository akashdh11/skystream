import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfTheme, NfToastHost;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        ExtensionId,
        ExtensionSystem,
        PlayerLaunch,
        ProviderTitle,
        StremioTitle;
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:sky_data/sky_data.dart' show PrefKeys, Profile;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNf;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/shared_title_finder.dart';
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/links/share_words.dart'
    show shareWordsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/common/playback/film_party.dart'
    show filmPartyProvider;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/playback/title_party.dart'
    show titlePartyProvider;
import 'package:skystream/common/playback/window_party.dart'
    show windowPartyProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider, profilesProvider;
import 'package:skystream/common/sync/server_in_use.dart'
    show skyStreamServerProvider;
import 'package:skystream/features/party/data/own_party_server.dart'
    show partyServerProvider;
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';
import 'package:skystream/features/party/domain/party_server.dart';
import 'package:skystream/features/party/party.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/fake_running_film.dart';
import '../../../support/memory_preferences.dart';
import '../../developer/support/fakes.dart' show FakeNavigator;
import '../../title/support/title_fakes.dart' show loadedTitle;
import 'party_fakes.dart';

const film = SharedTitle(name: 'Glass Harbor', isFilm: true, year: 2021);

/// One with a page on TMDB.
const listed = SharedTitle(
  name: 'Salt Road',
  isFilm: true,
  year: 2019,
  tmdbId: 77,
);

const pier = SharedTitle(
  name: 'Pier Nine',
  isFilm: false,
  season: 2,
  episode: 3,
);

/// SkyStream's server, as far as these tests know, and somebody's own.
final ServerAddress ours = ServerAddress.of('https://ours.example')!;
final ServerAddress own = ServerAddress.of('https://own.example')!;

/// This device: the whole app's side of a party, over a stand-in for the server, the
/// extensions and the player.
final class PartyStage extends FakeNavigator implements PartyServer {
  /// [name] is the one typed for a party before. The [profile] is this device's one,
  /// or null for one that was never touched.
  PartyStage({String? name = 'Mira', Profile? profile})
    : preferences = MemoryPreferences({PrefKeys.partyName.name: ?name}),
      profiles = InMemoryProfileStore(
        profiles: profile == null ? null : [profile],
      );

  final MemoryPreferences preferences;
  final InMemoryProfileStore profiles;
  final server = FakePartyServer();
  final finder = FakeFinder();
  final films = RunningFilms();
  final playerUp = ValueNotifier<bool>(false);
  FakeRunningFilm? running;
  Completer<void>? _closes;

  /// Every code whose room was asked for.
  final codes = <String>[];

  /// And at which servers.
  final servers = <ServerAddress?>[];

  /// The servers that have no party.
  final Set<ServerAddress> empty = {};

  /// Has this device use [server], as if it was entered in Settings.
  void uses(ServerAddress server) =>
      preferences.set(PrefKeys.syncServer, server.text);

  /// How many of the next codes are somebody else's.
  int taken = 0;

  /// What the next door waits for, or null.
  Completer<void>? holdsDoor;
  bool hasNoKey = false;

  final friends = <Friend>[];

  /// What went to the system's sheet.
  final shared = <String>[];

  @override
  Future<PartyDoor> doorOf(String code, {ServerAddress? at}) async {
    codes.add(code);
    servers.add(at);
    await holdsDoor?.future;
    if (hasNoKey) throw StateError('no key');
    final isTaken = taken-- > 0;
    return PartyDoor(
      seal: const PlainSeal(),
      connect: isTaken
          ? (_) => throw const PartyRefused(409)
          : empty.contains(at)
          ? (_) => throw const PartyRefused(404)
          : server.connect,
    );
  }

  List<Override> get overrides => overridesOf();

  /// With [hasRouter] over the real router, which brings its own way to the pages
  /// and to the player.
  List<Override> overridesOf({bool hasServer = true, bool hasRouter = false}) =>
      [
        preferencesProvider.overrideWithValue(preferences),
        profileStoreProvider.overrideWithValue(profiles),
        skyStreamServerProvider.overrideWithValue(hasServer ? ours : null),
        partyServerProvider.overrideWithValue(this),
        sharedTitleFinderProvider.overrideWithValue(finder),
        runningFilmProvider.overrideWithValue(films),
        if (!hasRouter) ...[
          playerUpProvider.overrideWithValue(playerUp),
          appNavigatorProvider.overrideWithValue(this),
        ],
        shareWordsProvider.overrideWithValue(
          (words, {required from}) async => shared.add(words),
        ),
        filmPartyProvider.overrideWith(appPartyOf),
        windowPartyProvider.overrideWith(windowPartyOf),
        titlePartyProvider.overrideWith(titlePartyOf),
      ];

  /// The player comes up with what it was given, and has loaded it at once.
  @override
  Future<void> openPlayer(PlayerLaunch launch) {
    launches.add(launch);
    plays(
      FilmNow(item: launch.item, episode: launch.episode),
      at: launch.start?.at ?? Duration.zero,
    );
    return (_closes = Completer<void>()).future;
  }

  /// A film is in the player.
  FakeRunningFilm plays(FilmNow now, {Duration at = Duration.zero}) {
    final film = running = FakeRunningFilm(now)
      ..turns(stage: FilmStage.ready, plays: true, place: at);
    playerUp.value = true;
    films.came(film);
    return film;
  }

  void closesPlayer() {
    playerUp.value = false;
    films.went(running!);
    _closes?.complete();
    _closes = null;
  }

  /// Somebody else comes in, or, as the [isHost], makes the party.
  Friend friend(String name, {bool isHost = false, String? face}) {
    final friend = Friend._(server, name, isHost: isHost, face: face);
    friends.add(friend);
    return friend;
  }

  /// Everybody else goes: a test leaves no timer behind.
  void end() {
    for (final friend in friends) {
      friend.line.leave();
    }
  }
}

/// Another device in the party.
final class Friend {
  Friend._(
    FakePartyServer server,
    String name, {
    required bool isHost,
    String? face,
  }) {
    line = PartyLine(
      connect: server.connect,
      seal: const PlainSeal(),
      pass: PartyPass.make(isHost: isHost),
      me: PartyPerson(name, face: face),
      makes: isHost,
      onNow: (now) => this.now = now,
      onNo: (_) {},
    );
    unawaited(line.open());
  }

  late final PartyLine line;
  PartyNow now = const PartyNow();
}

/// Looks for a title when the test says so.
final class FakeFinder implements SharedTitleFinder {
  final asked = <SharedTitle>[];
  final scopes = <CallScope?>[];
  final _answers = <Completer<FoundTitle?>>[];

  @override
  Future<FoundTitle?> find(
    SharedTitle title, {
    CallScope? under,
    Duration limit = Duration.zero,
  }) {
    asked.add(title);
    scopes.add(under);
    final answer = Completer<FoundTitle?>();
    _answers.add(answer);
    return answer.future;
  }

  /// A provider here has what was asked last, under an address of its own; or an
  /// add-on, whose sources are chosen by hand; or nobody has it.
  void finds({bool byHand = false, bool opensByItself = true}) {
    final title = asked.last;
    final episode = title.isFilm
        ? null
        : Episode(
            name: 'Pier ${title.episode}',
            url: 'here e${title.episode}',
            season: title.season!,
            episode: title.episode!,
          );
    final found = loadedTitle(title: title.name, episodes: [?episode]);
    _answers.last.complete(
      FoundTitle(
        byHand
            ? StremioTitle('movie', 'tt1', name: title.name)
            : ProviderTitle(
                const ExtensionId(
                  ExtensionSystem.skystream,
                  'com.example.plugin',
                ),
                found.item.url,
                name: title.name,
              ),
        SourcesRequest(title: found, episode: episode),
        opensByItself: opensByItself,
      ),
    );
  }

  void findsNothing() => _answers.last.complete(null);
}

/// [child] as the app has it, with the party's own stand-ins.
Future<void> pumpParty(
  WidgetTester tester,
  PartyStage stage,
  Widget child, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  double textScale = 1,
  Locale? locale,
  bool hasServer = true,

  /// What to take a picture of all of it by.
  Key? look,
}) async {
  final direction = switch (locale?.languageCode) {
    'ar' || 'he' || 'ur' => TextDirection.rtl,
    _ => TextDirection.ltr,
  };
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  await pumpNf(
    tester,
    Scaffold(body: child),
    preset: preset,
    locale: locale,
    textDirection: direction,
    theme: NfTheme.build(device: preset.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    above: (app) => RepaintBoundary(
      key: look,
      child: ProviderScope(
        overrides: stage.overridesOf(hasServer: hasServer),
        retry: (_, _) => null,
        child: app,
      ),
    ),
    around: (navigator) =>
        NfToastHost(suppressed: stage.playerUp, child: navigator),
  );
  // The app knows whose it is before its first page, and doesn't look on after it.
  final start = ProviderScope.containerOf(
    tester.element(find.byType(NfToastHost)),
    listen: false,
  ).listen(profilesProvider, (_, _) {});
  await tester.pump();
  start.close();
}

/// Lets the room's words arrive, and what opens open.
Future<void> settle(WidgetTester tester, [int tenths = 8]) async {
  // Not `pumpAndSettle`: a spinner never settles.
  for (var i = 0; i < tenths; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
