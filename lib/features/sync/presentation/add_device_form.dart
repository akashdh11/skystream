import 'dart:async' show Completer, unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusMemory,
        FormFactor,
        NfAlertAction,
        NfAlertRole,
        NfCodeBox,
        NfContext,
        NfForm,
        NfIcons,
        NfInfoNote,
        NfQrCode,
        NfToast,
        NfToastKind,
        NfToasts,
        afterFrameFocus,
        showNfDialog,
        showNfForm;
import 'package:sky_data/seal.dart' show showCode;
import 'package:sky_data/sync.dart' show SyncInvitation, SyncTrouble;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/sync/server_in_use.dart'
    show ownServerProvider;
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/features/sync/application/sync_code_is_over.dart';
import 'package:skystream/features/sync/domain/sync_link.dart';
import 'package:skystream/features/sync/presentation/sync_held.dart';
import 'package:skystream/features/sync/presentation/sync_locks.dart';
import 'package:skystream/features/sync/presentation/sync_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Shows a code that lets another device in, to scan and to type, and closes by
/// itself once one has come: a toast names it then.
Future<void> showAddDevice(BuildContext context) async {
  if (syncIsHeld(context)) return;
  final l10n = AppLocalizations.of(context)!;
  final toasts = NfToasts.of(context);
  Widget form(BuildContext _) => const _AddDevice();
  // A TV's panel is too narrow for the picture beside the code.
  final name = FormFactor.peek(context).isTv
      ? await showNfDialog<String>(context, title: l10n.syncAdd, builder: form)
      : await showNfForm<String>(context, title: l10n.syncAdd, builder: form);
  if (name == null) return;
  toasts.show(NfToast(l10n.syncCame(name), kind: NfToastKind.success));
}

/// The picture and the code stand side by side, or one under the other on a
/// phone, both always: not every camera opens a link of an app.
///
/// Left before a device has come, the code stays good for its time.
class _AddDevice extends ConsumerStatefulWidget {
  const _AddDevice();

  @override
  ConsumerState<_AddDevice> createState() => _AddDeviceState();
}

class _AddDeviceState extends ConsumerState<_AddDevice> {
  final FocusNode _box = FocusNode(debugLabel: 'Add a device: code');

  /// The devices that were there before.
  late final Set<String> _known = {
    for (final device in ref.read(syncProvider).others) device.id,
  };

  /// The invitation, or null while it is asked for.
  SyncInvitation? _now;
  bool _hasRunOut = false;

  /// The profiles whose PIN was given.
  final Set<String> _unlocked = {};

  /// Done as the form goes: no code is made then that nobody sees.
  final Completer<void> _left = Completer();

  bool get _isOver => _hasRunOut || _now?.trouble != null;

  @override
  void initState() {
    super.initState();
    _known;
    // Not while the tree is built: it changes a provider.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_ask()));
  }

  @override
  void dispose() {
    _left.complete();
    _box.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    if (!mounted) return;
    setState(() {
      _now = null;
      _hasRunOut = false;
    });
    SyncInvitation invitation;
    try {
      if (!await unlockProfiles(context, ref, _unlocked)) {
        if (mounted) NfForm.close(context);
        return;
      }
      if (!mounted) return;
      invitation = await ref
          .read(syncProvider.notifier)
          .invite(unlocked: _unlocked, left: _left.future);
    } on Object {
      // The device's secure store refuses, or its storage failed.
      invitation = (code: null, until: null, trouble: SyncTrouble.stuck);
    }
    if (!mounted) return;
    setState(() => _now = invitation);
    _placeFocus();
  }

  /// On the code, where an OK too many finds nothing to do, or on the button
  /// that begins again.
  void _placeFocus() => afterFrameFocus(() {
    if (!mounted) return;
    if (!_isOver) return _box.requestFocus();
    FocusEngine.of(context).focusStop(
      FocusMemory.routeKeyOf(context),
      _canGoOn ? 'form.go' : 'form.cancel',
    );
  }, requestFrame: true);

