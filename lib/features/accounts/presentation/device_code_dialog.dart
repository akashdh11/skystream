import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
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
        NfInteractionKind,
        NfInteractive,
        NfQrCode,
        NfSpinner,
        NfToast,
        NfToasts,
        afterFrameFocus,
        showNfDialog,
        showNfForm;
import 'package:sky_data/sky_data.dart' show DeviceCode;
import 'package:skystream/common/links/open_link.dart'
    show LinkAddress, openInBrowser;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsProvider;
import 'package:skystream/common/tracking/tracker.dart'
    show SignInService, TitleAccount, Tracker;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/code_sign_in.dart';
import 'package:skystream/features/accounts/domain/sign_in_problem.dart';
import 'package:skystream/features/accounts/presentation/sign_in_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Signs somebody in at [service] by a code that they allow in a browser (plan
/// 6E, Ruling 6E-R6). It completes with whether they are signed in now.
///
/// It is a sheet on a phone and a dialog elsewhere. [begin] gives the sign-in it
/// shows, which ends when the dialog is left.
Future<bool> showDeviceCodeDialog(
  BuildContext context, {
  required SignInService service,
  required CodeSignIn Function() begin,
}) async {
  final title = AppLocalizations.of(context)!.accountConnect(service.title);
  Widget dialog(BuildContext _) => DeviceCodeDialog(service, begin: begin);
  // A TV's panel is too narrow for the QR code beside the code.
  final connected = FormFactor.peek(context).isTv
      ? await showNfDialog<bool>(context, title: title, builder: dialog)
      : await showNfForm<bool>(context, title: title, builder: dialog);
  return connected ?? false;
}

/// What [showDeviceCodeDialog] opens.
///
/// **On the same device a button does it,** not somebody's typing (Ruling
/// 6E-R6): it opens the page with the code in it. For another device there are
/// the address, the code, and the QR code of the same page, which a phone
/// doesn't show of itself. Nothing is copied without a press that says so.
///
/// **On a TV it opens on the code,** and stays there as that comes: an OK too
/// many, or one held too long, would otherwise be Cancel's, while a phone is
/// allowing the code. Once it has come to nothing the focus is on the button
/// that begins again, and after a press there on the code.
///
/// **TMDB asks for no code** (batch 2, part B): its page's address has all there is. So a
/// phone has the button alone, a computer opens on it, and on a TV the address has the
/// code's place, and its focus.
class DeviceCodeDialog extends ConsumerStatefulWidget {
  /// The dialog for [service], over the sign-in that [begin] gives.
  const DeviceCodeDialog(this.service, {super.key, required this.begin});

  final SignInService service;
  final CodeSignIn Function() begin;

  @override
  ConsumerState<DeviceCodeDialog> createState() => _DeviceCodeDialogState();
}

class _DeviceCodeDialogState extends ConsumerState<DeviceCodeDialog> {
  late final CodeSignIn _signIn = widget.begin();
  late final AppLifecycleListener _life;
  final FocusNode _code = FocusNode(debugLabel: 'DeviceCodeDialog code');
  late CodeSignInState _now = _signIn.state.value;

  /// Whether the system is being asked for a browser, and whether it had none.
  bool _opening = false;
  bool _notOpened = false;

  @override
  void initState() {
    super.initState();
    _signIn.state.addListener(_changed);
    // Whoever comes back from the browser has most likely said yes there.
    _life = AppLifecycleListener(onResume: _signIn.askNow);
    _signIn.start();
    if (!_asksForCode) afterFrameFocus(_focusWay, requestFrame: true);
  }

  /// Whether the service's page asks for a code.
  bool get _asksForCode => widget.service is Tracker;

  /// Puts the focus on the way to the service's page: the code, on a TV that has none
  /// the address, and elsewhere the button.
  void _focusWay() {
    if (!mounted) return;
    if (_asksForCode || context.nf.device == DeviceClass.tv) {
      return _code.requestFocus();
    }
    FocusEngine.of(context)
        .focusStop(FocusMemory.routeKeyOf(context), 'form.go');
  }

  @override
  void dispose() {
    _life.dispose();
    _signIn.close();
    _signIn.state.removeListener(_changed);
    _code.dispose();
    super.dispose();
  }

  void _changed() {
    final before = _now;
    final now = _signIn.state.value;
    if (now is CodeAllowed) return NfForm.close(context, true);
    setState(() {
      _now = now;
      if (now is! CodeThere) _notOpened = false;
    });
    if ((now is CodeFailed) == (before is CodeFailed)) return;
    afterFrameFocus(() {
      if (!mounted) return;
      if (_now is! CodeFailed) return _focusWay();
      FocusEngine.of(context).focusStop(
        FocusMemory.routeKeyOf(context),
        _canGoOn ? 'form.go' : 'form.cancel',
      );
    }, requestFrame: true);
  }

