/// Where `explore_dpad_hold_test`'s hold ends, and how many repeats Down is
/// held to get there, by the device (plan 3F, Ruling 3F-24): constants
/// alone, which import nothing, so Explore's host cases read them without
/// the perf harness's support, as Search's read `search_hold_ends.dart`. The
/// suite reads each stop on TMDB mode's page, every row landed.
library;

/// Where the hold ends, and how many repeats Down is held to get there, by
/// the device. Each stop is TMDB mode's, `explore-tmdb.<row>.<kind>`: its
/// row's place on the page, from 0, and its kind, the stop's last part.
/// Right is held 19 repeats from row 1's first card, `explore-tmdb.0.0`,
/// twenty moves along a row of 20, the most a row shows. Then Down is held
/// `downRepeats` from there, n repeats making n + 1 moves, down TMDB's eight
/// rows to the last.
///
/// - **On a TV** every shown row ends in its View all tile (TVN-10), so
///   Right ends on row 1's, `end`. Down enters each row on its first card,
///   the band's entry and the entry rule's on both classes: 6 repeats, seven
///   moves, a row each, end on row 8's, `0`.
/// - **Off a TV** the twentieth Right moves nothing, so Right ends on row
///   1's twentieth card, `19`. Down walks each row in two presses, as Home's
///   does: its heading, then its first card, right under it. So 13 repeats,
///   fourteen moves, end on row 8's first card, `0`. In a wider window than a
///   phone's row 2's heading lies too far to the side of the twentieth card, so
///   the first press enters that row on its first card, and the last one, from
///   the last row, moves nothing.
///
/// The suite fails on any other. A host case holds each count and pins every
/// stop it lands on: the TV's in `explore_tv_test.dart` (Task 3F-14), the
/// phone's at CI's `pixel_6` size, 411 × 914 dp (Task 3F-16a), and two wider
/// windows'.
const exploreHoldEnds = (
  tv: (right: (row: 0, kind: 'end'), down: (row: 7, kind: '0'), downRepeats: 6),
  offTv: (
    right: (row: 0, kind: '19'),
    down: (row: 7, kind: '0'),
    downRepeats: 13,
  ),
);
