/// Saving a link from the sources panel (plan 4E, Task 4E-9; 4E-R9).
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart' show NfToast, NfToasts, showNfAlert;
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, MultimediaItem, SettingsPage, StreamResult;
import 'package:skystream/common/downloads/link_problem.dart' show isMagnet;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart' show DebridWhy;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesPurpose, SourcesRequest;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_row.dart' show SourceTier;
import 'package:skystream/features/title/application/download_flow.dart';
import 'package:skystream/features/title/application/sources_debrid.dart';
import 'package:skystream/features/title/application/sources_save.dart';
import 'package:skystream/features/title/application/sources_view_controller.dart';
import 'package:skystream/features/title/application/title_download.dart'
    show SavedTogether;
import 'package:skystream/features/title/presentation/download_dialogs.dart';
import 'package:skystream/features/title/presentation/overlay_opener.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the sources panel needs to save the links of its title.
@immutable
final class PanelDownloads {
  const PanelDownloads({
    required this.downloads,
    required this.state,
    required this.item,
    required this.name,
    required this.onThere,
    this.together,
  });

  final TitleDownloads downloads;

  /// How the download of what the panel lists links for is doing, null for none.
  final ProviderListenable<DownloadState?> state;

  /// The title as a link of it is saved: asked for as that is pressed, with the
  /// ids that are known by then, and with the link's add-on, which whoever plays
  /// the copy asks for the next episode.
  final MultimediaItem Function(SourceLink link) item;

  /// What is saved: "Glass Harbor · S1 E4 · The Lighthouse".
  final String name;

  /// What else is saved with it, when a person saves several episodes at once.
  final SavedTogether? together;

  /// Shows a download that is there already, over the panel whose context it
  /// gets: how it is doing, or what to do with it. The other function closes the
  /// panel, for a copy that plays.
  final void Function(
    BuildContext context,
    DownloadState? state,
    VoidCallback close,
  )
  onThere;
}

