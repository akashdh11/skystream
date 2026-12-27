// Batch 2, part D: which episodes the next one passes. In a watch party none, or two
// people would end up in different episodes.
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:sky_data/sky_data.dart' show EpisodeKind, PrefKeys;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/playback/filler_marks.dart';
import 'package:skystream/common/playback/film_party.dart';

import '../../support/memory_preferences.dart';

final class _Party extends Fake with ChangeNotifier implements FilmParty {
  @override
  bool isOn = false;
}

final _show = MultimediaItem(
  title: 'Hollow Peak',
  url: 'https://site.test/show',
  posterUrl: '',
);

Episode _episode(int number, {bool isPlace = false}) => Episode(
  name: 'Name $number',
  url: 'https://site.test/$number',
  season: 1,
  episode: number,
  numberIsPlace: isPlace,
);

const _marks = FillerMarks({
  (1, 2): EpisodeKind.filler,
  (1, 3): EpisodeKind.recap,
});

void main() {
  late _Party party;
  setUp(() => party = _Party());

  ProviderContainer containerOf({required bool skips, bool hasParty = true}) =>
      ProviderContainer.test(
        overrides: [
          preferencesProvider.overrideWithValue(
            MemoryPreferences({PrefKeys.skipFiller.name: skips}),
          ),
          if (hasParty) filmPartyProvider.overrideWithValue(party),
        ],
      );

  /// Which of the first four episodes are passed, or null where none can be.
  List<int>? passed(ProviderContainer container) =>
      switch (passedNow(container.read, _show)) {
        null => null,
        final passes => [
          for (var number = 1; number <= 4; number++)
            if (passes(_episode(number))) number,
        ],
      };

  test('filler and recaps are, with the switch on', () {
    for (final hasParty in [true, false]) {
      final container = containerOf(skips: true, hasParty: hasParty);
      container.read(openFillerMarksProvider).put(_show.url, _marks);
      expect(passed(container), [2, 3], reason: 'a party can be: $hasParty');
    }
  });

  test('none is while a watch party is on, and they are again after it', () {
    final container = containerOf(skips: true);
    container.read(openFillerMarksProvider).put(_show.url, _marks);
    party.isOn = true;
    expect(passed(container), isNull);
    expect(passedBy(container.read, _marks), isNull);
    party.isOn = false;
    expect(passed(container), [2, 3]);
  });

  test('none is with the switch off, or where nobody knows of any', () {
    final off = containerOf(skips: false);
    off.read(openFillerMarksProvider).put(_show.url, _marks);
    expect(passed(off), isNull);
    expect(passed(containerOf(skips: true)), isNull);
  });

  test('one whose number is only its place in the list has no mark', () {
    expect(_marks.of(_episode(2)), EpisodeKind.filler);
    expect(_marks.of(_episode(2, isPlace: true)), isNull);
  });

  test("a page that goes takes its own marks away, and not another page's", () {
    final open = OpenFillerMarks()..put('a', _marks);
    // Equal ones, and still another page's.
    final kinds = {(1, 2): EpisodeKind.filler, (1, 3): EpisodeKind.recap};
    final others = FillerMarks(kinds);
    open
      ..put('a', others)
      ..remove('a', _marks);
    expect(open.of('a'), same(others));
    open.remove('a', others);
    expect(open.of('a').isEmpty, isTrue);
  });
}
