// Batch 2, part D, on a title's page: the tags on its cards, the switch at the head of
// its episodes, and where Play goes. Who is asked is title_fillers_test.dart's.
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaContentType;
import 'package:sky_data/sky_data.dart'
    show EpisodeKind, FillerClient, FillerList, PrefKeys;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show fillerClientProvider;
import 'package:skystream/common/playback/film_party.dart';
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show titleSelectStop;

import '../../support/app_golden.dart';
import '../../support/memory_preferences.dart';
import 'support/sources_fakes.dart';
import 'support/stores_page.dart';

/// Six episodes of 24 minutes.
final _anime = skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.anime,
  episodes: [
    for (var n = 1; n <= 6; n++)
      Episode(
        name: 'Name $n',
        url: 'https://site.test/$n',
        season: 1,
        episode: n,
        runtime: 24,
      ),
  ],
);

/// Knows that the first two are filler and the third is a recap.
final class _Fillers extends Fake implements FillerClient {
  @override
  Future<FillerList?> ofShow(String slug, {CancelToken? cancelToken}) async =>
      FillerList(
        count: 6,
        kinds: const {
          1: EpisodeKind.filler,
          2: EpisodeKind.filler,
          3: EpisodeKind.recap,
        },
        airDays: const {},
      );
}

final class _Party extends Fake with ChangeNotifier implements FilmParty {
  @override
  bool isOn = false;

  void turns({required bool isOn}) {
    this.isOn = isOn;
    notifyListeners();
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  Future<(StoresPage, MemoryPreferences)> open(
    WidgetTester tester, {
    bool skips = false,
    FilmParty? party,
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Size? window = const Size(390, 1600),
  }) async {
    final kept = MemoryPreferences({PrefKeys.skipFiller.name: skips});
    final page = await openOverStores(
      tester,
      loaded: _anime,
      preset: preset,
      window: window,
      more: [
        fillerClientProvider.overrideWithValue(_Fillers()),
        preferencesProvider.overrideWithValue(kept),
        filmPartyProvider.overrideWithValue(party),
      ],
    );
    return (page, kept);
  }

  Finder tagOf(StoresPage page, int n, String word) =>
      find.descendant(of: page.cardOf(n), matching: find.text(word));

  testWidgets('its cards have their tags, and the switch sends Play past those '
      'episodes and is kept; one that is picked plays', (tester) async {
    final (page, kept) = await open(tester);
    expect(tagOf(page, 1, 'Filler'), findsOneWidget);
    expect(tagOf(page, 3, 'Recap'), findsOneWidget);
    expect(page.play, 'Play E1');

    await tester.tap(findStop(titleSelectStop));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip filler episodes'));
    await tester.pumpAndSettle();
    expect(kept.peek(PrefKeys.skipFiller), isTrue);
    await tester.binding.handlePopRoute();
    await page.settle();
    expect(page.play, 'Play E4');

    await tester.tap(findStop(episodeStopOf(2)));
    await page.settle();
    expect(page.open.navigator.launches.single.episode?.episode, 2);
  });

  testWidgets('a watch party that begins while the page is open has the same '
      'Play for everybody, until it ends', (tester) async {
    final party = _Party();
    addTearDown(party.dispose);
    final (page, _) = await open(tester, skips: true, party: party);
    expect(page.play, 'Play E4');
    party.turns(isOn: true);
    await page.settle();
    expect(page.play, 'Play E1');
    party.turns(isOn: false);
    await page.settle();
    expect(page.play, 'Play E4');
  });
}