  /// Begins again from a dialog that still waits. The button goes with that, and the
  /// focus is where it was when the dialog opened.
  void _again() {
    _signIn.again();
    afterFrameFocus(_focusWay, requestFrame: true);
  }

  /// Whether another try may help.
  bool get _canGoOn => switch (_now) {
    CodeFailed(:final why) => why != SignInProblem.wrongApp,
    _ => true,
  };

  /// Opens the service's page in the browser of this device.
  Future<void> _open(DeviceCode code) async {
    if (_opening) return;
    setState(() => _opening = true);
    final opened = await openInBrowser(code.pageWithCode ?? code.page);
    if (!mounted) return;
    setState(() {
      _opening = false;
      _notOpened = !opened;
    });
  }

  /// Puts [code] on the clipboard. Where that fails, it stands there to be
  /// typed.
  Future<void> _copy(DeviceCode code) async {
    final toasts = NfToasts.of(context);
    final copied = AppLocalizations.of(context)!.extensionCopied;
    try {
      await Clipboard.setData(ClipboardData(text: code.userCode!));
      toasts.show(NfToast(copied));
    } on Object catch (error) {
      talker.warning('A code could not be copied (${error.runtimeType})');
    }
  }

  /// The service's website, as people call it.
  String get _site => switch (widget.service) {
    Tracker.trakt => 'trakt.tv',
    Tracker.simkl => 'simkl.com',
    Tracker.myAnimeList => 'myanimelist.net',
    Tracker.aniList => 'anilist.co',
    TitleAccount.tmdb => 'themoviedb.org',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final device = context.nf.device;
    final now = _now;
    final code = now is CodeThere ? now.code : null;
    return PopScope(
      // At once, and not once the dialog has gone from the screen.
      onPopInvokedWithResult: (popped, _) {
        if (popped) _signIn.close();
      },
      child: NfForm(
        help: now is CodeFailed ? null : _help(l10n, device),
        fields: [
          if (now is! CodeFailed &&
              (_asksForCode || device != DeviceClass.phone))
            _CodeAndWay(
              code: code,
              node: _code,
              waitingLabel: _asksForCode
                  ? l10n.accountCodeAsking
                  : l10n.accountCodeWaiting(widget.service.title),
              asksForCode: _asksForCode,
              onCopy: device == DeviceClass.tv || code == null
                  ? null
                  : () => unawaited(_copy(code)),
            ),
          _Said(
            key: const ValueKey('said'),
            _said(l10n, now),
            isProblem: now is CodeFailed || _notOpened,
          ),
        ],
        actions: [
          NfAlertAction(
            id: 'cancel',
            label: now is CodeFailed ? l10n.close : l10n.cancel,
            onPressed: () => NfForm.close(context),
          ),
          // Whoever has said yes and sees it wait all the same.
          if (now case CodeThere(mayBeUsed: true))
            NfAlertAction(id: 'again', label: l10n.retry, onPressed: _again),
          if (now is CodeFailed && _canGoOn)
            NfAlertAction(
              id: 'go',
              label: switch (now.why) {
                SignInProblem.expired ||
                SignInProblem.declined => l10n.accountCodeNew,
                _ => l10n.retry,
              },
              role: NfAlertRole.main,
              onPressed: _signIn.start,
            ),
          if (now is! CodeFailed && device != DeviceClass.tv)
            NfAlertAction(
              id: 'go',
              label: l10n.accountCodeOpen(_site),
              role: NfAlertRole.main,
              busy: code == null || _opening,
              onPressed: () {
                if (code != null) unawaited(_open(code));
              },
            ),
        ],
      ),
    );
  }

  String _help(AppLocalizations l10n, DeviceClass device) {
    if (device == DeviceClass.tv) {
      return _asksForCode ? l10n.accountCodeHelpTv : l10n.accountPageHelpTv;
    }
    final service = widget.service.title;
    final here = _asksForCode
        ? l10n.accountCodeHelpOpen(service)
        : l10n.accountPageHelpOpen(service);
    return device == DeviceClass.phone
        ? here
        : '$here ${l10n.accountCodeHelpScan}';
  }

  String _said(AppLocalizations l10n, CodeSignInState now) {
    final service = widget.service.title;
    return switch (now) {
      CodeFailed(:final why) => signInProblemText(
        l10n,
        widget.service,
        why,
        canTurnOnDns: !ref.read(dohSettingsProvider).enabled,
      ),
      CodeComing(reached: false) ||
      CodeThere(reached: false) => l10n.accountCodeTrying(service),
      CodeThere(:final code) when _notOpened =>
        _asksForCode
            ? l10n.accountCodeNoBrowser(LinkAddress.textOf(code.page))
            : l10n.accountPageNoBrowser(LinkAddress.textOf(code.page)),
      CodeComing() when _asksForCode => l10n.accountCodeAsking,
      CodeComing() ||
      CodeThere() ||
      CodeAllowed() => l10n.accountCodeWaiting(service),
    };
  }
}

