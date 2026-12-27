// What a screen reader says while the film's own window shows the player: the
// app's window is hidden behind it then, and nothing drawn there can be read.

// These tests read the player's scoped providers from the scope the player's
// own widgets have, which is what the rule asks for.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Dialog, showDialog;
import 'package:nightfall/nightfall.dart' show DeviceClass, NfToast;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_player_mpv/osd.dart' show OsdTextMeasurer;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/film_window.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart'
    show SaidVolume;
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/features/player/presentation/osd/osd_speech.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show PlayerScreen;
import 'package:skystream/features/player/presentation/view_models/player_messages.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../../support/page_names.dart' show announced;
import '../../support/neutral_player_harness.dart';
import '../../vlc_screen_harness.dart';

final _l10n = AppLocalizationsEn();

const _kept = NfToast('Kept for later');

/// As on Windows, where all that is said in one go is one message.
void _test(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.windows),
);

/// The whole player, with a film in mpv's window.
Future<(FakePlayerEngine, OsdPlayerViewState)> _open(
  WidgetTester tester,
) async {
  final engine = FakePlayerEngine(
    capabilities: FakePlayerEngine.everything.copyWith(
      controlsDrawnByEngine: true,
      ownsWindow: true,
      pip: false,
    ),
  );
  await pumpPlayerOn(
    tester,
    engine,
    pushed: true,
    isTv: false,
    window: const Size(1440, 810),
    preloadedStreams: const [
      StreamResult(url: 'https://a.test/one.mkv', source: 'One'),
      StreamResult(url: 'https://a.test/two.mkv', source: 'Two'),
      StreamResult(url: 'https://a.test/three.mkv', source: 'Three'),
    ],
  );
  await settle(tester);
  engine.osd!.resize(const Size(1440, 810));
  await firstFrame(tester, engine);
  announced(tester);
  return (engine, tester.state<OsdPlayerViewState>(find.byType(OsdPlayerView)));
}

/// Minds the app's window, which is hidden behind the film's while [isAppAway].
class _Keeper implements FilmWindowKeeper {
  @override
  final ValueNotifier<bool> isAppAway = ValueNotifier(true);
  @override
  Future<bool> begin({String? title}) async => true;
  @override
  Future<void> leave() async => isAppAway.value = false;
  @override
  Future<void> settle() async {}
  @override
  ValueListenable<bool>? get staysOnTop => null;
  @override
  Future<void> toggleStayOnTop() async {}
  @override
  Future<bool> closeApp() async => true;
}

StartupModel _tries(StartupFacts facts) =>
    StartupModel.of(facts, AppLocalizationsEn(), device: DeviceClass.desktop);

