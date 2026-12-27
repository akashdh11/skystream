// What somebody asks for while the engine still opens the film anew for the last
// thing they asked for: on a slow line that takes some seconds, and the film has
// to go on where it was.
//
// Started as `files_test.dart` says.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/eye.dart';
import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

/// In kbit/s. The film has about 4500, so it takes a while until it plays at a
/// place of which nothing is there.
const _line = 6000;

extension on Rig {
  List<TrackInfo> get sounds => [
    for (final it in engine.tracks)
      if (it.ref.type == TrackType.audio) it,
  ];

  Future<void> choose(int sound) => engine.selectTrack(sounds[sound].ref);

  /// The film is open with [sound], and nothing of it has come yet.
  Future<void> waitsWith(int sound) async {
    await until(
      'it has opened with the sound $sound',
      () => sounds.elementAtOrNull(sound)?.selected ?? false,
    );
    await isOnItsWay();
  }

  Future<void> isOnItsWay() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    // Else the line is too fast, and the test looks at nothing.
    expect(plays, isFalse);
  }

  /// It goes on from [place]: what shows, and not only what the player says.
  Future<void> goesOnFrom(Duration place) async {
    await playsOn(seconds: 2);
    final shown = Eye.clock()!.place;
    debugPrint('ANEW from $place on: at ${this.place}, and $shown shows');
    expect(shown, closeToTime(place + _second * 3, _second * 3));
    expect(this.place, closeToTime(shown, _second));
    expect(failures, isEmpty);
  }
}

void main() {
  startDeviceTests();

  /// A film at 1:40, on a slow line.
  Future<Rig> playing(WidgetTester tester, String name) async {
    final origin = await Origin.start(name);
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('prog.mkv'), start: _second * 100);
    await rig.playsOn(seconds: 2);
    await origin.tell('rate', {'kbps': _line});
    return rig;
  }

  testWidgets('another sound: the last one counts', (tester) async {
    final rig = await playing(tester, 'twosounds');
    var place = rig.place;
    await rig.choose(1);
    await rig.waitsWith(1);
    await rig.choose(0);
    await rig.goesOnFrom(place);
    await rig.until('the first one is back', () => rig.sounds[0].selected);

    place = rig.place;
    await rig.choose(1);
    await rig.waitsWith(1);
    await rig.choose(0);
    await rig.choose(1);
    await rig.goesOnFrom(place);
    await Future<void>.delayed(_second);
    expect(rig.sounds[1].selected, isTrue);
  });

  testWidgets('another sound, in a pause', (tester) async {
    final rig = await playing(tester, 'pausedsounds');
    await rig.engine.pause();
    await rig.until('it is paused', () => rig.now.paused && rig.isReady);
    final place = rig.place;
    await rig.choose(1);
    await rig.waitsWith(1);
    // By now it is there.
    await Future<void>.delayed(_second * 6);
    await rig.choose(0);
    await rig.until('the first one is back', () => rig.sounds[0].selected);
    await rig.until('it stands there', () => rig.isReady);
    await rig.staysPaused(place);
    await rig.engine.play();
    await rig.goesOnFrom(place);
    expect(rig.sounds[0].selected, isTrue);
  });

  testWidgets('a delay behind another sound', (tester) async {
    final rig = await playing(tester, 'steps');
    final place = rig.place;
    await rig.choose(1);
    await rig.waitsWith(1);
    for (final ms in [50, 100]) {
      await rig.engine.setDelays(audio: Duration(milliseconds: ms));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await rig.isOnItsWay();
    }
    await rig.goesOnFrom(place);
    expect(rig.sounds[1].selected, isTrue);
  });

  testWidgets('ten seconds on, a pause, and the way out', (tester) async {
    final rig = await playing(tester, 'jumps');
    var place = rig.place;
    await rig.choose(1);
    await rig.waitsWith(1);
    place = rig.place + _second * 10;
    await rig.engine.seekTo(place);
    await rig.choose(0);
    await rig.goesOnFrom(place);
    expect(rig.sounds[0].selected, isTrue);

    place = rig.place;
    await rig.choose(1);
    await rig.waitsWith(1);
    await rig.engine.pause();
    await rig.isOnItsWay();
    await rig.engine.play();
    await rig.goesOnFrom(place);

    place = rig.place;
    await rig.choose(0);
    await rig.waitsWith(0);
    // The app keeps this one for the next time.
    expect(rig.place, closeToTime(place, _second));
  });

  testWidgets('another sound while a far jump loads', (tester) async {
    final rig = await playing(tester, 'farjump');
    await rig.engine.seekTo(_second * 400);
    await rig.isOnItsWay();
    await rig.choose(1);
    await rig.goesOnFrom(_second * 400);
    expect(rig.sounds[1].selected, isTrue);
  });
}
