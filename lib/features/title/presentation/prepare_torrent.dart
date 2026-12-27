import 'dart:async' show Timer, unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfAlertAction, showNfAlert;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/features/title/presentation/overlay_opener.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Says "Preparing torrent…" over [context]'s page, with Cancel, while [work]
/// gets one ready for another player (plan 4E, 4E-R13), and completes with what
/// it gives.
///
/// Null when the person gave up, by Cancel, Back or Esc, or when the page went
/// with the alert over it: the scope that [work] was given is cancelled then, and
/// what it still gives is dropped. Null too, and nothing is begun, while anything
/// lies over the page.
///
/// It may take minutes: nobody knows how long, so nothing here counts.
Future<T?> whilePreparingTorrent<T extends Object>(
  BuildContext context,
  Future<T> Function(CallScope scope) work,
) async {
  if (!isOnTop(context)) return null;
  final opener = Opener();
  final ready = await showNfAlert<T>(
    context,
    dismissible: false,
    builder: (_) => _Preparing<T>(work: work),
  );
  opener.focus();
  return ready;
}

class _Preparing<T extends Object> extends StatefulWidget {
  const _Preparing({required this.work});

  final Future<T> Function(CallScope scope) work;

  @override
  State<_Preparing<T>> createState() => _PreparingState<T>();
}

class _PreparingState<T extends Object> extends State<_Preparing<T>> {
  final CallScope _scope = CallScope();

  /// Runs while Cancel takes no press ([kUnpressed]).
  final Timer _unpressed = Timer(kUnpressed, () {});

  /// What came while something lay over the alert, which a pop would close in its
  /// place.
  T? _held;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((ModalRoute.isCurrentOf(context) ?? true) && _held != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_held case final ready? when mounted) _deliver(ready);
      });
    }
  }

  @override
  void dispose() {
    _unpressed.cancel();
    _scope.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    final ready = await widget.work(_scope);
    if (mounted && !_scope.isCancelled) _deliver(ready);
  }

  void _deliver(T ready) {
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    _held = onTop ? null : ready;
    if (onTop) NfAlert.close(context, ready);
  }

  void _cancel() {
    if (_unpressed.isActive) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) NfAlert.close(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopScope(
      // At once, and not only once the alert has faded out.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _scope.cancel();
      },
      child: NfAlert.waiting(
        text: l10n.playerPreparingTorrent,
        action: NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: _cancel,
        ),
      ),
    );
  }
}
