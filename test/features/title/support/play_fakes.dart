// What the tests of a title's play share (plan 2J, Task 2J-9; plan 2I, Task
// 2I-6; plan 4A, Task 4A-4; plan 4B, Task 4B-1): title_play_launch_test.dart,
// title_play_debrid_test.dart and title_play_guard_test.dart. The page's
// refusals in the app's log, options and streams to pick, a player-up signal
// that keeps its listeners, a link sent as the platform sends one, a loaded
// page in a container of its own, and a launch played as the player records
// one, which title_kinds_play_test.dart and title_provider_play_test.dart read.
// Every address is synthetic.
//
// Test doubles expose what they recorded.
// ignore_for_file: riverpod_lint/avoid_public_notifier_properties
import 'dart:async';

import 'package:flutter/foundation.dart'
    show
        ChangeNotifier,
        ValueListenable,
        ValueNotifier,
        VoidCallback,
        debugPrint;
import 'package:flutter/services.dart' show JSONMethodCodec, MethodCall;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' hide LogLevel;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/app/router/player_presence.dart' show PlayerPresence;
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridConfig;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, titleServiceProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/common/playback/external_call.dart' show ExternalCall;
import 'package:skystream/common/playback/external_start.dart'
    show ExternalOutcome, ExternalStarter;
import 'package:skystream/common/playback/external_torrent.dart'
    show ExternalTorrent, TorrentAnswer, TorrentNotServed, TorrentServed;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/library/presentation/history_provider.dart'
    show WatchHistory;
import 'package:skystream/features/player/domain/playback_progress.dart'
    show PlaybackProgressRecorder, ProgressSample;
import 'package:skystream/features/title/application/other_player.dart';
import 'package:skystream/features/title/application/provider_links.dart'
    show PickedLink;
import 'package:skystream/features/title/application/title_launch.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;
import 'package:talker/talker.dart' show LogLevel;

import '../../developer/support/fakes.dart';
import 'page_support.dart';
import 'sources_fakes.dart';
import 'title_fakes.dart';

/// The title page's refusals to play, in the app's log, oldest first.
List<String> refusals() => [
  for (final entry in talker.history)
    if (entry.logLevel == LogLevel.info)
      if (entry.message case final String message
          when message.startsWith('Title page: ignored'))
        message,
];

/// Runs [body] with the app's log history clean, and its console kept out of
/// the run's output: put back inside the body, since flutter_test checks the
/// debug variables before the tear-downs run (1E Ruling 26).
Future<void> quietly(Future<void> Function() body) async {
  talker.cleanHistory();
  addTearDown(talker.cleanHistory);
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    await body();
  } finally {
    debugPrint = printing;
  }
}

/// The plays of the one title page on the screen, as the page has them.
TitleLaunch playsOf(WidgetTester tester) {
  final screen = tester.element(find.byType(TitleScreen));
  return ProviderScope.containerOf(
    screen,
    listen: false,
  ).read(titlePageOf(screen).launch.notifier);
}

/// The page of a play in the app's own player: another player is neither asked
/// about nor told of.
final class NoPrompts implements OtherPlayerPage {
  const NoPrompts();

  @override
  Future<PickedLink?> pickLink(SourcesRequest request, OtherPlayer player) =>
      throw StateError('no other player is chosen');

  @override
  Future<T?> whilePreparing<T extends Object>(
    Future<T> Function(CallScope scope) work,
  ) => throw StateError('no other player is chosen');

  @override
  void tell(OtherPlayerNote note, OtherPlayer player) =>
      throw StateError('no other player is chosen');
}

/// A page whose person picks [answer] once [gate] opens, and that keeps what it
/// was asked and told.
final class FakePrompts implements OtherPlayerPage {
  FakePrompts([this.answer]);

  final PickedLink? answer;
  Completer<void>? gate;
  final asked = <SourcesRequest>[];
  final told = <(OtherPlayerNote, String)>[];

  /// What was prepared, one for each time that the page said so: its Cancel, and
  /// the page's own end, cancel it.
  final prepared = <CallScope>[];

  @override
  Future<PickedLink?> pickLink(
    SourcesRequest request,
    OtherPlayer player,
  ) async {
    asked.add(request);
    await gate?.future;
    return answer;
  }

  @override
  Future<T?> whilePreparing<T extends Object>(
    Future<T> Function(CallScope scope) work,
  ) {
    final scope = CallScope();
    prepared.add(scope);
    return Future.any<T?>([scope.whenCancelled.then((_) => null), work(scope)]);
  }

  @override
  void tell(OtherPlayerNote note, OtherPlayer player) =>
      told.add((note, player.name));
}

/// A starter that starts nothing, and says [outcome] once [gate] opens.
final class FakeStarter implements ExternalStarter {
  FakeStarter(this.outcome);

  final ExternalOutcome outcome;
  final calls = <ExternalCall>[];
  Completer<void>? gate;

  @override
  Future<ExternalOutcome> start(ExternalCall call) async {
    calls.add(call);
    await gate?.future;
    return outcome;
  }
}

/// A torrent server for other players, whose answers the test gives.
final class FakeExternalTorrent implements ExternalTorrent {
  FakeExternalTorrent({this.canServe = true});

  @override
  final bool canServe;

  /// What it was asked, in order: `serve` and `release`.
  final heard = <String>[];

  /// The links it was asked to serve, and whoever waits for each.
  final links = <String>[];

