/// The menu of an episode on a title page, and what the page says of marks set by
/// hand (plan 4E, Task 4E-3; 4E-R1 and 4E-R2a).
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfMenuAction, NfToast, NfToastAction, NfToastKind, NfToasts;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/downloads/download_look.dart';
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin, StremioOrigin, TitleOrigin;
import 'package:skystream/features/title/application/several_downloads.dart'
    show SelectedSaves;
import 'package:skystream/features/title/application/title_marks.dart';
import 'package:skystream/features/title/application/title_selection.dart'
    show SelectAll;
import 'package:skystream/features/title/domain/episode_names.dart'
    show episodeNameOf;
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/selection_bar.dart'
    show saveTextOf, selectAllTextOf;
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a pick in an episode's menu does.
enum EpisodeAction {
  /// What a press on the episode does.
  press,

  /// Opens the links of all add-ons, where a press plays what one of them has.
  searchAddons,
  watched,
  unwatched,

  /// Marks it as watched, and all before it.
  watchedUpTo,

  /// What the episode's download control does.
  download,

  /// Begins to select episodes, with this one ticked.
  select,
}

/// What a pick does in the menu that every episode has while some are selected.
enum SelectionAction { all, watched, unwatched, download, end }

/// What that menu offers: what the bar has, so that nobody has to go back to it
/// for that. [all] is what is ticked next. With nothing ticked ([hasSome]) the
/// marks are off, and so is Download when none of them can be saved, which it
/// says why: [saves] is null where the page offers none.
List<NfMenuAction<SelectionAction>> selectionActionsOf(
  SelectAll all,
  AppLocalizations l10n, {
  required bool hasSome,
  required SelectedSaves? saves,
}) => [
  if (selectAllTextOf(all, l10n) case final text?)
    NfMenuAction(label: text, value: SelectionAction.all, icon: NfIcons.select),
  NfMenuAction(
    label: l10n.titleMarkWatched,
    value: SelectionAction.watched,
    icon: NfIcons.eye,
    enabled: hasSome,
  ),
  NfMenuAction(
    label: l10n.titleMarkUnwatched,
    value: SelectionAction.unwatched,
    icon: NfIcons.eyeOff,
    enabled: hasSome,
  ),
  if (saves != null)
    NfMenuAction(
      label: saveTextOf(saves, l10n),
      value: SelectionAction.download,
      icon: NfIcons.download,
      enabled: saves == SelectedSaves.some,
    ),
  NfMenuAction(
    label: l10n.titleStopSelecting,
    value: SelectionAction.end,
    icon: NfIcons.close,
  ),
];

/// What the menu of the episode that looks like [look] offers, of a title from
/// [origin]. Nothing in it does nothing.
///
/// The first is what a press on the episode does, in its words: it plays, or goes
/// on where it was left ([resumes]), or it opens the title's sources, where it
/// doesn't play ([plays]). One that plays has those next, but a provider's: the
/// provider alone has links for it. Neither is there while nobody [finds] any.
///
/// Of the two marks there is the one that changes something: an episode that was
/// begun offers "watched". "Up to here" is there while one before it isn't
/// watched ([hasUnwatchedBefore]). Then what the card's download control does and
/// shows ([download]), where it has one: on a TV this is the way to it. The last
/// begins to select, with this one ticked.
List<NfMenuAction<EpisodeAction>> episodeActionsOf(
  EpisodeLook look,
  AppLocalizations l10n, {
  required TitleOrigin origin,
  required bool plays,
  required bool finds,
  required bool resumes,
  required bool hasUnwatchedBefore,
  DownloadShown? download,
}) => [
  if (plays)
    NfMenuAction(
      label: resumes ? l10n.resume : l10n.play,
      value: EpisodeAction.press,
      icon: NfIcons.play,
    ),
  if (finds && (!plays || origin is! ProviderOrigin))
    NfMenuAction(
      label: origin is StremioOrigin
          ? l10n.stremioSearchAddons
          : l10n.nuvioSearchForStreams,
      value: plays ? EpisodeAction.searchAddons : EpisodeAction.press,
      icon: NfIcons.search,
    ),
  if (look.standing is EpisodeWatched)
    NfMenuAction(
      label: l10n.titleMarkUnwatched,
      value: EpisodeAction.unwatched,
      icon: NfIcons.eyeOff,
    )
  else
    NfMenuAction(
      label: l10n.titleMarkWatched,
      value: EpisodeAction.watched,
      icon: NfIcons.eye,
    ),
  if (hasUnwatchedBefore)
    NfMenuAction(
      label: l10n.titleMarkUpTo,
      value: EpisodeAction.watchedUpTo,
      icon: NfIcons.check,
    ),
  if (download != null)
    NfMenuAction(
      label: download.nameOn(l10n),
      value: EpisodeAction.download,
      icon: download.icon,
    ),
  NfMenuAction(
    label: l10n.titleSelectThis,
    value: EpisodeAction.select,
    icon: NfIcons.select,
  ),
];

