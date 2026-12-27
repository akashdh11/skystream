import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show ValueListenable, internal;
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:flutter/painting.dart' show EdgeInsetsDirectional;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Column,
        CrossAxisAlignment,
        MainAxisSize,
        Navigator,
        Padding,
        Semantics,
        SizedBox,
        State,
        StatefulWidget,
        Text,
        ValueListenableBuilder,
        Widget,
        Wrap,
        WrapAlignment,
        WrapCrossAlignment;

import '../adaptive/adaptive_types.dart' show DeviceClass, OverlayKind;
import '../kit/controls/nf_button.dart' show NfButton, NfButtonStyle;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;
import 'nf_overlay_route.dart' show NfOverlayRoute;

/// Asks a yes or no question in a decision alert (FB-ALERT; IX-17, IX-18) and
/// completes with true when the person confirms, and with false when they do
/// not: Cancel, Esc, Back and a tap on the scrim are all Cancel.
///
/// The alert is the dialog at the width and with the padding of a decision on
/// the device (`NfSizes.alertWidth` and `alertPadding`): the [title] in the
/// large title style, the [body] under it in text-2 when there is one, and no
/// disc. [confirmLabel] and [cancelLabel] say what the two buttons say;
/// [cancelLabel] is the localisation's own "Cancel" unless the caller gives one.
///
/// ## Layout
///
/// The body lies 16 dp under the title, and 12 on a TV, and the buttons 24 dp
/// under the body, 20 on a TV: the board's gap and the 8 dp, or 16 px, of margin
/// its actions carry. With no body the buttons lie that far under the title. Off
/// a TV the last button reaches 4 dp into the end padding, so that its text
/// lines up with the alert's edge as a text button's should (1C Ruling 128).
///
/// ## Buttons
///
/// Off a TV they are at the end of the alert, Cancel first, 8 dp apart. Cancel
/// is a text button. The confirming one is a filled button, white with black
/// text, when it is harmless, as Install and Update Now are; and a text button
/// with red text when it is [danger], which marks it destructive (1C Ruling
/// 129). On a TV they are M buttons from the start edge, tonal at rest, the
/// destructive one danger-tonal; focus turns one white. Buttons that do not fit
/// side by side go onto a second line, and a label that is wider than the alert
/// is cut with an ellipsis, so nothing overflows at 200 % text.
///
/// ## Focus
///
/// Cancel has focus when the alert opens, so that Enter or OK never confirms
/// what the alert warns of. The exception is a harmless alert on a TV, which
/// starts on its action, as TVN-43 draws it: there a press of OK does what the
/// question asked (1C Ruling 130). With [startOnCancel] it starts on Cancel
/// too: for an action that destroys nothing and still isn't to be pressed by
/// accident. Cancel is the stop `confirm.cancel` and the confirming button
/// `confirm.ok`. Focus goes back to what opened the alert when it closes.
///
/// A confirm button acts as its key goes down and not on a repeat, so an OK that
/// is still held when the alert opens confirms nothing (1D Ruling 13).
///
/// [bodyNow] takes the [body]'s place where what will happen isn't known yet as
/// the alert opens, or can change while it is open: the text follows it, a
/// screen reader says it again, and the buttons and the focus stay.
///
/// For [settle] after it opens neither button takes a press, by a key or a
/// pointer: for a question whose answer can't be taken back, which a second
/// quick press or a double click would else give unread. Esc, Back and the
/// scrim close it at once.
Future<bool> confirmNf(
  BuildContext context, {
  required String title,
  String? body,
  ValueListenable<String>? bodyNow,
  required String confirmLabel,
  String? cancelLabel,
  bool danger = false,
  bool startOnCancel = false,
  Duration settle = Duration.zero,
}) async {
  assert(body == null || bodyNow == null, 'an alert has one body');
  final tokens = context.nf;
  final cancel =
      cancelLabel ?? MaterialLocalizations.of(context).cancelButtonLabel;
  final confirmed = await NfOverlayRoute.open<bool>(
    context,
    NfOverlayRoute<bool>(
      kind: OverlayKind.dialog560,
      title: title,
      width: tokens.sizes.alertWidth,
      padding: tokens.sizes.alertPadding,
      bleed: NfConfirmContent.bleedOf(tokens),
      builder: (_) => NfConfirmContent(
        body: body,
        bodyNow: bodyNow,
        cancelLabel: cancel,
        confirmLabel: confirmLabel,
        danger: danger,
        startOnCancel: startOnCancel,
        settle: settle,
      ),
    ),
  );
  // Esc, Back and the scrim complete the route with nothing: they are Cancel.
  return confirmed ?? false;
}

