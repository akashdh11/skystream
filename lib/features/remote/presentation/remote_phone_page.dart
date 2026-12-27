import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        confirmNf,
        kNoListCount,
        NfButton,
        NfContext,
        NfIcons,
        NfInfoNote,
        NfRow,
        NfRowCaption,
        NfRowEnd,
        NfRowPlace,
        NfSpinner,
        NfToast,
        NfToastKind,
        NfToasts;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsBodyPlace;
import 'package:skystream/features/remote/application/remote_pairings_store.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_invitation.dart';
import 'package:skystream/features/remote/domain/remote_message.dart'
    show looksLikeName;
import 'package:skystream/features/remote/domain/remote_pairings.dart';
import 'package:skystream/features/remote/presentation/pair_forms.dart';
import 'package:skystream/features/remote/presentation/remote_screen.dart';
import 'package:skystream/features/remote/presentation/remote_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// "Phone remote" on a phone and a tablet: the TVs and computers that it steers,
/// those it could, and how one gets into the list.
class RemotePhonePage extends ConsumerStatefulWidget {
  const RemotePhonePage({super.key, required this.group});

  /// The name of the page's focus group.
  final String group;

  @override
  ConsumerState<RemotePhonePage> createState() => _RemotePhonePageState();
}

class _RemotePhonePageState extends ConsumerState<RemotePhonePage> {
  /// Whether something lies over the page already: a form, or the remote.
  bool _isBusy = false;

  late final AppLifecycleListener _seen = AppLifecycleListener(
    // The permission may have been given, or the network be another one.
    onResume: () => ref.invalidate(foundHostsProvider),
  );

  @override
  void initState() {
    super.initState();
    _seen;
  }

  @override
  void dispose() {
    _seen.dispose();
    super.dispose();
  }

  Future<void> _over(Future<void> Function() what) async {
    if (_isBusy) return;
    _isBusy = true;
    try {
      await what();
    } finally {
      _isBusy = false;
      // One that came meanwhile asks now.
      if (mounted) setState(() {});
    }
  }

  void _steer(PairedDevice device) => unawaited(
    _over(() {
      ref.read(remoteSessionProvider.notifier).use(device);
      return showRemote(context);
    }),
  );

  void _pair(NearbyHost host) => unawaited(_over(() => _pairWith(host)));

  Future<void> _pairWith(NearbyHost host) async {
    if (await showCodeForm(context, host) && mounted) await showRemote(context);
  }

  void _typeAddress() => unawaited(
    _over(() async {
      final host = await showAddressForm(context);
      if (host != null && mounted) await _pairWith(host);
    }),
  );

