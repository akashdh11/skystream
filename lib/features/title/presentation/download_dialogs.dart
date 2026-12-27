/// The dialogs of a title page's downloads (plan 4E, 4E-R7, R8 and R10;
/// TVN-42 to 44): the one that says what will be saved, from where, how big it is
/// and where it goes, and the one of a film or an episode that is saved. Those of
/// one on its way, and the question before a delete, are Library's too
/// (`lib/common/downloads/`).
library;

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfAlertAction, NfAlertRole, NfContext, NfIcons;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult;
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/links/system_settings.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/application/download_flow.dart';
import 'package:skystream/features/title/application/download_presses.dart'
    show TakenDownload, TakenOnes, takenDownloadsProvider;
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/sources_panel_header.dart'
    show debridStepOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a [ConfirmDownload] closes with. Null is Cancel.
@immutable
sealed class DownloadAnswer {
  const DownloadAnswer();
}

/// It has begun, from [link]: for a torrent the one that debrid gave, or the
/// torrent itself while debrid still fetches its file.
final class DownloadGoesOn extends DownloadAnswer {
  const DownloadGoesOn(this.link);

  final StreamResult link;
}

/// It was there already. [link] is what it would have been saved from.
final class DownloadIsThere extends DownloadAnswer {
  const DownloadIsThere(this.link);

  final StreamResult link;
}

/// This link won't do because of [problem], and the person wants another.
final class WantsAnotherLink extends DownloadAnswer {
  const WantsAnotherLink(this.problem);

  final DownloadProblem problem;
}

/// It can't be saved where it was to go, and the person wants to choose another
/// folder in the settings.
final class WantsAnotherFolder extends DownloadAnswer {
  const WantsAnotherFolder();
}

/// What a press shows on a download that was taken before and isn't in the queue yet:
/// what it waits for, and Cancel, with which it closes with true. It closes by itself
/// once that is over.
class WaitsForTurn extends ConsumerStatefulWidget {
  const WaitsForTurn({super.key, required this.id, required this.how});

  final DownloadId id;

  /// How far it was as it was pressed.
  final TakenDownload how;

  @override
  ConsumerState<WaitsForTurn> createState() => _WaitsForTurnState();
}

class _WaitsForTurnState extends ConsumerState<WaitsForTurn> {
  final SecondPress _second = SecondPress()..begin();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final now = ref.watch(
      takenDownloadsProvider.select((taken) => taken.waitOf(widget.id)),
    );
    if (now != widget.how && (ModalRoute.isCurrentOf(context) ?? true)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) NfAlert.close(context);
      });
    }
    return NfAlert.waiting(
      text: widget.how == TakenDownload.asks
          ? l10n.resolving
          : l10n.downloadIsQueued,
      action: NfAlertAction(
        id: 'cancel',
        label: l10n.cancel,
        onPressed: _second.guard(() => NfAlert.close(context, true)),
      ),
    );
  }
}

/// The one dialog between a link and its download: what `showNfAlert` holds. It
/// changes from "Checking…" to the size and on to what went wrong, and nothing
/// opens over it.
///
/// - **Download now** has the focus from the start. Pressed before the check has
///   ended it waits for that, and starts then.
/// - **With a problem** its button is the way on: another link where there is
///   one, Retry when the network or the site is to blame. When the app may not
///   save files it is the system's settings, or our own for a folder that the
///   person chose, and where the system has no such page. Else there is only
///   Close.
/// - A press within half a second after a button has come to mean something else,
///   or after the dialog came up, does nothing ([SecondPress]).
/// - **A torrent goes through debrid** (4E-R15), and the dialog says so. Nobody is
///   asked before Download now is pressed. Then it says each step, and Cancel ends
///   that too.
class ConfirmDownload extends ConsumerStatefulWidget {
  /// Checks [link], which is to be saved as [item] or as its [episode]. For a
  /// torrent [askDebrid] asks for its file first, once the person wants it.
  ConfirmDownload({
    super.key,
    required TitleDownloads downloads,
    required MultimediaItem item,
    required Episode? episode,
    required StreamResult link,
    required this.name,
    required this.source,
    required this.hasAnother,
    this.others = 0,
    AskDebrid? askDebrid,
  }) : isByDebrid = askDebrid != null,
       isOnMobileData = false,
       _begin = (() => DownloadFlow(
         downloads: downloads,
         item: item,
         episode: episode,
         link: link,
         byDebrid: askDebrid,
         canWait: others == 0,
       ));

