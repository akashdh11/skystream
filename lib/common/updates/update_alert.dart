import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerState, ConsumerStatefulWidget;
import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfContext,
        NfProgressBar,
        NfToast,
        NfToasts;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/links/open_link.dart';
import 'package:skystream/common/updates/app_update.dart';
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/release_notes.dart';
import 'package:skystream/common/updates/update_check.dart';
import 'package:skystream/common/updates/update_download.dart';
import 'package:skystream/common/updates/update_words.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the dialog about the version [tag] shows: its notes, how far its file
/// has come, that it can be installed, or what went wrong. `UpdateDialog` opens
/// it.
class UpdateAlert extends ConsumerStatefulWidget {
  const UpdateAlert({
    super.key,
    required this.tag,
    required this.release,
    required this.unasked,
    required this.installing,
  });

  /// The release it is about.
  final String tag;

  /// Null when only the tag is known, and the file is there or on its way.
  final AppRelease? release;

  /// Whether it came by itself: it takes no press for its first half second.
  final bool unasked;

  /// Whether the system's installer opens at once.
  final bool installing;

  @override
  ConsumerState<UpdateAlert> createState() => _UpdateAlertState();
}

class _UpdateAlertState extends ConsumerState<UpdateAlert> {
  /// Until this has run out, a press was meant for the page below.
  Timer? _settling;

  /// Whether the button that was pressed is still at it.
  bool _isBusy = false;

  /// Whether the release has nothing that runs here.
  bool _hasNoFile = false;

  /// What came of the last way to the installer.
  InstallAnswer? _answer;

  /// Why GitHub, asked for the release's files, gave none.
  UpdateProblem? _unanswered;

  /// The release it is about: a newer one once GitHub names one.
  late String _tag = widget.tag;
  late AppRelease? _release = widget.release;

