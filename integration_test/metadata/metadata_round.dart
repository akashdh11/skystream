/// What the metadata clients' device suite shares with its host test (plan 3A,
/// Task 3A-10; Rulings 3A-30 (3), 3A-32): [metadataRoundLine], the suite's one
/// line of figures.
///
/// The scan for a planted key, `filesHolding`, and what holds the suite's
/// sockets to the loopback, `LoopbackOnly` and `LoopbackDirect`, are
/// sky_test's, which test/ uses too (the final fix wave, item 23): this file
/// held twins of them, since integration_test/ imports nothing from test/.
library;

import 'dart:convert' show jsonEncode;

/// The suite's one line: `METADATA-ROUND `, then [figures] as JSON, their
/// order kept. JSON escapes a newline inside a figure, so the line is one
/// line.
String metadataRoundLine(Map<String, Object?> figures) =>
    'METADATA-ROUND ${jsonEncode(figures)}';
