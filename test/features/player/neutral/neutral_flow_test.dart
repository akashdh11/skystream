// From the opening page into the film: what stands on both has one place, and
// the title's picture stays until the film has one.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfArtwork, NfSpinner;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/providers/device_info_provider.dart'
    show DeviceProfile;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_page_name.dart';
import 'package:skystream/features/player/presentation/screen/startup_words.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _links = [
  StreamResult(url: 'https://a.example/film.mp4', source: 'Nimbus 1080p'),
  StreamResult(url: 'https://b.example/film.mp4', source: 'Drift 720p'),
];

final _film = MultimediaItem(
  title: 'Hollow Peak',
  url: 'https://example.com/movie.mp4',
  posterUrl: '',
  bannerUrl: 'https://art.example/wide.jpg',
);

void main() {
  late FakePlayerEngine engine;
  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  final name = find.byType(PlayerPageName);

  for (final (what, platform, profile, window, inset) in const [
    (
      'a phone on its side',
      TargetPlatform.android,
      DeviceProfile(),
      Size(844, 390),
      EdgeInsets.only(left: 40),
    ),
    (
      'an upright phone',
      TargetPlatform.android,
      DeviceProfile(),
      Size(390, 844),
      EdgeInsets.only(top: 32),
    ),
    (
      'a tablet',
      TargetPlatform.android,
      DeviceProfile(isTablet: true),
      Size(1194, 834),
      EdgeInsets.only(top: 24),
    ),
    (
      'a computer',
      TargetPlatform.macOS,
      DeviceProfile(isDesktopOS: true),
      Size(1440, 810),
      EdgeInsets.zero,
    ),
    (
      'a small window of a computer',
      TargetPlatform.macOS,
      DeviceProfile(isDesktopOS: true),
      Size(700, 440),
      EdgeInsets.zero,
    ),
    (
      'a TV',
      TargetPlatform.android,
      DeviceProfile(isTv: true),
      Size(960, 540),
      EdgeInsets.zero,
    ),
  ]) {
    testWidgets("Back doesn't move on $what", (tester) async {
      final padding = FakeViewPadding(left: inset.left, top: inset.top);
      tester.view
        ..viewPadding = padding
        ..padding = padding;
      await pumpPlayerOn(
        tester,
        engine,
        item: _film,
        preloadedStreams: _links,
        isTv: profile.isTv,
        profile: profile,
        window: window,
      );
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
      expect(find.byType(NfArtwork), findsOneWidget);
      // It turns on the row that opens, and on the line that names it.
      final turns = find.byType(NfSpinner);
      expect(turns, findsNWidgets(2));
      for (final place in [
        find.byKey(PlayerKeys.startupRow(0)),
        find.byType(StartupWords),
      ]) {
        expect(find.descendant(of: place, matching: turns), findsOneWidget);
      }
      expect(name, findsOneWidget);
      final back = profile.isTv
          ? null
          : tester.getRect(find.byKey(PlayerKeys.startupBack));
      if (back != null) {
        // The middle of the app's own bar: that of Back on a title's page.
        final low = window.width < 600 && window.height >= 480;
        expect(back.center.dy, inset.top + (low ? 28 : 52));
      }

      // The system's bars go as the film comes.
      tester.view
        ..viewPadding = FakeViewPadding(left: inset.left)
        ..padding = FakeViewPadding(left: inset.left);
      await firstFrame(tester, engine);
      playerHooks(tester).debugChrome.poke();
      await settle(tester);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(name, findsOneWidget);
      if (back != null) {
        expect(tester.getRect(find.byKey(PlayerKeys.backButton)), back);
      }
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(NfArtwork), findsNothing);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets("it is the one of the title's page, where that has shown one", (
    tester,
  ) async {
    const picture = LaunchPicture(
      url: 'https://art.example/page.jpg',
      left: 0,
      top: 0,
      width: 960,
      height: 400,
    );
    await pumpPlayerOn(
      tester,
      engine,
      item: _film,
      picture: picture,
      preloadedStreams: _links,
      isTv: false,
    );
    expect(tester.widget<NfArtwork>(find.byType(NfArtwork)).url, picture.url);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets("the title's picture is there until the film has one", (
    tester,
  ) async {
    await pumpPlayerOn(
      tester,
      engine,
      item: _film,
      preloadedStreams: _links,
      isTv: false,
    );
    final art = find.byType(NfArtwork);
    expect(art, findsOneWidget);
    // It is opened, and there is no picture yet.
    await tester.pump(const Duration(seconds: 5));
    expect(art, findsOneWidget);

    await report(tester, engine);
    await tester.pump(const Duration(milliseconds: 60));
    expect(art, findsOneWidget, reason: 'it fades into the film');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(art, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
