/// `memory_explore_test`'s walk on a TV, press by press, and its choice of
/// Anime mode (plan 3F, Ruling 3F-26): records alone, which import nothing,
/// so Explore's host cases read them without the perf harness's support, as
/// they read `explore_hold_ends.dart`. The suite presses each key with
/// sky_test's `press` and pumps until focus lands on the press's stop; a host
/// case in `explore_tv_test.dart` (Task 3F-16b) makes the same presses on
/// TV-low, every row shown, and pins each stop, so a stop changed here fails
/// there.
library;

/// A press of the walk: the key, as sky_test's `press` names it, and the
/// stop focus lands on after it.
typedef ExploreWalkPress = ({String key, String stop});

/// How many rows TMDB mode's page has, which the walk enters: eight
/// (`kExploreTmdbRows`).
const int exploreWalkRows = 8;

/// How far along each row the walk goes before it comes back: 6 cards, as
/// Home's and Search's walks go (`memory_home_test`'s `home-walked`).
const int exploreWalkAlong = 6;

/// `explore-walked`'s presses on a TV, from row 1's first card,
/// `explore-tmdb.0.0`, every row landed (`ExploreSteps.landRows`): each of
/// the eight rows entered on its first card, by Down from the row above, as
/// the entry rule enters a row on both TV classes; Right 6 cards along it
/// and Left 6 back; then Up from row 8, row by row, to row 1's first card,
/// each row entered on the card it remembers, its first. On TV-low a Down
/// into a row the page hasn't built jumps the page there, and enters the row
/// once a frame has built it (Ruling 3F-19). Right goes along a row left to
/// right: the suite runs in English.
final List<ExploreWalkPress> exploreWalk = List.unmodifiable([
  for (var row = 0; row < exploreWalkRows; row++) ...[
    if (row > 0) (key: 'D', stop: 'explore-tmdb.$row.0'),
    for (var card = 1; card <= exploreWalkAlong; card++)
      (key: 'R', stop: 'explore-tmdb.$row.$card'),
    for (var card = exploreWalkAlong - 1; card >= 0; card--)
      (key: 'L', stop: 'explore-tmdb.$row.$card'),
  ],
  for (var row = exploreWalkRows - 2; row >= 0; row--)
    (key: 'U', stop: 'explore-tmdb.$row.0'),
]);

/// `explore-anime`'s way to Anime mode on a TV, from row 1's first card,
/// where the walk ends, the page at its top and the hero on a slide: Up to
/// the hero's art, Up to the header's Search, Left to the source, OK, which
/// opens its picker on the source shown, and Down to Anime. Then
/// [exploreChooseKey] chooses it.
const List<ExploreWalkPress> exploreToAnime = [
  (key: 'U', stop: 'explore-hero.art'),
  (key: 'U', stop: 'explore-search'),
  (key: 'L', stop: 'explore-source'),
  (key: 'O', stop: 'explore-sources.tmdb'),
  (key: 'D', stop: 'explore-sources.anime'),
];

/// The key that chooses the focused row of the picker: OK.
const String exploreChooseKey = 'O';
