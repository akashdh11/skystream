// The form of a Nuvio scraper before anything draws it (plan 6G, 6G-R6): what of
// its script's layout and of what is saved stands in it, and what a save of it
// writes.
//
// Every value is made up. One that stands for a password is compared as a truth
// value, and a test says where one was found, never what.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;
import 'package:skystream/common/extensions/form_more.dart';
import 'package:skystream/common/extensions/nuvio_form.dart';

import 'support/expect_settings.dart';

const _hidden = 'made-up-long-one';
const _short = '834';

NuvioSettingsField _text(
  String key, {
  String label = 'Text',
  bool isPassword = false,
  Object? standard,
  String? hint,
  String? description,
}) => NuvioSettingsField(
  type: 'text',
  key: key,
  label: label,
  isPassword: isPassword,
  defaultValue: standard,
  placeholder: hint,
  description: description,
);

NuvioSettingsField _select(
  String key, {
  Object? standard,
  List<String> values = const ['ask', 'never'],
}) => NuvioSettingsField(
  type: 'select',
  key: key,
  label: 'Choice',
  defaultValue: standard,
  options: [for (final value in values) (label: 'Is $value', value: value)],
);

NuvioSettingsField _toggle(String key, {Object? standard}) =>
    NuvioSettingsField(
      type: 'toggle',
      key: key,
      label: 'Switch',
      defaultValue: standard,
    );

NuvioSettingsField _number(String key, {Object? standard}) =>
    NuvioSettingsField(
      type: 'number',
      key: key,
      label: 'Number',
      defaultValue: standard,
    );

/// All that the page can get to say of [part], with where each stands.
Map<String, String> _saidIn(NuvioFormPart part) {
  final (:form, :values, :more) = part;
  return {
    'the form itself': '$form $values $more ${form.fields}',
    for (final (at, field) in form.fields.indexed) ...{
      'the title $at': field.title,
      'the description $at': '${field.description}',
      'the choices $at': [for (final option in field.options) option.label]
          .join('|'),
      'the default $at': field.defaultValue,
      'the value $at': values.of(form, field),
    },
    for (final (at, field) in more.fields.values.indexed) ...{
      'the hint $at': '${field.hint}',
      'the standard $at': field.standard,
      'the texts over $at': [for (final one in field.over) one.text].join('|'),
      'the words $at': '$field',
    },
    'the end': [for (final one in more.end) one.text].join('|'),
    'what is stored': '${more.stored}',
    'the defaults': '${more.defaults}',
    'what is left': '${more.left}',
  };
}

void _expectSilent(NuvioFormPart part, List<String> passwords) {
  for (final MapEntry(key: where, value: text) in _saidIn(part).entries) {
    expect(passwords.any(text.contains), isFalse, reason: 'a value in $where');
  }
}

