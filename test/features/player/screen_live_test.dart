import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfFocusRing;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart' show MaterialUiFinders;
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart'
    show StartupModel;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/fake_watch_tracker.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// A store that has every title ten minutes in, of ninety.
class _TenMinutesIn extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => episode == null
      ? (positionMs: 600000, durationMs: 5400000, updatedAtMs: 0)
      : null;
}

/// What the scrubber says on the real screen while the engine has not named a
/// length, and once it has.
///
/// The harness's default snapshot is `duration: 0, isSeekable: true`, as in the
/// first beat of any film. So the LIVE pill needs a verdict: the app's, from
/// the item and URL, or the engine's, which arrives as `isLive: true` with
/// `isSeekable: false`.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  testWidgets(
    'a movie with no length yet reads --:--, then the clock, then LIVE only '
    'when the engine says so',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        // A real length is what starts scrobbling, and the other screen
        // tests never send one; the tracker would otherwise read a sync
        // manager whose services are not stood up here.
        overrides: [watchTrackerProvider.overrideWithValue(FakeWatchTracker())],
      );
      final l10n = await english();

      await sendFirstFrame(tester);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
      expect(
        find.text(l10n.live),
        findsNothing,
        reason: 'a length that has not arrived is not a live verdict',
      );
      expect(find.text('0:01 / --:--'), findsOneWidget);

      await sendEvent(tester, snapshot(position: 1999, duration: 5400000));
      expect(find.text('0:01 / 1:30:00'), findsOneWidget);
      expect(find.text(l10n.live), findsNothing);

      await sendEvent(tester, <String, Object?>{
        ...snapshot(position: 2500),
        'isSeekable': false,
        'isLive': true,
      });
      expect(find.text(l10n.live), findsOneWidget);
      expect(find.textContaining('--:--'), findsNothing);

      // A playing film holds the stall watchdog; leave it paused.
      await sendEvent(tester, snapshot(state: 'paused', position: 2500));
    },
  );

  // Spec section 8: seeking in a live window. The steps are pressed as keys:
  // in a widget test the screen lays out for the host, a desktop, which has
  // no step buttons, and every step - a button, Left and Right, a double tap -
  // goes through the same `_seekBy`.
  group('a live window', () {
    MultimediaItem channel(String url) => MultimediaItem(
      title: 'Channel',
      url: url,
      posterUrl: '',
      provider: 'Remote',
      contentType: MultimediaContentType.livestream,
    );

    const windowLength = 120000;

    /// Where the window began, by the last [inWindow].
    late double windowStart;

    /// Live HLS 4,000 s into its own timeline, [fraction] of the way through
    /// a two-minute window.
    Map<String, Object?> inWindow(double fraction, {int position = 4000000}) {
      windowStart = position - windowLength * fraction;
      return <String, Object?>{
        ...snapshot(position: position, duration: windowLength),
        'positionFraction': fraction,
      };
    }

    /// How far into the window each seek went.
    List<double> fractionsSent() => [
      for (final place in placesSought()) (place - windowStart) / windowLength,
    ];

    Future<void> stepBack(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
    }

    testWidgets(
      'on a television, Left steps back in it',
      variant: texturePlatform,
      (tester) async {
        const url = 'https://example.com/live/index.m3u8';
        await pumpPlayer(tester, item: channel(url), videoUrl: url);
        await sendEvent(tester, inWindow(0.5));
        // The first picture raises the bars, and while they are up the arrows
        // move focus; once they hide, Left and Right seek, as on demand.
        await tester.pump(const Duration(seconds: 4));

        await stepBack(tester);

        expect(fractionsSent().single, closeTo(0.5 - 10 / 120, 1e-6));
        await sendEvent(tester, <String, Object?>{
          ...inWindow(0.42),
          'state': 'paused',
        });
      },
    );

    // Review Focus 4: a feed that reports no window keeps today's controls.
    testWidgets(
      'a feed with no window does not step, until one arrives',
      variant: texturePlatform,
      (tester) async {
        const url = 'https://example.com/live.ts';
        await pumpPlayer(
          tester,
          item: channel(url),
          videoUrl: url,
          isTv: false,
        );
        final l10n = await english();
        await sendEvent(tester, <String, Object?>{
          ...snapshot(position: 2500),
          'isSeekable': false,
          'isLive': true,
        });

        await stepBack(tester);
        expect(find.text(l10n.live), findsOneWidget);
        expect(placesSought(), isEmpty);

        await sendEvent(tester, inWindow(0.5));
        await stepBack(tester);
        expect(fractionsSent(), hasLength(1));

        await sendEvent(tester, <String, Object?>{
          ...inWindow(0.42),
          'state': 'paused',
        });
      },
    );

    // The Android TV run of P1 Part 1: Right from play/pause reaches LIVE, but
    // the pill drew only InkWell's faint default overlay, where every other
    // player button draws the white ring, so a remote could not see it.
    testWidgets(
      'on a television, LIVE draws the remote\'s focus ring',
      variant: texturePlatform,
      (tester) async {
        final l10n = await english();
        const url = 'https://example.com/live/manifest.mpd';
        await pumpPlayer(tester, item: channel(url), videoUrl: url);
        await sendEvent(tester, inWindow(0.5));
        await revealPlayerControls(tester);
        // An arrow counts from then on.
        await tester.pump(StartupModel.settles);
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowRight,
          platform: 'android',
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(filmControls(tester).focus.at, PlayerStop.goLive);

        final ring = find.descendant(
          of: find.byMaterialTooltip(l10n.playerGoLive),
          matching: find.byType(NfFocusRing),
        );
        expect(tester.widget<NfFocusRing>(ring).visible, isTrue);

        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  // An address can look live and be a film's: `/live/` in it is enough. The
  // place goes along with every open, live or not, and a live channel comes
  // with none.
  group('where it opens', () {
    const looksLive = 'https://a.test/live/index.m3u8';

    int? lastStart() => engineOpens().last.at;

    testWidgets(
      'a film at a live-looking address opens at its place',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          preloadedStreams: const [StreamResult(url: looksLive, source: 'A')],
          overrides: [
            historyRepositoryProvider.overrideWithValue(_TenMinutesIn()),
          ],
        );
        expect(lastStart(), 600000);
      },
    );

    testWidgets(
      'and is failed over to at its place',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          preloadedStreams: const [
            StreamResult(url: 'https://b.test/film.mp4', source: 'B'),
            StreamResult(url: looksLive, source: 'A'),
          ],
          overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
        );
        await sendFirstFrame(tester);
        await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
        await sendEvent(tester, snapshot(state: 'error'));
        await settle(tester);
        await waitGone(tester);
        expect(engineOpens().last.url, looksLive);
        expect(lastStart(), 120000);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'a live channel opens at none, whatever is stored',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          item: MultimediaItem(
            title: 'Channel',
            url: looksLive,
            posterUrl: '',
            provider: 'Remote',
            contentType: MultimediaContentType.livestream,
          ),
          videoUrl: looksLive,
          overrides: [
            historyRepositoryProvider.overrideWithValue(_TenMinutesIn()),
          ],
        );
        expect(lastStart(), isNull);
      },
    );
  });
}
