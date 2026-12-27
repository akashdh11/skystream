/// What the player gives everything drawn in it, through its scoped providers:
/// one value for what there is to draw, and one object for what can be done.
library;

// These tests read the player's scoped providers from the scope the player's
// own widgets have, which is what the rule asks for.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/player/application/player_providers.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// Answers every question for links when the test says so.
class _Plugin extends SkyStreamProvider {
  final Completer<List<StreamResult>> links = Completer<List<StreamResult>>();

  @override
  String get name => 'Plugin';
  @override
  String get packageName => 'test.plugin';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) => links.future;
}

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// The providers as the widget keyed [key] has them.
  ProviderContainer scopeOf(WidgetTester tester, Key key) =>
      ProviderScope.containerOf(
        tester.element(find.byKey(key, skipOffstage: false)),
        listen: false,
      );
  PlayerViewState viewOf(WidgetTester tester) =>
      scopeOf(tester, PlayerKeys.video).read(playerViewStateProvider);

  testWidgets(
    'the scoped view state follows the screen from resolving to playing',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      expect(viewOf(tester).stage, PlayerStage.playing);
      expect(viewOf(tester).pictureUp, isFalse);
      expect(viewOf(tester).capabilities.form, PlayerFormFactor.tv);
      await sendFirstFrame(tester);
      expect(viewOf(tester).pictureUp, isTrue);
      expect(viewOf(tester).startup.playedRows, {0});
      expect(
        viewOf(tester),
        same(playerHooks(tester).debugSession.viewState.value),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Retry from the failed screen through the controller resolves again',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(state: 'error'));
      await settle(tester);
      await waitGone(tester);
      final scope = scopeOf(tester, PlayerKeys.startupView);
      expect(scope.read(playerViewStateProvider).stage, PlayerStage.failed);
      expect(scope.read(playerViewStateProvider).failure, isNotNull);
      final before = engineOpens().length;
      scope.read(playerControllerProvider).retry();
      expect(scope.read(playerViewStateProvider).stage, PlayerStage.resolving);
      expect(scope.read(playerViewStateProvider).failure, isNull);
      await settle(tester);
      expect(engineOpens(), hasLength(before + 1));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the next episode is named at once, and then whom its links are asked of',
    variant: texturePlatform,
    (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final episodes = [
        for (final n in [1, 2])
          Episode(
            name: 'Part $n',
            url: 'https://site.test/$n',
            season: 1,
            episode: n,
          ),
      ];
      late GatedDownloads downloads;
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Show',
          url: 'https://site.test/show',
          posterUrl: '',
          contentType: MultimediaContentType.series,
          episodes: episodes,
        ),
        episode: episodes.first,
        videoUrl: episodes.first.url,
        preloadedStreams: const [
          StreamResult(
            url: 'https://a.test/1.mkv',
            source: 'A',
            providerName: 'A',
          ),
        ],
        overrides: [
          activeProviderProvider.overrideWithValue(_Plugin()),
          downloadServiceProvider.overrideWith(
            (ref) => downloads = GatedDownloads(ref),
          ),
        ],
      );
      await sendFirstFrame(tester);
      expect(viewOf(tester).hasNext, isTrue);

      scopeOf(tester, PlayerKeys.video).read(playerControllerProvider).next();
      await tester.pump();
      // It looks on the disk first, and this disk is slow.
      expect(downloads.gate.isCompleted, isFalse);
      expect(viewOf(tester).episode, episodes.last);
      expect(viewOf(tester).hasPrevious, isTrue);
      expect(find.textContaining('Part 2'), findsOneWidget);

      downloads.gate.complete();
      await tester.pump();
      expect(viewOf(tester).startup.pluginName, 'Plugin');
      expect(find.text(l10n.playerGettingLinks('Plugin')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a report of the position is no news to whoever draws the view state',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);
      await settle(tester);
      var told = 0;
      final session = playerHooks(tester).debugSession;
      session.viewState.addListener(() => told++);
      for (var second = 2; second < 12; second++) {
        await sendEvent(
          tester,
          snapshot(position: second * 1000, duration: 5400000),
        );
      }
      expect(session.playback.value.position, const Duration(seconds: 11));
      expect(told, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a device that is known only after the player opened is told to it then',
    variant: texturePlatform,
    (tester) async {
      final profile = Completer<DeviceProfile>();
      await pumpPlayer(
        tester,
        overrides: [
          deviceProfileProvider.overrideWith((ref) => profile.future),
        ],
      );
      expect(viewOf(tester).capabilities.form, PlayerFormFactor.unknown);
      profile.complete(const DeviceProfile(isTv: true));
      await tester.pump();
      expect(viewOf(tester).capabilities.form, PlayerFormFactor.tv);
      expect(viewOf(tester).capabilities.backHidesChrome, isTrue);
      expect(playerHooks(tester).debugSession.form, PlayerFormFactor.tv);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    "a handset's window that grows into a tablet's is told after the frame",
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        profile: const DeviceProfile(),
        panelPhysicalSize: const Size(800, 400),
      );
      expect(viewOf(tester).capabilities.form, PlayerFormFactor.phone);
      tester.view.physicalSize = const Size(1200, 900);
      await tester.pump();
      await tester.pump();
      expect(viewOf(tester).capabilities.form, PlayerFormFactor.tablet);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the panel and the dial, which are routes of their own, have the same '
    'player',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);
      final player = scopeOf(tester, PlayerKeys.video);
      final PlayerUiController ui = player.read(playerUiControllerProvider);
      expect(ui.chrome, same(playerHooks(tester).debugChrome));

      await tester.tap(playerButton(PlayerStop.options));
      await settle(tester);
      final panel = scopeOf(tester, PlayerKeys.panel);
      expect(
        panel.read(playerSessionProvider),
        same(playerHooks(tester).debugSession),
      );
      expect(panel.read(playerUiControllerProvider), same(ui));
      expect(ui.sheetContext, isNotNull);
      await sendBack(tester);
      await settle(tester);
      expect(ui.sheetContext, isNull);

      await tester.tap(playerButton(PlayerStop.speed));
      await settle(tester);
      // The dial has no scope: it is handed what it shows and what it sets.
      final dial = find.byKey(PlayerKeys.sliderDialog);
      await tester.tap(find.descendant(of: dial, matching: find.text('1.5x')));
      await settle(tester);
      expect(speedsAsked().last, 1.5);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
