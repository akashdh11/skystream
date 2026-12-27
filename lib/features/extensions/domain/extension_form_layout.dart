/// What stands in the form of an extension's own settings, and what a person
/// has changed there so far (plan 6D, R2 to R6). It draws nothing.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_extensions/sky_extensions.dart'
    show
        SkyStreamField,
        SkyStreamForm,
        SkyStreamFormEdits,
        SkyStreamFormValues,
        SkyStreamSettingType,
        SkyStreamSubProvider,
        skyStreamWebsiteOf;
import 'package:skystream/common/extensions/form_more.dart';

/// What the rows of a group are, in the order the groups stand in a form that
/// is known as a whole from the start.
enum FormGroupKind {
  /// A switch for each provider inside the extension.
  providers,

  /// The extension's own settings.
  settings,

  /// Which address of its website it takes.
  address,
}

/// One row of the form: a setting, which may be drawn as several switches, a
/// provider, or the website address.
@immutable
sealed class FormRow {
  const FormRow(this.place);

  /// Which one it is, counted as they came. It names the row's stop: the
  /// extension's own key may hold anything (plan 6D, §3).
  final int place;
}

/// The switch of the provider [provider] inside the extension.
final class FormProviderRow extends FormRow {
  const FormProviderRow(super.place, this.provider);

  final SkyStreamSubProvider provider;

  @override
  String toString() => 'FormProviderRow($place)';
}

/// The setting [field].
final class FormFieldRow extends FormRow {
  const FormFieldRow(
    super.place,
    this.field, {
    required this.isSecret,
    this.more,
  });

  final SkyStreamField field;

  /// Whether what is typed is hidden (6D-R5). It stays so for the form's life
  /// once the manifest or the script has said it.
  final bool isSecret;

  /// What it has beyond [field], where its source has such (6G-R6).
  final FormFieldMore? more;

  @override
  String toString() => 'FormFieldRow($place, ${field.type.name})';
}

/// The choice of the website address (6D-R6).
final class FormAddressRow extends FormRow {
  const FormAddressRow(super.place);

  @override
  String toString() => 'FormAddressRow($place)';
}

/// Rows of one [kind] that stand under one caption.
@immutable
final class FormGroup {
  const FormGroup(this.kind, this.rows);

  final FormGroupKind kind;
  final List<FormRow> rows;

  @override
  String toString() => 'FormGroup(${kind.name}, $rows)';
}

/// What stands in the form, from the top to the bottom.
///
/// **What stands, stays where it is** (6D-R2): the manifest's part is drawn at
/// once, and what the script says later comes under all of it, whatever it is.
/// So the list of providers that an extension makes itself stands last.
@immutable
final class FormLayout {
  const FormLayout._(this.groups, this._next);

  /// A form nothing is known of yet.
  static const FormLayout nothing = FormLayout._([], 0);

  final List<FormGroup> groups;

  /// The place of the next row to come.
  final int _next;

  Iterable<FormRow> get rows => groups.expand((group) => group.rows);

  /// This layout with what [form] says now.
  ///
  /// A row that stands takes what is said of it anew, unless it [isTouched]: a
  /// person who has begun to type goes on in the field they began in. One that
  /// [form] doesn't have any more goes, unless it is touched. The website
  /// address comes only when it [offersAddress], since a setting of the script's
  /// may take its place. [more] is what the fields have beyond [form], by their
  /// keys.
  FormLayout grownBy(
    SkyStreamForm form, {
    required bool offersAddress,
    required bool Function(FormRow row) isTouched,
    Map<String, FormFieldMore> more = const {},
  }) {
    final fields = {for (final field in form.fields) field.key: field};
    final providers = {for (final one in form.providers) one.id: one};
    var hasAddress = false;
    FormRow? kept(FormRow row) {
      final touched = isTouched(row);
      switch (row) {
        case FormProviderRow(:final place, :final provider):
          final now = providers.remove(provider.id);
          if (touched) return row;
          return now == null ? null : FormProviderRow(place, now);
        case FormFieldRow(:final place, :final field):
          final now = fields.remove(field.key);
          if (now == null && !touched) return null;
          return FormFieldRow(
            place,
            touched ? field : now!,
            isSecret: row.isSecret || (now?.secret ?? false),
            more: touched ? row.more : more[field.key],
          );
        case FormAddressRow():
          if (!touched && !form.addressApplies) return null;
          hasAddress = true;
          return row;
      }
    }

    final stands = <FormGroup>[
      for (final FormGroup(:kind, :rows) in groups)
        if ([for (final row in rows) ?kept(row)] case final rows
            when rows.isNotEmpty)
          FormGroup(kind, List.unmodifiable(rows)),
    ];
    var next = _next;
    List<FormRow> comingTo(FormGroupKind kind) => switch (kind) {
      FormGroupKind.providers => [
        for (final one in providers.values) FormProviderRow(next++, one),
      ],
      FormGroupKind.settings => [
        for (final field in fields.values)
          FormFieldRow(
            next++,
            field,
            isSecret: field.secret,
            more: more[field.key],
          ),
      ],
      FormGroupKind.address => [
        if (offersAddress && form.addressApplies && !hasAddress)
          FormAddressRow(next++),
      ],
    };
    // More of what stands last goes on there, under its caption.
    final last = stands.lastOrNull;
    if (last != null) {
      final rows = [...last.rows, ...comingTo(last.kind)];
      stands.last = FormGroup(last.kind, List.unmodifiable(rows));
    }
    for (final kind in FormGroupKind.values) {
      if (kind == last?.kind) continue;
      final rows = comingTo(kind);
      if (rows.isNotEmpty) stands.add(FormGroup(kind, List.unmodifiable(rows)));
    }
    return FormLayout._(List.unmodifiable(stands), next);
  }

