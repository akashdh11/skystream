import 'dart:async' show unawaited;

import 'package:challenge_browser/challenge_browser.dart'
    show DialogKind, PageDialog;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfTextField,
        showNfDialog;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamPageDialogAnswer, cutText;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Shows a page's own alert, confirm or prompt that its plugin's chrome client
/// left to the app (Phase 7c's §8; plan 2F-11) in the kit's dialog
/// (`showNfDialog`), as Android's WebView shows one, and answers what the
/// person chose: whose page asks, its message, a prompt's field with its default
/// text, OK, and Cancel but for an alert. OK answers yes, with a prompt's text; Cancel, Back,
/// Esc and a tap outside answer no. It closes by itself, answering no, when
/// [gone] completes: its page went.
///
/// With [onForceClose] it has one button more, "Force close", which answers no
/// and then calls it: the way out from a page that asks again at each answer. It
/// stands last, under the other two, a finger's width from them and at the other
/// edge, so that nobody who presses the same place or the same keys again gets to
/// it; and the focus never starts there.
///
/// The site stands over the message, for the page can write there what it likes,
/// and would else ask in the app's name. It is in the dialog's heading, which stays
/// where it is while the message scrolls: a prompt starts at its field, under all
/// of the message. Both of its texts are cut ([_mostOfText]).
///
/// A screen reader hears the site and the message as the dialog's name. On a TV an alert
/// and a confirm start on OK, and a prompt on its field.
Future<CloudStreamPageDialogAnswer> showCloudStreamPageDialog(
  BuildContext context,
  PageDialog dialog, {
  Future<void>? gone,
  VoidCallback? onForceClose,
}) async {
  final site = _siteOf(dialog, AppLocalizations.of(context)!);
  final answer = await showNfDialog<CloudStreamPageDialogAnswer>(
    context,
    subtitle: inOwnDirection(context, site),
    builder: (_) => _PageDialog(
      dialog: dialog,
      site: site,
      gone: gone,
      onForceClose: onForceClose,
    ),
  );
  return answer ?? (accept: false, text: null);
}

/// Whose page asks: its host, or that a page does, where it has none.
///
/// Of a long host its end stands: that says whose it is, and the beginning can be
/// any name that the person trusts.
String _siteOf(PageDialog dialog, AppLocalizations strings) {
  final host = dialog.url?.host ?? '';
  if (host.isEmpty) return strings.extensionPageAsks;
  return host.length <= _mostOfSite
      ? host
      : '…${host.substring(host.length - _mostOfSite)}';
}

/// The most of a host that is shown: two lines of a phone, so the heading leaves
/// room for a field over the keyboard with large text too.
const int _mostOfSite = 60;

/// The most of a page's text that is laid out.
const int _mostOfText = 2000;

/// A page's own dialog, as [showCloudStreamPageDialog] shows it.
class _PageDialog extends StatefulWidget {
  const _PageDialog({
    required this.dialog,
    required this.site,
    required this.gone,
    required this.onForceClose,
  });

  final PageDialog dialog;
  final String site;
  final Future<void>? gone;
  final VoidCallback? onForceClose;

  @override
  State<_PageDialog> createState() => _PageDialogState();
}

class _PageDialogState extends State<_PageDialog> {
  /// A prompt's field, with its default text.
  TextEditingController? _field;

  /// The dialog's route: it goes when its page goes.
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    if (widget.dialog.kind == DialogKind.prompt) {
      _field = TextEditingController(
        text: cutText(widget.dialog.defaultText ?? '', _mostOfText),
      );
    }
    unawaited(widget.gone?.then((_) => _pageWent()));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _field?.dispose();
    super.dispose();
  }

  /// Its page went: it goes, which no pop reports, and so answers no.
  void _pageWent() {
    final route = _route;
    if (!mounted || route == null || !route.isActive) return;
    route.navigator?.removeRoute(route);
  }

  void _answer(bool accept) => Navigator.of(context)
      .pop<CloudStreamPageDialogAnswer>((
        accept: accept,
        text: accept ? _field?.text : null,
      ));

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final gap = tv ? tokens.spacing.tvControlGap : tokens.spacing.s8;
    final field = _field;
    final onForceClose = widget.onForceClose;
    final message = cutText(widget.dialog.message, _mostOfText);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The dialog has no title: the site and this name it for a screen reader.
        Semantics(
          namesRoute: true,
          label: '${widget.site}\n$message',
          excludeSemantics: true,
          child: Text(
            linesInOwnDirection(context, message),
            style: tokens.typography.body.copyWith(color: tokens.colors.text1),
          ),
        ),
        if (field != null) ...[
          SizedBox(height: tokens.spacing.s16),
          NfTextField(
            controller: field,
            stopId: 'cs.page-dialog.field',
            autofocus: true,
            hint: strings.extensionSheetFieldHint,
            onSubmitted: (_) => _answer(true),
          ),
        ],
        SizedBox(height: tokens.spacing.s24),
        Wrap(
          alignment: tv ? WrapAlignment.start : WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            if (widget.dialog.kind != DialogKind.alert)
              NfButton(
                label: strings.cancel,
                style: tv ? NfButtonStyle.tonal : NfButtonStyle.text,
                stopId: 'cs.page-dialog.cancel',
                onPressed: () => _answer(false),
              ),
            NfButton(
              label: strings.ok,
              style: tv ? NfButtonStyle.tonal : NfButtonStyle.filled,
              autofocus: field == null,
              stopId: 'cs.page-dialog.ok',
              onPressed: () => _answer(true),
            ),
          ],
        ),
        if (onForceClose != null) ...[
          // The dialog stands in the middle: it moves the other two up by half
          // of what comes under them. So with this much the button has its place
          // under where they were; and beside it, after a dialog that was higher.
          SizedBox(height: tv ? gap : tokens.sizes.touchTarget),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: NfButton(
              label: strings.extensionSheetForceClose,
              style: tv ? NfButtonStyle.tonal : NfButtonStyle.text,
              danger: true,
              stopId: 'cs.page-dialog.force',
              onPressed: () {
                // First the dialog, so that the window under it is on top as it
                // ends.
                _answer(false);
                onForceClose();
              },
            ),
          ),
        ],
      ],
    );
  }
}
