/// What the form of an extension's own settings has beyond what SkyStream's
/// format knows (plan 6G, 6G-R6): texts between the fields, a hint, a number, and
/// a password that is saved and not shown.
///
/// `SkyStreamForm` and its fields stay what every form is made of. These stand
/// beside them, by the field's key, for a source whose format has more; the page
/// asks them, and never which system it is.
library;

import 'package:flutter/foundation.dart' show immutable;

/// A text of the extension's own that is no field: a caption, or a note.
@immutable
final class FormWords {
  const FormWords(this.text, {this.isCaption = false});

  final String text;
  final bool isCaption;

  @override
  String toString() => 'FormWords(${isCaption ? 'caption' : 'note'})';
}

/// How it stands with a password that is saved. What it is, no form knows.
enum FormPassword {
  /// A run gets it.
  saved,

  /// It is there, and the device's protected storage doesn't give it now.
  shut,

  /// Nothing can read it any more, as on a new phone set up from a backup.
  lost,
}

/// What a field has beyond `SkyStreamField`.
@immutable
final class FormFieldMore {
  const FormFieldMore({
    this.over = const [],
    this.hint,
    this.isNumber = false,
    this.password,
    this.standard = '',
  });

  /// What stands over it, after the field before it.
  final List<FormWords> over;

  /// What stands in it while it is empty.
  final String? hint;

  /// Whether it takes a number and nothing else.
  final bool isNumber;

  /// Whether a password is saved for it, which its field doesn't show; null for
  /// none.
  final FormPassword? password;

  /// What it holds with its default, and empty for none.
  final String standard;

  @override
  String toString() =>
      'FormFieldMore(${over.length} texts over it'
      '${isNumber ? ', a number' : ''}'
      '${password == null ? '' : ', a password: ${password!.name}'})';
}

/// Whether [text] can be saved in a field that takes a number and nothing else.
bool isFormNumber(String text) =>
    text.trim().isEmpty || (num.tryParse(text.trim())?.isFinite ?? false);

/// What a whole form has beyond `SkyStreamForm`, by the keys of its fields.
///
/// It holds settings, but no password that is saved, and says nothing of them.
@immutable
final class FormMore {
  const FormMore({
    this.fields = const {},
    this.end = const [],
    this.trouble,
    this.isUnread = false,
    this.isInTheOpen = false,
    this.stored = const {},
    this.defaults = const {},
    this.left = const {},
  });

  /// One for each field of the form.
  final Map<String, FormFieldMore> fields;

  /// What stands under the last field.
  final List<FormWords> end;

  /// Why some of what is saved isn't in the form: [FormPassword.shut] or
  /// [FormPassword.lost]; null where all of it can be read.
  final FormPassword? trouble;

  /// Whether nothing of what is saved can be read now, so that there is no form:
  /// a save would write over what nobody has seen.
  final bool isUnread;

  /// Whether the app's secrets lie where other programs can read them, for want
  /// of a protected storage that takes them (6E-R5).
  final bool isInTheOpen;

  /// The settings that are saved, as they are kept, those that the form has no
  /// field for among them.
  final Map<String, Object?> stored;

  /// The defaults that the form shows, as the extension gave them.
  final Map<String, Object?> defaults;

  /// The settings that a save doesn't name where nobody changed them: they stay
  /// as they lie.
  final Set<String> left;

  /// How much there is, and nothing of it.
  @override
  String toString() =>
      'FormMore(${fields.length} fields, ${stored.length} stored'
      '${trouble == null ? '' : ', ${trouble!.name}'}'
      '${isUnread ? ', unread' : ''})';
}
