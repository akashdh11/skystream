// The developer page's controller and the file picker: the state says whether
// a picker is open and no second one is asked for meanwhile; a picker that is
// cancelled, that fails or that outlives the page leaves the controller as it
// should; and the controller waits for the player to close.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/developer/application/dev_file_picker.dart';
import 'package:skystream/features/developer/application/dev_play_controller.dart';

import 'support/fakes.dart';

const _clip = PickedDevFile(name: 'clip.mkv', path: '/sdcard/clip.mkv');

void main() {
  late FakeNavigator nav;
  late ProviderContainer c;
  late ProviderSubscription<bool> screen;

  void mount(FakePicker picker) {
    nav = FakeNavigator();
    c = ProviderContainer(
      overrides: [
        appNavigatorProvider.overrideWithValue(nav),
        devFilePickerProvider.overrideWithValue(picker),
      ],
    );
    addTearDown(c.dispose);
    // What the screen does: watches the state.
    screen = c.listen(devPlayControllerProvider, (_, _) {});
  }

  DevPlayController controller() => c.read(devPlayControllerProvider.notifier);
  bool busy() => c.read(devPlayControllerProvider);

  test('busy while a picker is open, and no second picker meanwhile', () async {
    final picker = FakePicker()..gate = Completer<PickedDevFile?>();
    mount(picker);
    expect(busy(), isFalse);
    final first = controller().playLocalVideo(title: 'A title');
    expect(busy(), isTrue, reason: 'busy from the moment the picker opens');
    // A second tap, or the other row, while the picker is open.
    await controller().playLocalVideo(title: 'A title');
    await controller().playTorrentFile(title: 'A title');
    expect(picker.asked, [true], reason: 'one picker, the first');
    picker.gate!.complete(_clip);
    await first;
    expect(busy(), isFalse);
    expect(nav.launches.single.videoUrl, '/sdcard/clip.mkv');
  });

  test('a cancelled picker clears the state, and the next request asks '
      'again', () async {
    final picker = FakePicker()..gate = Completer<PickedDevFile?>();
    mount(picker);
    final run = controller().playTorrentFile(title: 'A title');
    expect(busy(), isTrue);
    picker.gate!.complete(null);
    await run;
    expect(busy(), isFalse);
    // The next request is not taken for a second one.
    await controller().playLocalVideo(title: 'A title');
    expect(picker.asked, [false, true]);
  });

  test(
    'a picker that fails clears the state and passes the error on',
    () async {
      final picker = FakePicker()..error = StateError('already_active');
      mount(picker);
      await expectLater(
        controller().playLocalVideo(title: 'A title'),
        throwsA(isA<StateError>()),
      );
      expect(busy(), isFalse);
      expect(nav.launches, isEmpty);
    },
  );

  test('a screen that went while the picker was open gets no player', () async {
    final picker = FakePicker()..gate = Completer<PickedDevFile?>();
    mount(picker);
    final run = controller().playLocalVideo(title: 'A title');
    screen.close(); // the page is popped, and nothing watches the controller
    await c.pump();
    picker.gate!.complete(_clip);
    await run; // no error from the disposed controller
    expect(nav.launches, isEmpty);
  });

  test('the controller waits for the player after a file, whichever the '
      'picker: it is done when the player closes', () async {
    for (final play in [
      (DevPlayController c) => c.playLocalVideo(title: 'A title'),
      (DevPlayController c) => c.playTorrentFile(title: 'A title'),
    ]) {
      mount(FakePicker(_clip));
      nav.gate = Completer<void>();
      var done = false;
      final run = play(controller()).then((_) => done = true);
      await pumpEventQueue();
      expect(nav.launches, hasLength(1), reason: 'the player is open');
      expect(done, isFalse, reason: 'and the controller waits for it');
      nav.gate!.complete();
      await run;
      expect(done, isTrue);
    }
  });
}
