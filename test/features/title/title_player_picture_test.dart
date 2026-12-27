// A player goes on from the title's page (the owner, 27 December 2026: from a
// title's page into its film everything stays where it is): every play of the page
// hands over the title's picture and the box it lies in, in each window, and its
// logo, and none where the page shows none. Every address is synthetic.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkKind, NfArtwork;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadId, DownloadedCopy;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;

import '../../support/app_golden.dart';
import '../../support/fake_title_downloads.dart';
import 'support/page_view_support.dart';
import 'support/play_fakes.dart' show handedOver;
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart' show letLand;

const _art = 'https://img.test/back.png';
const _poster = 'https://img.test/poster.png';
const _logo = 'https://img.test/logo.png';
const _asked = {'Referer': 'https://site.test/'};
const _file = '/media/Films/saved.mkv';
const _play = 'title-play';

LoadedTitle _pictured(LoadedTitle title) => LoadedTitle(
  title.item.copyWith(bannerUrl: _art, headers: _asked),
  title.origin,
);

final _bare = skyLoaded(title: 'Glass Harbor');
final _film = _pictured(_bare);
final _series = _pictured(
  skyLoaded(
    title: 'Hollow Peak',
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 30),
  ),
);

/// The windows that a title's page lies in differently.
const _windows = <String, (FormFactorPreset, Size?)>{
  'a phone': (FormFactorPreset.phonePortrait, null),
  'a phone on its side': (FormFactorPreset.phoneLandscape, null),
  'a tablet': (FormFactorPreset.tabletPortrait, null),
  'a tablet on its side': (FormFactorPreset.tabletLandscape, null),
  'a computer': (FormFactorPreset.desktop, null),
  'a wide computer': (FormFactorPreset.desktop, Size(1920, 1080)),
  'a computer wider than the picture': (
    FormFactorPreset.desktop,
    Size(3440, 1440),
  ),
  'a TV': (FormFactorPreset.tv, null),
};

/// Where [picture] says it lies.
Rect _boxOf(LaunchPicture picture) =>
    Rect.fromLTWH(picture.left, picture.top, picture.width, picture.height);

/// The page's own [url], as it is drawn.
Finder _drawn(String url) =>
    find.byWidgetPredicate((it) => it is NfArtwork && it.url == url);