/// What a decision alert holds under its title, as [confirmNf] puts it in the
/// dialog: the [body] in text-2, then the two buttons, Cancel and the action.
///
/// Cancel pops the route with false and the action with true. Cancel takes
/// focus when this builds, except on a TV when the action is not [danger] and
/// [startOnCancel] is false: then the action does.
///
/// Internal to the overlays: the barrel does not export it. It is public so the
/// golden specimen can draw what `confirmNf` holds without opening a route.
@internal
class NfConfirmContent extends StatefulWidget {
  /// An alert's content with a [cancelLabel] button and a [confirmLabel] one,
  /// which is red when it is [danger].
  const NfConfirmContent({
    super.key,
    this.body,
    this.bodyNow,
    required this.cancelLabel,
    required this.confirmLabel,
    this.danger = false,
    this.startOnCancel = false,
    this.settle = Duration.zero,
  });

  /// The text under the title, or null for none.
  final String? body;

  /// The same, where it changes while the alert is open.
  final ValueListenable<String>? bodyNow;

  /// What the Cancel button says.
  final String cancelLabel;

  /// What the button that confirms says.
  final String confirmLabel;

  /// Whether confirming is destructive.
  final bool danger;

  /// Whether a TV starts on Cancel even when confirming is harmless.
  final bool startOnCancel;

  /// How long after it opens its buttons take no press.
  final Duration settle;

  /// How far the buttons of an alert reach into the dialog's padding at its end:
  /// 4 dp, as the board's actions carry a margin of -4, or none on a TV, where
  /// the buttons start at the start edge and are not text buttons (1C Ruling
  /// 128).
  static EdgeInsetsDirectional? bleedOf(NfTokens tokens) =>
      tokens.device == DeviceClass.tv
      ? null
      : EdgeInsetsDirectional.only(end: tokens.spacing.s4);

  @override
  State<NfConfirmContent> createState() => _NfConfirmContentState();
}

class _NfConfirmContentState extends State<NfConfirmContent> {
  /// Runs while the buttons take no press.
  Timer? _settling;

  @override
  void initState() {
    super.initState();
    if (widget.settle > Duration.zero) {
      _settling = Timer(widget.settle, () {});
    }
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  void _answer({required bool confirmed}) {
    if (_settling?.isActive ?? false) return;
    Navigator.of(context).pop<bool>(confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final NfConfirmContent(
      :body,
      :bodyNow,
      :cancelLabel,
      :confirmLabel,
      :danger,
      :startOnCancel,
    ) = widget;
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final spacing = tokens.spacing;
    // A TV has no text buttons: there they rest tonal. A TV keeps its controls
    // 12 dp apart so that the focused one's growth never touches the next. Off
    // a TV a harmless action is the alert's one primary action, filled, and a
    // destructive one is red text (1C Ruling 129).
    final cancelStyle = tv ? NfButtonStyle.tonal : NfButtonStyle.text;
    final confirmStyle = tv
        ? NfButtonStyle.tonal
        : danger
        ? NfButtonStyle.text
        : NfButtonStyle.filled;
    final gap = tv ? spacing.tvControlGap : spacing.s8;
    // Cancel, unless a TV's alert is harmless (TVN-43) and doesn't ask for it.
    final onCancel = !tv || danger || startOnCancel;
    // The gap under the title, and under the body: 16, and 12 on a TV. The
    // buttons lie 8 further under what is above them, as their margin has it.
    final under = tv ? spacing.s12 : spacing.s16;
    final bleed = NfConfirmContent.bleedOf(tokens);
    Widget text(String body) => Text(
      body,
      style: tokens.typography.body.copyWith(color: tokens.colors.text2),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (body != null || bodyNow != null) ...[
          // The body keeps to the padding: only the buttons bleed.
          _keep(
            bleed,
            bodyNow == null
                ? text(body!)
                : Semantics(
                    liveRegion: true,
                    child: ValueListenableBuilder(
                      valueListenable: bodyNow,
                      builder: (_, now, _) => text(now),
                    ),
                  ),
          ),
          SizedBox(height: under),
        ],
        SizedBox(height: spacing.s8),
        Wrap(
          alignment: tv ? WrapAlignment.start : WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            NfButton(
              label: cancelLabel,
              style: cancelStyle,
              autofocus: onCancel,
              stopId: 'confirm.cancel',
              onPressed: () => _answer(confirmed: false),
            ),
            NfButton(
              label: confirmLabel,
              style: confirmStyle,
              danger: danger,
              autofocus: !onCancel,
              stopId: 'confirm.ok',
              onPressed: () => _answer(confirmed: true),
            ),
          ],
        ),
      ],
    );
  }

  /// [child] kept [by] clear at its sides, or as it is when [by] is null.
  static Widget _keep(EdgeInsetsDirectional? by, Widget child) =>
      by == null ? child : Padding(padding: by, child: child);
}
