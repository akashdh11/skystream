import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/services.dart'
    show TextEditingValue, TextInputAction, TextInputType, TextSelection;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass, OverlayIntent;
import '../kit/controls/nf_button.dart' show NfButton, NfButtonStyle;
import '../kit/controls/nf_text_field.dart' show NfTextField;
import '../overlays/nf_adaptive.dart' show showNfAdaptive;
import '../tokens/nf_tokens.dart' show NfContext;
import 'tv_text_entry.dart' show TvTextEntry;

/// The default way a TV asks for a line of text: a panel with a text field in
/// it, and the system's own keyboard asked for at once.
///
/// It is what `TvTextEntry.of` answers where no `TvTextEntryScope` gives
/// another, and what an `NfTextField` on a TV opens when OK goes down on it. A
/// remote has no keyboard of its own, and the system's covers much of the screen
/// and keeps the arrows for itself. So the field that is edited is not the one
/// in the page: it is the one in this panel, which stands on its own over it.
///
/// ## The panel
///
/// The overlay is a form (`OverlayIntent.form`), so it is the surface that
/// `showNfAdaptive` picks for one on the device: the TV's side panel, a sheet
/// on a phone or in a compact window, and a dialog on a tablet or a desktop.
/// Its title is the `title` it is asked for, or none. It holds:
/// - one text field, the stop `ime.field`, with the `initial` text and the
///   caret at the end of it, and the `hint` while the text is empty. It is the
///   page field's kind of text, as `edit` is told it: hidden when `obscure`, and
///   with the `keyboardType` it is given, a web address, an email address or a
///   visible password being typed with no corrections or suggestions, as
///   `NfTextField` has it (1C Ruling 71). The keyboard offers the
///   `textInputAction` it is given, and Done where there is none. The field
///   takes focus as the panel opens, on any device and whether or not a key
///   showed focus, and with focus it asks for the system keyboard. It is edited
///   in place, so OK on it never opens another entry, whatever scope is above;
/// - one button, the stop `ime.submit`, labelled `submitLabel`, or
///   `MaterialLocalizations.okButtonLabel` where none is given. It is the
///   screen's one primary action: at the end of the panel, and at its start on
///   a TV, where a button rests tonal and turns white with focus.
///
/// ## Keys
///
/// The field's keys are `remoteTextFieldKeys`: while the keyboard is up the
/// arrows are the keyboard's, and with it put away Down leaves the field for
/// the button, Up comes back, and OK asks for the keyboard again. The panel's
/// focus is the focus engine's own, so the arrows stay in the panel.
///
/// ## Answer
///
/// The future completes with the text of the field when the keyboard's action
/// confirms it, whichever action that is, or the button is pressed, and an empty
/// text is an answer too. Back, Esc and a tap on the scrim complete it with null,
/// whatever has been typed. Focus goes back to the control that opened the panel
/// (IX-18, TVN-41). What the page's field does with the keyboard's action, once
/// the panel has confirmed its text, is that field's own: see `NfTextField`
/// (1D Rulings 61 and 63).
///
/// The caret of the field blinks while the field has focus, as that of any text
/// field does, so the panel is not at rest in the sense the rest of the kit is,
/// a screen that asks for no frame, until focus is on the button.
///
/// Another entry, the letter grid of Phase 3, is another [TvTextEntry]; a
/// `TvTextEntryScope` hands it to the screens that should use it.
final class SystemImeEntry implements TvTextEntry {
  /// The system keyboard's entry. It has no state: every one is the same.
  const SystemImeEntry();

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) => showNfAdaptive<String>(
    context,
    intent: OverlayIntent.form,
    title: title,
    builder: (_) => _EntryForm(
      initial: initial,
      hint: hint,
      submitLabel: submitLabel,
      obscure: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
    ),
  );
}

/// What the panel of a [SystemImeEntry] holds: the field and the button that
/// confirms it.
///
/// It owns the text, so that the button can read what the field holds.
class _EntryForm extends StatefulWidget {
  const _EntryForm({
    required this.initial,
    required this.hint,
    required this.submitLabel,
    required this.obscure,
    required this.keyboardType,
    required this.textInputAction,
  });

  final String initial;

  final String? hint;

  final String? submitLabel;

  final bool obscure;

  final TextInputType? keyboardType;

  final TextInputAction? textInputAction;

  @override
  State<_EntryForm> createState() => _EntryFormState();
}

/// The text of an entry. A [TextEditingController] says its text in a dump of the
/// widgets; one that [hides] it doesn't.
class _EntryText extends TextEditingController {
  _EntryText(super.value, {required this.hides}) : super.fromValue();

  final bool hides;

  @override
  String toString() => hides ? describeIdentity(this) : super.toString();
}

class _EntryFormState extends State<_EntryForm> {
  /// The text, with the caret at its end from the start. A field that finds no
  /// selection when it takes focus places the caret itself, and shows the
  /// handle of a touch under it, which a remote has no use for.
  late final TextEditingController _text = _EntryText(
    TextEditingValue(
      text: widget.initial,
      selection: TextSelection.collapsed(offset: widget.initial.length),
    ),
    hides: widget.obscure,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Closes the panel with the text as it stands.
  void _submit() => Navigator.of(context).pop<String>(_text.text);

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfTextField(
          controller: _text,
          hint: widget.hint,
          // The kind of text, as the page's field has it: the field turns the
          // keyboard's corrections off for a hidden text and for an address
          // (1C Ruling 71), and the keyboard offers the page field's action.
          obscure: widget.obscure,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction ?? TextInputAction.done,
          onSubmitted: (_) => _submit(),
          autofocus: true,
          stopId: 'ime.field',
          // The field is the thing being edited here: OK on it asks for the
          // keyboard and opens no entry of its own.
          tvDirectEdit: true,
        ),
        // A TV keeps its controls 12 dp apart, so that the focused one's
        // growth never touches the next.
        SizedBox(height: tv ? tokens.spacing.tvControlGap : tokens.spacing.s16),
        Align(
          alignment: tv
              ? AlignmentDirectional.centerStart
              : AlignmentDirectional.centerEnd,
          child: NfButton(
            label:
                widget.submitLabel ??
                MaterialLocalizations.of(context).okButtonLabel,
            style: NfButtonStyle.filled,
            stopId: 'ime.submit',
            onPressed: _submit,
          ),
        ),
      ],
    );
  }
}
