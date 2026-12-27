/// Where `search_dpad_hold_test`'s hold ends, and how many repeats Down is
/// held to get there, by the device (plan 3T, Rulings 3T-17 and 3T-51):
/// constants alone, which import nothing, so Search's host cases read Down's
/// counts without the perf harness's support (Ruling 3T-54). The suite reads
/// each stop on the sections Search shows, through `SearchSteps.stopOf`.
library;

/// Where the hold ends, and how many repeats Down is held to get there, by
/// the device. Each stop is named by its section's place among the sections
/// Search shows (`SearchSteps.sections`), in their order, and its kind, the
/// stop's last part. Right is held 19 repeats from the first section's first
/// card, twenty moves along a section of 20 (`SearchSteps.searchItems`). Then
/// Down is held `downRepeats` from there, n repeats making n + 1 moves,
/// through the seven sections with hits to the seventh.
///
/// - **On a TV** every section with hits ends in its View all tile, so
///   Right ends on the first section's, `end`. Down enters each section on
///   its first card, the entry rule's: 5 repeats, six moves, a section each,
///   end on the seventh's, `0`.
/// - **On a phone,** a window under [holdWideFrom] dp, the twentieth Right
///   moves nothing, so Right ends on the first section's twentieth card,
///   `19`. Down walks each section in two presses: its heading, then its
///   row's first card, right under it. So 10 repeats, eleven moves, end on the
///   seventh's heading, `viewAll` (Ruling 3T-51).
/// - **In a wider window,** a tablet's or a desktop's, Right ends as on a
///   phone, on the card at the window's right edge. From there the next
///   section's heading lies too far to the side for Down, by the kit's rule,
///   Android's own, so the first press enters its row, on its first card. Every
///   section after takes two presses, as on a phone: 10 repeats, eleven moves,
///   end on the seventh's first card, `0`.
///
/// The suite fails on any other. A host case holds Down by each count and
/// pins every stop it lands on, the phone's at CI's `pixel_6` size, 411 × 914
/// dp, the wider window's at five sizes from [holdWideFrom] up
/// (`search_tv_test.dart` and `search_screen_test.dart`).
const holdEnds = (
  tv: (
    right: (section: 0, kind: 'end'),
    down: (section: 6, kind: '0'),
    downRepeats: 5,
  ),
  phone: (
    right: (section: 0, kind: '19'),
    down: (section: 6, kind: 'viewAll'),
    downRepeats: 10,
  ),
  wide: (
    right: (section: 0, kind: '19'),
    down: (section: 6, kind: '0'),
    downRepeats: 10,
  ),
);

/// The width in dp from which a window off a TV has [holdEnds]' `wide` ends.
/// No device the suite runs on lies between a phone's 411 dp and this, so where
/// between the two the path turns isn't held.
const holdWideFrom = 600.0;
