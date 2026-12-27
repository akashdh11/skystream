import 'dart:convert' show jsonEncode;

import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/form_more.dart';

/// The form of a Nuvio scraper as the page takes it.
typedef NuvioFormPart = ({
  SkyStreamForm form,
  SkyStreamFormValues values,
  FormMore more,
});

/// How long a form is waited for, from its opening on (6G-R6). It holds what the
/// script's own 20 seconds don't: asking for the key of the passwords, fetching
/// the script, and a place to run it in.
const Duration kNuvioFormPatience = Duration(seconds: 20);

/// The form of the scraper [id] (6G-R6): nothing at once, for the still rows,
/// and then the whole of it, or why there is none ([SkyStreamForm.fault]).
///
/// **What is saved comes first,** and the script after it. That question alone
/// asks a secure store again that refused a moment ago: the other way round the
/// script would run without a password that the person has just unlocked.
///
/// **Only the script knows the fields.** While it is asked, and after it has
/// failed, there is nothing a save could write, so what is saved stays.
///
/// It ends after [patience], whatever it waits for: a keychain that
/// asks the person for a password hears no cancel. A cancel of [scope] ends the
/// run, and so does that end.
///
/// [isInTheOpen] is asked last, since the store tells it once it was asked for
/// something.
Stream<NuvioFormPart> nuvioFormOf(
  ExtensionId id, {
  required NuvioRuntime runtime,
  required CallScope scope,
  required bool Function() isInTheOpen,
  Duration patience = kNuvioFormPatience,
}) async* {
  yield _partOf(const SkyStreamForm(version: 0));
  Future<NuvioFormPart> ask() async {
    final saved = await runtime.settingsOf(id);
    if (saved.state == NuvioSettingsState.unreadable &&
        saved.passwords.isEmpty) {
      return _partOf(
        SkyStreamForm(
          version: 0,
          fault: ExtensionPasswordUnread(id, missing: false),
        ),
        more: const FormMore(isUnread: true),
      );
    }
    final layout = await runtime.settingsLayout(id, scope: scope);
    return nuvioFormPartOf(layout, saved, isInTheOpen: isInTheOpen());
  }

  NuvioFormPart part;
  try {
    part = await ask().timeout(
      patience,
      onTimeout: () {
        scope.cancel();
        throw ExtensionTimedOut(id, patience);
      },
    );
  } on ExtensionFailure catch (failure) {
    part = _partOf(SkyStreamForm(version: 0, fault: failure));
  }
  yield part;
}

NuvioFormPart _partOf(
  SkyStreamForm form, {
  SkyStreamFormValues values = const SkyStreamFormValues(preferences: {}),
  FormMore more = const FormMore(),
}) => (form: form, values: values, more: more);

