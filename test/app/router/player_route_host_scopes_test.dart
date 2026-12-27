// What the player route host gives the player and what stays the app's: the
// view's metrics beside the app's text scale and accessibility, the app's own
// Navigator, ScaffoldMessenger, Overlay and ProviderScope, the app's one focus
// rule and its strategy, which no player changes, and the one player built for
// a host's life. The player the router builds by default is here too.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, InputModality, InputModalityScope, NfSpinner, NfTheme;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        LaunchLogo,
        LaunchPicture,
        MultimediaItem,
        PlayerLaunch,
        StreamResult;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press, pumpNf;
import 'package:skystream/app/router/player_route_host.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';

import 'support/player_host_harness.dart';

/// A stand-in player that counts the States it is given.
class _Player extends StatefulWidget {
  const _Player(this.states);
  final List<int> states;
  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  @override
  void initState() {
    super.initState();
    widget.states.add(widget.states.length);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// Opens the host from its page: with the Select key, or with a touch.
Future<void> _open(WidgetTester tester, {bool byTouch = false}) async {
  if (byTouch) {
    await tester.tap(find.text('open'));
  } else {
    await press(tester, 'O');
  }
  await tester.pumpAndSettle();
}

void main() {
  group('what the host gives the player', () {
    testWidgets(
      'the view\'s size, padding and insets replace the app\'s; the app\'s text scale and accessibility stay',
      (tester) async {
        late BuildContext c;
        // What the system bars and the keyboard take of the view, in physical
        // pixels.
        tester.view
          ..padding = const FakeViewPadding(top: 60)
          ..viewPadding = const FakeViewPadding(top: 60)
          ..viewInsets = const FakeViewPadding(bottom: 200);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetViewInsets);
        await pumpHost(
          tester,
          seen: (x) => c = x,
          // What a shell or the text scaling has made of the metrics above the
          // route: its own padding and insets, a text scale and the
          // accessibility switches the platform does not have.
          app: (d) => d.copyWith(
            padding: const EdgeInsets.only(top: 48, bottom: 20),
            viewPadding: EdgeInsets.zero,
            viewInsets: EdgeInsets.zero,
            textScaler: const TextScaler.linear(1.5),
            disableAnimations: true,
            boldText: true,
          ),
        );
        await _open(tester);
        final density = tester.view.devicePixelRatio;
        expect(MediaQuery.sizeOf(c), tester.view.physicalSize / density);
        expect(MediaQuery.paddingOf(c), EdgeInsets.only(top: 60 / density));
        expect(MediaQuery.viewPaddingOf(c), EdgeInsets.only(top: 60 / density));
        expect(
          MediaQuery.viewInsetsOf(c),
          EdgeInsets.only(bottom: 200 / density),
        );
        expect(MediaQuery.textScalerOf(c).scale(10), 15);
        expect(MediaQuery.disableAnimationsOf(c), isTrue);
        expect(MediaQuery.boldTextOf(c), isTrue);
      },
    );
    test('the default player is PlayerScreen, opened with everything the launch holds', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final launch = PlayerLaunch(
        item: MultimediaItem(
          title: 'Show',
          url: 'https://example.com/show',
          posterUrl: '',
          provider: 'Remote',
        ),
        videoUrl: 'a-token-and-not-a-url',
        episode: Episode(name: 'E1', url: 'https://example.com/e1'),
        preloadedStreams: const [
          StreamResult(url: 'https://example.com/s.m3u8', source: 'Mirror'),
        ],
        isPicked: true,
        isSavedCopy: true,
        moreEpisodes: true,
        picture: const LaunchPicture(
          url: 'https://art.example/show.jpg',
          left: 0,
          top: 0,
          width: 390,
          height: 220,
        ),
        logo: const LaunchLogo(
          url: 'https://art.example/show.png',
          width: 300,
          shape: 2.5,
        ),
      );
      final screen =
          container.read(playerScreenBuilderProvider)(launch) as PlayerScreen;
      expect(screen.item, same(launch.item));
      expect(screen.videoUrl, 'a-token-and-not-a-url');
      expect(screen.episode, same(launch.episode));
      expect(screen.preloadedStreams, same(launch.preloadedStreams));
      expect(screen.isPicked, isTrue);
      expect(screen.isSavedCopy, isTrue);
      expect(screen.moreEpisodes, isTrue);
      expect(screen.picture, same(launch.picture));
      expect(screen.logo, same(launch.logo));
    });
  });

