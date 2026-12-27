import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfAlertAction,
        NfAlertRole,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfForm,
        NfIcons,
        NfTextField,
        NfToast,
        NfToastKind,
        NfToasts,
        confirmNf,
        showNfForm;
import 'package:sky_data/sync.dart' show ServerCheck;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/links/open_link.dart' show openLink;
import 'package:skystream/common/sync/server_in_use.dart';
import 'package:skystream/common/sync/sync.dart' show moveSync, syncProvider;
import 'package:skystream/features/sync/application/server_asker.dart';
import 'package:skystream/features/sync/presentation/sync_held.dart';
import 'package:skystream/features/sync/presentation/sync_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The guide for a server of one's own (`docs/own-server.md`).
final Uri kOwnServerGuide = Uri.parse(
  'https://github.com/akashdh11/skystream/blob/HEAD/docs/own-server.md',
);

/// Asks for the server that the sync and the watch parties go over.
Future<void> showServerForm(BuildContext context) => showNfForm<void>(
  context,
  title: AppLocalizations.of(context)!.server,
  builder: (_) => const _ServerForm(),
);

/// The text of the address's field. A [TextEditingController] says its text in a
/// dump of the widgets, which a report can hold; this one doesn't.
class _AddressText extends TextEditingController {
  _AddressText({super.text});

  @override
  String toString() => describeIdentity(this);
}

class _ServerForm extends ConsumerStatefulWidget {
  const _ServerForm();

  @override
  ConsumerState<_ServerForm> createState() => _ServerFormState();
}

class _ServerFormState extends ConsumerState<_ServerForm> {
  late final ServerAddress? _ours = ref.read(skyStreamServerProvider);

  /// The one of their own that is in use, or null.
  late final ServerAddress? _own = ref.read(ownServerProvider);

  /// Whether SkyStream's is there and not in use: another one is entered, or
  /// something that is none.
  late final bool _canGoBack =
      _ours != null && ref.read(serverInUseProvider) != _ours;
  late final _AddressText _text = _AddressText(text: _own?.text);

  /// Whether an address is being checked, or the change made.
  bool _isBusy = false;

  /// Whether the change is made: nothing else can be pressed then.
  bool _isMoving = false;

  /// Which check is waited for: the answer to an older one counts for nothing.
  int _checks = 0;
  String Function(AppLocalizations l10n)? _fault;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _edited(String _) {
    // What is checked is not what stands there any more.
    final isChecking = _isBusy && !_isMoving;
    if (isChecking) _checks++;
    if (_fault == null && !isChecking) return;
    setState(() {
      _fault = null;
      if (isChecking) _isBusy = false;
    });
  }

  /// Takes what was typed, once something at that address has said that it is a
  /// server for this.
  Future<void> _use() async {
    if (_isBusy) return;
    // Where there is none of SkyStream's to go back to, an empty field means none.
    if (_text.text.trim().isEmpty && _own != null && _ours == null) {
      return _move(null);
    }
    final (:address, :wantsHttps) = ServerAddress.read(_text.text);
    if (address == null) {
      return setState(
        () =>
            _fault = (l10n) =>
                wantsHttps ? l10n.serverWantsHttps : l10n.extFaultNoAddress,
      );
    }
    if (address == ref.read(serverInUseProvider)) return NfForm.close(context);
    // SkyStream's own needs no question, whoever types it.
    if (address == _ours) return _move(null);
    setState(() {
      _isBusy = true;
      _fault = null;
    });
    final turn = ++_checks;
    final check = await ref.read(serverAskerProvider)(address);
    if (!mounted || turn != _checks) return;
    setState(() {
      _isBusy = false;
      _fault = switch (check) {
        ServerCheck.ready => null,
        ServerCheck.unreachable => (l10n) => l10n.serverNotReached,
        ServerCheck.other => (l10n) => l10n.serverOther,
        ServerCheck.unready => (l10n) => l10n.serverUnready,
      };
    });
    if (check == ServerCheck.ready) await _move(address);
  }

  /// Goes back to SkyStream's, and waits for no check for that.
  Future<void> _useOurs() async {
    if (_isMoving) return;
    _checks++;
    setState(() => _isBusy = false);
    await _move(null);
  }

  /// Has the sync and the parties go over [server], or SkyStream's for null. A
  /// device that syncs with others is asked first: it leaves them.
  Future<void> _move(ServerAddress? server) async {
    if (_isBusy) return;
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    // The form can go meanwhile, and the change isn't left half done.
    final read = ProviderScope.containerOf(context, listen: false).read;
    final sync = read(syncProvider);
    if (sync.isOn && syncIsHeld(context)) return;
    if (sync.others.isNotEmpty) {
      final isSure = await confirmNf(
        context,
        title: l10n.serverMoveTitle,
        body: l10n.serverMoveBody,
        confirmLabel: server == null ? l10n.serverUseOurs : l10n.serverUse,
        startOnCancel: true,
      );
      if (!isSure || !mounted) return;
    }
    setState(() => _isBusy = _isMoving = true);
    try {
      await moveSync(read, server);
      final now = read(serverInUseProvider);
      if (now != null) {
        toasts.show(NfToast(serverLine(l10n, now, ours: _ours)));
      }
    } on Object {
      // The device's secure store refuses to give up a key, or to keep one.
      toasts.show(NfToast(l10n.syncNotKept, kind: NfToastKind.error));
    }
    if (mounted) NfForm.close(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfForm(
      help: l10n.serverHelp,
      fields: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: NfButton(
            label: l10n.serverGuide,
            icon: NfIcons.external,
            style: context.nf.device == DeviceClass.tv
                ? NfButtonStyle.tonal
                : NfButtonStyle.text,
            stopId: 'form.guide',
            onPressed: () => unawaited(openLink(context, kOwnServerGuide)),
          ),
        ),
        NfTextField(
          controller: _text,
          label: l10n.remoteAddress,
          hint: 'https://',
          error: _fault?.call(l10n),
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onChanged: _edited,
          onSubmitted: (_) => unawaited(_use()),
          stopId: 'form.address',
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        if (_canGoBack)
          NfAlertAction(
            id: 'ours',
            label: l10n.serverUseOurs,
            onPressed: () => unawaited(_useOurs()),
          ),
        NfAlertAction(
          id: 'go',
          label: l10n.serverUse,
          role: NfAlertRole.main,
          busy: _isBusy,
          onPressed: () => unawaited(_use()),
        ),
      ],
    );
  }
}
