import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfInteractionState;
import 'package:skystream/common/sources/source_labels.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/common/widgets/quiet_row.dart';

/// A link as a row of what lies over a film: its name on up to two lines, and one
/// quiet line of what people choose by ([SourceLabels.lineOf]).
///
/// The options panel has it in its Sources tab, and the page that opens a film in
/// its own list, with [whileOpening]: there the link that is being opened says how
/// far it has come and has what turns at its end.
///
/// It is the face alone. Who shows it puts an `NfInteractive` round it, named by
/// [SourceLabels.semanticsOf].
class SourceRowFace extends StatelessWidget {
  const SourceRowFace(
    this.row, {
    super.key,
    required this.look,
    required this.labels,
    required this.state,
    this.whileOpening = false,
  });

  final SourceRow row;
  final QuietRowLook look;
  final SourceLabels labels;
  final NfInteractionState state;
  final bool whileOpening;

  /// Whether the link can't be used, so that its row is set back.
  static bool isSetBack(SourceRow row, {bool whileOpening = false}) =>
      !(whileOpening && row.note != null) &&
      (row.unplayable ||
          row.reason != null ||
          row.reach == SourceReach.notVideo);

  static QuietRowEnd _endOf(SourceRow row, {required bool whileOpening}) =>
      whileOpening && row.note != null
      ? QuietRowEnd.busy
      : row.playing
      ? QuietRowEnd.chosen
      : QuietRowEnd.nothing;

  @override
  Widget build(BuildContext context) => QuietRowFace(
    look: look,
    state: state,
    title: row.title,
    line: labels.lineOf(row, whileOpening: whileOpening),
    isOn: row.playing || whileOpening && row.note != null,
    isSetBack: isSetBack(row, whileOpening: whileOpening),
    end: _endOf(row, whileOpening: whileOpening),
  );

  /// How high the face of [row] is in a list whose rows are [width] wide.
  static double heightOf(
    BuildContext context,
    SourceRow row, {
    required QuietRowLook look,
    required SourceLabels labels,
    required double width,
    bool whileOpening = false,
  }) => QuietRowFace.heightOf(
    context,
    look,
    width: width,
    title: row.title,
    line: labels.lineOf(row, whileOpening: whileOpening),
    atEnd: _endOf(row, whileOpening: whileOpening) == QuietRowEnd.nothing
        ? 0
        : look.mark,
  );
}
