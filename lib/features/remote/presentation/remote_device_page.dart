import 'dart:async' show scheduleMicrotask, unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        confirmNf,
        DeviceClass,
        kNoListCount,
        NfButton,
        NfContext,
        NfIcons,
        NfInfoNote,
        NfQrCode,
        NfRow,
        NfRowCaption,
        NfRowPlace;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/remote/remote_icons.dart';
import 'package:skystream/common/settings/settings.dart'
    show PrefValue, SettingsBodyPlace;
import 'package:skystream/features/remote/application/remote_host_control.dart';
import 'package:skystream/features/remote/application/remote_pairings_store.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_invitation.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';
import 'package:skystream/features/remote/presentation/remote_words.dart';
import 'package:skystream/features/settings/settings.dart' show settingSaver;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// "Phone remote" on a TV and a computer: the switch, how a phone is connected,
/// and the phones that are.
///
/// The six digits are the way that works with every phone; the picture beside
/// them is for a camera that opens the app's links. Both are there only while
/// the page is open: whoever isn't in front of the screen can't connect.
class RemoteDevicePage extends ConsumerStatefulWidget {
  const RemoteDevicePage({super.key, required this.group});

  /// The name of the page's focus group.
  final String group;

  @override
  ConsumerState<RemoteDevicePage> createState() => _RemoteDevicePageState();
}

class _RemoteDevicePageState extends ConsumerState<RemoteDevicePage> {
  static const _switch = PrefValue(PrefKeys.phoneRemote);

  late final RemoteHostControl _control = ref.read(
    remoteHostControlProvider.notifier,
  );

  /// The app comes back into sight: maybe from the system's settings.
  late final AppLifecycleListener _seen = AppLifecycleListener(
    onResume: () => unawaited(_control.lookAgain()),
  );

  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _seen;
    unawaited(_control.lookAgain());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Beside the list of the sections the page is drawn while the keys only rest
    // on its section: it shows no digits then.
    _show(isOpen: SettingsBodyPlace.of(context).chosen);
  }

  void _show({required bool isOpen}) {
    if (_isOpen == isOpen) return;
    _isOpen = isOpen;
    // Not while the page is built: the digits are another provider's state.
    scheduleMicrotask(() => _control.showDigits(isOpen: isOpen));
  }

  @override
  void dispose() {
    _seen.dispose();
    _show(isOpen: false);
    super.dispose();
  }

  Future<void> _remove(PairedPhone phone) async {
    final l10n = AppLocalizations.of(context)!;
    final isSure = await confirmNf(
      context,
      title: l10n.removeRepoConfirm(
        inOwnDirection(context, phoneName(l10n, phone)),
      ),
      body: l10n.remoteForgetPhone,
      confirmLabel: l10n.cloudStreamRemove,
      danger: true,
    );
    if (isSure) await _control.forget(phone.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final sizes = tokens.sizes;
    final sides = ShellInsets.sidesOf(context);
    final isOn = ref.watch(_switch.shown);
    final host = ref.watch(remoteHostControlProvider);
    final phones =
        ref.watch(pairingsStoreProvider).value?.phones ?? const <PairedPhone>[];
    var order = 0;
    return ListView(
      key: PageStorageKey<String>(widget.group),
      semanticChildCount: kNoListCount,
      padding: EdgeInsetsDirectional.fromSTEB(
        sides.start + spacing.gutter,
        0,
        sides.end + spacing.gutter,
        // The view's padding, not the media's (1E Ruling 31).
        math.max(
              ShellInsets.of(context).bottom,
              MediaQuery.viewPaddingOf(context).bottom,
            ) +
            spacing.s24,
      ),
      children: [
        NfRow.toggle(
          title: l10n.remoteAllow,
          line: l10n.remoteAllowLine,
          icon: RemoteIcons.phone,
          value: isOn,
          onChanged: settingSaver(context, _switch, rowId: 'phone-remote'),
          stopId: '${widget.group}.allow',
          order: order++,
        ),
        if (isOn && host.hasFailed)
          _Below(
            child: _Note(
              text: l10n.remoteNotOpened,
              button: l10n.retry,
              stopId: '${widget.group}.retry',
              order: order++,
              onPressed: () => unawaited(_control.switchTo(isOn: true)),
            ),
          ),
        if (isOn && host.isOpen) ...[
          _Below(
            child: _Pairing(host: host, group: widget.group, order: order++),
          ),
          ..._notes(l10n, host, () => order++),
        ],
        if (phones.isNotEmpty) ...[
          SizedBox(height: sizes.groupsApart),
          NfRowCaption(l10n.remotePhones),
          for (final (index, phone) in phones.indexed)
            Padding(
              key: ValueKey(phone.id),
              padding: EdgeInsetsDirectional.only(
                top: index == 0 ? 0 : sizes.rowsApart,
              ),
              child: NfRow(
                title: phoneName(l10n, phone),
                line: host.connected.contains(phone.id)
                    ? l10n.accountConnected
                    : l10n.accountNotConnected,
                icon: RemoteIcons.phone,
                place: _placeOf(index, phones.length),
                stopId: '${widget.group}.phone.$index',
                order: order++,
                onTap: () => unawaited(_remove(phone)),
              ),
            ),
        ],
      ],
    );
  }

  /// What stands in the way of a phone, as far as the device can tell.
  Iterable<Widget> _notes(
    AppLocalizations l10n,
    RemoteHostState host,
    int Function() order,
  ) sync* {
    final settings = ref.watch(networkSettingsProvider);
    if (host.addresses.isEmpty) {
      yield _Below(child: NfInfoNote(l10n.remoteNoNetwork));
      return;
    }
    if (host.fault case final fault?) {
      final isDenied = fault == NearbyFault.denied;
      yield _Below(
        child: _Note(
          text: isDenied ? l10n.remoteNotAllowed : l10n.remoteNotSeen,
          button: isDenied && settings != null
              ? l10n.titleDownloadOpenSettings
              : null,
          stopId: '${widget.group}.settings',
          order: order(),
          onPressed: () => unawaited(settings?.call()),
        ),
      );
    } else if (defaultTargetPlatform == TargetPlatform.windows &&
        !host.hasHadAPhone &&
        settings != null) {
      yield _Below(
        child: _Note(
          text: l10n.remoteWindows,
          button: l10n.titleDownloadOpenSettings,
          stopId: '${widget.group}.settings',
          order: order(),
          onPressed: () => unawaited(settings()),
        ),
      );
    }
  }

  static NfRowPlace _placeOf(int index, int count) => switch (index) {
    0 => count == 1 ? NfRowPlace.only : NfRowPlace.first,
    _ => index == count - 1 ? NfRowPlace.last : NfRowPlace.middle,
  };
}

