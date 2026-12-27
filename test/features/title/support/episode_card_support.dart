// What the tests of an episode's card and of the section of cards share (plan
// 4C, Task 4C-2): looks as the page makes them, and a page that holds only the
// cards.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfArtworkScope,
        NfTintedGround,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_grid_tv.dart'
    show TvEpisodeGrid;
import 'package:skystream/features/title/presentation/episode_list.dart'
    show episodeStops;
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/episode_section.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart';
import '../../../support/silent_cache_manager.dart';

final en = lookupAppLocalizations(const Locale('en'));

/// Noon of the day these tests are at.
final cardDay = DateTime(2026, 12, 22, 12);

/// Three lines and more of what happens in an episode.
const longText =
    'The storm lifts for an hour, and that is not enough. Two of them stay '
    'behind with the rope, and the third goes on alone to see what the light '
    'on the ridge was.';

const underWay = EpisodeUnderWay(31 * 60 * 1000, 52 * 60 * 1000);

/// Episode [number], which stands as [standing] says and has every fact.
EpisodeLook lookAt(
  int number, {
  EpisodeStanding standing = const EpisodeUntouched(),
  String? name,
  String? text = longText,
  bool hasFacts = true,
  bool isPlays = false,
  bool? isTicked,
  String? waitsFor,
  String? picture,
  AppLocalizations? l10n,
}) {
  final words = l10n ?? en;
  final episode = Episode(
    name: name ?? 'Name $number',
    url: 'https://site.test/$number',
    season: 1,
    episode: number,
    rating: hasFacts ? 8.4 : null,
    runtime: hasFacts ? 52 : null,
    airDate: hasFacts ? '2026-08-07' : null,
    posterUrl: picture,
  );
  return EpisodeLook(
    episode: episode,
    shown: episode,
    title: episodeTitleOf(episode, words),
    spoken: [
      ?waitsFor,
      spokenEpisodeOf(episode, standing, words, now: cardDay),
    ].join(', '),
    standing: standing,
    facts: episodeFactsOf(episode, words, now: cardDay),
    status: waitsFor ?? statusTextOf(standing, words),
    text: text,
    isPlays: isPlays,
    isWaiting: waitsFor != null,
    isTicked: isTicked,
  );
}

/// The looks of episodes 1 to [count].
List<EpisodeLook> looksOf(int count) => [
  for (var number = 1; number <= count; number++) lookAt(number),
];

/// A page with [head] over the cards, which a test may change with [show].
class CardsPage extends StatefulWidget {
  const CardsPage({
    super.key,
    required this.looks,
    this.head = 40,
    this.isTvGrid = false,
  });

  final List<EpisodeLook> looks;

  /// How high what is over the cards is.
  final double head;

  /// Whether they lie as on a TV's title page.
  final bool isTvGrid;

  @override
  State<CardsPage> createState() => CardsPageState();
}

class CardsPageState extends State<CardsPage> {
  late List<EpisodeLook> looks = widget.looks;

  final scroll = ScrollController();
  final played = <Episode>[];

  /// The episodes whose menu was asked for, and where.
  final asked = <(int, Offset?)>[];

  void show(VoidCallback change) => setState(change);

  List<String> get _stops =>
      episodeStops(1, [for (final look in looks) look.episode]);

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    controller: scroll,
    slivers: [
      SliverToBoxAdapter(child: SizedBox(height: widget.head)),
      FocusGroup(
        id: 'title-episodes',
        kind: FocusGroupKind.grid,
        child: widget.isTvGrid
            ? TvEpisodeGrid(looks: looks, stops: _stops, onPlay: played.add)
            : EpisodeCards(
                looks: looks,
                stops: _stops,
                onPlay: played.add,
                onOptions: (look, at) => asked.add((look.episode.episode, at)),
              ),
      ),
    ],
  );
}

Future<CardsPageState> pumpCards(
  WidgetTester tester,
  List<EpisodeLook> looks, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  double head = 40,
  Locale? locale,
  bool isTinted = false,
  bool isTvGrid = false,
}) async {
  await pumpAppScreen(
    tester,
    // A picture never comes.
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: switch (CardsPage(looks: looks, head: head, isTvGrid: isTvGrid)) {
        // As on a title's page, whose black may have a colour in it.
        final page when isTinted => NfTintedGround(child: page),
        final page => page,
      },
    ),
    preset: preset,
    locale: locale,
  );
  return tester.state(find.byType(CardsPage));
}

/// The cards that are built, in their order.
List<EpisodeCard> builtCards(WidgetTester tester) =>
    tester.widgetList<EpisodeCard>(find.byType(EpisodeCard)).toList();

/// The part of episode [number]'s card with the key [part].
Finder partOf(int number, String part) =>
    find.byKey(ValueKey<String>('title-episode-1-$number.$part'));

/// Makes the window [size] large, in dp.
Future<void> resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pump();
}
