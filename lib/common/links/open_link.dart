import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        NfAlert,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfQrCode,
        NfToast,
        NfToasts,
        OverlayIntent,
        showNfAdaptive;
import 'package:sky_core/sky_core.dart' show publicHostOf;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

/// Opens [address] in the browser, or in the app the system has for it.
///
/// On a TV it shows the address in a panel instead, in letters and as a QR code,
/// to be opened on a phone or a computer: Android TV has no browser, or one that
/// only says so (plan 6A, R10).
/// A like panel comes where the system can't open the address.
///
/// With [hasOwnApp] an app of the address's own may be there, as YouTube's is for
/// its videos: then a TV is asked for that first, and never for a browser.
///
/// With [hidesAddress] the address may hold a person's key: the panel then names
/// its host alone, with nothing to copy (plan 6G, R8). The QR code beside it still
/// has all of it, for the person's own phone; a TV, which others look at, shows
/// none.
///
/// One link at a time: while the system is being asked, another call does
/// nothing. No answer within ten seconds counts as a no.
///
/// The returned future is over when the browser has it, or when the panel has
/// closed. It never fails, and it does nothing more once [context] is gone.
Future<void> openLink(
  BuildContext context,
  Uri address, {
  bool hasOwnApp = false,
  bool hidesAddress = false,
}) async {
  if (_asking) return;
  final tv = FormFactor.peek(context).isTv;
  if ((!tv || hasOwnApp) && await _opened(address, onlyApps: tv)) return;
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context)!;
  await showNfAdaptive<void>(
    context,
    intent: OverlayIntent.form,
    title: tv ? l10n.settingsLinkElsewhere : l10n.settingsLinkNotOpened,
    builder: (_) => _AddressPanel(address, hidesAddress: hidesAddress),
  );
}

/// Whether the system is being asked to open an address.
bool _asking = false;

/// Opens [address] in the browser, or in the app the system has for it, and
/// gives back whether it did. For a dialog that shows the address itself; else
/// it is [openLink]'s. It never fails, and takes ten seconds at most.
Future<bool> openInBrowser(Uri address) => _opened(address, onlyApps: false);

/// Whether the system has opened [address], [onlyApps] in an app that is no
/// browser.
Future<bool> _opened(Uri address, {required bool onlyApps}) async {
  _asking = true;
  try {
    return await launchUrl(
      address,
      mode: onlyApps
          ? LaunchMode.externalNonBrowserApplication
          : LaunchMode.externalApplication,
    ).timeout(const Duration(seconds: 10));
  } on Object catch (error) {
    // The error itself may name the address, as Android's does.
    talker.warning('A link could not be opened (${error.runtimeType})');
    return false;
  } finally {
    _asking = false;
  }
}

/// What the panel holds: the address, as a QR code too for the phone beside a
/// larger screen (plan 6E, Task 6E-1), Close, and Copy, which a TV has no use for.
class _AddressPanel extends StatelessWidget {
  const _AddressPanel(this.address, {required this.hidesAddress});

  final Uri address;

  /// Whether nobody may read it here: its host stands in its place.
  final bool hidesAddress;

  /// How large the code is: on a TV it is scanned from the sofa.
  static const double _code = 200;
  static const double _codeOnTv = 220;

  /// Puts the address on the clipboard, closes the panel and says so. Where the
  /// clipboard fails, the address stays, to be read.
  Future<void> _copy(BuildContext context) async {
    final toasts = NfToasts.of(context);
    final copied = AppLocalizations.of(context)!.extensionCopied;
    try {
      await Clipboard.setData(ClipboardData(text: '$address'));
    } on Object catch (error) {
      talker.warning('A link could not be copied (${error.runtimeType})');
      return;
    }
    // Closed meanwhile, by Back or by a second press.
    if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
    NfAlert.close(context);
    toasts.show(NfToast(copied));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    final gap = tv ? spacing.tvControlGap : spacing.s8;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A phone can't scan its own screen.
        if (tokens.device != DeviceClass.phone &&
            !(tv && hidesAddress) &&
            NfQrCode.canHold('$address')) ...[
          Align(
            alignment: tv
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.center,
            child: NfQrCode(
              data: '$address',
              size: tv ? _codeOnTv : _code,
              semanticLabel: AppLocalizations.of(context)!.settingsLinkQrCode,
            ),
          ),
          SizedBox(height: spacing.s24),
        ],
        if (hidesAddress) LinkHost(address) else LinkAddress(address),
        SizedBox(height: spacing.s24),
        Wrap(
          alignment: tv ? WrapAlignment.start : WrapAlignment.end,
          spacing: gap,
          runSpacing: gap,
          children: [
            NfButton(
              label: AppLocalizations.of(context)!.close,
              style: tv ? NfButtonStyle.tonal : NfButtonStyle.text,
              autofocus: true,
              stopId: 'link.close',
              onPressed: () => NfAlert.close(context),
            ),
            if (!tv && !hidesAddress)
              NfButton(
                label: MaterialLocalizations.of(context).copyButtonLabel,
                style: NfButtonStyle.filled,
                stopId: 'link.copy',
                onPressed: () => unawaited(_copy(context)),
              ),
          ],
        ),
      ],
    );
  }
}

/// The address, for a person to read and type: without the `https://` that every
/// browser adds by itself, over as many lines as it takes, and from left to
/// right in every language. A `www.` stays: some sites answer only there.
class LinkAddress extends StatelessWidget {
  const LinkAddress(this.address, {super.key});

  static const String _added = 'https://';

  final Uri address;

  /// [address] as it is shown.
  static String textOf(Uri address) {
    final whole = '$address';
    return whole.startsWith(_added) ? whole.substring(_added.length) : whole;
  }

  @override
  Widget build(BuildContext context) => _Address(textOf(address));
}

/// The host of an address that nobody may read, as [LinkAddress] is drawn. What
/// looks like a key in it is left out.
class LinkHost extends StatelessWidget {
  LinkHost(Uri address, {super.key}) : host = publicHostOf(address.host);

  final String host;

  @override
  Widget build(BuildContext context) => _Address(host);
}

class _Address extends StatelessWidget {
  const _Address(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Text(
      text,
      textDirection: TextDirection.ltr,
      textAlign: switch (Directionality.of(context)) {
        TextDirection.ltr => TextAlign.left,
        TextDirection.rtl => TextAlign.right,
      },
      style: tokens.typography.titleM.copyWith(color: tokens.colors.text1),
    );
  }
}
