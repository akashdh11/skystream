// The developer page's controller and a link: what the launch of a link holds,
// how a link is titled, that a link is trimmed and a blank one refused as v2's
// dialog did, and that the controller waits for the player to close.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/developer/application/dev_file_picker.dart';
import 'package:skystream/features/developer/application/dev_play_controller.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'support/fakes.dart';

final _l10n = AppLocalizationsEn();

void main() {
  late FakeNavigator nav;
  late DevPlayController controller;

  setUp(() {
    nav = FakeNavigator();
    final c = ProviderContainer(
      overrides: [
        appNavigatorProvider.overrideWithValue(nav),
        devFilePickerProvider.overrideWithValue(FakePicker()),
      ],
    );
    addTearDown(c.dispose);
    c.listen(devPlayControllerProvider, (_, _) {}); // what the screen does
    controller = c.read(devPlayControllerProvider.notifier);
  });

  Future<void> play(String link) =>
      controller.playUrl(link, fallbackTitle: _l10n.networkStream);

  test('a link is launched as typed: its query and fragment kept, one '
      'episode at the same address, no poster', () async {
    const link = 'https://host/films/movie.m3u8?token=1#t';
    await play(link);
    final l = nav.launches.single;
    final e = l.item.episodes!.single;
    expect((l.videoUrl, l.item.url, e.url), (link, link, link));
    expect((l.item.posterUrl, e.posterUrl), ('', ''));
    expect(
      (l.item.title, e.name),
      ('movie.m3u8', 'movie.m3u8'),
      reason: 'titled by the last segment of the path, not of the query',
    );
  });

  test('a link with no name in it takes the fallback title', () async {
    for (final link in [
      'https://host', // no path
      'https://host/films/', // a folder
      'http://[::1', // not a URI at all
    ]) {
      await play(link);
    }
    expect(nav.launches.map((l) => (l.item.title, l.videoUrl)), [
      (_l10n.networkStream, 'https://host'),
      (_l10n.networkStream, 'https://host/films/'),
      (_l10n.networkStream, 'http://[::1'),
    ]);
    // A path is titled by its file, a link or not.
    await play('/sdcard/Movies/clip.mkv');
    expect(nav.launches.last.item.title, 'clip.mkv');
  });

  test('a padded link opens the trimmed one, as v2 took it', () async {
    for (final padded in [
      '  https://host/a.mp4 ',
      'https://host/b.mp4\n',
      '\thttp://host/c.mp4\r\n',
    ]) {
      await play(padded);
    }
    expect(
      nav.launches.map(
        (l) =>
            (l.videoUrl, l.item.url, l.item.episodes!.single.url, l.item.title),
      ),
      [
        (
          'https://host/a.mp4',
          'https://host/a.mp4',
          'https://host/a.mp4',
          'a.mp4',
        ),
        (
          'https://host/b.mp4',
          'https://host/b.mp4',
          'https://host/b.mp4',
          'b.mp4',
        ),
        (
          'http://host/c.mp4',
          'http://host/c.mp4',
          'http://host/c.mp4',
          'c.mp4',
        ),
      ],
    );
  });

  test('a blank answer, spaces or a newline alone, opens nothing', () async {
    for (final blank in ['', '   ', '\n', '\r\n\t ']) {
      await play(blank);
    }
    expect(nav.launches, isEmpty);
  });

  test('the controller waits for the player: it is done when the player '
      'closes', () async {
    nav.gate = Completer<void>();
    var done = false;
    final run = play('https://host/a.mp4').then((_) => done = true);
    await pumpEventQueue();
    expect(nav.launches, hasLength(1), reason: 'the player is open');
    expect(done, isFalse, reason: 'and the controller waits for it');
    nav.gate!.complete();
    await run;
    expect(done, isTrue);
  });
}
