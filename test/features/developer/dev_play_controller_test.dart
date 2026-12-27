// Task 1E-3: the developer page's controller builds the launches that v2's
// Developer Options built, and opens the player through the app's one gate. It
// opens none while a player is up or opens (1E Rulings 46 and 61; plan 4A, Task
// 4A-4).
import 'dart:async' show Completer, unawaited;

import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem, PlayerLaunch;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/common/playback/player_gate.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/developer/application/dev_file_picker.dart';
import 'package:skystream/features/developer/application/dev_play_controller.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:talker/talker.dart' show LogLevel;

import 'support/fakes.dart';

final _l10n = AppLocalizationsEn();

/// The page's requests that were refused, in the app's log, oldest first.
List<String> _refusals() => [
  for (final entry in talker.history)
    if (entry.logLevel == LogLevel.info)
      if (entry.message case final String message
          when message.startsWith('Developer page: ignored'))
        message,
];

void main() {
  late FakeNavigator nav;
  // [up] stands for the app's answer to whether the player is up; without it
  // the seam's own default answers.
  ProviderContainer container(FakePicker picker, {ValueListenable<bool>? up}) {
    nav = FakeNavigator();
    final c = ProviderContainer(
      overrides: [
        appNavigatorProvider.overrideWithValue(nav),
        devFilePickerProvider.overrideWithValue(picker),
        if (up != null) playerUpProvider.overrideWithValue(up),
      ],
    );
    addTearDown(c.dispose);
    c.listen(
      devPlayControllerProvider,
      (_, _) {},
    ); // kept alive across the awaits, as the screen keeps it
    return c;
  }

  test('a local video plays as v2 built it', () async {
    final picker = FakePicker(
      const PickedDevFile(name: 'clip.mkv', path: '/sdcard/clip.mkv'),
    );
    await container(picker)
        .read(devPlayControllerProvider.notifier)
        .playLocalVideo(title: 'A title');
    final l = nav.launches.single;
    expect(picker.asked, [true]);
    expect(
      (l.videoUrl, l.item.title, l.item.url, l.item.posterUrl, l.item.provider),
      ('/sdcard/clip.mkv', 'clip.mkv', '/sdcard/clip.mkv', '', 'Local'),
    );
    expect(l.item.episodes!.single.name, 'clip.mkv');
    expect(l.episode, isNull);
    expect(l.preloadedStreams, isNull);
  });
  test('a URL is titled by its last path segment, else the fallback', () async {
    final c = container(FakePicker(null))
        .read(devPlayControllerProvider.notifier);
    await c.playUrl(
      'https://host/films/movie.m3u8',
      fallbackTitle: _l10n.networkStream,
    );
    await c.playUrl(
      'magnet:?xt=urn:btih:abc',
      fallbackTitle: _l10n.networkStream,
    );
    await c.playUrl('', fallbackTitle: _l10n.networkStream);
    expect(nav.launches.map((l) => l.item.title), [
      'movie.m3u8',
      _l10n.networkStream,
    ]);
  });
  test(
    'a torrent file picks any file; a cancelled picker opens nothing',
    () async {
      final picker = FakePicker(
        const PickedDevFile(name: 'show.torrent', path: '/d/show.torrent'),
      );
      await container(picker)
          .read(devPlayControllerProvider.notifier)
          .playTorrentFile(title: 'A title');
      expect(picker.asked, [false]);
      expect(nav.launches.single.item.provider, 'Torrent');
      await container(FakePicker(null))
          .read(devPlayControllerProvider.notifier)
          .playTorrentFile(title: 'A title');
      expect(nav.launches, isEmpty);
    },
  );

  // A second player is a second engine, which a TV stick may not
  // survive: a request made while a player is up, or opens, opens nothing, and
  // says so in the log, as v2's launcher did (1E Rulings 46 and 61).
  group('one player at a time', () {
    setUp(() {
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      // The refusals go to the app's log, whose console is debugPrint here:
      // kept out of the run's output (1E's e27). These are plain tests, which
      // flutter_test does not check the debug variables of, so a tear-down
      // puts it back.
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = printing);
    });

    test('no request plays: no file is asked for, nothing opens, and each '
        'refusal is logged', () async {
      final up = ValueNotifier<bool>(true);
      addTearDown(up.dispose);
      final picker = FakePicker(
        const PickedDevFile(name: 'clip.mkv', path: '/sdcard/clip.mkv'),
      );
      final c = container(
        picker,
        up: up,
      ).read(devPlayControllerProvider.notifier);
      await c.playLocalVideo(title: 'A title');
      await c.playTorrentFile(title: 'A title');
      await c.playUrl(
        'https://host/films/movie.m3u8',
        fallbackTitle: _l10n.networkStream,
      );
      expect(picker.asked, isEmpty);
      expect(nav.launches, isEmpty);
      expect(_refusals(), hasLength(3));
    });

    test('it is read as the player would open: a player that comes up while '
        'the picker is open keeps the picked file from playing', () async {
      final up = ValueNotifier<bool>(false);
      addTearDown(up.dispose);
      final picker = FakePicker()..gate = Completer<PickedDevFile?>();
      final c = container(
        picker,
        up: up,
      ).read(devPlayControllerProvider.notifier);
      final playing = c.playLocalVideo(title: 'A title');
      up.value = true;
      picker.gate!.complete(
        const PickedDevFile(name: 'clip.mkv', path: '/sdcard/clip.mkv'),
      );
      await playing;
      expect(picker.asked, [true]);
      expect(nav.launches, isEmpty);
      expect(_refusals(), hasLength(1));
    });

    /// A link typed on the page of [c].
    Future<void> link(DevPlayController c) => c.playUrl(
      'https://host/films/movie.m3u8',
      fallbackTitle: _l10n.networkStream,
    );

    /// Asks for a player as another page of [c]'s app does, through its gate.
    Future<void> fromAnotherPage(ProviderContainer c) => c
        .read(playerGateProvider)
        .open(
          (by: 'Another page', what: 'a play request'),
          page: CallScope(),
          prepare: (_) => PlayerLaunch(
            item: MultimediaItem(title: 't', url: 'u', posterUrl: ''),
            videoUrl: 'u',
          ),
        );

    // A player opens from the press until it is up, and one gate knows of
    // every opening: a link typed in that time would open a second beside it
    // (4A-4's review).
    test('nor does a request play while a player opens, for another page or '
        'for this one', () async {
      final picker = FakePicker(
        const PickedDevFile(name: 'clip.mkv', path: '/sdcard/clip.mkv'),
      );
      final app = container(picker);
      final c = app.read(devPlayControllerProvider.notifier);
      nav.gate = Completer<void>();
      unawaited(fromAnotherPage(app));
      expect(nav.launches, hasLength(1));
      await c.playLocalVideo(title: 'A title');
      await c.playTorrentFile(title: 'A title');
      await link(c);
      expect(picker.asked, isEmpty);
      expect(nav.launches, hasLength(1));
      const refusal =
          'Developer page: ignored a play request while a player opens';
      expect(_refusals(), [refusal, refusal, refusal]);

      // That one has closed: a link plays, and one typed again doesn't.
      nav.gate!.complete();
      await pumpEventQueue();
      nav.gate = Completer<void>();
      unawaited(link(c));
      unawaited(link(c));
      expect(nav.launches, hasLength(2));
      expect(_refusals(), hasLength(4));
    });

    test('a page that goes while its player opens holds no other page '
        'back', () async {
      final app = container(FakePicker(null));
      nav.gate = Completer<void>();
      unawaited(link(app.read(devPlayControllerProvider.notifier)));
      expect(nav.launches, hasLength(1));
      app.invalidate(devPlayControllerProvider); // its controller ends
      unawaited(fromAnotherPage(app));
      expect(nav.launches, hasLength(2));
    });

    test('until the app says otherwise no player is up, and a request '
        'plays', () async {
      final c = container(FakePicker(null));
      expect(c.read(playerUpProvider).value, isFalse);
      await c
          .read(devPlayControllerProvider.notifier)
          .playUrl(
            'https://host/films/movie.m3u8',
            fallbackTitle: _l10n.networkStream,
          );
      expect(nav.launches, hasLength(1));
      expect(_refusals(), isEmpty);
    });
  });
}
