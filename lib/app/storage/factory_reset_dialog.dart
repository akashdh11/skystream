import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfCheckRow,
        NfContext,
        NfForm,
        showNfAlert,
        showNfDialog;
import 'package:skystream/app/storage/factory_reset.dart'
    show FactoryReset, ResetObstacle;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Asks whether everything is to be deleted, and does it after a yes: [reset].
///
/// The question has a tick, and its button is off until that is set, because
/// this can't be undone. Cancel, Back and a tap outside keep everything. Then
/// "Clearing…" shows, and with it what is in the way of the reset, if anything
/// is, and what a person can do about it.
///
/// It needs no provider: it opens from Settings and from the pages of a start
/// that failed.
Future<void> askFactoryReset(BuildContext context, FactoryReset reset) async {
  final sizes = context.nf.sizes;
  final sure = await showNfDialog<bool>(
    context,
    title: AppLocalizations.of(context)!.factoryResetDialogTitle,
    width: sizes.alertWidth,
    padding: sizes.alertPadding,
    builder: (_) => const _Question(),
  );
  if (!(sure ?? false) || !context.mounted) return;
  await showNfAlert<void>(
    context,
    // A tap beside it, while it works, wouldn't be meant.
    dismissible: false,
    builder: (_) => _Reset(reset),
  );
}

class _Question extends StatefulWidget {
  const _Question();

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  bool _sure = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfForm(
      help: '${l10n.factoryResetDialogContent}\n\n${l10n.settingsFactoryStays}',
      fields: [
        NfCheckRow(
          label: l10n.settingsFactorySure,
          value: _sure,
          autofocus: true,
          stopId: 'form.sure',
          onChanged: (sure) => setState(() => _sure = sure),
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'reset',
          label: l10n.factoryReset,
          role: NfAlertRole.danger,
          onPressed: _sure ? () => NfForm.close(context, true) : null,
        ),
      ],
    );
  }
}

/// The reset at work, and what is in its way.
class _Reset extends StatefulWidget {
  const _Reset(this.reset);

  final FactoryReset reset;

  @override
  State<_Reset> createState() => _ResetState();
}

class _ResetState extends State<_Reset> {
  final Set<ResetObstacle> _passed = {};

  /// What is in the way, or null while it works.
  ResetObstacle? _obstacle;

  /// Whether something is on its way out: from here on there is no way back.
  bool _finishing = false;

  /// Whether it has been, so that "Nothing was changed" may be untrue: the
  /// unfinished downloads go first.
  bool _hasBegun = false;

  /// Whether the person has left. The alert is still mounted while it closes,
  /// and nothing more may go then.
  bool _left = false;

  @override
  void initState() {
    super.initState();
    unawaited(_go());
  }

  Future<void> _go() async {
    var obstacle = await widget.reset.prepare({..._passed});
    if (!mounted || _left) return;
    if (obstacle == null) {
      setState(() => _finishing = _hasBegun = true);
      obstacle = await widget.reset.finish(
        Localizations.localeOf(context),
        passed: {..._passed},
      );
      if (!mounted) return;
    }
    setState(() {
      _finishing = false;
      _obstacle = obstacle;
    });
  }

  void _again([ResetObstacle? past]) {
    if (past != null) _passed.add(past);
    setState(() => _obstacle = null);
    unawaited(_go());
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_finishing,
    onPopInvokedWithResult: (didPop, _) => _left = _left || didPop,
    child: _alert(context, AppLocalizations.of(context)!),
  );

  Widget _alert(BuildContext context, AppLocalizations l10n) {
    final cancel = NfAlertAction(
      id: 'cancel',
      label: l10n.cancel,
      onPressed: _finishing ? null : () => NfAlert.close(context),
    );
    final obstacle = _obstacle;
    if (obstacle == null) {
      return NfAlert.waiting(text: l10n.settingsResetClearing, action: cancel);
    }
    final again = NfAlertAction(
      id: 'again',
      label: l10n.retry,
      role: NfAlertRole.main,
      onPressed: _again,
    );
    final rest = NfAlertAction(
      id: 'rest',
      label: l10n.settingsFactoryRest,
      role: NfAlertRole.danger,
      onPressed: () => _again(obstacle),
    );
    final text = switch (obstacle) {
      ResetObstacle.downloads => l10n.settingsFactoryDownloads,
      ResetObstacle.signIns => l10n.settingsFactorySignIns,
      ResetObstacle.storage =>
        _hasBegun
            ? l10n.settingsFactoryStopped
            : '${l10n.settingsResetRefused} ${l10n.settingsResetNeedsRoom}',
      ResetObstacle.system => l10n.settingsFactoryRefused,
    };
    return NfAlert(
      title: l10n.factoryReset,
      // The first step has stopped them for the rest of this run.
      body: _hasBegun ? '$text ${l10n.settingsFactoryDownloadsOff}' : text,
      actions: switch (obstacle) {
        ResetObstacle.downloads ||
        ResetObstacle.signIns => [cancel, rest, again],
        ResetObstacle.storage => [cancel, again],
        ResetObstacle.system => [
          cancel,
          NfAlertAction(
            id: 'settings',
            label: l10n.settingsFactoryOpenSettings,
            role: NfAlertRole.main,
            onPressed: () => unawaited(widget.reset.openAppSettings()),
          ),
        ],
      },
    );
  }
}
