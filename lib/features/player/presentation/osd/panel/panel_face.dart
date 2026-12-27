import 'package:flutter/widgets.dart' show IconData;

import '../../../../../common/sources/source_labels.dart';
import '../../../../../common/sources/source_row.dart';
import '../../../../../common/sources/source_row_face.dart';
import '../../../../../common/widgets/quiet_row.dart' show QuietRowEnd;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../view_models/player_panel_model.dart';

/// What a row of the options panel shows on mpv's screen, whichever tab it is of.
sealed class RowFace {
  const RowFace();

  /// What a screen reader says of it: what it does of the same row in the app's
  /// own window, with the state in words.
  String spoken(AppLocalizations l10n);
}

/// A name with one quiet line under it and a sign at its end: all of it one thing
/// to press, as the app's own `QuietRowFace` is.
final class WordsFace extends RowFace {
  const WordsFace({
    required this.title,
    this.line,
    this.value,
    this.icon,
    this.isOn = false,
    this.isSetBack = false,
    this.end = QuietRowEnd.nothing,
    this.progress,
    this.named,
  });

  factory WordsFace.option(PanelOption<Object> row) => WordsFace(
    title: row.title,
    line: row.quiet,
    value: row.value,
    icon: row.icon,
    isOn: row.isChosen,
    isSetBack: row.does == null,
    end: row.busy
        ? QuietRowEnd.busy
        : row.isChosen
        ? QuietRowEnd.chosen
        : row.opens
        ? QuietRowEnd.opens
        : QuietRowEnd.nothing,
    named: (l10n) => _spokenOf(
      l10n,
      [row.title, ?row.line],
      row.tags,
      isBusy: row.busy,
      isChosen: row.isChosen,
    ),
  );

  /// A link, as `SourceRowFace` shows it.
  factory WordsFace.source(SourceRow row, SourceLabels labels) => WordsFace(
    title: row.title,
    line: labels.lineOf(row),
    isOn: row.playing,
    isSetBack: SourceRowFace.isSetBack(row),
    end: row.playing ? QuietRowEnd.chosen : QuietRowEnd.nothing,
    named: (_) => labels.semanticsOf(row),
  );

  /// An episode. mpv's screen has no pictures, so its line says what those show,
  /// and what was begun has its bar under the words.
  factory WordsFace.episode(PanelEpisode<Object> row) => WordsFace(
    title: row.title,
    line: row.quiet(hasPicture: false),
    isOn: row.playing,
    end: row.playing ? QuietRowEnd.chosen : QuietRowEnd.nothing,
    progress: row.progress,
    named: (l10n) => _spokenOf(
      l10n,
      [row.title, ?row.line, ?row.aired],
      row.tags,
      seen: row.progress,
      isChosen: row.playing,
    ),
  );

  final String title;
  final QuietLine? line;

  /// What a row that opens a page is set to, at its end.
  final String? value;

  /// What a row that does something is known by, ahead of its words.
  final IconData? icon;

  /// Whether it is the one that holds now, and whether it can't be used.
  final bool isOn;
  final bool isSetBack;
  final QuietRowEnd end;

  /// How much of it has been seen, 0 to 1. Null for no bar.
  final double? progress;

  /// All that a screen reader says, with what the eye has from a sign or a colour
  /// in words. Null for the title alone.
  final String Function(AppLocalizations l10n)? named;

  @override
  String spoken(AppLocalizations l10n) => named?.call(l10n) ?? title;
}

String _spokenOf(
  AppLocalizations l10n,
  List<String> words,
  List<PanelTag> tags, {
  double? seen,
  bool isBusy = false,
  bool isChosen = false,
}) => [
  ...words,
  for (final tag in tags) tag.text,
  if (seen != null) l10n.percentWatched((seen * 100).round()),
  if (isBusy) l10n.loading,
  if (isChosen) l10n.selected,
].join(', ');

/// A row of which not everything is known before it shows. It is asked once.
final class LateFace extends RowFace {
  LateFace(this._ask);

  final WordsFace Function() _ask;
  late final WordsFace face = _ask();

  @override
  String spoken(AppLocalizations l10n) => face.spoken(l10n);
}

/// A name with the kit's switch at its end.
final class SwitchFace extends RowFace {
  const SwitchFace(
    this.title, {
    required this.isOn,
    this.line,
    this.isOff = false,
  });

  final String title;
  final QuietLine? line;
  final bool isOn;

  /// Whether it can't be used now.
  final bool isOff;

  @override
  String spoken(AppLocalizations l10n) =>
      l10n.playerNameAndState(title, isOn ? l10n.on : l10n.off);
}

/// A name and a value that goes up and down by steps.
final class StepperFace extends RowFace {
  const StepperFace(this.row);

  final PanelStepper<Object> row;

  @override
  String spoken(AppLocalizations l10n) =>
      l10n.playerNameAndState([row.title, ?row.line].join(', '), row.value);
}

/// A row in its list, with what stands [over] it, so that it scrolls and stays
/// with it: captions, [PanelNote]s and [PanelBlank]s. The last row has what comes
/// after it too.
final class PaneRow {
  const PaneRow(
    this.id,
    this.face, {
    this.over = const [],
    this.under = const [],
    this.isFirst = false,
  });

  final String id;
  final RowFace face;
  final List<Object> over;
  final List<Object> under;

  /// Whether nothing at all is over it.
  final bool isFirst;
}

/// Rows that haven't come yet: a few that stand still.
final class PanelComing {
  const PanelComing();
}

/// All that a tab or a page lists: the [rows], or without one what is said in
/// their place, [alone]. It opens on the row [entry].
final class PaneRows {
  const PaneRows(this.rows, {this.alone = const [], this.entry});

  /// The rows of [content], each as [faceOf] shows it.
  static PaneRows of<V extends Object>(
    PanelContent<V> content, {
    RowFace Function(PanelRow<V> row) faceOf = PaneRows.face,
  }) {
    final rows = <PaneRow>[];
    var over = <Object>[];
    for (final PanelSection(:caption, :notes, :blank, rows: own)
        in content.sections) {
      over = [...over, ?caption, ...notes, ?blank];
      for (final row in own) {
        rows.add(
          PaneRow(row.id, faceOf(row), over: over, isFirst: rows.isEmpty),
        );
        over = [];
      }
    }
    if (rows.isNotEmpty && over.isNotEmpty) {
      final last = rows.removeLast();
      rows.add(
        PaneRow(
          last.id,
          last.face,
          over: last.over,
          under: over,
          isFirst: last.isFirst,
        ),
      );
    }
    return PaneRows(
      rows,
      alone: rows.isEmpty ? over : const [],
      entry: content.entryRow?.id,
    );
  }

  static RowFace face(PanelRow<Object> row) => switch (row) {
    PanelOption(:final toggled?) => SwitchFace(
      row.title,
      line: row.quiet,
      isOn: toggled,
      isOff: row.does == null,
    ),
    PanelOption() => WordsFace.option(row),
    PanelStepper() => StepperFace(row),
    PanelEpisode() => WordsFace.episode(row),
  };

  final List<PaneRow> rows;
  final List<Object> alone;
  final String? entry;
}