  /// Asks about an invitation that the camera brought. Any page of the web can
  /// make such a link, so nothing is connected before the person says so.
  Future<void> _ask(RemoteInvitation invitation) async {
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final name = invitation.name ?? 'SkyStream';
    final said = inOwnDirection(context, name);
    // A link that says it is a device of the person's, by its name or its id,
    // would take that one's place. The app may just have started with it: the
    // question waits until it is known who is on the list.
    final pairings = await ref.read(pairingsStoreProvider.future);
    if (!mounted) return;
    final isKnown = pairings.devices.any(
      (one) => one.id == invitation.id || looksLikeName(one.name, name),
    );
    // Each that may be called.
    final where = [
      for (final address in invitation.addresses) '$address:${invitation.port}',
    ].join('\n');
    final isWanted = await confirmNf(
      context,
      title: l10n.remoteInvite(said),
      body:
          '${isKnown ? l10n.remoteInviteKnown(said) : l10n.remoteInviteBody}'
          '\n\n$where',
      confirmLabel: l10n.remoteConnect,
    );
    if (!isWanted || !mounted) return;
    toasts.show(NfToast(l10n.remoteConnecting(said)));
    final why = await ref
        .read(remoteSessionProvider.notifier)
        .pair(
          NearbyHost(
            id: invitation.id,
            name: name,
            address: invitation.addresses.first,
            port: invitation.port,
          ),
          invitation.digits,
          alsoAt: invitation.addresses,
        );
    if (!mounted) return;
    if (why != null) {
      toasts.show(
        NfToast(refusalText(l10n, why, said), kind: NfToastKind.error),
      );
      return;
    }
    await showRemote(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final sides = ShellInsets.sidesOf(context);
    final group = widget.group;
    // Beside the list of the sections the page is drawn while the keys only rest
    // on its section: it looks for nothing then, and asks for no permission.
    final isChosen = SettingsBodyPlace.of(context).chosen;
    if (isChosen && ref.watch(openInvitationProvider) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _isBusy) return;
        final invitation = ref.read(openInvitationProvider.notifier).take();
        if (invitation != null) unawaited(_over(() => _ask(invitation)));
      });
    }
    final found = isChosen ? ref.watch(foundHostsProvider) : null;
    final pairings = ref.watch(pairingsStoreProvider).value;
    final devices = pairings?.devices ?? const <PairedDevice>[];
    final others = [
      for (final host in found?.value ?? const <NearbyHost>[])
        if (host.id != pairings?.id &&
            devices.every((device) => device.id != host.id))
          host,
    ];
    final settings = ref.watch(networkSettingsProvider);
    final isDenied = found?.error == NearbyFault.denied;
    var order = 0;
    return ListView(
      key: PageStorageKey<String>(group),
      semanticChildCount: kNoListCount,
      padding: EdgeInsetsDirectional.fromSTEB(
        sides.start + spacing.gutter,
        spacing.s8,
        sides.end + spacing.gutter,
        // The view's padding, not the media's (1E Ruling 31).
        math.max(
              ShellInsets.of(context).bottom,
              MediaQuery.viewPaddingOf(context).bottom,
            ) +
            spacing.s24,
      ),
      children: [
        if (devices.isNotEmpty) ...[
          NfRowCaption(l10n.remoteYourDevices),
          for (final (index, device) in devices.indexed)
            NfRow(
              key: ValueKey(device.id),
              title: device.name,
              icon: NfIcons.monitor,
              end: NfRowEnd.chevron,
              place: _placeOf(index, devices.length),
              stopId: '$group.device.$index',
              order: order++,
              onTap: () => _steer(device),
            ),
          SizedBox(height: tokens.sizes.groupsApart),
        ],
        NfRowCaption(l10n.remoteNearby),
        for (final (index, host) in others.indexed)
          NfRow(
            key: ValueKey(host.id),
            title: host.name,
            line: l10n.accountNotConnected,
            icon: NfIcons.monitor,
            end: NfRowEnd.chevron,
            place: index == 0 ? NfRowPlace.first : NfRowPlace.middle,
            stopId: '$group.found.$index',
            order: order++,
            onTap: () => _pair(host),
          ),
        NfRow(
          title: l10n.remoteTypeAddress,
          line: l10n.remoteTypeAddressLine,
          icon: NfIcons.keyboard,
          end: NfRowEnd.chevron,
          place: others.isEmpty ? NfRowPlace.only : NfRowPlace.last,
          stopId: '$group.address',
          order: order++,
          onTap: _typeAddress,
        ),
        SizedBox(height: spacing.s16),
        if (isDenied) ...[
          NfInfoNote(l10n.remoteNotAllowed, icon: NfIcons.alert),
          if (settings != null)
            Padding(
              padding: EdgeInsetsDirectional.only(top: spacing.s12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: NfButton(
                  label: l10n.titleDownloadOpenSettings,
                  stopId: '$group.settings',
                  order: order++,
                  onPressed: () => unawaited(settings()),
                ),
              ),
            ),
        ] else if (others.isEmpty) ...[
          if (found != null && !found.hasError)
            Padding(
              padding: EdgeInsetsDirectional.only(bottom: spacing.s16),
              child: Row(
                spacing: spacing.s12,
                children: [
                  const NfSpinner(),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        l10n.remoteLooking,
                        style: tokens.typography.label.copyWith(
                          color: tokens.colors.text2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          NfInfoNote(l10n.remoteHowTo(l10n.settings, l10n.phoneRemote)),
        ],
      ],
    );
  }

  static NfRowPlace _placeOf(int index, int count) => switch (index) {
    0 => count == 1 ? NfRowPlace.only : NfRowPlace.first,
    _ => index == count - 1 ? NfRowPlace.last : NfRowPlace.middle,
  };
}
