/// The dialog of a download that is on its way or has failed (plan 5B,
/// 5B-R18; TVN-44): how far it is, or what is wrong, with what can be done
/// about it. A title's page and Library open the same one.
library;

import 'dart:async' show Timer, unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfContext,
        NfIcons,
        NfMediaRowProgress,
        showNfAlert;
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:skystream/common/downloads/delete_question.dart';
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/common/downloads/out_of_sight.dart';
import 'package:skystream/common/downloads/streams_need_app.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the dialog has its download do. None is waited for: how the download
/// stands says what came of it. [drop] stops it and removes what has arrived.
typedef DownloadOrders = ({
  VoidCallback pause,
  VoidCallback resume,
  VoidCallback retry,
  VoidCallback drop,
});

/// The orders for the download [id] of a title's page.
DownloadOrders downloadOrdersOf(TitleDownloads downloads, DownloadId id) => (
  pause: () => unawaited(downloads.pause(id)),
  resume: () => unawaited(downloads.resume(id)),
  retry: () => unawaited(downloads.retry(id)),
  drop: () => unawaited(downloads.cancel(id)),
);

/// Shows how a download is doing, and follows it. [name] is what it is called,
/// [state] gives how it stands, null once there is no such download, and
/// [orders] are what the buttons do ([downloadOrdersOf]).
///
/// - Its first button stops one that isn't finished, or deletes a failed one.
///   It asks in the same dialog when something has arrived, and does it at once
///   when nothing has.
/// - Then Pause, Resume or Retry. When one failed for want of a link
///   (`linkExpired`, `noLink`, `unsupported`, or one of debrid's reasons),
///   [otherWay] is there in its place: "Select another source" on a title's
///   page, "Open settings" in Library when debrid needs a sign-in. **This
///   completes with true when it was pressed,** with the dialog closed and focus
///   back where it was, and the caller does what the button says. Without
///   [otherWay] it stays Retry, which looks for a link; only one that can't be
///   saved has no button then.
/// - One that can't get at its folder has "Open settings" in the place of Close:
///   there another folder can be chosen, and Retry then takes the download to
///   it. Not on iOS, which has nothing to choose.
/// - It closes by itself when the download is done or gone, also while it asks.
///   One that isn't on its way as this is called opens nothing.
Future<bool> showDownloadProgress(
  BuildContext context, {
  required DownloadOrders orders,
  required String name,
  required ProviderListenable<DownloadState?> state,
  String? otherWay,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final now = _standOf(container.read(state));
  if (now == null) return false;
  final way = await showNfAlert<_Way>(
    context,
    builder: (_) => _Progress(
      orders: orders,
      name: name,
      state: state,
      first: now,
      otherWay: otherWay,
    ),
  );
  if (way == _Way.folder) {
    container.read(appNavigatorProvider).openSettings(SettingsPage.network);
  }
  return way == _Way.other;
}

/// What the person wants that the dialog can't do itself.
enum _Way {
  /// What `otherWay` says.
  other,

  /// To choose another folder.
  folder,
}

/// What of a download changes the dialog's words and buttons. The rest is
/// numbers, which only [_Numbers] hears.
typedef _Stand = ({DownloadPhase phase, DownloadProblem? problem});

/// How [state] stands, or null when it is done or gone.
_Stand? _standOf(DownloadState? state) => switch (state) {
  null || DownloadState(phase: DownloadPhase.done) => null,
  DownloadState(:final phase, :final problem) => (
    phase: phase,
    problem: problem,
  ),
};

class _Progress extends ConsumerStatefulWidget {
  const _Progress({
    required this.orders,
    required this.name,
    required this.state,
    required this.first,
    required this.otherWay,
  });

  final DownloadOrders orders;
  final String name;
  final ProviderListenable<DownloadState?> state;

  /// How it stood when the dialog was opened.
  final _Stand first;
  final String? otherWay;

  @override
  ConsumerState<_Progress> createState() => _ProgressState();
}

class _ProgressState extends ConsumerState<_Progress> {
  /// What the dialog shows: how the download stood last, once it is done or
  /// gone and the dialog is on its way out.
  late _Stand _shown = widget.first;

  /// The question whether to stop or delete it, while it is asked. Its words
  /// stay as they were asked, whatever the download does meanwhile.
  RemovalWords? _question;

  /// Runs while no button takes a press: the dialog has just opened, or a
  /// button has just come to mean something else.
  Timer? _settling;

  void _settle() {
    _settling?.cancel();
    _settling = Timer(deleteQuestionSettles, () {});
  }

  @override
  void initState() {
    super.initState();
    _settle();
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  /// [press], but for the time in which no button takes one.
  VoidCallback _pressed(VoidCallback press) => () {
    if (!(_settling?.isActive ?? false)) press();
  };

  void _close([_Way? way]) => NfAlert.close(context, way);

  /// Stops or deletes it, or asks first.
  void _drop() {
    final state = ref.read(widget.state);
    if (state == null) return;
    if (!hasSomethingArrived(state)) return _dropNow();
    final l10n = AppLocalizations.of(context)!;
    _settle();
    setState(() {
      _question = state.phase == DownloadPhase.failed
          ? removalWordsOf(
              l10n,
              name: l10n.downloadNameInText(widget.name),
              isUnfinished: true,
            )
          : cancelWordsOf(l10n, bytes: state.receivedBytes);
    });
  }

  void _dropNow() {
    widget.orders.drop();
    _close();
  }

  void _keep() {
    _settle();
    setState(() => _question = null);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(widget.state.select(_standOf), (_, _) => _settle());
    final stand = ref.watch(widget.state.select(_standOf));
    if (stand != null) {
      _shown = stand;
    } else if (ModalRoute.isCurrentOf(context) ?? true) {
      // Once nothing lies over it: a pop would close that instead.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _close();
      });
    }
    final l10n = AppLocalizations.of(context)!;
    if (_question case final question?) {
      return NfAlert(
        title: question.title,
        body: question.body,
        actions: [
          NfAlertAction(
            id: 'keep',
            label: question.cancel ?? l10n.cancel,
            onPressed: _pressed(_keep),
          ),
          NfAlertAction(
            id: 'confirm',
            label: question.confirm,
            role: NfAlertRole.danger,
            onPressed: _pressed(_dropNow),
          ),
        ],
      );
    }
    final (:phase, :problem) = _shown;
    return NfAlert(
      title: switch (phase) {
        DownloadPhase.queued => l10n.libraryStatusQueued,
        DownloadPhase.waiting => l10n.libraryStatusWaiting,
        DownloadPhase.paused => l10n.downloadPaused,
        DownloadPhase.failed => l10n.libraryDownloadFailed,
        DownloadPhase.starting ||
        DownloadPhase.running ||
        DownloadPhase.done => l10n.downloading,
      },
      body: widget.name,
      actions: _actionsOf(l10n),
      child: _Numbers(widget.state, _shown),
    );
  }

  static bool _isForWantOfLink(DownloadProblem? problem) => switch (problem) {
    DownloadProblem.linkExpired ||
    DownloadProblem.noLink ||
    DownloadProblem.debridSignIn ||
    DownloadProblem.debridFetches ||
    DownloadProblem.debridAccount ||
    DownloadProblem.unsupported => true,
    _ => false,
  };

  List<NfAlertAction> _actionsOf(AppLocalizations l10n) {
    final (:phase, :problem) = _shown;
    final orders = widget.orders;
    final drop = NfAlertAction(
      id: 'drop',
      label: phase == DownloadPhase.failed
          ? l10n.delete
          : l10n.libraryCancelDownload,
      role: NfAlertRole.danger,
      onPressed: _pressed(_drop),
    );
    final close = NfAlertAction(
      id: 'close',
      label: l10n.close,
      onPressed: _pressed(_close),
    );
    // One button from phase to phase, so that focus stays on it.
    NfAlertAction go(
      String label,
      VoidCallback press, {
      NfAlertRole role = NfAlertRole.plain,
    }) => NfAlertAction(
      id: 'go',
      label: label,
      role: role,
      onPressed: _pressed(press),
    );
    return switch (phase) {
      DownloadPhase.failed => [
        drop,
        if (problem == DownloadProblem.noPermission &&
            defaultTargetPlatform != TargetPlatform.iOS)
          NfAlertAction(
            id: 'folder',
            label: l10n.titleDownloadOpenSettings,
            onPressed: _pressed(() => _close(_Way.folder)),
          )
        else
          close,
        if (_isForWantOfLink(problem) && widget.otherWay != null)
          go(widget.otherWay!, () => _close(_Way.other), role: NfAlertRole.main)
        else if (problem != DownloadProblem.unsupported)
          go(l10n.retry, orders.retry, role: NfAlertRole.main),
      ],
      DownloadPhase.paused => [drop, go(l10n.resume, orders.resume), close],
      _ => [drop, go(l10n.pause, orders.pause), close],
    };
  }
}

