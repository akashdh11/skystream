// What stands in the form of an extension's own settings, and where (plan
// 6D-3): what came first stays first, whatever the script says later.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/domain/extension_form_layout.dart';

SkyStreamField _field(
  String key, {
  SkyStreamSettingType type = SkyStreamSettingType.text,
  bool isPassword = false,
  bool isBaseUrl = false,
}) => SkyStreamField(
  key: key,
  title: key,
  type: type,
  isPassword: isPassword,
  isBaseUrl: isBaseUrl,
);

SkyStreamForm _form({
  List<SkyStreamField> fields = const [],
  List<String> providers = const [],
  List<String> addresses = const [],
}) => SkyStreamForm(
  version: 1,
  fields: fields,
  providers: [
    for (final id in providers) SkyStreamSubProvider(id: id, name: id),
  ],
  domains: [for (final url in addresses) SkyStreamDomain(name: url, url: url)],
  ownAddress: 'https://own.test',
  hasOneProvider: providers.isEmpty,
);

FormLayout _grown(
  FormLayout from,
  SkyStreamForm form, {
  bool offersAddress = true,
  Set<int> touched = const {},
}) => from.grownBy(
  form,
  offersAddress: offersAddress,
  isTouched: (row) => touched.contains(row.place),
);

/// Each group as its kind and its rows, `1:key`.
List<String> _of(FormLayout layout) => [
  for (final FormGroup(:kind, :rows) in layout.groups)
    '${kind.name} ${[for (final row in rows) '${row.place}:${switch (row) {
        FormProviderRow(:final provider) => provider.id,
        FormFieldRow(:final field) => field.key,
        FormAddressRow() => 'address',
      }}'].join(' ')}',
];

void main() {
  test('a form that is known as a whole has its providers first, then its '
      'settings, then its address', () {
    expect(
      _of(
        _grown(
          FormLayout.nothing,
          _form(fields: [_field('a'), _field('b')], providers: ['p', 'q']),
        ),
      ),
      ['providers 0:p 1:q', 'settings 2:a 3:b'],
    );
    expect(
      _of(
        _grown(
          FormLayout.nothing,
          _form(fields: [_field('a')], addresses: ['https://two.test']),
        ),
      ),
      ['settings 0:a', 'address 1:address'],
    );
  });

  test('what comes later stands under all that stands, in its group where that '
      'is the last', () {
    final first = _grown(
      FormLayout.nothing,
      _form(fields: [_field('a')]),
      offersAddress: false,
    );
    expect(
      _of(
        _grown(
          first,
          _form(fields: [_field('a'), _field('b')], providers: ['p']),
        ),
      ),
      ['settings 0:a 1:b', 'providers 2:p'],
    );
    final providers = _grown(FormLayout.nothing, _form(providers: ['p']));
    expect(
      _of(
        _grown(providers, _form(fields: [_field('a')], providers: ['p', 'q'])),
      ),
      ['providers 0:p 1:q', 'settings 2:a'],
    );
  });

  test('the address waits until no setting can take its place', () {
    final form = _form(addresses: ['https://two.test']);
    final early = _grown(FormLayout.nothing, form, offersAddress: false);
    expect(early.rows, isEmpty);
    expect(_of(_grown(early, form)), ['address 0:address']);
    expect(
      _of(
        _grown(
          early,
          _form(
            fields: [_field('site', isBaseUrl: true)],
            addresses: ['https://two.test'],
          ),
        ),
      ),
      ['settings 0:site'],
    );
  });

  test('a row takes what is said anew, but for one that was touched, and one '
      'that is there no more goes, but for that', () {
    final first = _grown(
      FormLayout.nothing,
      _form(fields: [_field('a'), _field('b'), _field('c')]),
    );
    final then = _grown(
      first,
      _form(
        fields: [
          _field('a', type: SkyStreamSettingType.toggle),
          _field('b', type: SkyStreamSettingType.toggle),
          _field('d'),
        ],
      ),
      touched: {0, 2},
    );
    expect(_of(then), ['settings 0:a 1:b 2:c 3:d']);
    expect(
      [for (final row in then.rows) (row as FormFieldRow).field.type],
      [
        SkyStreamSettingType.text,
        SkyStreamSettingType.toggle,
        SkyStreamSettingType.text,
        SkyStreamSettingType.text,
      ],
    );
    // A place is given once: another row doesn't get the key of one that went.
    expect(_of(_grown(first, _form(fields: [_field('a'), _field('d')]))), [
      'settings 0:a 3:d',
    ]);
    // It is saved as it was drawn.
    expect(
      [for (final field in then.drawn(_form()).fields) field.key],
      ['a', 'b', 'c', 'd'],
    );
  });

  test('a field that was hidden once stays hidden', () {
    final first = _grown(
      FormLayout.nothing,
      _form(fields: [_field('a', isPassword: true), _field('b')]),
    );
    final then = _grown(
      first,
      _form(fields: [_field('a'), _field('b', isPassword: true)]),
      touched: {1},
    );
    expect(
      [for (final row in then.rows) (row as FormFieldRow).isSecret],
      [true, true],
    );
  });

  group('a draft', () {
    const values = SkyStreamFormValues(
      preferences: {'a': 'before'},
      address: 'https://two.test',
    );
    final form = _form(
      fields: [
        _field('a'),
        _field('u', type: SkyStreamSettingType.url),
      ],
      addresses: ['https://two.test'],
    );

    test('is changed by a change, and not when it is put back', () {
      final draft = FormDraft(values);
      expect(draft.isChanged, isFalse);
      draft.setText(form, form.fields.first, 'after');
      expect(draft.isChanged, isTrue);
      expect(draft.textOf(form, form.fields.first), 'after');
      draft.setText(form, form.fields.first, 'before');
      expect(draft.isChanged, isFalse);
      draft.setOn('p', false);
      expect(draft.isOn('p'), isFalse);
      expect(draft.isChanged, isTrue);
      draft.setOn('p', true);
      expect(draft.isChanged, isFalse);
      draft.setAddress(null);
      expect(draft.edits.address, (url: null));
      draft.setAddress('https://two.test');
      expect(draft.isChanged, isFalse);
      expect(draft.edits.address, isNull);
    });

    test('knows what is no address, of what was changed alone', () {
      final draft = FormDraft(values);
      final url = form.fields.last;
      expect(draft.isBad(form, url), isFalse);
      for (final (typed, isBad) in [
        ('mirror.test', false),
        ('https://mirror.test/a', false),
        ('', false),
        ('two words', true),
        ('ftp://mirror.test', true),
      ]) {
        draft
          ..setText(form, url, typed)
          ..setAddress(typed.isEmpty ? null : typed);
        expect(draft.isBad(form, url), isBad, reason: typed);
        expect(draft.isAddressBad(form), isBad, reason: typed);
      }
      draft.setText(form, form.fields.first, 'two words');
      expect(draft.isBad(form, form.fields.first), isFalse);
    });

    test('says nothing of what it holds', () {
      final draft = FormDraft(values)
        ..setText(form, form.fields.first, 'after');
      expect('$draft ${draft.edits} ${form.fields}', isNot(contains('after')));
      expect('$draft', 'FormDraft(changed)');
    });
  });
}
