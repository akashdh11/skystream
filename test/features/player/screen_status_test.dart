import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// What the screen says while the engine is not showing a picture.
///
/// Every case here used to be silent: a failover's reason was overwritten by
/// the source name in the same synchronous run, an advance left the outgoing
/// episode's last frame up under a play glyph for the whole resolve, a dropped
/// live feed did the same for its two-second wait. Each one read as a hang. A feed
/// keeps that frame again today, with a word over it, and for seconds only.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  testWidgets(
    'a failover says why the last source was given up on',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        // Bare paths, so the resolver's health probe answers without a socket.
        preloadedStreams: [
          const StreamResult(
            url: '/sources/alpha.mkv',
            source: '1080p',
            providerName: 'Alpha',
          ),
          const StreamResult(
            url: '/sources/beta.mkv',
            source: '720p',
            providerName: 'Beta',
          ),
        ],
      );
      final l10n = await english();

      // The first source dies before it ever plays.
      await sendEvent(tester, snapshot(state: 'error'));
      await settle(tester);

      expect(find.textContaining(l10n.homeSlidePosition(2, 2)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(PlayerKeys.startupRow(0)),
          matching: find.textContaining(
            toBeginningOfSentenceCase(l10n.playerReasonPlaybackError),
          ),
        ),
        findsOneWidget,
        reason:
            'the reason stands in the row of the source it belongs to: the '
            'line above the list now names the next one',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  /// A two-episode series playing its first, with the disk lookup that opens
  /// every advance held shut so the screen can be looked at mid-advance.
  ///
  /// Hands back a getter: the service is built the first time the advance
  /// reads it, which is after this returns.
  Future<GatedDownloads Function()> pumpShow(WidgetTester tester) async {
    final first = Episode(
      name: 'One',
      url: 'https://example.com/e1.mp4',
      season: 1,
      episode: 1,
    );
    final second = Episode(
      name: 'Two',
      url: 'https://example.com/e2.mp4',
      season: 1,
      episode: 2,
    );
    final show = MultimediaItem(
      title: 'Show',
      url: 'https://example.com/show',
      posterUrl: '',
      contentType: MultimediaContentType.series,
      episodes: [first, second],
      provider: 'Remote',
    );
    late GatedDownloads downloads;
    await pumpPlayer(
      tester,
      item: show,
      episode: first,
      videoUrl: first.url,
      overrides: [
        downloadServiceProvider.overrideWith(
          (ref) => downloads = GatedDownloads(ref),
        ),
      ],
    );
    await sendFirstFrame(tester);
    expect(find.byKey(openingOverlayKey), findsNothing);
    expect(find.byKey(PlayerKeys.controls), findsOneWidget);
    return () => downloads;
  }

  testWidgets(
    'advancing covers the outgoing episode while the next one resolves',
    variant: texturePlatform,
    (tester) async {
      final downloads = await pumpShow(tester);
      final l10n = await english();

      // A minute from the end and then end of media. The near-end position
      // is load-bearing: an ending with no numbers behind it is a truncated
      // stream, and the screen fails such a source over rather than
      // advancing on it.
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));

      expect(
        find.byKey(openingOverlayKey),
        findsOneWidget,
        reason:
            'the outgoing episode\'s last frame under a play glyph, for as '
            'long as the next one takes to resolve, is the bug',
      );
      expect(find.byKey(PlayerKeys.controls), findsNothing);
      expect(find.text(l10n.loading), findsOneWidget);

      downloads().gate.complete();
      await settle(tester);

      expect(
        openingRow(l10n),
        findsOneWidget,
        reason: 'the chain went on to open the next episode',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Next while playing is not undone by the episode being left',
    variant: texturePlatform,
    (tester) async {
      final downloads = await pumpShow(tester);
      final l10n = await english();

      // Not tapped: how the button is pressed is for the tests of the bars.
      filmControls(tester).press(PlayerStop.next);
      await tester.pump();
      expect(find.byKey(openingOverlayKey), findsOneWidget);

      // The outgoing engine has not been told to stop and is still ticking.
      await sendEvent(tester, snapshot(position: 3000));

      expect(
        find.byKey(openingOverlayKey),
        findsOneWidget,
        reason:
            'a tick from the episode being left is not the next episode\'s '
            'first frame; taken for one, the overlay came off and the chrome '
            'remounted over a picture about to be replaced',
      );

      downloads().gate.complete();
      await settle(tester);
      expect(openingRow(l10n), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a dropped live feed says it is reconnecting while it waits',
    variant: texturePlatform,
    (tester) async {
      final channel = MultimediaItem(
        title: 'News',
        url: 'https://example.com/live.m3u8',
        posterUrl: '',
        contentType: MultimediaContentType.livestream,
        provider: 'Remote',
      );
      await pumpPlayer(tester, item: channel, videoUrl: channel.url);
      await sendFirstFrame(tester);
      expect(find.byKey(openingOverlayKey), findsNothing);
      final l10n = await english();

      await sendEvent(tester, snapshot(state: 'ended'));

      // Over its last picture, where the engine can keep one: it is back in a
      // moment, as a rule.
      expect(find.byKey(openingOverlayKey), findsNothing);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expect(
        find.byKey(PlayerKeys.endedCard),
        findsNothing,
        reason:
            'a live feed has no end. Reaching one means the stream dropped, '
            'and "you have finished" over a channel that is coming back is '
            'the one thing the ended card must never say',
      );

      // The reopen delay, then the open itself.
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);

      expect(engineOpens(), hasLength(2), reason: 'the feed was reopened');
      expect(find.byKey(openingOverlayKey), findsNothing);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