  /// The episode each of them was asked for.
  final episodes = <Episode?>[];
  final _asks = <Completer<TorrentAnswer>>[];

  @override
  Future<TorrentAnswer> serve(StreamResult link, {Episode? episode}) {
    heard.add('serve');
    links.add(link.url);
    episodes.add(episode);
    _asks.add(Completer());
    return _asks.last.future;
  }

  @override
  Future<void> release() async => heard.add('release');

  /// Answers the last that asked with [address].
  void answer(String address) =>
      _asks.last.complete(TorrentServed(Uri.parse(address)));

  /// Answers the last that asked that it isn't served, and why.
  void refuse(TorrentNotServed why) => _asks.last.complete(why);
}

/// Three streams of one add-on, and one of Nuvio's.
final firstStream = stremioStream(addonA, 'https://cdn.test/1.m3u8');
final secondStream = stremioStream(
  addonA,
  'https://cdn.test/2.m3u8',
  name: '720p',
);
final thirdStream = stremioStream(
  addonA,
  'https://cdn.test/3.m3u8',
  name: 'Auto',
);
final scraperStream = nuvioStream(scraperOne, 'https://n.test/1.m3u8');

/// The addresses of the links [launch] hands the player, in their order.
List<String> handedOver(PlayerLaunch launch) => [
  for (final stream in launch.preloadedStreams!) stream.url,
];

/// Keeps the listeners it has, so a test sees one left on it: the
/// player-up signal's stand-ins.
mixin KeepsListeners on ChangeNotifier {
  /// Its listeners, in the order they were added.
  final listeners = <VoidCallback>[];

  @override
  void addListener(VoidCallback listener) {
    listeners.add(listener);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners.remove(listener);
    super.removeListener(listener);
  }
}

/// A player-up signal that the test sets.
final class PlayerUp extends ValueNotifier<bool> with KeepsListeners {
  PlayerUp() : super(false);
}

/// The app's own player-up signal, keeping its listeners.
final class KeptPlayerPresence extends PlayerPresence with KeepsListeners {
  KeptPlayerPresence(super.onTop, super.pages);
}

/// Sends [uri] to the app as the platform sends a link: a
/// `pushRouteInformation` on `flutter/navigation`, as the route tests do.
Future<void> sendLink(WidgetTester tester, String uri) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

/// The page of [loaded], loaded, in a container of its own: its panels'
/// sources asked of [calls], debrid set as [config] says over [service], its
/// settings' first read waiting for [settingsRead] when given, the player
/// opened by [navigator], [up] the player-up signal when given, and the plays
/// sent to [otherPlayer], if there is one.
Future<HeldPage> loadedPage(
  LoadedTitle loaded, {
  required DebridConfig config,
  required FakeDebridService service,
  required FakeNavigator navigator,
  FakeSourcesCalls? calls,
  Future<void>? settingsRead,
  ValueListenable<bool>? up,
  OtherPlayer? otherPlayer,
  List<Override> more = const [],
}) => openPage(
  ProviderContainer.test(
    overrides: [
      ...titleOverrides(
        service: FakeTitleService(),
        views: Stream.value(targetOf(loaded).view),
        otherPlayer: otherPlayer,
      ),
      ...more,
      ...sourcesOverrides(calls ?? FakeSourcesCalls(nuvioActive: false)),
      ...debridOverrides(config, service, read: settingsRead),
      appNavigatorProvider.overrideWithValue(navigator),
      if (up != null) playerUpProvider.overrideWithValue(up),
    ],
  ),
  loaded,
);

/// Opens one more page in the app of [container], the page of [loaded] on the
/// route [route], and lets it load.
Future<HeldPage> openPage(
  ProviderContainer container,
  LoadedTitle loaded, {
  Object route = 'the route',
}) async {
  final titles = container.read(titleServiceProvider) as FakeTitleService;
  final page = HeldPage(
    container,
    TitlePageKey(targetOf(loaded).target, route),
  );
  await pumpEventQueue();
  titles.loads.last.answer(loaded);
  await pumpEventQueue();
  return page;
}

/// What the player's recorder wrote, kept in place of the store. Only
/// saveProgress is ever called, as in the player's own tests.
class StubHistory implements WatchHistory {
  int writes = 0;
  MultimediaItem? item;
  String? lastEpisodeUrl;
  int? season;
  int? episode;

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {
    writes++;
    this.item = item;
    this.lastEpisodeUrl = lastEpisodeUrl;
    this.season = season;
    this.episode = episode;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not needed: ${invocation.memberName}');
}

/// [launch] played as the player records it, by the player's own recorder over
/// a stub of the store: two minutes into an hour, forced, as a pause or the
/// screen's end writes; a live channel with no position, as the player records
/// one. Gives what it wrote, once.
StubHistory recordPlay(PlayerLaunch launch) {
  final stub = StubHistory();
  final recorder = PlaybackProgressRecorder(
    read: <T>(_) => stub as T,
    item: launch.item,
    episode: launch.episode,
    videoUrl: launch.videoUrl,
    token: 1,
  );
  if (launch.item.contentType == MultimediaContentType.livestream) {
    recorder.recordLivestream();
  } else {
    final wrote = recorder.record(
      const ProgressSample(
        position: Duration(minutes: 2),
        duration: Duration(hours: 1),
        token: 1,
      ),
      force: true,
    );
    expect(wrote, isTrue, reason: 'the recorder wrote the play');
  }
  expect(stub.writes, 1);
  return stub;
}
