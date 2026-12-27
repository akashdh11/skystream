import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass, OverlayIntent;
import '../kit/controls/nf_button.dart' show NfButton;
import '../tokens/nf_tokens.dart' show NfContext;
import 'nf_adaptive.dart' show showNfAdaptive;
import 'nf_alert.dart' show NfAlertAction, NfAlertRole, nfAlertButtonStyle;
import 'nf_overlay_route.dart' show NfOverlayRoute;

/// Opens a form: something to fill in, and buttons that take it or leave it.
/// It completes with the value that closes it ([NfForm.close]), or with null
/// when it is left.
///
/// It is a sheet above the keyboard on a phone, a dialog on a tablet and a
/// desktop, and a panel on a TV, under [title]. [builder] builds an [NfForm], or
/// a widget of the app that builds one and builds it anew as the form goes on.
///
/// Back, Esc and a tap outside leave it, whatever it is doing: whoever started
/// something for it stops that when it has gone. Focus goes back to what opened
/// it. See `NfOverlayRoute`.
Future<T?> showNfForm<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) => showNfAdaptive<T>(
  context,
  intent: OverlayIntent.form,
  title: title,
  builder: builder,
);

/// What a form opened by [showNfForm] holds: a sentence of help, its fields, and
/// its buttons under them.
///
/// ## Layout
///
/// The [help] is in the body style and text-2. The [fields] are 16 dp apart, and
/// the buttons 24 dp under the last, 16 on a TV. The buttons are at the end, and
/// at the start on a TV: side by side when they all fit so, else each on a line
/// of its own. It scrolls as a whole with its surface, and a field that is typed
/// in is kept in sight over the keyboard.
///
/// What is wrong with a field stands under that field (`NfTextField.error`),
/// where a screen reader hears it and where it can be mended. A fault that is no
/// one field's, a server that refuses the account say, stands under the last of
/// the fields it was asked with, next to the buttons.
///
/// Back, Esc and a tap outside drop what was typed, without a question: a form
/// is short. One that takes long to fill in is a page.
///
/// ## Focus
///
/// Give the first field `autofocus`: a form is opened to type in it. On a TV the
/// field has the focus then, and OK opens the keyboard. ↑ and ↓ walk the fields
/// and the buttons, ← and → go from button to button. A button keeps the focus
/// while its [NfAlertAction.id] stays, whatever else of it changes; its focus
/// stop is `form.<id>`. One that goes while it has the focus takes it along: let
/// a button go only for something that is typed, or give the focus to a field.
class NfForm extends StatelessWidget {
  /// A form of [fields] with [actions], in the order they are read: the one that
  /// leaves it first, the main one last.
  const NfForm({
    super.key,
    this.help,
    required this.fields,
    required this.actions,
  });

  /// What to fill in and what for, or null for nothing.
  final String? help;

  /// Its fields, top to bottom.
  final List<Widget> fields;

  /// Its buttons. A press closes nothing by itself: [close] does.
  final List<NfAlertAction> actions;

  /// Closes the form that [context] is in, with [value].
  ///
  /// It does nothing once the form is closing. A form often closes when a
  /// service has answered, and something may lie over it by then: it goes from
  /// under that at once, and [value] is handed over all the same.
  static void close(BuildContext context, [Object? value]) {
    if (!context.mounted) return;
    final route = ModalRoute.of(context);
    assert(route is NfOverlayRoute, 'the context is not one in the form');
    if (route is! NfOverlayRoute || !route.isActive) return;
    if (route.isCurrent) {
      route.navigator!.pop(value);
    } else {
      route.navigator!.removeRoute(route, value);
    }
  }

  @override
  Widget build(BuildContext context) {
    assert(
      actions.where((action) => action.role == NfAlertRole.main).length <= 1,
      'a form has one main button at most',
    );
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    final between = tv ? spacing.tvControlGap : spacing.s8;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (help case final help?)
          Padding(
            padding: EdgeInsetsDirectional.only(bottom: spacing.s16),
            child: Text(
              help,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing.s16,
          children: fields,
        ),
        SizedBox(height: tv ? spacing.s16 : spacing.s24),
        OverflowBar(
          alignment: tv ? MainAxisAlignment.start : MainAxisAlignment.end,
          overflowAlignment: tv
              ? OverflowBarAlignment.start
              : OverflowBarAlignment.end,
          spacing: between,
          overflowSpacing: between,
          children: [
            for (final action in actions)
              NfButton(
                key: ValueKey(action.id),
                label: action.label,
                icon: action.icon,
                style: nfAlertButtonStyle(action.role, tv: tv),
                danger: action.role == NfAlertRole.danger,
                busy: action.busy,
                stopId: 'form.${action.id}',
                onPressed: action.onPressed,
              ),
          ],
        ),
      ],
    );
  }
}