void main() {
  group('what stands in the form', () {
    test('is each field with its words, its hint and its default', () {
      final (:form, :values, :more) = nuvioFormPartOf([
        const NuvioSettingsField(type: 'header', label: 'Where'),
        const NuvioSettingsField(
          type: 'info',
          label: 'A site of your own.',
          description: 'With its port.',
        ),
        _text('host', hint: 'https://', description: 'Its address.'),
        _select('quality', standard: 'ask'),
        _toggle('hd', standard: true),
        _number('limit', standard: 5.0),
        const NuvioSettingsField(type: 'info', label: 'That is all.'),
      ], const NuvioSavedSettings(values: {'host': 'https://one.test'}));
      expect(form.complete, isTrue);
      expect(form.fields.map((field) => field.key), [
        'host',
        'quality',
        'hd',
        'limit',
      ]);
      expect(form.fields.map((field) => field.type), [
        SkyStreamSettingType.text,
        SkyStreamSettingType.select,
        SkyStreamSettingType.toggle,
        SkyStreamSettingType.text,
      ]);
      expect(
        [for (final field in form.fields) values.of(form, field)],
        ['https://one.test', 'ask', 'true', '5'],
      );
      final FormFieldMore(:over, :hint) = more.fields['host']!;
      expect(over.map((one) => (one.text, one.isCaption)), [
        ('Where', true),
        ('A site of your own.\nWith its port.', false),
      ]);
      expect(hint, 'https://');
      expect(form.fields.first.description, 'Its address.');
      expect(more.fields['limit']!.isNumber, isTrue);
      expect(more.fields['quality']!.isNumber, isFalse);
      expect(
        [for (final field in more.fields.values) field.standard],
        ['', 'ask', 'true', '5'],
      );
      expect(more.end.map((one) => one.text), ['That is all.']);
      expect(more.trouble, isNull);
    });

    test('has no field that could never be saved or chosen', () {
      final (:form, values: _, :more) = nuvioFormPartOf([
        _text(''),
        _text('host', label: 'First'),
        _toggle('host'),
        _select('quality', values: const []),
      ], const NuvioSavedSettings());
      expect(form.fields.map((field) => (field.key, field.title)), [
        ('host', 'First'),
      ]);
      expect(more.fields.keys, ['host']);
    });

    test('of two fields with one name, the first one\'s default counts', () {
      final (:form, :values, :more) = nuvioFormPartOf([
        _toggle('host', standard: true),
        _text('host', standard: 'the other one'),
      ], const NuvioSavedSettings());
      expect(values.of(form, form.fields.single), 'true');
      expect(more.fields['host']!.standard, 'true');
      expect(nuvioSaveOf(form, more, const SkyStreamFormEdits()).values, {
        'host': true,
      });
    });

    test('the longest form there can be is ready within a frame', () async {
      final long = 'x' * 1000000;
      final layout = NuvioSettingsField.parseLayout([
        for (var i = 0; i < 1000; i++)
          {
            'type': i.isEven ? 'select' : 'text',
            'key': 'k$i',
            'label': long,
            'placeholder': long,
            'description': long,
            'defaultValue': long,
            'options': [for (var j = 0; j < 5; j++) '$j${'y' * 3000}'],
          },
      ]);
      // A few such fields are all that the limit leaves.
      expect(layout.length, inInclusiveRange(4, 20));
      final saved = NuvioSavedSettings(
        values: {for (var i = 0; i < 50; i++) 'gone$i': 'made-up-one-$i'},
        passwords: {for (var i = 0; i < 50; i++) 'gone$i'},
      );
      final hold = await lowestMaxHold(() async {
        nuvioFormPartOf(layout, saved);
      });
      expect(hold, lessThan(kFrameBudget));
    });

    test('names a field without a label by its key', () {
      final (:form, values: _, more: _) = nuvioFormPartOf([
        _text('host', label: ' '),
      ], const NuvioSavedSettings());
      expect(form.fields.single.title, 'host');
    });

    test('shows a choice that nobody made as none', () {
      final (:form, :values, more: _) = nuvioFormPartOf([
        _select('quality'),
      ], const NuvioSavedSettings());
      expect(values.of(form, form.fields.single), '');
    });

    test('keeps a choice that is on offer no more', () {
      final (:form, :values, :more) = nuvioFormPartOf([
        _select('quality', standard: 'ask'),
      ], const NuvioSavedSettings(values: {'quality': 'often'}));
      expect(values.of(form, form.fields.single), 'often');
      final save = nuvioSaveOf(form, more, const SkyStreamFormEdits());
      expect(save.values, {'quality': 'often'});
    });
  });

  group('a saved password', () {
    test('is said to be there, and nowhere what it is', () {
      final part = nuvioFormPartOf(
        [
          _text('account'),
          _text('pass', isPassword: true),
          _text('apiKey', label: 'Key'),
          _number('pin'),
        ],
        const NuvioSavedSettings(
          values: {
            'account': 'someone',
            'pass': _hidden,
            'apiKey': 'made-up-other-one',
            'pin': 834,
            'token': 'made-up-third-one',
          },
          passwords: {'pass', 'apiKey', 'pin', 'token'},
        ),
      );
      final (:form, :values, :more) = part;
      _expectSilent(part, [
        _hidden,
        'made-up-other-one',
        _short,
        'made-up-third-one',
      ]);
      expect(
        {for (final field in form.fields) field.key: field.secret},
        {'account': false, 'pass': true, 'apiKey': true, 'pin': true},
      );
      expect(
        [for (final field in more.fields.values) field.password],
        [null, FormPassword.saved, FormPassword.saved, FormPassword.saved],
      );
      expect(values.of(form, form.fields.first), 'someone');
      expect(more.stored.keys, ['account']);
    });

    test('of nothing is none', () {
      final (form: _, values: _, :more) = nuvioFormPartOf([
        _text('pass', isPassword: true),
        _text('other', isPassword: true),
      ], const NuvioSavedSettings(values: {'pass': ' '}));
      expect(more.fields['pass']!.password, isNull);
      expect(more.fields['other']!.password, isNull);
    });

    test('that the script quotes is cut out of its texts', () {
      const quoted = 'it is $_hidden now';
      final part = nuvioFormPartOf(
        [
          const NuvioSettingsField(type: 'header', label: quoted),
          _text(
            'pass',
            isPassword: true,
            label: quoted,
            hint: quoted,
            description: quoted,
            standard: _hidden,
          ),
          _text('login', standard: 'someone:$_hidden'),
          const NuvioSettingsField(
            type: 'select',
            key: 'quality',
            label: 'Choice',
            options: [(label: quoted, value: 'one')],
          ),
          const NuvioSettingsField(
            type: 'info',
            label: 'Then',
            description: quoted,
          ),
        ],
        const NuvioSavedSettings(
          values: {'pass': _hidden},
          passwords: {'pass'},
        ),
      );
      _expectSilent(part, [_hidden]);
      expect(part.form.fields.first.title.startsWith('it is '), isTrue);
      expect(part.form.fields.first.title.endsWith(' now'), isTrue);
    });

    test('that is short takes no other default with it', () {
      final (form: _, values: _, :more) = nuvioFormPartOf([
        _text('pin', isPassword: true),
        _number('port', standard: 18342),
        _text('same', standard: _short),
      ], const NuvioSavedSettings(values: {'pin': _short}, passwords: {'pin'}));
      expect(more.defaults.keys, ['port']);
    });

    test('that can not be read says so, and each way of it', () {
      for (final (state, password) in [
        (NuvioSettingsState.missing, FormPassword.lost),
        (NuvioSettingsState.unreadable, FormPassword.shut),
      ]) {
        final (:form, :values, :more) = nuvioFormPartOf(
          [_text('account'), _text('pass', isPassword: true)],
          NuvioSavedSettings(
            values: const {'account': 'someone'},
            passwords: const {'pass', 'token'},
            unread: const {'pass', 'token'},
            state: state,
          ),
        );
        expect(more.trouble, password);
        expect(more.fields['pass']!.password, password);
        expect(more.fields['account']!.password, isNull);
        expect(values.of(form, form.fields.last), '');
        final save = nuvioSaveOf(form, more, const SkyStreamFormEdits());
        expect(save.values, {'account': 'someone'});
        expect(save.remove, isEmpty);
        expect(save.form, {'account', 'pass'});
      }
    });
  });

  group('a choice whose name alone looks like a password', () {
    const lost = NuvioSavedSettings(
      passwords: {'pinMode'},
      unread: {'pinMode'},
      state: NuvioSettingsState.missing,
    );

    test('is the choice it is, and one save settles it', () {
      final (:form, :values, :more) = nuvioFormPartOf([
        _select('pinMode', standard: 'ask'),
      ], lost);
      final field = form.fields.single;
      expect(field.type, SkyStreamSettingType.select);
      expect(field.secret, isFalse);
      expect(more.fields['pinMode']!.password, isNull);
      expect(values.of(form, field), 'ask');
      expect(more.trouble, FormPassword.lost);
      final save = nuvioSaveOf(form, more, const SkyStreamFormEdits());
      expect(save.values, {'pinMode': 'ask'});
    });

    test('isn\'t written over while it only can not be read just now', () {
      final (:form, values: _, :more) = nuvioFormPartOf(
        [_select('pinMode', standard: 'ask')],
        const NuvioSavedSettings(
          passwords: {'pinMode'},
          unread: {'pinMode'},
          state: NuvioSettingsState.unreadable,
        ),
      );
      expect(
        nuvioSaveOf(form, more, const SkyStreamFormEdits()).values,
        isEmpty,
      );
      expect(
        nuvioSaveOf(
          form,
          more,
          const SkyStreamFormEdits(fields: {'pinMode': 'never'}),
        ).values,
        {'pinMode': 'never'},
      );
    });

    test('is shown as it is saved', () {
      final (:form, :values, more: _) = nuvioFormPartOf(
        [_select('pinMode', standard: 'ask')],
        const NuvioSavedSettings(
          values: {'pinMode': 'never'},
          passwords: {'pinMode'},
        ),
      );
      expect(values.of(form, form.fields.single), 'never');
    });

    // The script's last version had a text there, and somebody typed into it.
    const typed = NuvioSavedSettings(
      values: {'pass': _hidden},
      passwords: {'pass'},
    );

    test(
      'that is a choice now is said nowhere, and stays until one is made',
      () {
        for (final standard in [null, 'ask']) {
          final part = nuvioFormPartOf([
            _select('pass', standard: standard),
          ], typed);
          final (:form, :values, :more) = part;
          _expectSilent(part, [_hidden]);
          expect(values.of(form, form.fields.single), '');
          expect(more.stored, isEmpty);
          final left = nuvioSaveOf(form, more, const SkyStreamFormEdits());
          expect(left.values, isEmpty);
          expect(left.remove, isEmpty);
          expect(left.form, {'pass'});
          for (final chosen in ['ask', 'never']) {
            final save = nuvioSaveOf(
              form,
              more,
              SkyStreamFormEdits(fields: {'pass': chosen}),
            );
            expect(save.values, {'pass': chosen});
          }
        }
      },
    );

    test('that is a switch now is said nowhere, and a save settles it', () {
      for (final standard in [true, false, null]) {
        final part = nuvioFormPartOf([
          _toggle('pass', standard: standard),
        ], typed);
        final (:form, :values, :more) = part;
        _expectSilent(part, [_hidden]);
        final isOn = standard ?? false;
        expect(values.of(form, form.fields.single), '$isOn');
        expect(more.stored, isEmpty);
        final save = nuvioSaveOf(form, more, const SkyStreamFormEdits());
        expect(save.values, {'pass': isOn});
      }
    });

    test('that is a choice now is cut out of what the script says', () {
      final part = nuvioFormPartOf([
        _select('pass'),
        _text('host', hint: 'not $_hidden', description: _hidden),
      ], typed);
      _expectSilent(part, [_hidden]);
    });
  });

  group('a save', () {
    final layout = [
      _text('host'),
      _text('pass', isPassword: true),
      _select('quality', standard: 1080, values: const ['1080', '720']),
      _toggle('hd', standard: true),
      _number('limit', standard: 20),
      _text('note', standard: 'as it comes'),
    ];
    const saved = NuvioSavedSettings(
      values: {
        'host': 'https://one.test',
        'pass': _hidden,
        'limit': 1.0,
        'since': 'an older version',
        'seen': [1, 2],
        'token': 'made-up-third-one',
      },
      passwords: {'pass', 'token'},
    );

    ({Map<String, Object?> values, Set<String> remove, Set<String> form})
    saveOf(Map<String, String> edits) {
      final (:form, values: _, :more) = nuvioFormPartOf(layout, saved);
      return nuvioSaveOf(form, more, SkyStreamFormEdits(fields: edits));
    }

    test('writes the shown defaults too, and all as it was kept', () {
      final (:values, :remove, :form) = saveOf(const {});
      expectSettings(values, {
        'host': 'https://one.test',
        'quality': 1080,
        'hd': true,
        'limit': 1.0,
        'note': 'as it comes',
        'since': 'an older version',
        'seen': [1, 2],
      });
      expect(remove, isEmpty);
      expect(form, {'host', 'pass', 'quality', 'hd', 'limit', 'note'});
    });

    test('writes what was changed, each to its type', () {
      final (:values, :remove, form: _) = saveOf(const {
        'host': ' https://two.test ',
        'quality': '720',
        'hd': 'false',
        'limit': ' 7.5 ',
        'note': 'mine',
      });
      expect(values['host'], 'https://two.test');
      expect(values['quality'], '720');
      expect(values['hd'], false);
      expect(values['limit'], 7.5);
      expect(values['note'], 'mine');
      expect(remove, isEmpty);
    });

    test('writes a default that was put back as the script gave it', () {
      expect(saveOf(const {'quality': '1080'}).values['quality'], 1080);
      expect(saveOf(const {'limit': '20'}).values['limit'], 20);
    });

    test('drops a text that was emptied', () {
      final (:values, :remove, form: _) = saveOf(const {
        'host': '',
        'limit': ' ',
      });
      expect(values.containsKey('host'), isFalse);
      expect(values.containsKey('limit'), isFalse);
      expect(remove, isEmpty, reason: 'only a password has to be named');
    });

    test('names a kept password only to replace or to remove it', () {
      expect(saveOf(const {}).values.containsKey('pass'), isFalse);
      final replaced = saveOf(const {'pass': 'made-up-new-one'});
      expect(replaced.values['pass'] == 'made-up-new-one', isTrue);
      expect(replaced.remove, isEmpty);
      final removed = saveOf(const {'pass': ''});
      expect(removed.values.containsKey('pass'), isFalse);
      expect(removed.remove, {'pass'});
      final blank = saveOf(const {'pass': '  '});
      expect(blank.values.containsKey('pass'), isFalse);
      expect(blank.remove, isEmpty, reason: 'spaces are no answer');
    });

    test('writes the default of one that is saved as nothing', () {
      final (:form, values: _, :more) = nuvioFormPartOf([
        _text('note', standard: 'as it comes'),
        _text('host'),
      ], const NuvioSavedSettings(values: {'note': null, 'host': null}));
      expect(nuvioSaveOf(form, more, const SkyStreamFormEdits()).values, {
        'note': 'as it comes',
        'host': null,
      });
    });

    test('names what a secret name alone makes no password', () {
      final part = nuvioFormPartOf(
        [_text('token'), _number('pin'), _text('apiKey', label: 'Key')],
        const NuvioSavedSettings(
          values: {'token': true, 'pin': <Object?>[], 'apiKey': 'off'},
        ),
      );
      final (:form, values: _, :more) = part;
      expect(
        [for (final field in more.fields.values) field.password],
        [null, null, FormPassword.saved],
        reason: 'the last is called one by the form too, and so it is kept',
      );
      expectSettings(
        nuvioSaveOf(form, more, const SkyStreamFormEdits()).values,
        {'token': true, 'pin': <Object?>[]},
      );
    });

    test('names no password that the form has no field for', () {
      final (:values, :remove, form: _) = saveOf(const {});
      expect(values.containsKey('token'), isFalse);
      expect(remove, isEmpty);
    });

    test('of a field that is not there fails, and does not say which', () {
      expect(
        () => saveOf(const {_hidden: 'x'}),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '$error'.contains(_hidden),
            'says the name',
            isFalse,
          ),
        ),
      );
    });
  });

  test('a number is one, or nothing', () {
    expect(
      ['', ' ', '5', ' -1.5 ', '1e3'].map(isFormNumber),
      everyElement(isTrue),
    );
    expect(
      ['five', '1,5', 'NaN', 'Infinity', '5 6'].map(isFormNumber),
      everyElement(isFalse),
    );
  });
}
