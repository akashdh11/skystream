/// How far a page moves so that its rows come and go without moving what a
/// person looks at (plan 3S, decision 17).
library;

/// A row of a page as its place goes: what it is called, and how high it is, 0
/// for one that takes no room.
typedef PlacedRow = ({String id, double height});

/// The first of [rows] whose title is in view, or null when none has it there:
/// each title starts [titleAt] down its row, the rows start [above] down the
/// page, and the view shows it from [line] to [foot].
String? titledRowOf(
  List<PlacedRow> rows, {
  required double above,
  required double titleAt,
  required double line,
  required double foot,
}) {
  var top = above;
  for (final row in rows) {
    final title = top + titleAt;
    if (title >= foot) return null;
    // A dp of rounding cuts no title.
    if (row.height > 0 && title >= line - 1) return row.id;
    top += row.height;
  }
  return null;
}

/// Whether any of the row [id] of [rows] is in view, from [line] to [foot], the
/// rows starting [above] down the page.
bool rowInView(
  List<PlacedRow> rows,
  String id, {
  required double above,
  required double line,
  required double foot,
}) {
  var top = above;
  for (final row in rows) {
    final end = top + row.height;
    if (row.id == id) return top < foot && end > line;
    top = end;
  }
  return false;
}

/// How far a page has to move, as its rows go from [before] to [after], for
/// what a person looks at to stay where it is on screen. The rows start
/// [aboveBefore] down the page, and now [above].
///
/// What they look at is the row [kept], as the one with focus on a TV. With
/// none it is the first row not wholly above [line], where the view's part for
/// rows begins, on the page; and while something above the rows is there still,
/// that: nothing moves then.
///
/// Where that row goes, the next one that stays takes its place: the kept row's
/// own, else the view's top. So a row that the top cuts through leaves no half
/// of another there.
double keptMoveOf({
  required List<PlacedRow> before,
  required List<PlacedRow> after,
  required double aboveBefore,
  required double above,
  required double line,
  String? kept,
}) {
  var top = aboveBefore;
  var at = -1;
  var start = 0.0;
  for (final (index, row) in before.indexed) {
    if (kept == null ? top + row.height > line : row.id == kept) {
      at = index;
      start = top;
      break;
    }
    top += row.height;
  }
  if (at < 0 && kept != null) {
    return keptMoveOf(
      before: before,
      after: after,
      aboveBefore: aboveBefore,
      above: above,
      line: line,
    );
  }
  if (at < 0 || (kept == null && line < aboveBefore)) return 0;

  // Where each row that takes room starts and ends now.
  final places = <String, ({double start, double end})>{};
  top = above;
  for (final row in after) {
    if (row.height > 0) {
      places[row.id] = (start: top, end: top + row.height);
    }
    top += row.height;
  }
  if (places[before[at].id] case final place?) return place.start - start;
  final from = kept == null ? line : start;
  for (final row in before.skip(at + 1)) {
    if (places[row.id] case final place?) return place.start - from;
  }
  for (final row in before.take(at).toList().reversed) {
    if (places[row.id] case final place?) return place.end - from;
  }
  return above - from;
}