void main() {
  setUpAll(OsdTextMeasurer.load);
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  group('a toast', () {
    _test('is said at once, and once', (tester) async {
      final (_, view) = await _open(tester);
      expect(view.toast(_kept), isTrue);
      await tester.idle();
      expect(announced(tester), ['Kept for later']);
      await tester.pump(const Duration(seconds: 5));
      expect(announced(tester), isEmpty);
      // Somebody has pressed the same thing again.
      expect(view.toast(_kept), isTrue);
      await tester.idle();
      expect(announced(tester), ['Kept for later']);
    });

    _test('that waited for the next film is said with it, and once', (
      tester,
    ) async {
      final (engine, view) = await _open(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      announced(tester);
      expect(view.toast(_kept), isTrue);
      await tester.idle();
      expect(announced(tester), isEmpty);
      await firstFrame(tester, engine);
      expect(announced(tester), ['Kept for later']);
      expect(view.debugToast, _kept);
      await tester.pump(const Duration(seconds: 5));
      expect(announced(tester), isEmpty);
    });

    _test("of the app's own window is the app's to say", (tester) async {
      final (engine, view) = await _open(tester);
      for (var i = 0; i < 3; i++) {
        engine.fail(FailureKind.source);
        await settle(tester);
      }
      announced(tester);
      expect(view.toast(_kept), isFalse);
      view.widget.controller.retry();
      await settle(tester);
      await firstFrame(tester, engine);
      expect(view.debugToast, _kept, reason: 'it is drawn again');
      expect(announced(tester), isEmpty);
    });
  });

  group('while a toast is read', () {
    // Half a second, and 0.4 s for each of its three words.
    const toEnd = Duration(milliseconds: 1700);
    const soon = Duration(milliseconds: 200);

    _test('the wheel waits, and a key ends that', (tester) async {
      final (engine, view) = await _open(tester);
      void louder() => view.film!.readout.say(const SaidVolume(60));
      view.toast(_kept);
      await tester.pump(soon);
      louder();
      await tester.pump(toEnd - soon * 2);
      expect(announced(tester), [_kept.message]);
      await tester.pump(soon);
      expect(announced(tester), ['Volume: 60%']);

      await tester.pump(toEnd);
      view.toast(_kept);
      await tester.pump(soon);
      for (var i = 0; i < 2; i++) {
        engine.osd!.press('RIGHT');
        await tester.pump(soon);
      }
      expect(announced(tester), [_kept.message]);
      final place = view.film!.seekBar.value.spoken(_l10n);
      await tester.pump(soon * 2);
      expect(announced(tester), ['${_l10n.playerForwardSeconds(20)}\n$place']);
    });

    _test('the button that a key goes to is said at once', (tester) async {
      final (engine, view) = await _open(tester);
      view.toast(_kept);
      await tester.pump(soon);
      engine.osd!.press('TAB');
      await tester.pump(const Duration(milliseconds: 40));
      expect(announced(tester), [_kept.message, 'Back']);
    });

    _test('what goes with its film is never said', (tester) async {
      final (engine, view) = await _open(tester);
      view.toast(_kept);
      await tester.pump(soon);
      engine.osd!
        ..press('RIGHT')
        ..press('SPACE');
      await tester.pump(soon);
      // Not for the jump: nothing here can play it.
      engine.fail(FailureKind.unsupported);
      await settle(tester);
      await tester.pump(toEnd);
      await firstFrame(tester, engine);
      await tester.pump(toEnd);
      expect(announced(tester), [_kept.message, 'Trying Two']);
    });
  });

  _test('the film is heard for as long as its window shows it', (tester) async {
    final (engine, _) = await _open(tester);
    final osd = engine.osd!..press('TAB');
    await tester.pump(const Duration(seconds: 1));
    expect(announced(tester), ['Back']);
    osd.press('m');
    await tester.pump(const Duration(milliseconds: 100));
    engine.fail(FailureKind.source);
    await settle(tester);
    expect(announced(tester), ['Trying Two']);
  });

  group('between two videos', () {
    _test('what is tried is said once, and nothing as it plays', (
      tester,
    ) async {
      final (engine, _) = await _open(tester);
      for (final next in ['Two', 'Three']) {
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(announced(tester), ['Trying $next']);
        await tester.pump(const Duration(seconds: 3));
        expect(announced(tester), isEmpty);
      }
      await firstFrame(tester, engine);
      await tester.pump(const Duration(seconds: 1));
      expect(announced(tester), isEmpty);
    });

    _test('the source before is tried again, and why, in one message', (
      tester,
    ) async {
      final (engine, view) = await _open(tester);
      view.widget.controller.pickSource(1, onTrial: true);
      await settle(tester);
      expect(announced(tester), ['Trying Two']);
      await firstFrame(tester, engine);
      expect(view.film, isNotNull);
      engine.fail(FailureKind.source);
      await settle(tester);
      final why = describePlayerNotice(_l10n, const SourceRestoredNotice());
      expect(announced(tester), ['$why\nTrying One']);
    });

    _test('nothing of it is said while a dialog holds the film', (
      tester,
    ) async {
      final (_, view) = await _open(tester);
      ProviderScope.containerOf(tester.element(find.byType(PlayerScreen)))
              .read(filmWindowProvider)!
              .value!
              .keeper =
          _Keeper();
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(PlayerScreen)),
          builder: (_) => const Dialog(child: Text('A site asks')),
        ),
      );
      await settle(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('A site asks'), findsOneWidget);
      expect(view.film, isNull, reason: 'the film waits behind it');
      expect(announced(tester), isNot(contains(startsWith('Trying'))));
    });

    _test('the app says itself why nothing plays', (tester) async {
      final (engine, _) = await _open(tester);
      for (var i = 0; i < 2; i++) {
        engine.fail(FailureKind.source);
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
      }
      announced(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(announced(tester), isEmpty);
    });

    _test("nothing of it is heard from the app's hidden window", (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final (engine, _) = await _open(tester);
      ProviderScope.containerOf(tester.element(find.byType(PlayerScreen)))
              .read(filmWindowProvider)!
              .value!
              .keeper =
          _Keeper();
      final tried = find.semantics.byLabel('Trying Two');
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(find.text('Trying Two'), findsOneWidget);
      expect(tried, findsNothing);
      // Where the app's window is in front, it is the one that is heard.
      for (var i = 0; i < 2; i++) {
        engine.fail(FailureKind.source);
        await settle(tester);
      }
      expect(
        find.semantics.byPredicate(
          (node) => node.getSemanticsData().flagsCollection.isLiveRegion,
        ),
        findsAny,
      );
      semantics.dispose();
    });

    _test('no number that runs is said', (tester) async {
      final heard = <String>[];
      final speech = OsdSpeech(say: heard.add, back: () => 'Back');
      const rows = [
        StartupRow(label: 'One', reachability: SourceReachability.reachable),
      ];
      const opens = StartupFacts(rows: rows, sourceName: 'One');
      speech.tries(_tries(opens));
      expect(heard, ['Trying One']);
      for (var peers = 1; peers < 5; peers++) {
        speech.tries(
          _tries(
            StartupFacts(rows: rows, sourceName: 'One', detail: '$peers peers'),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
      }
      speech.tries(_tries(opens));
      expect(heard, ['Trying One']);
    });
  });
}
