import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/sound_return.dart';

import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';

/// The outputs of a computer as mpv lists them.
List<Object> outputs(List<String> names) => [
  {'name': 'auto', 'description': 'Autoselect device'},
  for (final name in names) {'name': name, 'description': name},
];

void main() {
  group('a slow mpv:', () => soundTests(isQuick: false));
  group('a quick mpv:', () => soundTests(isQuick: true));
}

void soundTests({required bool isQuick}) {
  const television = 'wasapi/{television}';

  void withFilm(void Function(EngineUnderTest it) body) =>
      EngineUnderTest.run(isQuick: isQuick, (it) {
        it
          ..play(film)
          ..tell((fake) => fake.change('current-ao', 'wasapi'))
          ..pass(seconds(1));
        body(it);
      });

  int timesOpened(EngineUnderTest it) =>
      it.fake.commandNames.where((name) => name == 'ao-reload').length;

  test('nobody looks for outputs while there is one', () {
    withFilm((it) {
      it.pass(seconds(20));
      expect(it.fake.observed, isNot(contains(SoundReturn.devices)));
      expect(timesOpened(it), 0);
    });
  });

  test('the sound is back when its output is', () {
    withFilm((it) {
      it
        ..tell((fake) => fake.change('current-ao', 'null'))
        ..tell((fake) => fake.change(SoundReturn.devices, outputs([])))
        ..pass(seconds(20));
      expect(it.fake.observed, contains(SoundReturn.devices));
      expect(timesOpened(it), 0);
      it
        ..tell(
          (fake) => fake.change(SoundReturn.devices, outputs([television])),
        )
        ..pass(seconds(0.3));
      expect(timesOpened(it), 1);
      it
        ..tell((fake) => fake.change('current-ao', 'wasapi'))
        ..pass(seconds(20));
      expect(timesOpened(it), 1);
    });
  });

  test('an output that is told of too early is tried twice more, in a pause, '
      'too', () {
    withFilm((it) {
      it
        ..ask((engine) => engine.pause())
        ..tell((fake) => fake.change('current-ao', 'null'))
        ..tell(
          (fake) => fake.change(SoundReturn.devices, outputs([television])),
        )
        ..pass(seconds(60));
      expect(timesOpened(it), 3);
      // One that goes brings nothing back.
      it
        ..tell((fake) => fake.change(SoundReturn.devices, outputs([])))
        ..pass(seconds(20));
      expect(timesOpened(it), 3);
      it
        ..tell(
          (fake) => fake.change(SoundReturn.devices, outputs([television])),
        )
        ..pass(seconds(20));
      expect(timesOpened(it), 6);
    });
  });

  test('an mpv that was told to play into nothing is left alone', () {
    withFilm((it) {
      it
        ..tell(
          (fake) => fake
            ..change('ao', [
              {'name': 'null', 'enabled': true},
            ])
            ..change('current-ao', 'null'),
        )
        ..tell(
          (fake) => fake.change(SoundReturn.devices, outputs([television])),
        )
        ..pass(seconds(20));
      expect(timesOpened(it), 0);
    });
  });
}