/// The address and the code, if the page asks for one, and beside them the QR code
/// where there is another device's camera to read it. What isn't there yet has its room.
class _CodeAndWay extends StatelessWidget {
  const _CodeAndWay({
    required this.code,
    required this.node,
    required this.waitingLabel,
    required this.asksForCode,
    required this.onCopy,
  });

  final DeviceCode? code;
  final FocusNode node;

  /// What a screen reader hears until the code or the address is there.
  final String waitingLabel;
  final bool asksForCode;
  final VoidCallback? onCopy;

  /// How large the QR code is: on a TV it is scanned from the sofa (plan 6E §5).
  static const double _qr = 200;
  static const double _qrOnTv = 220;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final code = this.code;
    final typed = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.s8,
      children: [
        if (!asksForCode && tokens.device == DeviceClass.tv)
          _AddressBox(
            code?.page,
            waitingLabel: waitingLabel,
            node: node,
            stopId: 'form.code',
          )
        else if (code == null)
          Text('', style: tokens.typography.body)
        else
          LinkAddress(code.page),
        if (asksForCode)
          if (code == null)
            NfCodeBox.waiting(
              waitingLabel: waitingLabel,
              focusNode: node,
              autofocus: true,
              stopId: 'form.code',
            )
          else
            NfCodeBox(
              code: code.userCode!,
              copyLabel: l10n.accountCodeCopy,
              onCopy: onCopy,
              focusNode: node,
              autofocus: true,
              stopId: 'form.code',
            ),
      ],
    );
    if (tokens.device == DeviceClass.phone) return typed;
    final size = tokens.device == DeviceClass.tv ? _qrOnTv : _qr;
    final page = '${code?.pageWithCode ?? code?.page ?? ''}';
    return Row(
      spacing: spacing.s24,
      children: [
        if (code == null)
          SizedBox.square(
            dimension: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.colors.surface4,
                borderRadius: BorderRadius.circular(tokens.radii.card),
              ),
            ),
          )
        else if (NfQrCode.canHold(page))
          NfQrCode(
            data: page,
            size: size,
            semanticLabel: l10n.settingsLinkQrCode,
          ),
        Expanded(child: typed),
      ],
    );
  }
}

/// The [address] of a page that asks for no code, as the code's box is on a TV: it holds
/// the focus, and a press on it does nothing.
class _AddressBox extends StatelessWidget {
  const _AddressBox(
    this.address, {
    required this.waitingLabel,
    required this.node,
    required this.stopId,
  });

  final Uri? address;
  final String waitingLabel;
  final FocusNode node;
  final String stopId;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final corners = BorderRadius.circular(tokens.radii.card);
    final text = switch (address) {
      null => null,
      final address => LinkAddress.textOf(address),
    };
    return ListenableBuilder(
      listenable: node,
      // To a screen reader an NfInteractive is a button, and this is a text.
      builder: (context, box) => Semantics(
        container: true,
        label: text ?? waitingLabel,
        focusable: true,
        focused: node.hasPrimaryFocus,
        onFocus: node.requestFocus,
        child: box,
      ),
      child: ExcludeSemantics(
        child: NfInteractive(
          kind: NfInteractionKind.control,
          onTap: null,
          semanticLabel: text ?? waitingLabel,
          focusNode: node,
          autofocus: true,
          stopId: stopId,
          shape: RoundedRectangleBorder(borderRadius: corners),
          builder: (context, state) => DecoratedBox(
            decoration: BoxDecoration(
              color: state.tvFocus ? state.tvFill(colors) : colors.surface4,
              borderRadius: corners,
            ),
            child: Padding(
              padding: EdgeInsets.all(tokens.spacing.s16),
              child: text == null
                  ? Align(
                      heightFactor: 1,
                      child: NfSpinner(onWhite: state.tvFocus),
                    )
                  : Text(
                      text,
                      textDirection: TextDirection.ltr,
                      style: tokens.typography.titleM.copyWith(
                        color: state.tvFocus
                            ? state.tvContent(colors)
                            : colors.text1,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How it goes. A screen reader says each change as it comes: nothing else tells
/// of it.
class _Said extends StatelessWidget {
  const _Said(this.text, {super.key, required this.isProblem});

  final String text;
  final bool isProblem;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Semantics(
      container: true,
      liveRegion: true,
      label: text,
      child: ExcludeSemantics(
        child: isProblem
            ? NfInfoNote(text, icon: NfIcons.alert)
            : Text(
                text,
                style: tokens.typography.label.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
      ),
    );
  }
}