/// The bar with what has arrived, and under it the speed and the time left, or
/// what there is to say in their place. It hears every tick, and nothing round
/// it is built again.
///
/// The place under the bar is as high for each of them, so the buttons stay
/// where they are as a download starts, pauses and goes on.
class _Numbers extends ConsumerWidget {
  const _Numbers(this.state, this.shown);

  final ProviderListenable<DownloadState?> state;

  /// How the download stands, or stood last.
  final _Stand shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final type = tokens.typography;
    final now = ref.watch(state);
    final (:phase, :problem) = shown;
    final received = now?.receivedBytes;
    final total = now?.totalBytes;
    // Only a stream's size is guessed, until all of it is there.
    final isGuess = now?.isSizeGuess ?? false;
    final percent = total == null || total <= 0
        ? null
        : l10n.downloadPercent(received ?? 0, total);
    final sentence = switch (phase) {
      DownloadPhase.queued => l10n.libraryQueuedHint,
      DownloadPhase.starting => l10n.libraryStatusStarting,
      DownloadPhase.waiting => downloadWaitText(l10n, problem),
      DownloadPhase.failed => downloadProblemText(
        l10n,
        problem ?? DownloadProblem.other,
      ),
      DownloadPhase.running ||
      DownloadPhase.paused ||
      DownloadPhase.done => null,
    };
    final caption = type.caption.copyWith(color: tokens.colors.text3);
    final value = type.body.copyWith(
      color: tokens.colors.text1,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final scaler = MediaQuery.textScalerOf(context);
    Widget figure(IconData icon, String label, String? text) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: spacing.s4,
            children: [
              Icon(
                icon,
                size: scaler.scale(caption.fontSize!),
                color: caption.color,
              ),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: caption,
                ),
              ),
            ],
          ),
          Text(
            text ?? '–',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: value,
          ),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.s12,
      children: [
        NfMediaRowProgress(
          // Dashes only for one that runs. Any other stands still.
          value: switch (now?.progress) {
            final part? => part,
            null => phase == DownloadPhase.running ? null : 0,
          },
          caption: l10n.downloadArrived(received, total, isGuess: isGuess),
          percent: percent,
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight:
                scaledLineHeight(scaler, caption) +
                scaledLineHeight(scaler, value),
          ),
          child: sentence != null
              ? Text(
                  sentence,
                  style: type.body.copyWith(
                    color: phase == DownloadPhase.failed
                        ? tokens.colors.dangerText
                        : tokens.colors.text1,
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.s12,
                  children: [
                    figure(
                      NfIcons.download,
                      l10n.speed,
                      phase == DownloadPhase.paused
                          ? l10n.statusPaused
                          : switch (now?.bytesPerSecond) {
                              final speed? => l10n.downloadSpeed(speed),
                              null => null,
                            },
                    ),
                    figure(NfIcons.timer, l10n.remaining, switch (now?.left) {
                      final left? when phase != DownloadPhase.paused =>
                        l10n.downloadTimeLeft(left),
                      _ => null,
                    }),
                  ],
                ),
        ),
        if (isGuess &&
                switch (ref.watch(streamsNeedAppProvider)) {
                  StreamNeed.nothing => false,
                  StreamNeed.begin =>
                    phase == DownloadPhase.queued ||
                        phase == DownloadPhase.waiting,
                  StreamNeed.all => phase != DownloadPhase.failed,
                } ||
            // Only the open app finds its link.
            (now?.isWithoutLink ?? false) && ref.watch(restsOutOfSightProvider))
          Text(l10n.libraryOnlyWhileOpen, style: caption),
      ],
    );
  }
}