/// Presses [stop] with what the device has.
Future<void> _press(
  WidgetTester tester,
  String stop, {
  bool isTv = false,
}) async {
  if (isTv) {
    expect(focusedStopId(), stop);
    await press(tester, 'O');
  } else {
    await tester.tap(findStop(stop));
  }
  await letLand(tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final MapEntry(key: where, value: (preset, window))
      in _windows.entries) {
    for (final direction in TextDirection.values) {
      testWidgets(
        '$where, ${direction.name}: Play hands over the picture where '
        'it lies, and what it is asked with',
        (tester) async {
          for (final title in [_film, _series]) {
            final page = await openTitle(
              tester,
              title,
              preset: preset,
              window: window,
              locale: direction == TextDirection.rtl
                  ? const Locale('ar')
                  : null,
            );
            await letLand(tester);
            await page.land();
            await _press(tester, _play, isTv: preset == FormFactorPreset.tv);
            final picture = page.navigator.launches.single.picture!;
            expect(picture.url, _art);
            expect(picture.headers, _asked);
            expect(picture.isPoster, isFalse);
            expect(_boxOf(picture), tester.getRect(_drawn(_art)));
            final drawn = tester.widget<NfArtwork>(_drawn(_art));
            expect(
              (drawn.fit, drawn.alignment, drawn.decodeScale, drawn.kind),
              (BoxFit.cover, Alignment.center, 1, ArtworkKind.backdrop),
              reason: 'as the player draws it',
            );
          }
        },
      );
    }

    testWidgets('$where: a poster in its place is said to be one', (
      tester,
    ) async {
      final film = LoadedTitle(
        _bare.item.copyWith(posterUrl: _poster),
        _bare.origin,
      );
      final page = await openTitle(
        tester,
        film,
        preset: preset,
        window: window,
      );
      await letLand(tester);
      await page.land();
      await _press(tester, _play, isTv: preset == FormFactorPreset.tv);
      final picture = page.navigator.launches.single.picture;
      if (preset == FormFactorPreset.phonePortrait) {
        // It stands beside the title's words there, as a small one.
        expect(picture, isNull);
        return;
      }
      expect(picture!.url, _poster);
      expect(picture.isPoster, isTrue);
      expect(_boxOf(picture), tester.getRect(_drawn(_poster)));
      expect(
        tester.widget<NfArtwork>(_drawn(_poster)).alignment,
        Alignment.topCenter,
      );
    });
  }

  testWidgets(
    'a title without a picture hands over none, and so does one whose '
    'picture failed',
    (tester) async {
      final bare = await openTitle(tester, _bare);
      await letLand(tester);
      await bare.land();
      await _press(tester, _play);
      expect(bare.navigator.launches.single.picture, isNull);

      final page = await openTitle(tester, _film);
      await letLand(tester);
      await page.land();
      await page.pictures.refuse(tester, _art);
      await _press(tester, _play);
      expect(page.navigator.launches.single.picture, isNull);
    },
  );

  for (final MapEntry(key: where, value: (preset, window))
      in _windows.entries) {
    testWidgets('$where: the logo goes along once the page has drawn it, with '
        'the width that it was fetched for', (tester) async {
      final isTv = preset == FormFactorPreset.tv;
      final film = LoadedTitle(
        _film.item.copyWith(logoUrl: _logo),
        _film.origin,
      );
      Future<LaunchLogo?> played(
        Future<void> Function(OpenPage page) first,
      ) async {
        final page = await openTitle(
          tester,
          film,
          preset: preset,
          window: window,
        );
        await letLand(tester);
        await page.land();
        await first(page);
        await _press(tester, _play, isTv: isTv);
        return page.navigator.launches.single.logo;
      }

      expect(await played((_) async {}), isNull, reason: 'on its way');
      expect(
        await played((page) => page.pictures.refuse(tester, _logo)),
        isNull,
        reason: 'it failed',
      );
      late double wide;
      final logo = await played((page) async {
        await page.pictures.give(tester, _logo, size: const Size(500, 200));
        wide = tester.getSize(_drawn(_logo)).width;
      });
      expect(logo!.url, _logo);
      expect(logo.headers, _asked);
      expect(logo.shape, moreOrLessEquals(2.5, epsilon: .02));
      expect(logo.width, moreOrLessEquals(wide, epsilon: .5));
    });
  }

  testWidgets(
    'a page that is scrolled hands it over from where it is, and none '
    'once it is gone',
    (tester) async {
      final page = await openTitle(tester, _series);
      await letLand(tester);
      await page.land();
      final whole = tester.getRect(_drawn(_art));
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;

      scroll.jumpTo(120);
      await tester.pump();
      await tester.tap(findStop('title-episode-1-1'));
      await letLand(tester);
      expect(
        _boxOf(page.navigator.launches.last.picture!),
        whole.shift(const Offset(0, -120)),
      );

      scroll.jumpTo(whole.height * .8);
      await tester.pump();
      await tester.tap(findStop('title-episode-1-2'));
      await letLand(tester);
      expect(page.navigator.launches, hasLength(2));
      expect(page.navigator.launches.last.picture, isNull);
    },
  );

  testWidgets('a saved copy, and a link picked in the panel, go on from the '
      'picture too', (tester) async {
    final saved = await openTitle(
      tester,
      _film,
      downloads: FakeTitleDownloads()
        ..save(
          DownloadId.of(playedItemOf(_film), null),
          const DownloadedCopy(path: _file),
        ),
    );
    await letLand(tester);
    await saved.land();
    await _press(tester, _play);
    final launch = saved.navigator.launches.single;
    expect(handedOver(launch), [_file]);
    expect(launch.picture!.url, _art);

    final film = _pictured(stremioLoaded());
    final page = await openTitle(
      tester,
      film,
      prepare: (page) => page.own
        ..own = cinema
        ..addons = 1,
    );
    await tester.pump();
    await page.land();
    page.own.asks.lastWhere((ask) => ask.runs).answer([
      stremioStream(cinema, 'https://cdn.test/own.m3u8'),
    ]);
    await letLand(tester);
    await _press(tester, _play);
    final picked = page.navigator.launches.single;
    expect(handedOver(picked), ['https://cdn.test/own.m3u8']);
    expect(_boxOf(picked.picture!), tester.getRect(_drawn(_art)));
  });
}