/// The form that [layout], a scraper's `onSettings()`, makes with what is
/// [saved] for it.
///
/// - **A field without a name** is left out: it could never be saved. Of two with
///   one name, the first stands.
/// - **What a person sees** of a setting is what is saved, else its default. A
///   choice with neither shows as not chosen.
/// - **A saved password** isn't in what this gives, and what the script quotes of
///   one, in a text or as a default, is cut out. What is one, the vault says: it
///   alone keeps a value that a save doesn't name. It is one by the field's type
///   first: a choice or a switch that only its name made look like a password is
///   what the script says it is, with its default where it can't be read any
///   more, and the next save settles it. One whose saved value is none that it
///   offers was typed in when the field was still a text, and is said nowhere: a
///   choice shows as not chosen, and the password stays until a person chooses;
///   a switch shows its default, which the next save writes.
NuvioFormPart nuvioFormPartOf(
  List<NuvioSettingsField> layout,
  NuvioSavedSettings saved, {
  bool isInTheOpen = false,
}) {
  final isShut = saved.state == NuvioSettingsState.unreadable;
  final unread = isShut ? FormPassword.shut : FormPassword.lost;
  final fields = <SkyStreamField>[];
  final kept = <String, FormPassword>{};
  final left = <String>{};
  // The keys of passwords from the time when their field was typed in.
  final former = <String>{};
  final onForm = <String, NuvioSettingsField>{};
  for (final field in layout) {
    final type = switch (field.type) {
      'text' || 'number' => SkyStreamSettingType.text,
      'select' => SkyStreamSettingType.select,
      'toggle' => SkyStreamSettingType.toggle,
      _ => null,
    };
    final key = field.key;
    if (type == null ||
        key.isEmpty ||
        type == SkyStreamSettingType.select && field.options.isEmpty ||
        onForm.containsKey(key)) {
      continue;
    }
    final drawn = SkyStreamField(
      key: key,
      title: field.label.trim().isEmpty ? key : field.label,
      type: type,
      description: field.description,
      isPassword: field.isPassword || saved.passwords.contains(key),
      options: [
        for (final option in field.options)
          SkyStreamSettingOption(label: option.label, value: option.value),
      ],
    );
    fields.add(drawn);
    onForm[key] = field;
    if (drawn.secret) {
      final password = saved.unread.contains(key)
          ? unread
          : saved.passwords.contains(key) ||
                NuvioSettingsVault.isPassword(field, saved.values[key])
          ? FormPassword.saved
          : null;
      if (password != null) {
        kept[key] = password;
        left.add(key);
      }
    } else if (saved.unread.contains(key)) {
      // It may be there again, so its default must not take its place unasked.
      if (isShut) left.add(key);
    } else if (saved.passwords.contains(key) &&
        !_offers(field, saved.values[key])) {
      former.add(key);
      if (type == SkyStreamSettingType.select) left.add(key);
    }
  }

  final hidden = {
    ...kept.keys,
    ...former,
    ...saved.passwords.where((key) => !onForm.containsKey(key)),
  };
  final quoted = [
    for (final MapEntry(:key, :value) in saved.values.entries)
      if (hidden.contains(key)) _shown(value),
  ].where((text) => text.trim().length >= _shortestQuoted).toList();
  String clean(String text) =>
      quoted.fold(text, (text, password) => text.replaceAll(password, '•••'));
  final stored = {
    for (final MapEntry(:key, :value) in saved.values.entries)
      if (!hidden.contains(key)) key: value,
  };
  final defaults = {
    // A switch where a password was typed once: with no default it is off, and the
    // next save says so.
    for (final field in layout)
      if (field.type == 'toggle' &&
          former.contains(field.key) &&
          identical(onForm[field.key], field))
        field.key: false,
    for (final MapEntry(:key, :value) in NuvioSettingsField.defaults([
      // Of two fields with one name, the one that stands there.
      for (final field in layout)
        if (identical(onForm[field.key] ?? field, field)) field,
    ]).entries)
      if (!_quotes(_shown(value), quoted)) key: value,
  };

  final more = <String, FormFieldMore>{};
  var over = <FormWords>[];
  for (final field in layout) {
    if (field.type == 'header' || field.type == 'info') {
      final text = [
        field.label,
        ?field.description,
      ].where((text) => text.trim().isNotEmpty).join('\n');
      if (text.isNotEmpty) {
        over.add(FormWords(clean(text), isCaption: field.type == 'header'));
      }
      continue;
    }
    if (!identical(onForm[field.key], field)) continue;
    more[field.key] = FormFieldMore(
      over: over,
      hint: switch (field.placeholder?.trim()) {
        null || '' => null,
        final hint => clean(hint),
      },
      isNumber: field.type == 'number',
      password: kept[field.key],
      standard: field.type == 'toggle'
          ? '${defaults[field.key] == true}'
          : _shown(defaults[field.key]),
    );
    over = [];
  }

  return (
    form: SkyStreamForm(
      version: 0,
      complete: true,
      fields: [
        for (final field in fields)
          SkyStreamField(
            key: field.key,
            title: clean(field.title),
            type: field.type,
            description: switch (field.description?.trim()) {
              null || '' => null,
              final text => clean(text),
            },
            isPassword: field.isPassword,
            options: [
              for (final option in field.options)
                SkyStreamSettingOption(
                  label: clean(option.label),
                  value: option.value,
                ),
            ],
          ),
      ],
    ),
    values: SkyStreamFormValues(
      preferences: {
        for (final field in fields)
          field.key: field.type == SkyStreamSettingType.toggle
              ? '${(stored[field.key] ?? defaults[field.key]) == true}'
              : kept.containsKey(field.key) || former.contains(field.key)
              ? ''
              : _shown(stored[field.key] ?? defaults[field.key]),
      },
    ),
    more: FormMore(
      fields: more,
      end: over,
      trouble: switch (saved.state) {
        NuvioSettingsState.fine => null,
        NuvioSettingsState.unreadable => FormPassword.shut,
        NuvioSettingsState.missing => FormPassword.lost,
      },
      isInTheOpen: isInTheOpen,
      stored: stored,
      defaults: defaults,
      left: left,
    ),
  );
}