  /// Goes on with [flow], a link that was checked before the dialog opened, or that
  /// is on its way already. It belongs to the dialog from now on.
  ConfirmDownload.of(
    DownloadFlow flow, {
    super.key,
    required this.name,
    required this.source,
    required this.hasAnother,
    this.others = 0,
    this.isByDebrid = false,
    this.isOnMobileData = false,
  }) : _begin = (() => flow);

  final DownloadFlow Function() _begin;

  /// What is saved: "Glass Harbor · S1 E4 · The Lighthouse".
  final String name;

  /// What the link is called and where it comes from, never with more of its
  /// address than the host.
  final List<String> source;

  /// Whether another link is worth a try.
  final bool hasAnother;

  /// How many episodes are saved after it, each from a link like this one.
  final int others;

  /// Whether debrid makes what is saved.
  final bool isByDebrid;

  /// Whether it would use the person's mobile data, which it says.
  final bool isOnMobileData;

  @override
  ConsumerState<ConfirmDownload> createState() => _ConfirmDownloadState();
}

class _ConfirmDownloadState extends ConsumerState<ConfirmDownload> {
  late final DownloadFlow _flow = widget._begin();
  final SecondPress _settling = SecondPress()..begin();

  late DownloadStep _shown = _flow.step;

  /// Whether the person had said yes before the dialog opened.
  late final bool _isWanted = switch (_flow.step) {
    DownloadChecking(:final isWanted) => isWanted,
    DownloadStarting() => true,
    _ => false,
  };

  /// What has come to an end while something lay over the dialog: a pop would
  /// close that instead.
  DownloadAnswer? _held;

  @override
  void initState() {
    super.initState();
    _isWanted;
    _flow.addListener(_go);
    // It has begun since the dialog was asked for, and nothing more will come.
    if (_flow.step is DownloadBegun) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _go();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((ModalRoute.isCurrentOf(context) ?? true) && _held != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _held != null) _close(_held);
      });
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  void _go() {
    final step = _flow.step;
    if (step is DownloadBegun) {
      final link = _flow.link;
      _close(step.isNew ? DownloadGoesOn(link) : DownloadIsThere(link));
      return;
    }
    // Download now has come to mean something else, or means itself again. Or
    // there is something to read before it.
    final isNews = switch (step) {
      DownloadStopped() => true,
      DownloadReady(:final check) => check.hasLostFolder,
      _ => false,
    };
    if (isNews || _shown is DownloadStopped) _settling.begin();
    setState(() => _shown = step);
  }

  void _close(DownloadAnswer? answer) {
    _held = answer;
    NfAlert.close(context, answer);
  }

  /// Opens the system's settings. Whoever comes back finds Download now again. A
  /// TV can have no page for that: another folder may do.
  Future<void> _toSettings(Future<bool> Function() open) async {
    bool didOpen;
    try {
      didOpen = await open();
    } on Object {
      didOpen = false;
    }
    if (!mounted) return;
    didOpen ? _flow.again() : _close(const WantsAnotherFolder());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopScope(
      // As it is left, not when it has faded: a check that passes in between
      // would start what was cancelled.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _flow.end();
      },
      child: NfAlert(
        title: switch (_shown) {
          DownloadStopped() => l10n.downloadUnavailable,
          DownloadReady() => l10n.confirmDownload,
          // Nobody is asked anything: it only takes a while.
          _ => _isWanted ? l10n.download : l10n.confirmDownload,
        },
        body: widget.name,
        actions: _actionsOf(l10n),
        child: _Lines(
          source: widget.source,
          others: widget.others,
          isByDebrid: widget.isByDebrid,
          isOnMobileData: widget.isOnMobileData,
          step: _shown,
        ),
      ),
    );
  }

  List<NfAlertAction> _actionsOf(AppLocalizations l10n) {
    final step = _shown;
    // One button from step to step, so that the focus stays on it.
    NfAlertAction go(String label, VoidCallback press, {bool busy = false}) =>
        NfAlertAction(
          id: 'go',
          label: label,
          role: NfAlertRole.main,
          busy: busy,
          onPressed: _settling.guard(press),
        );
    final way = switch (step) {
      DownloadByDebrid() ||
      DownloadChecking(isWanted: false) ||
      DownloadReady() => go(l10n.downloadNow, _flow.download),
      DownloadFetching() ||
      DownloadChecking() => go(l10n.titleDownloadChecking, () {}, busy: true),
      DownloadStarting() ||
      DownloadBegun() => go(l10n.starting, () {}, busy: true),
      final DownloadStopped step => _wayOutOf(step, l10n, go),
    };
    return [
      NfAlertAction(
        id: 'cancel',
        label: way == null ? l10n.close : l10n.cancel,
        onPressed: _settling.guard(() => _close(null)),
      ),
      ?way,
    ];
  }

  /// What to do about [step], or null when there is nothing.
  NfAlertAction? _wayOutOf(
    DownloadStopped step,
    AppLocalizations l10n,
    NfAlertAction Function(String label, VoidCallback press) go,
  ) {
    final DownloadStopped(:problem, :isChosenFolder) = step;
    switch (problem) {
      case DownloadProblem.noNetwork || DownloadProblem.siteBusy:
        return go(l10n.retry, _flow.again);
      case DownloadProblem.noPermission:
        // No link gets in where the app may not write. An iPhone has nothing to
        // set for it, neither here nor there.
        if (defaultTargetPlatform == TargetPlatform.iOS) return null;
        final open = isChosenFolder ? null : ref.read(systemSettingsProvider);
        return go(
          l10n.titleDownloadOpenSettings,
          open == null
              ? () => _close(const WantsAnotherFolder())
              : () => unawaited(_toSettings(open)),
        );
      case DownloadProblem.noSpace ||
          DownloadProblem.tooLarge ||
          DownloadProblem.linkExpired ||
          DownloadProblem.noLink ||
          DownloadProblem.debridSignIn ||
          DownloadProblem.debridFetches ||
          DownloadProblem.debridAccount ||
          DownloadProblem.unsupported ||
          DownloadProblem.other:
        return widget.hasAnother
            ? go(
                l10n.selectAnotherSource,
                () => _close(WantsAnotherLink(problem)),
              )
            : null;
    }
  }
}

