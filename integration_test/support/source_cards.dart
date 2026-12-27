// How a device suite finds a link in the sources panel, whose cards are in one
// list, the best first, whoever gave them (plan 4A, Task 4A-7b).
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/sources/source_card.dart' show SourceCard;
import 'package:skystream/common/sources/source_row.dart' show SourceReach;

/// The stop of the first link in the open panel that [finder] gave, an add-on
/// or a scraper by its name, once no test of that link is under way; null
/// before.
///
/// A scraper's links are tested, which asks the link's server too, so a suite
/// that counts what the player asks there waits for it first. An add-on's
/// aren't: its link is there as soon as it is in the panel.
String? settledLinkOf(String finder) {
  for (final element in find.byType(SourceCard).evaluate()) {
    final row = (element.widget as SourceCard).row;
    if (row.provider == finder && row.reach != SourceReach.checking) {
      return 'sources.${row.id}';
    }
  }
  return null;
}