/// Whether [value], what is saved for the choice or the switch [field], is one
/// that it can have.
bool _offers(NuvioSettingsField field, Object? value) =>
    value == null ||
    (field.type == 'toggle'
        ? value is bool
        : field.options.any((option) => option.value == _shown(value)));

/// The shortest password that is cut out of a script's own texts: a shorter one
/// is in every other word.
const int _shortestQuoted = 3;

/// Whether [text], a default, holds one of [passwords]. A short one has to be all
/// of it: a port of five digits may well have those of a PIN in it.
bool _quotes(String text, List<String> passwords) => passwords.any(
  (password) =>
      password.length < 8 ? text == password : text.contains(password),
);

/// [value], any JSON value, as a field shows it. A whole number is one, however
/// JavaScript wrote it.
String _shown(Object? value) => switch (value) {
  null => '',
  final String text => text,
  final double number
      when number == number.truncateToDouble() && number.abs() < 1e15 =>
    '${number.toInt()}',
  num() || bool() => '$value',
  _ => jsonEncode(value),
};

/// What a save of [edits] to a form writes: `NuvioRuntime.saveSettings`' own
/// [values], names to `remove`, and names on the `form`.
///
/// - **Everything the form shows is written,** the defaults with it, as v2 did: a
///   scraper expects each of its values once somebody has saved.
/// - **What nobody changed is written as it was kept,** to the type, and so is
///   what the form has no field for.
/// - **A saved password isn't named** unless it was replaced; one that was edited
///   to nothing goes.
/// - **A text that was emptied** is no setting any more, and shows its default
///   the next time.
({Map<String, Object?> values, Set<String> remove, Set<String> form})
nuvioSaveOf(SkyStreamForm form, FormMore more, SkyStreamFormEdits edits) {
  final types = {for (final field in form.fields) field.key: field.type};
  final values = {
    for (final MapEntry(:key, :value) in more.defaults.entries)
      if (!more.left.contains(key)) key: value,
    // Of one that is saved as null, the form shows the default.
    for (final MapEntry(:key, :value) in more.stored.entries)
      if (value != null || more.defaults[key] == null) key: value,
  };
  final remove = <String>{};
  for (final MapEntry(:key, value: edited) in edits.fields.entries) {
    final type = types[key], field = more.fields[key];
    if (type == null || field == null) {
      // The key is the script's own text, so it is not said.
      throw ArgumentError('a field that the form does not have');
    }
    final text = edited.trim();
    if (type == SkyStreamSettingType.toggle) {
      values[key] = edited == 'true';
    } else if (field.password != null && edited.isEmpty) {
      remove.add(key);
    } else if (text.isEmpty) {
      if (field.password == null) values.remove(key);
    } else if (field.isNumber) {
      values[key] = num.parse(text);
    } else {
      final standard = more.defaults[key];
      final chosen = type == SkyStreamSettingType.select ? edited : text;
      values[key] = _shown(standard) == chosen ? standard : chosen;
    }
  }
  return (values: values, remove: remove, form: {...more.fields.keys});
}