  /// Whether another try may help here.
  bool get _canGoOn => _now?.trouble != SyncTrouble.gone;

  void _look(SyncState state) {
    for (final device in state.others) {
      if (_known.contains(device.id)) continue;
      return NfForm.close(
        context,
        syncDeviceName(AppLocalizations.of(context)!, device.name, device.kind),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncProvider, (_, state) => _look(state));
    if (_now?.until case final until?) {
      ref.listen(syncCodeIsOverProvider(until), (_, isOver) {
        if (!isOver) return;
        setState(() => _hasRunOut = true);
        _placeFocus();
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final trouble = _now?.trouble;
    return NfForm(
      fields: [
        if (!_isOver)
          _PictureAndCode(
            code: _now?.code,
            server: ref.watch(ownServerProvider),
            node: _box,
          )
        else
          Semantics(
            container: true,
            liveRegion: true,
            child: NfInfoNote(
              trouble == null
                  ? l10n.syncRanOut
                  : syncTroubleText(l10n, trouble),
              icon: NfIcons.alert,
            ),
          ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.close,
          onPressed: () => NfForm.close(context),
        ),
        if (_isOver && _canGoOn)
          NfAlertAction(
            id: 'go',
            label: trouble == null ? l10n.accountCodeNew : l10n.retry,
            role: NfAlertRole.main,
            onPressed: () => unawaited(_ask()),
          ),
      ],
    );
  }
}

/// What isn't there yet has its room, so that nothing moves as the code comes.
class _PictureAndCode extends StatelessWidget {
  const _PictureAndCode({
    required this.code,
    required this.server,
    required this.node,
  });

  final String? code;

  /// The server of a person's own that this device uses, or null.
  final ServerAddress? server;
  final FocusNode node;

  /// How large the picture is: on a TV it is scanned from the sofa.
  static const double _size = 200, _onPhone = 234, _onTv = 220;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final code = this.code;
    final isPhone = tokens.device == DeviceClass.phone;
    final size = switch (tokens.device) {
      DeviceClass.phone => _onPhone,
      DeviceClass.tv => _onTv,
      _ => _size,
    };
    final align = isPhone ? TextAlign.center : TextAlign.start;
    final quiet = tokens.typography.body.copyWith(color: tokens.colors.text2);
    final picture = code == null
        ? SizedBox.square(
            dimension: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.colors.surface4,
                borderRadius: BorderRadius.circular(tokens.radii.card),
              ),
            ),
          )
        : NfQrCode(
            data: SyncLink.of(code, server: server),
            size: size,
            semanticLabel: l10n.syncPicture,
          );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.syncScan, style: tokens.typography.titleM, textAlign: align),
        SizedBox(height: spacing.s4),
        Text(
          l10n.syncOrType(l10n.settings, l10n.backupAndSync, l10n.syncEnter),
          style: quiet,
          textAlign: align,
        ),
        SizedBox(height: spacing.s12),
        if (code == null)
          NfCodeBox.waiting(
            waitingLabel: l10n.accountCodeAsking,
            focusNode: node,
            autofocus: true,
            stopId: 'form.code',
          )
        else
          NfCodeBox(
            code: showCode(code),
            focusNode: node,
            autofocus: true,
            stopId: 'form.code',
          ),
        SizedBox(height: spacing.s8),
        Text(l10n.syncOnce, style: quiet, textAlign: align),
        // The picture has it in it, and the code doesn't.
        if (server case final server?) ...[
          SizedBox(height: spacing.s8),
          Text(
            l10n.syncAddServer(l10n.server, serverName(l10n, server)),
            style: quiet,
            textAlign: align,
          ),
        ],
      ],
    );
    return isPhone
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: spacing.s16,
            children: [
              Center(child: picture),
              words,
            ],
          )
        : Row(
            spacing: spacing.s24,
            children: [
              picture,
              Expanded(child: words),
            ],
          );
  }
}