/// A part of the page under another one.
class _Below extends StatelessWidget {
  const _Below({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(top: context.nf.sizes.groupsApart),
    child: child,
  );
}

/// A note, with a button under it where there is something to do.
class _Note extends StatelessWidget {
  const _Note({
    required this.text,
    required this.button,
    required this.stopId,
    required this.order,
    required this.onPressed,
  });

  final String text;
  final String? button;
  final String stopId;
  final int order;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: context.nf.spacing.s12,
    children: [
      NfInfoNote(text, icon: NfIcons.alert),
      if (button case final button?)
        NfButton(
          label: button,
          stopId: stopId,
          order: order,
          onPressed: onPressed,
        ),
    ],
  );
}

/// How a phone is connected: the steps with the digits, and beside them, or
/// under them in a narrow window, the picture that says the same to a camera.
class _Pairing extends StatelessWidget {
  const _Pairing({
    required this.host,
    required this.group,
    required this.order,
  });

  final RemoteHostState host;
  final String group;
  final int order;

  /// How large the picture is: on a TV it is scanned from the sofa.
  static const double _picture = 200;
  static const double _pictureOnTv = 232;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final RemoteHostState(:id, :name, :port, :addresses, :digits) = host;
    final link = digits == null || addresses.isEmpty
        ? null
        : RemoteInvitation(
            id: id,
            name: name,
            addresses: addresses,
            port: port,
            digits: digits,
          ).link(fits: NfQrCode.canHold);
    final steps = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing.s12,
      children: [
        _Step(1, l10n.remoteStepNetwork),
        _Step(2, l10n.remoteStepOpen(l10n.settings, l10n.phoneRemote)),
        _Step(3, l10n.remoteStepChoose(inOwnDirection(context, name))),
        if (digits != null || !host.isSpent) _Digits(digits),
        if (host.isSpent)
          Consumer(
            builder: (context, ref, _) => _Note(
              text: l10n.remoteCodeSpent,
              button: l10n.accountCodeNew,
              stopId: '$group.code',
              order: order,
              onPressed: () =>
                  ref.read(remoteHostControlProvider.notifier).newDigits(),
            ),
          ),
        if (addresses.firstOrNull case final address?)
          Semantics(
            container: true,
            child: Text(
              l10n.remoteAddressHere('$address:$port'),
              style: tokens.typography.label.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
      ],
    );
    final size = tokens.device == DeviceClass.tv ? _pictureOnTv : _picture;
    final picture = SizedBox(
      width: size,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.s12,
        children: [
          SizedBox.square(
            dimension: size,
            child: link != null && NfQrCode.canHold(link)
                ? NfQrCode(
                    data: link,
                    size: size,
                    semanticLabel: l10n.remoteQrCode,
                  )
                // As the dots in place of the digits.
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.colors.surface2,
                      borderRadius: BorderRadius.circular(tokens.radii.card),
                    ),
                  ),
          ),
          Semantics(
            container: true,
            child: Text(
              l10n.remoteScan,
              style: tokens.typography.label.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, room) => room.maxWidth < size * 2.4
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: spacing.s24,
              children: [steps, picture],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: spacing.s32,
              children: [
                picture,
                Expanded(child: steps),
              ],
            ),
    );
  }
}

/// A numbered step.
class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  static const double _disc = 28;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final style = tokens.typography.body;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: tokens.spacing.s12,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.colors.surface3,
              shape: BoxShape.circle,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints.tightFor(
                width: _disc,
                height: _disc,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$number',
                  style: tokens.typography.label.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              // The first line's middle on the disc's.
              padding: const EdgeInsets.only(top: 2),
              child: Text(text, style: style),
            ),
          ),
        ],
      ),
    );
  }
}

/// The six digits, large enough for the sofa. A screen reader says them one by
/// one.
///
/// Null while there are none, as long as the keys only rest on the page's row in
/// the list: six dots keep their room, so that the page doesn't ask for a code
/// that isn't there, and nothing moves as it opens.
class _Digits extends StatelessWidget {
  const _Digits(this.digits);

  final String? digits;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final digits = this.digits;
    final shown = ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          spacedDigits(digits ?? '••••••'),
          key: digits == null ? null : const ValueKey<String>('remote-digits'),
          textDirection: TextDirection.ltr,
          style: tokens.typography.display.copyWith(
            color: digits == null ? tokens.colors.text3 : null,
            letterSpacing: 6,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
    if (digits == null) return shown;
    return Semantics(
      container: true,
      liveRegion: true,
      label: digits.split('').join(' '),
      child: shown,
    );
  }
}
