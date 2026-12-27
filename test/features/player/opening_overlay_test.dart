import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfTheme;
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, MultimediaItem, StreamResult;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_backdrop.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/fake_watch_tracker.dart';
import '../../support/memory_preferences.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// The startup gap this file exists for.
///
/// The screen reaches the playing stage while the engine still opens its source
/// and its surface is empty - many seconds on a cold source, forever on a dead
/// one. The video widget has to stay mounted through that
/// (nothing attaches otherwise), so an opaque overlay above it covers the gap.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  group('the opening overlay', () {
    testWidgets(
      'covers the video until the first frame lands',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(tester);

        expect(
          engineSurface,
          findsOneWidget,
          reason: 'the video has to stay mounted or the engine never attaches',
        );
        final overlay = find.byKey(openingOverlayKey);
        expect(
          overlay,
          findsOneWidget,
          reason: 'the source is open but no frame exists yet',
        );
        expect(
          tester.getSize(overlay),
          tvSize,
          reason: 'a gap the viewer can see through is the gap itself',
        );
        // The title's picture lies between the two, and this below both.
        final ground = find
            .descendant(
              of: find.byType(PlayerBackdrop),
              matching: find.byType(ColoredBox),
            )
            .first;
        expect(
          tester.widget<ColoredBox>(ground).color.a,
          1.0,
          reason: 'opaque, and by a plain colour rather than an effect layer',
        );
        expect(tester.getSize(ground), tvSize);
        expect(
          find.byKey(PlayerKeys.controls),
          findsNothing,
          reason: 'a seek bar over a black rectangle is the bug',
        );

        await sendFirstFrame(tester);

        expect(find.byKey(openingOverlayKey), findsNothing);
        expect(
          find.descendant(
            of: find.byType(PlayerBackdrop),
            matching: find.byType(ColoredBox),
          ),
          findsNothing,
          reason: 'on a TV nothing fades',
        );
        expect(
          find.byKey(PlayerKeys.controls),
          findsOneWidget,
          reason:
              'the chrome takes over the moment there is a picture behind it',
        );

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'a long source name never pushes the row status off a narrow screen',
      variant: texturePlatform,
      (tester) async {
        // A source name capped at a fixed width, plus the icon and the gaps,
        // leaves no room for the badge on a 320px phone and the Row overflows.
        // The name is Flexible instead.
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final longName = 'Provider ' * 40; // ~360 chars, wider than any phone
        final streams = [
          StreamResult(url: 'https://a.example/1.m3u8', source: longName),
          StreamResult(url: 'https://b.example/2.m3u8', source: longName),
        ];

        // Its own tree rather than pumpPlayer: the probe list only exists
        // while the race is running, and the frames that lay it out have to
        // be looked at one at a time.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesProvider.overrideWithValue(MemoryPreferences()),
              deviceProfileProvider.overrideWithValue(
                const AsyncValue.data(DeviceProfile(isTv: false)),
              ),
              deviceFactsProvider.overrideWithValue(
                const DeviceFacts(
                  isTv: false,
                  isDesktopOs: false,
                  osLowRamFlag: false,
                  is32BitUserland: false,
                  totalRamMb: 8192,
                ),
              ),
              playerSettingsProvider.overrideWithBuild(
                (_, _) => const PlayerSettings(),
              ),
              activeProviderProvider.overrideWithValue(null),
              historyRepositoryProvider.overrideWithValue(NoHistory()),
              watchTrackerProvider.overrideWithValue(FakeWatchTracker()),
            ],
            child: MaterialApp(
              // As in the app: a toast over the film is measured by it.
              theme: NfTheme.build(device: DeviceClass.phone),
              builder: aroundPages,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: PlayerScreen(
                item: MultimediaItem(
                  title: 'Channel One',
                  url: 'https://example.com/movie.mp4',
                  posterUrl: '',
                ),
                videoUrl: 'https://example.com/movie.mp4',
                preloadedStreams: streams,
              ),
            ),
          ),
        );

        var sawRows = false;
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
          if (find.byKey(PlayerKeys.startupRow(1)).evaluate().isNotEmpty) {
            sawRows = true;
          }
        }
        expect(
          sawRows,
          isTrue,
          reason:
              'the probe rows must have been laid out at 320px, or this '
              'test proves nothing',
        );

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('says which source is being opened', variant: texturePlatform, (
      tester,
    ) async {
      await pumpPlayer(tester);

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        openingRow(l10n),
        findsOneWidget,
        reason: 'nine sources failing over must not look like one hanging',
      );

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'selecting another row abandons the source and opens that one',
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

        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(
          find.textContaining(l10n.homeSlidePosition(1, 2)),
          findsOneWidget,
        );

        // No Skip any more: the list is the control, and a row is a choice.
        expect(find.text('Skip source'), findsNothing);
        await tester.tap(find.text('720p'));
        await settle(tester);

        expect(
          find.textContaining(l10n.homeSlidePosition(2, 2)),
          findsOneWidget,
          reason: 'the row the viewer selected is the one being opened',
        );
        expect(
          find.byKey(openingOverlayKey),
          findsOneWidget,
          reason: 'the next source has not produced a frame either',
        );

        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
