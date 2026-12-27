import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:skystream/features/remote/domain/remote_message.dart'
    show FieldNews;

/// The text field that has this app's focus, for a phone's keyboard.
final class FieldTyper {
  FieldTyper({required this._onChange});

  /// Told as the focus comes into a field, goes to another one, or leaves it.
  final void Function(FieldNews field) _onChange;

  EditableTextState? _field;
  int _number = 0;

  /// The numbers given so far, to the fields of every phone's line.
  static int _numbers = 0;
  bool _isListening = false;

  void start() {
    if (_isListening) return;
    _isListening = true;
    FocusManager.instance.addListener(_look);
    _look();
  }

  void stop() {
    if (!_isListening) return;
    _isListening = false;
    FocusManager.instance.removeListener(_look);
    _field = null;
  }

  static EditableTextState? _focused() => FocusManager
      .instance
      .primaryFocus
      ?.context
      ?.findAncestorStateOfType<EditableTextState>();

  void _look() {
    final field = _focused();
    if (identical(field, _field)) return;
    _field = field;
    _number = ++_numbers;
    _onChange(_newsOf(field, number: _number));
  }

  static FieldNews _newsOf(EditableTextState? field, {required int number}) {
    if (field == null) return const FieldNews(isOpen: false);
    final widget = field.widget;
    // A password, a key, an address with a key in it: none of those has a
    // keyboard that offers words.
    final isSecret = widget.obscureText;
    final isHidden =
        isSecret ||
        !widget.enableSuggestions ||
        widget.keyboardType == TextInputType.url ||
        widget.keyboardType == TextInputType.visiblePassword;
    return FieldNews(
      isOpen: true,
      isHidden: isHidden,
      isSecret: isSecret,
      text: isHidden ? null : widget.controller.text,
      number: number,
    );
  }

  /// Puts [text] into the field, in place of what stands there, and does what
  /// the keyboard's own button does where [isDone]; whether there is a field. With
  /// [only], that is the one field that may have it, by the number it was told.
  bool type(String text, {required bool isDone, int? only}) {
    final field = _focused();
    if (field == null || !field.mounted) return false;
    if (only != null && (only != _number || !identical(field, _field))) {
      return false;
    }
    final value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    final widget = field.widget;
    if (widget.readOnly) {
      // A TV's field, which has its text from an entry (`NfTextField`).
      if (widget.controller.text != text) {
        widget.controller.value = value;
        widget.onChanged?.call(text);
      }
      if (isDone) widget.onSubmitted?.call(text);
      return true;
    }
    field.userUpdateTextEditingValue(value, SelectionChangedCause.keyboard);
    if (isDone) {
      field.performAction(widget.textInputAction ?? TextInputAction.done);
    }
    return true;
  }

  /// Waits until the focus is in a field, [within] that time.
  Future<void> fieldSoon({Duration within = const Duration(seconds: 2)}) async {
    if (_focused() != null) return;
    final field = Completer<void>();
    void look() {
      if (_focused() != null && !field.isCompleted) field.complete();
    }

    FocusManager.instance.addListener(look);
    final late = Timer(within, () {
      if (!field.isCompleted) field.complete();
    });
    await field.future;
    late.cancel();
    FocusManager.instance.removeListener(look);
  }
}
