/// Back, the lock and the bars, with no screen around them. What a viewer sees
/// of it is in `screen_back_test.dart` and `player_lock_test.dart`.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;

/// A picture that plays, on [form].
PlayerViewState _playingOn(PlayerFormFactor form) => PlayerViewState.initial(
  item: MultimediaItem(title: 't', url: 'u', posterUrl: ''),
  capabilities: PlayerCapabilities.resolve(
    platform: TargetPlatform.android,
    form: form,
    obeysOrientationRequests: false,
  ),
).copyWith(stage: PlayerStage.playing, pictureUp: true);

void main() {
  // Widget tests for their clock alone.
  late PlayerUiController ui;
  late bool waits;
  setUp(() {
    waits = false;
    ui = PlayerUiController(isPlaying: () => true, isWaiting: () => waits);
  });
  final tv = _playingOn(PlayerFormFactor.tv);
  final phone = _playingOn(PlayerFormFactor.phone);

  testWidgets('on a television Back puts the bars away before it leaves', (
    tester,
  ) async {
    expect(ui.chromeMode.value, ChromeMode.full);
    expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.chromeHidden);
    expect(ui.chromeMode.value, ChromeMode.hidden);
    expect(
      ui.back(fromChrome: false, view: tv),
      PlayerBackStep.swallowed,
      reason: 'the 300 ms echo',
    );
    await tester.pump(const Duration(milliseconds: 301));
    expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.leave);
    ui.dispose();
  });

  testWidgets('whatever holds the bars, and none of it brings them back', (
    tester,
  ) async {
    ui.chrome.poke(hold: true);
    expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.chromeHidden);
    expect(ui.chromeMode.value, ChromeMode.hidden);
    ui.chrome.release();
    await tester.pump(const Duration(seconds: 1));
    expect(ui.chromeMode.value, ChromeMode.hidden);
    expect(ui.chrome.isHeld, isFalse);
    expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.leave);
    ui.dispose();
  });

  testWidgets('it leaves at once where there are no bars to put away', (
    tester,
  ) async {
    expect(ui.back(fromChrome: false, view: phone), PlayerBackStep.leave);
    expect(ui.back(fromChrome: true, view: tv), PlayerBackStep.leave);
    for (final view in [
      tv.copyWith(stage: PlayerStage.failed),
      tv.copyWith(ended: EndedKind.finished),
      tv.copyWith(inPip: true),
    ]) {
      expect(ui.back(fromChrome: false, view: view), PlayerBackStep.leave);
    }
    expect(ui.chrome.value, isTrue);
    // The page beside Apple's small window has its bars.
    expect(
      ui.back(
        fromChrome: false,
        view: tv.copyWith(inPip: true, pipBeside: true),
      ),
      PlayerBackStep.chromeHidden,
    );
    ui.dispose();
  });

  testWidgets('the bars stay while the picture is in a window beside the app', (
    tester,
  ) async {
    ui.chrome.dismiss();
    ui.onPipBeside(on: true);
    ui.onPipBeside(on: true);
    expect(ui.chromeMode.value, ChromeMode.full);
    await tester.pump(const Duration(minutes: 1));
    expect(ui.chromeMode.value, ChromeMode.full);
    ui.onPipBeside(on: false);
    expect(ui.chrome.isHeld, isFalse);
    await tester.pump(const Duration(seconds: 4));
    expect(ui.chromeMode.value, ChromeMode.hidden);
    ui.dispose();
  });

  testWidgets(
    'Back closes who stands beside the film, once, and the lock does',
    (tester) async {
      ui.onPartyBeside(up: true);
      expect(
        ui.back(fromChrome: false, view: phone),
        PlayerBackStep.overlayClosed,
      );
      expect(ui.partyBeside.value, isFalse);
      expect(
        ui.back(fromChrome: false, view: phone),
        PlayerBackStep.swallowed,
        reason: 'the same press again',
      );
      await tester.pump(const Duration(milliseconds: 301));

      ui.onPartyBeside(up: true);
      expect(ui.back(fromChrome: true, view: phone), PlayerBackStep.leave);
      ui.locked.value = true;
      expect(ui.partyBeside.value, isFalse);
      ui.dispose();
    },
  );

  testWidgets('a locked screen takes two presses, and the lock goes with the '
      'second', (tester) async {
    ui.locked.value = true;
    expect(ui.back(fromChrome: false, view: phone), PlayerBackStep.swallowed);
    await tester.pump(const Duration(milliseconds: 301));
    expect(ui.locked.value, isTrue);
    expect(ui.back(fromChrome: false, view: phone), PlayerBackStep.leave);
    expect(ui.locked.value, isFalse);

    // Too late for a second press.
    ui.locked.value = true;
    expect(ui.back(fromChrome: false, view: phone), PlayerBackStep.swallowed);
    await tester.pump(const Duration(milliseconds: 2001));
    expect(ui.back(fromChrome: false, view: phone), PlayerBackStep.swallowed);
    ui.dispose();
  });

  testWidgets('a seek with the bars down brings the seek bar alone, for three '
      'seconds after the last one', (tester) async {
    ui.chrome.toggle();
    ui.showSeekBar();
    expect(ui.chromeMode.value, ChromeMode.seekBar);
    expect(ui.chrome.value, isFalse);
    await tester.pump(const Duration(seconds: 2));
    ui.showSeekBar();
    await tester.pump(const Duration(seconds: 2));
    expect(ui.chromeMode.value, ChromeMode.seekBar);
    await tester.pump(const Duration(seconds: 1));
    expect(ui.chromeMode.value, ChromeMode.hidden);

    ui.showSeekBar();
    ui.chrome.poke();
    expect(ui.chromeMode.value, ChromeMode.full);
    ui.showSeekBar();
    expect(ui.chromeMode.value, ChromeMode.full);
    await tester.pump(const Duration(seconds: 3));
    expect(ui.chromeMode.value, ChromeMode.hidden, reason: 'and not twice');
    ui.dispose();
  });

  testWidgets('what is up stays up while the film waits for its data', (
    tester,
  ) async {
    for (final (up, mode) in [
      (() => ui.chrome.poke(), ChromeMode.full),
      (() => ui.showSeekBar(), ChromeMode.seekBar),
    ]) {
      ui.chrome.dismiss();
      up();
      waits = true;
      await tester.pump(const Duration(seconds: 25));
      expect(ui.chromeMode.value, mode);
      waits = false;
      await tester.pump(const Duration(seconds: 3));
      expect(ui.chromeMode.value, ChromeMode.hidden);

      // It brings nothing up, and Back puts away what is.
      waits = true;
      await tester.pump(const Duration(seconds: 25));
      expect(ui.chromeMode.value, ChromeMode.hidden);
      up();
      expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.chromeHidden);
      await tester.pump(const Duration(seconds: 25));
      expect(ui.chromeMode.value, ChromeMode.hidden);
      waits = false;
    }
    ui.dispose();
  });

  testWidgets('nothing of the bars is drawn behind the lock or beside the '
      'panel', (tester) async {
    expect(ui.shown.value, ChromeMode.full);
    ui.onPanel(up: true);
    expect(ui.shown.value, ChromeMode.hidden);
    ui.onPanel(up: false);
    expect(ui.shown.value, ChromeMode.full);
    expect(ui.unlockUp.value, isFalse);
    ui.locked.value = true;
    expect(ui.shown.value, ChromeMode.hidden);
    expect(ui.chromeMode.value, ChromeMode.full);
    expect(ui.unlockUp.value, isTrue, reason: 'the chip is up instead');
    ui.chrome.toggle();
    expect(ui.unlockUp.value, isFalse);
    ui.locked.value = false;
    ui.showSeekBar();
    expect(ui.shown.value, ChromeMode.seekBar);
    ui.dispose();
  });

  testWidgets('Back puts the lone seek bar away before it leaves', (
    tester,
  ) async {
    ui.chrome.toggle();
    ui.showSeekBar();
    expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.chromeHidden);
    expect(ui.chromeMode.value, ChromeMode.hidden);
    expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.swallowed);
    await tester.pump(const Duration(milliseconds: 301));
    expect(ui.back(fromChrome: false, view: tv), PlayerBackStep.leave);
    ui.dispose();
    ui.showSeekBar();
  });
}