/// Where the file comes from, how big it is and where it goes, or what is wrong.
///
/// The last two lines have their room from the start, so the buttons stay where
/// they are when the answer comes. A screen reader hears that answer.
class _Lines extends StatelessWidget {
  const _Lines({
    required this.source,
    required this.others,
    required this.isByDebrid,
    required this.isOnMobileData,
    required this.step,
  });

  final List<String> source;
  final int others;
  final bool isByDebrid;
  final bool isOnMobileData;
  final DownloadStep step;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final style = tokens.typography.body.copyWith(color: tokens.colors.text2);
    final (size, place, problem) = switch (step) {
      // Said over it where others follow.
      DownloadByDebrid() => (
        others > 0 ? null : l10n.titleDownloadByDebrid,
        null,
        null,
      ),
      DownloadFetching(:final progress) => (
        debridStepOf(l10n, progress),
        null,
        null,
      ),
      DownloadChecking() => (l10n.titleDownloadChecking, null, null),
      DownloadReady(:final check) || DownloadStarting(:final check) => (
        l10n.downloadSizeIn(check),
        l10n.downloadPlaceIn(check),
        null,
      ),
      DownloadStopped(:final problem, :final isComing, :final isChosenFolder) =>
        (
          null,
          null,
          isComing
              ? downloadWaitText(l10n, problem)
              : isChosenFolder
              ? l10n.libraryFolderUnwritable
              : downloadProblemText(l10n, problem),
        ),
      // The dialog is on its way out.
      DownloadBegun() => (null, null, null),
    };
    final line = scaledLineHeight(MediaQuery.textScalerOf(context), style);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.s4,
      children: [
        Text(
          source.map((part) => inOwnDirection(context, part)).join(' · '),
          style: style,
        ),
        if (isOnMobileData) Text(l10n.titleDownloadOnMobileData, style: style),
        if (others > 0)
          Visibility(
            // They won't come from this one.
            visible: step is! DownloadStopped,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s4,
              children: [
                Text(l10n.titleDownloadMore(others), style: style),
                if (isByDebrid)
                  Text(l10n.titleDownloadAllByDebrid, style: style),
              ],
            ),
          ),
        Semantics(
          container: true,
          liveRegion: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 2 * line + spacing.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s4,
              children: [
                if (size != null)
                  Text(
                    size,
                    // Not each percent of what debrid fetches.
                    semanticsLabel: switch (step) {
                      DownloadFetching(:final progress) => debridStepOf(
                        l10n,
                        progress,
                        says: false,
                      ),
                      _ => null,
                    },
                    style: style,
                  ),
                if (place != null) Text(place, style: style),
                if (problem != null)
                  Text(
                    problem,
                    style: style.copyWith(color: tokens.colors.dangerText),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What a check that has passed says to the person who saves the link.
extension PassedCheckText on AppLocalizations {
  /// How large it is, or why nobody can say yet.
  String downloadSizeIn(DownloadCheck check) => switch (check) {
    // Nothing is known of its size, nor whether it fits.
    DownloadCheck(problem: DownloadProblem.siteBusy) => libraryWaitsBusy,
    DownloadCheck(problem: DownloadProblem.debridFetches) =>
      libraryDebridFetches,
    DownloadCheck(:final bytes?) when bytes > 0 => downloadSize(
      bytes,
      isGuess: check.isSizeGuess,
    ),
    _ => titleDownloadSizeUnknown,
  };

  /// Where it goes: the folder's name when the person has chosen one, else the
  /// usual one of the system.
  String downloadPlaceIn(DownloadCheck check) {
    if (check.hasLostFolder) return libraryFolderLost;
    final folder = p.basename(check.folder?.trim() ?? '');
    if (folder.isNotEmpty) {
      return titleDownloadToFolder(downloadNameInText(folder));
    }
    return defaultTargetPlatform == TargetPlatform.iOS
        ? titleDownloadToApp
        : titleDownloadToUsual;
  }
}

/// What an [AlreadyDownloaded] closes with. Null is Cancel.
@immutable
sealed class SavedAnswer {
  const SavedAnswer();
}

final class PlaySaved extends SavedAnswer {
  const PlaySaved(this.copy);

  final DownloadedCopy copy;
}

/// [isReachable] is false when the file's card or drive is out.
final class DeleteSaved extends SavedAnswer {
  const DeleteSaved({required this.isReachable});

  final bool isReachable;
}

/// The dialog of one that is saved: Play now, Delete and Cancel. Play now has the
/// focus. When its folder can't be reached it says so, and offers no play.
///
/// It closes by itself when the download goes, as when its file was deleted
/// outside the app.
class AlreadyDownloaded extends ConsumerStatefulWidget {
  const AlreadyDownloaded({
    super.key,
    required this.name,
    required this.state,
    required this.copy,
  });

  final String name;
  final ProviderListenable<DownloadState?> state;

  /// The file, null when it can't be reached. A press on Play now before it has
  /// come waits for it.
  final Future<DownloadedCopy?> copy;

  @override
  ConsumerState<AlreadyDownloaded> createState() => _AlreadyDownloadedState();
}

class _AlreadyDownloadedState extends ConsumerState<AlreadyDownloaded> {
  final SecondPress _settling = SecondPress()..begin();
  DownloadedCopy? _copy;
  bool _isOutOfReach = false;
  bool _wantsPlay = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    DownloadedCopy? copy;
    try {
      copy = await widget.copy;
    } on Object {
      // As good as out of reach.
    }
    if (!mounted) return;
    if (copy != null && _wantsPlay) return _close(PlaySaved(copy));
    // Play now goes, and the focus on to Close ([NfAlert]).
    if (copy == null) _settling.begin();
    setState(() {
      _copy = copy;
      _isOutOfReach = copy == null;
    });
  }

  void _play() {
    if (_copy case final copy?) return _close(PlaySaved(copy));
    setState(() => _wantsPlay = true);
  }

  void _close(SavedAnswer? answer) => NfAlert.close(context, answer);

  @override
  Widget build(BuildContext context) {
    final isThere = ref.watch(
      widget.state.select((state) => state?.phase == DownloadPhase.done),
    );
    if (!isThere && (ModalRoute.isCurrentOf(context) ?? true)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _close(null);
      });
    }
    final l10n = AppLocalizations.of(context)!;
    return NfAlert(
      title: widget.name,
      body: _isOutOfReach
          ? l10n.libraryFileOutOfReach
          : l10n.videoAlreadyDownloadedPrompt,
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: _isOutOfReach ? l10n.close : l10n.cancel,
          onPressed: _settling.guard(() => _close(null)),
        ),
        NfAlertAction(
          id: 'delete',
          label: l10n.delete,
          icon: NfIcons.trash,
          role: NfAlertRole.danger,
          onPressed: _settling.guard(
            () => _close(DeleteSaved(isReachable: !_isOutOfReach)),
          ),
        ),
        if (!_isOutOfReach)
          NfAlertAction(
            id: 'play',
            label: l10n.playNow,
            icon: NfIcons.play,
            role: NfAlertRole.main,
            busy: _wantsPlay,
            onPressed: _settling.guard(_play),
          ),
      ],
    );
  }
}