  @override
  void initState() {
    super.initState();
    if (widget.unasked) {
      _settling = Timer(const Duration(milliseconds: 500), () {
        setState(() => _settling = null);
      });
    }
    if (ref.read(appFetchesUpdatesProvider)) {
      // Who waited here for the file gets what they asked for.
      ref.listenManual(updateDownloadProvider, (before, now) {
        if (before is UpdateFileComing &&
            _isMine(now) is UpdateFileReady &&
            _isLookedAt) {
          unawaited(_install());
        }
      });
      if (widget.installing && _file is UpdateFileReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_install());
        });
      }
    }
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  /// Whether somebody has it before them: not while it closes, nor while
  /// another app is in front, which an installer must not cover.
  bool get _isLookedAt =>
      (ModalRoute.isCurrentOf(context) ?? true) &&
      switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
        _ => false,
      };

  /// [file] if it is of this dialog's release.
  UpdateFile? _isMine(UpdateFile file) => switch (file) {
    UpdateFileComing(:final tag) ||
    UpdateFileReady(:final tag) ||
    UpdateFileFailed(:final tag) => tag == _tag ? file : null,
    NoUpdateFile() => null,
  };

  UpdateFile? get _file => ref.read(appFetchesUpdatesProvider)
      ? _isMine(ref.read(updateDownloadProvider))
      : null;

  /// Does [work] for the button that was pressed, which is busy meanwhile.
  Future<void> _press(Future<void> Function() work) async {
    if (_isBusy || _settling != null) return;
    setState(() => _isBusy = true);
    try {
      await work();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Asks GitHub for the newest release, which the dialog is about from then
  /// on. Says whether there is one.
  Future<bool> _ask() async {
    final answer = await ref.read(appUpdateProvider.notifier).check();
    if (!mounted) return false;
    switch (answer) {
      case NoUpdateAnswer(:final problem):
        setState(() => _unanswered = problem);
        return false;
      case UpToDate():
        // The release has been taken back since.
        NfToasts.of(context).show(
          NfToast(
            AppLocalizations.of(context)!.updateLine(
              ref.read(appUpdateProvider),
              const NoUpdateFile(),
              clock.now(),
            ),
          ),
        );
        NfAlert.close(context);
        return false;
      case NewerRelease(:final release):
        setState(() {
          _unanswered = null;
          _release = release;
          _tag = release.tag;
        });
        return true;
    }
  }

  Future<void> _update() => _press(() async {
    // After a start only the tag is known. And a file that isn't what the
    // release says may have been put right there since.
    final asks = switch (_file) {
      UpdateFileFailed(why: UpdateFileProblem.damaged) => true,
      _ => _release == null,
    };
    if (asks && !await _ask()) return;
    final release = _release!;
    ReleaseFile? file;
    try {
      file = (await ref.read(updateTargetProvider.future))
          .choose(release.files);
    } on Object catch (error) {
      talker.warning('Update: the device is unknown (${error.runtimeType})');
    }
    if (!mounted) return;
    if (!ref.read(appFetchesUpdatesProvider)) {
      await openLink(context, file?.address ?? release.page);
      if (mounted) NfAlert.close(context);
    } else if (file == null) {
      setState(() => _hasNoFile = true);
    } else {
      _answer = null;
      // Not awaited: it goes on when the dialog is gone.
      unawaited(
        ref.read(updateDownloadProvider.notifier).fetch(release.tag, file),
      );
    }
  });

  Future<void> _openPage() => _press(() async {
    await openLink(context, _release!.page);
    // The browser has it from here, as on a device where it gets the file.
    _hasNoFile = false;
    if (mounted) NfAlert.close(context);
  });

  Future<void> _install() => _press(() async {
    setState(() => _answer = null);
    final answer = await ref
        .read(updateDownloadProvider.notifier)
        .install(_tag);
    if (mounted) setState(() => _answer = answer);
  });

  void _close() {
    if (_settling == null) NfAlert.close(context);
  }

  /// Whether something went wrong that it still says.
  bool get _hasFailed =>
      _hasNoFile ||
      _unanswered != null ||
      _file is UpdateFileFailed ||
      switch (_answer) {
        null || InstallAnswer.begun => false,
        InstallAnswer.notAllowed ||
        InstallAnswer.refused ||
        InstallAnswer.gone => true,
      };

  /// It has been closed, by a button or by Back. Who has read of this release
  /// isn't told of it again, unless it failed or is still on its way. One that
  /// was taken back may come again.
  void _closed() {
    if (_hasFailed || _file is UpdateFileComing) return;
    if (ref.read(appUpdateProvider).newer != _tag) return;
    final prefs = ref.read(preferencesProvider);
    unawaited(
      prefs
          .set(PrefKeys.declinedUpdateTag, _tag)
          .then<void>(
            (_) {},
            onError: (Object error) => talker.warning(
              'Update: the answer was not kept (${error.runtimeType})',
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final file = ref.watch(appFetchesUpdatesProvider)
        ? _isMine(ref.watch(updateDownloadProvider))
        : null;
    final later = NfAlertAction(
      id: 'later',
      label: l10n.later,
      onPressed: _close,
    );
    NfAlertAction main(String id, String label, Future<void> Function() work) =>
        NfAlertAction(
          id: id,
          label: label,
          role: NfAlertRole.main,
          busy: _isBusy,
          onPressed: () => unawaited(work()),
        );

    final (
      String? body,
      Widget? child,
      List<NfAlertAction> actions,
    ) = switch (file) {
      UpdateFileComing(:final percent) => (
        null,
        _Coming(percent),
        [NfAlertAction(id: 'hide', label: l10n.updateHide, onPressed: _close)],
      ),
      UpdateFileReady() => (
        switch (_answer) {
          InstallAnswer.notAllowed => l10n.updateNotAllowed,
          InstallAnswer.refused => l10n.updateNotOpened,
          _ => l10n.updateReady(versionText(_tag)),
        },
        null,
        [later, main('install', l10n.install, _install)],
      ),
      _ when _unanswered != null => (
        l10n.updateCheckProblem(_unanswered!),
        null,
        [later, main('update', l10n.retry, _update)],
      ),
      UpdateFileFailed() => (
        l10n.updateFileProblem(file),
        null,
        [later, main('update', l10n.retry, _update)],
      ),
      _ when _hasNoFile => (
        l10n.updateNoFile,
        null,
        [later, main('page', l10n.updateOpenPage, _openPage)],
      ),
      _ => (
        switch (ref.watch(keptAppVersionProvider).value) {
          _ when _answer == InstallAnswer.gone => l10n.updateGone,
          final own? => l10n.updateYouHave(own.split(' ').first),
          null => null,
        },
        _notes(l10n),
        [later, main('update', l10n.updateNow, _update)],
      ),
    };
    return PopScope<Object?>(
      canPop: _settling == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _closed();
      },
      child: NfAlert(
        title: l10n.updateAvailableTag(_tag),
        body: body,
        actions: actions,
        child: child,
      ),
    );
  }

  Widget? _notes(AppLocalizations l10n) {
    final notes = plainReleaseNotes(_release?.notes ?? '');
    if (notes.isEmpty) return null;
    final nf = context.nf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: nf.spacing.s4,
      children: [
        Text(
          l10n.updateWhatsNew,
          style: nf.typography.label.copyWith(color: nf.colors.text1),
        ),
        Text(
          notes,
          style: nf.typography.body.copyWith(color: nf.colors.text2),
          // They are in the language of who wrote them, not in the app's.
          textDirection: Bidi.detectRtlDirectionality(notes)
              ? TextDirection.rtl
              : TextDirection.ltr,
        ),
      ],
    );
  }
}

/// How far the file has come.
class _Coming extends StatelessWidget {
  const _Coming(this.percent);

  final int? percent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final nf = context.nf;
    final style = nf.typography.body.copyWith(color: nf.colors.text2);
    final percent = this.percent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: nf.spacing.s12,
      children: [
        Row(
          spacing: nf.spacing.s12,
          children: [
            // Told to a screen reader once, when it begins: the percent beside
            // it would interrupt it a hundred times.
            Expanded(
              child: Semantics(
                container: true,
                liveRegion: true,
                label: l10n.downloadingUpdate,
                child: ExcludeSemantics(
                  child: Text(l10n.downloadingUpdate, style: style),
                ),
              ),
            ),
            if (percent != null)
              Text(l10n.updatePercent(percent), style: style),
          ],
        ),
        NfProgressBar(value: percent == null ? null : percent / 100),
        if (nf.device == DeviceClass.tv)
          Text(
            l10n.updateHideLine,
            style: nf.typography.caption.copyWith(color: nf.colors.text2),
          ),
      ],
    );
  }
}