  /// [form] with the settings as they are drawn here: what a person changed is
  /// saved as the field was that they changed it in.
  SkyStreamForm drawn(SkyStreamForm form) => SkyStreamForm(
    version: form.version,
    fields: [
      for (final row in rows)
        if (row is FormFieldRow) row.field,
    ],
    domains: form.domains,
    providers: form.providers,
    ownAddress: form.ownAddress,
    hasOneProvider: form.hasOneProvider,
    makesProviders: form.makesProviders,
    complete: form.complete,
    fault: form.fault,
  );

  @override
  String toString() => 'FormLayout($groups)';
}

/// The website address [url] as a row says it: its site alone. What follows the
/// site, and what stands before it, may be a key.
String siteShownOf(String url) {
  try {
    if (skyStreamWebsiteOf(url) case final site?) return site;
  } on FormatException {
    // Whatever somebody stored there.
  }
  final bare = url.split(RegExp('[?#]')).first;
  return bare.substring(bare.lastIndexOf('@') + 1);
}

/// What a person has changed in a form that is open, over [values], which were
/// stored as it opened. What was put back is no change.
///
/// It holds passwords, and says nothing of what it holds.
final class FormDraft {
  FormDraft(this.values);

  final SkyStreamFormValues values;

  final Map<String, String> _fields = {};
  final Map<String, bool> _providers = {};
  ({String? url})? _address;

  /// Whether something would be lost if the form closed now.
  bool get isChanged =>
      _fields.isNotEmpty || _providers.isNotEmpty || _address != null;

  /// What [field] of [form] holds.
  String textOf(SkyStreamForm form, SkyStreamField field) =>
      _fields[field.key] ?? values.of(form, field);

  void setText(SkyStreamForm form, SkyStreamField field, String text) {
    if (text == values.of(form, field)) {
      _fields.remove(field.key);
    } else {
      _fields[field.key] = text;
    }
  }

  /// Has the save take away the password that is kept for [field], which shows
  /// none of it: what it holds is nothing, so nothing is what it is changed to.
  void removePassword(SkyStreamField field) => _fields[field.key] = '';

  /// Leaves the password that is kept for [field] as it is.
  void keepPassword(SkyStreamField field) => _fields.remove(field.key);

  /// Whether a save takes away the password that is kept for [field].
  bool removesPassword(SkyStreamField field) => _fields[field.key] == '';

  /// Whether the provider [id] is on.
  bool isOn(String id) => _providers[id] ?? values.isOn(id);

  void setOn(String id, bool on) {
    if (on == values.isOn(id)) {
      _providers.remove(id);
    } else {
      _providers[id] = on;
    }
  }

  /// The website address, null for the extension's own.
  String? get address => (_address ?? (url: values.address)).url;

  void setAddress(String? url) =>
      _address = url == values.address ? null : (url: url);

  /// Whether what a person typed into [field] of [form] can't be saved: it
  /// takes an address, or where it [isNumber] a number, and this is none.
  bool isBad(
    SkyStreamForm form,
    SkyStreamField field, {
    bool isNumber = false,
  }) {
    final typed = _fields[field.key];
    if (isNumber) return typed != null && !isFormNumber(typed);
    return typed != null &&
        (field.isAddress || field.type == SkyStreamSettingType.url) &&
        field.type != SkyStreamSettingType.select &&
        !_isWebsite(typed);
  }

  /// Whether the website address of [form] can't be saved.
  bool isAddressBad(SkyStreamForm form) => switch (_address?.url) {
    final url? =>
      !form.domains.any((domain) => domain.url == url) && !_isWebsite(url),
    null => false,
  };

  static bool _isWebsite(String typed) {
    try {
      skyStreamWebsiteOf(typed);
      return true;
    } on FormatException {
      return false;
    }
  }

  /// What a save takes.
  SkyStreamFormEdits get edits => SkyStreamFormEdits(
    fields: Map.unmodifiable(_fields),
    providers: Map.unmodifiable(_providers),
    address: _address,
  );

  /// Whether it is changed, never what.
  @override
  String toString() => 'FormDraft(${isChanged ? 'changed' : 'unchanged'})';
}
