import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfInfoNote,
        NfPickerOption,
        NfPickerPill,
        confirmNf,
        showNfFullScreen,
        showNfPicker;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/remote/application/remote_pairings_store.dart';
import 'package:skystream/features/remote/application/remote_providers.dart'
    show openInvitationProvider;
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/data/remote_opening.dart'
    show RemoteRefusal;
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';
import 'package:skystream/features/remote/presentation/pair_forms.dart';
import 'package:skystream/features/remote/presentation/remote_buttons.dart';
import 'package:skystream/features/remote/presentation/remote_film.dart';
import 'package:skystream/features/remote/presentation/remote_sheets.dart';
import 'package:skystream/features/remote/presentation/remote_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the remote over the whole window, for the device that is in use.
Future<void> showRemote(BuildContext context) =>
    showNfFullScreen<void>(context, builder: (_) => const RemoteScreen());

/// The phone as the remote of a TV or a computer: the arrows with OK, Back,
/// Home, Search and the volume, and while something plays the film's own
/// controls in their place.
///
/// The line to the device stands while it is open.
class RemoteScreen extends ConsumerStatefulWidget {
  const RemoteScreen({super.key});

  @override
  ConsumerState<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends ConsumerState<RemoteScreen> {
  late final RemoteSession _session = ref.read(remoteSessionProvider.notifier);
  void Function()? _letGo;

  /// Whether the arrows are wanted although something plays.
  bool _wantsButtons = false;

  /// As wide as a remote gets on a tablet.
  static const double _most = 440;

  @override
  void initState() {
    super.initState();
    // Not while the page is built: the line is another provider's state.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _letGo = _session.hold();
    });
  }

  @override
  void dispose() {
    // Not while the widgets are taken down: it changes the session.
    if (_letGo case final letGo?) scheduleMicrotask(letGo);
    super.dispose();
  }

  Future<void> _choose() async {
    final l10n = AppLocalizations.of(context)!;
    final devices =
        ref.read(pairingsStoreProvider).value?.devices ??
        const <PairedDevice>[];
    final device = ref.read(remoteSessionProvider).device;
    if (device == null) return;
    final picked = await showNfPicker(
      context,
      title: l10n.remoteYourDevices,
      options: [
        for (final one in devices)
          NfPickerOption(one.name, icon: NfIcons.monitor),
        NfPickerOption(
          l10n.cloudStreamRemove,
          line: device.name,
          icon: NfIcons.trash,
        ),
      ],
      current: devices.indexWhere((one) => one.id == device.id),
    );
    if (picked == null || !mounted) return;
    if (picked < devices.length) return _session.use(devices[picked]);
    final isSure = await confirmNf(
      context,
      title: l10n.removeRepoConfirm(inOwnDirection(context, device.name)),
      body: l10n.remoteForgetDevice,
      confirmLabel: l10n.cloudStreamRemove,
      danger: true,
    );
    if (isSure) await _session.forget(device);
  }

  /// Connects the phone anew to a device that has forgotten it.
  Future<void> _pair() async {
    final device = ref.read(remoteSessionProvider).device;
    if (device == null) return;
    final PairedDevice(:id, :name, :address, :port) = device;
    final host = NearbyHost(id: id, name: name, address: address, port: port);
    if (await showCodeForm(context, host) && mounted) _session.again();
  }

  @override
  Widget build(BuildContext context) {
    // The camera brought another code picture: the page under this one asks.
    final route = ModalRoute.of(context);
    ref.listen(openInvitationProvider, (_, invitation) {
      if (invitation == null || route == null) return;
      Navigator.of(context)
        ..popUntil((one) => identical(one, route))
        ..pop();
    });
    // The device was the last one, and is removed.
    ref.listen(remoteSessionProvider.select((now) => now.device), (_, device) {
      if (device == null) unawaited(Navigator.of(context).maybePop());
    });
    // Another film has its own controls first again.
    ref.listen(remoteSessionProvider.select((now) => now.film == null), (_, _) {
      if (_wantsButtons) setState(() => _wantsButtons = false);
    });
    final (:device, :link, :why, :hasFilm) = ref.watch(
      remoteSessionProvider.select(
        (now) => (
          device: now.device,
          link: now.link,
          why: now.why,
          hasFilm: now.film != null,
        ),
      ),
    );
    if (device == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    final isOn = link == RemoteLink.on;
    final head = Row(
      spacing: spacing.s8,
      children: [
        NfIconButton(
          icon: NfIcons.chevronDown,
          tooltip: l10n.close,
          style: NfIconButtonStyle.floating,
          stopId: 'remote.close',
          onPressed: () => unawaited(Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: Center(
            child: NfPickerPill(
              label: device.name,
              icon: NfIcons.monitor,
              stopId: 'remote.device',
              onPressed: () => unawaited(_choose()),
            ),
          ),
        ),
        NfIconButton(
          icon: NfIcons.keyboard,
          tooltip: l10n.remoteKeyboard,
          style: NfIconButtonStyle.floating,
          stopId: 'remote.keyboard',
          onPressed: isOn
              ? () => unawaited(showRemoteKeyboard(context, device.name))
              : null,
        ),
      ],
    );
    final Widget body;
    if (!isOn) {
      body = _NoLine(
        name: device.name,
        why: link == RemoteLink.lost ? why : null,
        onRetry: _session.again,
        onPair: () => unawaited(_pair()),
      );
    } else if (hasFilm && !_wantsButtons) {
      body = RemoteFilmControls(
        deviceName: device.name,
        onButtons: () => setState(() => _wantsButtons = true),
      );
    } else {
      body = RemoteButtons(
        onFilm: hasFilm ? () => setState(() => _wantsButtons = false) : null,
      );
    }
    return ColoredBox(
      color: context.nf.colors.base,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _most * 2),
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                spacing.gutter,
                spacing.s12,
                spacing.gutter,
                spacing.s16,
              ),
              child: Column(
                spacing: spacing.s16,
                children: [
                  head,
                  Expanded(child: body),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What stands in the remote's place while there is no line.
class _NoLine extends StatelessWidget {
  const _NoLine({
    required this.name,
    required this.why,
    required this.onRetry,
    required this.onPair,
  });

  final String name;

  /// Why, or null while it is being opened.
  final RemoteRefusal? why;
  final VoidCallback onRetry;

  /// Asks for the digits: the device knows this phone no more.
  final VoidCallback onPair;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    return Center(
      child: SingleChildScrollView(
        child: Semantics(
          liveRegion: true,
          child: switch (why) {
            null => Text(
              l10n.remoteConnecting(inOwnDirection(context, name)),
              textAlign: TextAlign.center,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text2,
              ),
            ),
            final why => Column(
              mainAxisSize: MainAxisSize.min,
              spacing: tokens.spacing.s16,
              children: [
                NfInfoNote(
                  refusalText(l10n, why, inOwnDirection(context, name)),
                  icon: NfIcons.alert,
                ),
                if (why == RemoteRefusal.unknown)
                  NfButton(
                    label: l10n.remoteConnect,
                    stopId: 'remote.connect',
                    onPressed: onPair,
                  )
                else
                  NfButton(
                    label: l10n.retry,
                    stopId: 'remote.retry',
                    onPressed: onRetry,
                  ),
              ],
            ),
          },
        ),
      ),
    );
  }
}
