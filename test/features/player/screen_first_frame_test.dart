import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// The bars come up over a video's first frame, as Android's own player does,
/// and hide by themselves a few seconds into playback. A screen reader user
/// depends on it: with the bars down the player has no controls to find.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  final film = MultimediaItem(
    title: 'The Matrix',
    url: 'https://example.com/matrix',
    posterUrl: '',
    provider: 'Remote',
  );

  testWidgets(
    'the controls come up over the first frame',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, item: film, videoUrl: film.url);
      await sendFirstFrame(tester);

      expect(chromeShown(tester), isTrue);
    },
  );

  testWidgets(
    "the controls come back over the next source's first frame, with the remote "
    'on play/pause',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        // Bare paths, so the resolver's health probe answers without a socket.
        preloadedStreams: const [
          StreamResult(
            url: '/sources/alpha.mkv',
            source: '1080p',
            providerName: 'Alpha',
          ),
          StreamResult(
            url: '/sources/beta.mkv',
            source: '720p',
            providerName: 'Beta',
          ),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 6000));
      await tester.pump(const Duration(seconds: 4));
      expect(chromeShown(tester), isFalse, reason: 'gone a few seconds in');

      // No engine plays the source, so the next one has its turn, and its first
      // picture is a new picture. The same source, opened again by itself, brings
      // nothing up.
      int played() => engineOpens().where((open) => open.plays).length;
      final before = played();
      cannotPlay();
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 10 && played() == before; i++) {
        await settle(tester);
      }
      expect(played(), before + 1);
      expect(engineOpens().last.url, contains('beta'));
      await sendEvent(tester, snapshot(position: 9000));
      await sendEvent(tester, snapshot(position: 9500));

      expect(chromeShown(tester), isTrue);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'player-play-pause',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final (isTv, labels) in [
    // A remote has a Back button of its own.
    (true, ['Pause', 'Options']),
    (false, ['Back', 'Pause', 'Options']),
  ]) {
    testWidgets(
      'a screen reader finds the controls on the first frame of '
      '${isTv ? 'a television' : 'a phone'}',
      variant: texturePlatform,
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final semantics = tester.ensureSemantics();

        await pumpPlayer(tester, item: film, videoUrl: film.url, isTv: isTv);
        await sendFirstFrame(tester);
        await tester.pump(const Duration(milliseconds: 400));

        for (final label in labels) {
          expect(find.semantics.byLabel(label), findsOne, reason: label);
        }
        semantics.dispose();
      },
    );
  }
}
