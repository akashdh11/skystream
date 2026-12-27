/// The limits of a Nuvio run that both of its sides read (Rulings 2E-27,
/// 2E-28 and 2E-81). The runtime (2E-6) writes a run's HTML budget into its
/// slot's snapshot under [kNuvioHtmlBudgetKey], and the slot's worker
/// channels read it there; no synchronous DOM or crypto call of the run
/// takes more than [kNuvioCallCap] of wall time; and the pool opens a run's
/// slot with no less heap than [kNuvioHeapFloorMb] when the device allows it.
library;

import 'package:sky_core/sky_core.dart' show RamClass;

/// The least heap, in MB, a Nuvio run's slot opens with when the device's
/// safe maximum allows it (Ruling 2E-81): v2's limit, which every v2 run had
/// (`lib/core/nuvio/data/nuvio_engine.dart:139-141`). The pool opens a
/// `nuvio` slot at `min(max(policy start, kNuvioHeapFloorMb), safe max)`, or
/// at its scraper's remembered limit when that is higher, so a scraper that
/// ran under v2 runs on the low class too (spec §5.11: "never stricter than
/// v2.9 when memory allows").
const int kNuvioHeapFloorMb = 96;

/// The most wall time one synchronous DOM or crypto call of a run may take
/// (Ruling 2E-27): under the wedge watch's 10 s grace, and above any
/// legitimate call measured. Past it the call ends with an error the scraper
/// sees.
const Duration kNuvioCallCap = Duration(seconds: 3);

/// The snapshot key of a run's HTML budget (Ruling 2E-28): whole UTF-16 code
/// units, as text. A slot whose snapshot lacks it, or holds no positive whole
/// number there, gets [kNuvioHtmlBudgetLow].
const String kNuvioHtmlBudgetKey = 'htmlBudget';

/// The snapshot key of the passwords among a run's settings, a JSON list of
/// texts: what the worker's console takes out of the scraper's words, however
/// short. The scraper never sees the list. A run without one has no such key.
const String kNuvioPasswordsKey = 'passwords';

/// A run's HTML budget on a low device: 4 Mi code units.
const int kNuvioHtmlBudgetLow = 4 * 1024 * 1024;

/// A run's HTML budget on a mid device: 8 Mi code units.
const int kNuvioHtmlBudgetMid = 8 * 1024 * 1024;

/// A run's HTML budget on a high device: 16 Mi code units.
const int kNuvioHtmlBudgetHigh = 16 * 1024 * 1024;

/// The HTML budget of a run on a device of [ramClass] (Ruling 2E-28): the
/// most HTML its pages may hold at once, in UTF-16 code units. A parsed page
/// holds 25 to 36 times its text in the worker's heap, so it follows the
/// device's RAM, as the runtime's other limits do.
int nuvioHtmlBudget(RamClass ramClass) => switch (ramClass) {
  RamClass.low => kNuvioHtmlBudgetLow,
  RamClass.mid => kNuvioHtmlBudgetMid,
  RamClass.high => kNuvioHtmlBudgetHigh,
};