/// What the menu of [episode] is called, "S1 E4" with its name under it. One
/// without a number of its own has its name alone. [season] is the one it stands
/// in on the page, 0 for the Specials.
({String title, String? subtitle}) episodeMenuNameOf(
  Episode episode,
  AppLocalizations l10n, {
  required int season,
}) => episode.hasNumber
    ? (
        title: episodeNumberOf(episode, l10n, season),
        subtitle: episodeNameOf(episode),
      )
    : (title: episodeTitleOf(episode, l10n), subtitle: null);

/// What [marked] did, "24 episodes marked as watched".
String markedTextOf(EpisodesMarked marked, AppLocalizations l10n) =>
    marked.watched
    ? l10n.titleMarkedWatched(marked.count)
    : l10n.titleMarkedUnwatched(marked.count);

/// Says what came of the marks set on a page, and takes the last of them back.
///
/// Each toast takes the place of the one before it: with a second change the
/// first can't be taken back any more, and once a change is undone it isn't so.
/// The Undo of a toast that is still there works after the page has closed.
final class MarkToasts {
  MarkToasts(this._marks);

  final TitleMarks _marks;

  NfToast? _last;

  /// Says [outcome] on the page [context] is in. [seasonText] names a season,
  /// "Season 3".
  ///
  /// A TV's toast has no button, and says where the page's is.
  void say(
    MarkOutcome outcome,
    BuildContext context, {
    required bool isTv,
    required String Function(int season) seasonText,
  }) {
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    final toast = switch (outcome) {
      EpisodesMarked(count: 0) => null,
      EpisodesMarked() => NfToast(
        isTv
            ? l10n.titleUndoIsAbove(markedTextOf(outcome, l10n))
            : markedTextOf(outcome, l10n),
        kind: NfToastKind.success,
        action: NfToastAction(
          label: l10n.libraryUndo,
          onPressed: () => unawaited(_undo(toasts, l10n, of: outcome)),
        ),
      ),
      MarkSeasonMissing(:final season) => NfToast(
        l10n.titleMarkNoSeason(seasonText(season)),
        kind: NfToastKind.error,
      ),
      MarksNotSaved() => NfToast(
        l10n.titleMarksNotSaved,
        kind: NfToastKind.error,
      ),
    };
    if (toast != null) _show(toasts, toast);
  }

  /// Takes the last change back, and says so on the page [context] is in.
  Future<void> undo(BuildContext context) =>
      _undo(NfToasts.of(context), AppLocalizations.of(context)!);

  Future<void> _undo(
    NfToasts toasts,
    AppLocalizations l10n, {
    EpisodesMarked? of,
  }) async {
    switch (await _marks.undo(of: of)) {
      case MarksUndo.done:
        _show(
          toasts,
          NfToast(l10n.titleMarksUndone, kind: NfToastKind.success),
        );
      case MarksUndo.failed:
        _show(toasts, NfToast(l10n.titleUndoFailed, kind: NfToastKind.error));
      case MarksUndo.nothing:
    }
  }

  void _show(NfToasts toasts, NfToast toast) {
    toasts.show(toast, instead: _last);
    _last = toast;
  }
}