/// What a press on a link does that saves it: on its button in a panel that
/// plays, and on the link itself in one that saves.
///
/// The link is checked, and it starts. The panel stays, or closes when it is
/// there for nothing else, and a toast says that it began. What can't be saved
/// opens the dialog that says why, whose "Select another source" goes back to the
/// panel.
///
/// **A torrent goes through debrid first** (4E-R15), as one that is played does:
/// the strip says each step, with Cancel, and what debrid gives is checked and
/// starts. While debrid still fetches the file the download waits for it, and the
/// toast says so. Without either the dialog says why. When others are saved with
/// it, the dialog opens before the start too and says that debrid fetches them;
/// they need debrid's link, so there nothing waits.
///
/// **What lies over the panel** meanwhile, as a site's check that opens by itself,
/// doesn't take the press back: what came of it waits until that has gone.
///
/// While there is a download of the title already, that opens instead: only one
/// that failed is begun anew. But of several that are saved together
/// ([PanelDownloads.together]) the others go on by the link that was pressed,
/// unless it is of a title that was searched for by hand: nobody would look for
/// the others there, so it is saved alone.
mixin SourcesSaving<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  SourcesRequest get request;

  /// What saves them, or null where nothing does.
  PanelDownloads? get downloads;

  SourcesViewController get controller;

  /// What asks debrid for the torrents of the panel.
  SourcesDebrid get debrid;

  /// Whether a press means nothing any more: the panel is leaving, or gone, or
  /// something lies over it.
  bool get isOver;

  /// Completes once nothing lies over the panel, at once when nothing does. False
  /// when the panel is leaving, or gone.
  Future<bool> whenOnTop();

  /// Closes the panel, with nothing to play.
  void closePanel();

  /// Kept, since the panel's route can end after the panel has gone.
  late final SourcesSave _saver = ref.read(
    sourcesSaveProvider(request).notifier,
  );

  /// Keeps the row of a link that is saved up to date. For the build.
  void watchSaving() {
    final state = downloads?.state;
    if (state != null) ref.listen(state, (_, now) => _saver.heard(now));
  }

  /// How many presses there were on a link, to save it or to play it.
  int _presses = 0;

  /// Ends what is checked: nothing starts later.
  void cancelSaving() {
    _presses++;
    _saver.cancel();
  }

  /// Saves [link], or shows the download there is.
  Future<void> save(SourceLink link) async {
    final downloads = this.downloads;
    if (downloads == null || isOver) return;
    // The second press on it, while its link is checked or starts. What is listed
    // by then is its own, or was begun by a link whose place it has taken.
    if (_saver.isAtWorkOn(link)) return;
    _presses++;
    final torrent = _torrentOf(link);
    // As it is now: a search by hand can come over the panel before it starts.
    final together = _togetherBy(link);
    // One that is ticked alone comes with nobody.
    final hasOthers = _othersIn(together) > 0;
    final there = ref.read(downloads.state);
    _saver.heard(there);
    if (there != null && there.phase != DownloadPhase.failed) {
      // Its own: what comes of that is on its way.
      if (_saver.isStarting()) return;
      // The others are found by what debrid makes of a torrent.
      if (torrent == null || !hasOthers) {
        debrid.cancel();
        cancelSaving();
        return _showThere(downloads, link, together);
      }
    }
    StreamResult? direct;
    var isFetched = false;
    if (torrent == null) {
      debrid.cancel();
    } else {
      cancelSaving();
      final file = await debrid.toSave(link, wantsSeason: hasOthers);
      if (file == null || !await whenOnTop()) return;
      direct = file.link;
      isFetched = file.why == DebridWhy.fetching && !hasOthers;
      if (direct == null && !isFetched) {
        return _saySo(
          downloads,
          link,
          together,
          torrent,
          DownloadStopped.byDebrid(file.why),
        );
      }
    }
    final flow = await _saver.save(
      link,
      direct: direct,
      isFetched: isFetched,
      asks: direct != null && hasOthers,
      downloads: downloads.downloads,
      item: downloads.item(link),
      isInSight: () => !isOver,
    );
    if (flow == null) return;
    if (!await whenOnTop()) return flow.dispose();
    switch (flow.step) {
      case DownloadBegun(:final isNew):
        final saved = flow.link;
        flow.dispose();
        isNew
            ? _sayBegun(link, together, saved)
            : _showThere(downloads, link, together, saved);
      case _:
        await _ask(
          downloads,
          link,
          together,
          flow,
          isByDebrid: torrent != null,
        );
    }
  }

  /// [link] as debrid takes it, or null for one that is no magnet.
  static StreamResult? _torrentOf(SourceLink link) {
    final given = link.toStreamResult();
    return given != null && isMagnet(given) ? given : null;
  }

  /// Opens the dialog that says why debrid has no link to [torrent]'s file.
  Future<void> _saySo(
    PanelDownloads downloads,
    SourceLink link,
    SavedTogether? together,
    StreamResult torrent,
    DownloadStopped step,
  ) => _ask(
    downloads,
    link,
    together,
    DownloadFlow.stopped(
      step,
      downloads: downloads.downloads,
      item: downloads.item(link),
      episode: request.episode,
      link: torrent,
    ),
    isByDebrid: true,
  );

  /// Lets the frame go by with which the line of debrid's wait goes, and the next
  /// one, for a list that goes back to where it stood first. They give the focus
  /// back to what was pressed: a dialog takes it from there. False when another
  /// link was pressed meanwhile, or the panel has gone.
  Future<bool> _lineHasGone() async {
    final presses = _presses;
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!await whenOnTop() || presses != _presses) return false;
    FocusManager.instance.applyFocusChangesIfNeeded();
    return true;
  }

  /// Opens the dialog of [link]: what is wrong with it, or once more whether to
  /// save it.
  Future<void> _ask(
    PanelDownloads downloads,
    SourceLink link,
    SavedTogether? together,
    DownloadFlow flow, {
    required bool isByDebrid,
  }) async {
    if (isByDebrid && !await _lineHasGone() || !mounted) return flow.dispose();
    final opener = Opener();
    final answer = await showNfAlert<DownloadAnswer>(
      context,
      builder: (_) => ConfirmDownload.of(
        flow,
        name: downloads.name,
        source: _named(link),
        hasAnother: controller.hasAnotherToSave(link),
        others: _othersIn(together),
        isByDebrid: isByDebrid,
      ),
    );
    opener.focus();
    if (!mounted || isOver) return;
    switch (answer) {
      case null:
        break;
      case DownloadGoesOn(link: final saved):
        _saver.begun(link);
        _sayBegun(link, together, saved);
      case DownloadIsThere(link: final saved):
        _showThere(downloads, link, together, saved);
      case WantsAnotherLink(:final problem):
        if (speaksAgainstSource(problem, isByDebrid: isByDebrid)) {
          controller.refuse(link, problem);
        }
      case WantsAnotherFolder():
        ref.read(appNavigatorProvider).openSettings(SettingsPage.network);
    }
  }

  void _showThere(
    PanelDownloads downloads,
    SourceLink link,
    SavedTogether? together, [
    StreamResult? saved,
  ]) {
    // One that is ticked alone is shown as any other: nothing begins with it.
    if (_othersIn(together) > 0 && _goOnTogether(together, link, saved)) return;
    downloads.onThere(context, ref.read(downloads.state), closePanel);
  }

  /// What is saved with [link], null for nothing.
  SavedTogether? _togetherBy(SourceLink link) {
    final together = downloads?.together;
    return together != null &&
            together.count > 1 &&
            link.system == ExtensionSystem.nuvio &&
            ref.read(sourcesViewControllerProvider(request)).aim != null
        ? null
        : together;
  }

  /// How many of [together] are saved after the first, each from a link like its.
  static int _othersIn(SavedTogether? together) => (together?.count ?? 1) - 1;

  /// Whether [together] is saved with it: the others are queued by [saved], or by
  /// [link] as it is, and the panel closes.
  bool _goOnTogether(
    SavedTogether? together,
    SourceLink link,
    StreamResult? saved,
  ) {
    final stream =
        saved ??
        link.toStreamResult(
          languageName: ref.read(subtitleLanguageNameProvider),
        );
    if (together == null || stream == null) return false;
    closePanel();
    together.follow(stream);
    return true;
  }

  /// What a link is called: who found it, and its picture's height.
  static List<String> _named(SourceLink link) => [
    if (link.finderName.isEmpty) link.title else link.finderName,
    ?SourceTier.ofHeight(link.facts.height)?.label,
  ];

  void _sayBegun(SourceLink link, SavedTogether? together, StreamResult saved) {
    if (_goOnTogether(together, link, saved)) return;
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    final text = [
      // A magnet still: the download waits until debrid has the file.
      if (isMagnet(saved))
        l10n.libraryDebridFetches
      else
        l10n.titleDownloadBegun,
      ..._named(link),
    ].join(' · ');
    if (request.purpose == SourcesPurpose.download) closePanel();
    toasts.show(NfToast(text));
  }
}