  group('what the host leaves to the app', () {
    testWidgets(
      'the player has the app\'s Navigator, ScaffoldMessenger, Overlay and ProviderScope; the host adds none',
      (tester) async {
        late BuildContext c;
        await pumpHost(tester, seen: (x) => c = x);
        await _open(tester);
        // The home page is under the player, still built.
        final home = tester.element(find.text('open', skipOffstage: false));
        expect(Navigator.of(c), same(Navigator.of(home)));
        expect(ScaffoldMessenger.of(c), same(ScaffoldMessenger.of(home)));
        expect(Overlay.of(c), same(Overlay.of(home)));
        expect(
          ProviderScope.containerOf(c),
          same(ProviderScope.containerOf(home)),
        );
      },
    );
  });

  group('the focus rule', () {
    testWidgets(
      'opened by a touch it starts hidden, and what shows focus in the app shows it in the player',
      (tester) async {
        late BuildContext c;
        await pumpHost(
          tester,
          seen: (x) => c = x,
          preset: FormFactorPreset.desktop,
        );
        await _open(tester, byTouch: true);
        expect(InputModality.of(c).focusVisible, isFalse);
        // As a menu of the app does, which no key told the scope of.
        InputModalityScope.revealFocus(c);
        await tester.pump();
        expect(InputModality.of(c).focusVisible, isTrue);
      },
    );
    testWidgets(
      'a key pressed while the host waits: the player is built showing focus',
      (tester) async {
        final ready = Completer<void>();
        late BuildContext c;
        await pumpHost(
          tester,
          seen: (x) => c = x,
          preset: FormFactorPreset.desktop,
          overrides: [
            playerDataReadyProvider.overrideWith((ref) => ready.future),
          ],
        );
        // A touch opens the host while the data is pending: the app hides focus.
        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(NfSpinner), findsOneWidget, reason: 'waiting');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        ready.complete();
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(InputModality.of(c).focusVisible, isTrue);
      },
    );
    testWidgets('no player changes the strategy, as it comes or as it goes', (
      tester,
    ) async {
      late BuildContext c;
      await pumpHost(
        tester,
        seen: (x) => c = x,
        preset: FormFactorPreset.desktop,
      );
      // The framework's own record of the last input says touch from now on.
      // The app then shows focus without a key that the framework saw, so the
      // two disagree, as they do for a remote whose keys the framework
      // discards: a strategy given back to the framework would show.
      await _open(tester, byTouch: true);
      InputModalityScope.revealFocus(c);
      await tester.pump();
      final changes = <FocusHighlightMode>[];
      FocusManager.instance.addHighlightModeListener(changes.add);
      addTearDown(
        () => FocusManager.instance.removeHighlightModeListener(changes.add),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
    });
  });

  group('a player that is built once', () {
    testWidgets(
      'a rebuild of the host, or new data under it, builds nothing again',
      (tester) async {
        final states = <int>[];
        var built = 0;
        await pumpNf(
          tester,
          PlayerRouteHost(launch: hostLaunch),
          above: hostScope([
            playerScreenBuilderProvider.overrideWithValue((l) {
              built++;
              return _Player(states);
            }),
          ]),
          preset: FormFactorPreset.desktop,
          theme: NfTheme.build(device: DeviceClass.desktop),
          localizationsDelegates: hostL10n.delegates,
          supportedLocales: hostL10n.locales,
        );
        await tester.pump();
        await tester.pump();
        expect([built, states.length], [1, 1]);

        Future<void> expectUntouched(String after) async {
          expect([built, states.length], [1, 1], reason: after);
          expect(find.byType(_Player), findsOneWidget, reason: after);
        }

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        await expectUntouched('after a change of the focus modality');
        // The data provider is computed again, with the data it had still there.
        ProviderScope.containerOf(tester.element(find.byType(PlayerRouteHost)))
            .invalidate(playerDataReadyProvider);
        await tester.pump();
        await tester.pump();
        await expectUntouched('after the data provider was computed again');
        tester.element(find.byType(PlayerRouteHost)).markNeedsBuild();
        await tester.pump();
        await expectUntouched('after the host was rebuilt');
      },
    );
  });
}
