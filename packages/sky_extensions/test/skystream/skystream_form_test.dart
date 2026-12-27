// What a SkyStream plugin can be set to, and what a save of it writes (plan 6D,
// Task 6D-2; 6D-R2, R3, R5 and R6): the description read from a manifest and
// from a script's answer, and the changes a person made to it. Nothing runs
// here; skystream_settings_test.dart asks real workers.
//
// Every package, address and value is made up.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/skystream/skystream_models.dart'
    show kSkyStreamMaxTitle, readSkyStreamFields;
import 'package:sky_extensions/src/skystream/skystream_secrets.dart'
    show skyStreamSecretKeysOf;

SkyStreamForm _formOf(Map<String, Object?> manifest) =>
    SkyStreamForm.ofManifest(manifest, version: 3);

SkyStreamField _field(Map<String, Object?> json) => SkyStreamField.read(json)!;

List<String> _keysOf(SkyStreamForm form) => [
  for (final field in form.fields) field.key,
];

void main() {
  group('the settings of a manifest', () {
    test('one broken entry goes, and the rest stay, in their order', () {
      final form = _formOf({
        'settings': [
          {'key': 'quality', 'type': 'select', 'options': 'no list'},
          'no object',
          {'title': 'no key'},
          {'key': ''},
          {
            'key': {'a': 1},
          },
          {'key': 'name', 'title': 7},
          {'key': 'x' * 300},
          {
            'key': 'lang',
            'type': 'list',
            'options': [
              'en',
              {'value': 2, 'label': true},
              {'label': 'no value'},
              {'value': 'v' * 5000},
              null,
            ],
          },
          {'key': 'count', 'default': 5, 'options': 'x'},
        ],
      });
      expect(_keysOf(form), ['name', 'lang', 'count']);
      expect(form.fields.first.title, '7');
      expect(
        form.fields[1].options.map((option) => (option.value, option.label)),
        [('en', 'en'), ('2', 'true')],
      );
      expect(form.fields.last.defaultValue, '5');
    });

    test(
      'a key that has another place, or is the runtime\'s, is no setting',
      () {
        final form = _formOf({
          'settings': [
            {'key': ':storage'},
            {'key': '_provider_enabled_one', 'type': 'toggle'},
            {'key': '_skystream_providers_v1'},
            {'key': 'kept'},
          ],
        });
        expect(_keysOf(form), ['kept']);
      },
    );

    test('10,000 settings and texts of 100,000 characters are cut', () {
      final long = 'a' * 100000;
      final form = _formOf({
        'settings': [
          for (var i = 0; i < 10000; i++)
            {
              'key': 'k$i',
              'title': long,
              'description': long,
              'default': long,
              'type': 'select',
              'options': [
                for (var o = 0; o < 150; o++) {'value': '$o', 'label': long},
              ],
            },
        ],
      });
      expect(form.fields, hasLength(kSkyStreamMaxSettings));
      final field = form.fields.first;
      expect(field.title.length, lessThan(1000));
      expect(field.description!.length, lessThan(2000));
      expect(field.defaultValue.length, lessThan(5000));
      expect(field.options, hasLength(100));
      expect(field.options.first.label.length, lessThan(1000));
    });

    test('settings, addresses and providers that are no lists are none', () {
      final form = _formOf(const {
        'settings': 1,
        'domains': 'x',
        'providers': 2,
      });
      expect(form.isEmpty, isTrue);
      expect(form.hasOneProvider, isTrue);
    });
  });

  test(
    "the script's setting wins by its key, in the manifest's order, and what "
    'it adds comes after',
    () {
      final form =
          _formOf({
            'settings': [
              {'key': 'a', 'title': 'A'},
              {'key': 'b', 'title': 'B'},
            ],
          }).withScript(
            readSkyStreamFields([
              {'key': 'c', 'title': 'C'},
              {'key': 'a', 'title': 'A of the script'},
              // A broken one of the script leaves the manifest's.
              {'key': 'b', 'type': 'select'},
            ]),
          );
      expect(form.fields.map((field) => field.title), [
        'A of the script',
        'B',
        'C',
      ]);
      expect(form.complete, isTrue);
    },
  );

  group("a row's details", () {
    test('give the same form as the manifest in them', () {
      final form = SkyStreamForm.ofDetails(
        jsonEncode({
          'version': 9,
          'settings': [
            {'key': 'a'},
          ],
        }),
      );
      expect(_keysOf(form), ['a']);
      expect((form.version, form.complete), (9, false));
    });

    for (final details in [null, 'no JSON', '[]', '3']) {
      test('$details: nothing to set, and nothing thrown', () {
        expect(SkyStreamForm.ofDetails(details).isEmpty, isTrue);
      });
    }
  });

  group('the providers inside a plugin (6D-R2)', () {
    test('each id once, a broken one gone, and none of the plugin\'s own '
        'namespaces', () {
      final form = _formOf({
        'providers': [
          {'id': 'a-b', 'name': 'First'},
          {'id': 3},
          {'id': 'a_b', 'name': 'Second'},
          {'id': 'a-b', 'name': 'First again'},
          {'id': 'settings'},
          'no object',
        ],
      });
      // Both have a switch, though one namespace serves only the last.
      expect(form.providers.map((provider) => provider.id), ['a-b', 'a_b']);
      expect(form.hasOneProvider, isFalse);
    });

    test('a name without end is cut, whoever gives it', () {
      final long = 'n' * (kSkyStreamMaxTitle + 1);
      final form = _formOf({
        'providers': [
          {'id': 'one', 'name': long, 'baseUrl': 'https://a.test'},
        ],
      });
      final given = form.withProviders([
        SkyStreamSubProvider(id: 'two', name: long),
      ]);
      expect(form.providers.single.baseUrl, 'https://a.test');
      for (final provider in [...form.providers, ...given.providers]) {
        expect(provider.name, hasLength(kSkyStreamMaxTitle));
      }
    });

    test('an empty list says that the script makes it', () {
      final form = _formOf(const {'providers': <Object?>[]});
      expect((form.makesProviders, form.isEmpty), (true, true));
      final made = form.withProviders(const [
        SkyStreamSubProvider(id: 'one', name: 'One'),
      ]);
      expect(made.isEmpty, isFalse);
    });
  });

  group('the website address (6D-R6)', () {
    const domains = [
      {'name': 'Main', 'url': 'https://a.test/'},
      {'url': 'https://b.test'},
      {'name': 'no address'},
    ];

    test('is offered for one provider with addresses and no setting of its '
        'own for it', () {
      expect(_formOf(const {'domains': domains}).addressApplies, isTrue);
      expect(_formOf(const {'domains': <Object?>[]}).addressApplies, isFalse);
      expect(
        _formOf(const {
          'domains': domains,
          'providers': [
            {'id': 'one'},
          ],
        }).addressApplies,
        isFalse,
      );
      for (final own in [
        {'key': 'base_url'},
        {'key': 'baseUrl', 'type': 'url'},
        {'key': 'site', 'isBaseUrl': true},
      ]) {
        expect(
          _formOf({
            'domains': domains,
            'settings': [own],
          }).addressApplies,
          isFalse,
          reason: '$own',
        );
      }
    });

    test('its choices are as listed', () {
      expect(
        _formOf(const {'domains': domains}).domains
            .map((domain) => (domain.name, domain.url)),
        [('Main', 'https://a.test/'), ('https://b.test', 'https://b.test')],
      );
    });

    test('a listed one is stored as listed, a typed one as its origin, and the '
        "extension's own as none", () {
      final form = _formOf(const {'domains': domains});
      String? stored(String? url, {String? before = 'https://old.test'}) =>
          SkyStreamFormValues(preferences: const {}, address: before)
              .changesOf(form, SkyStreamFormEdits(address: (url: url)))
              .address!
              .url;
      expect(stored('https://a.test/'), 'https://a.test/');
      expect(stored('c.test/path?x=1'), 'https://c.test');
      expect(stored(null), isNull);
      expect(stored(''), isNull);
    });

    test(
      'the one that is stored already is no change, also one no list has',
      () {
        final save =
            const SkyStreamFormValues(
              preferences: {},
              address: 'https://v2.test',
            ).changesOf(
              _formOf(const {'domains': domains}),
              const SkyStreamFormEdits(address: (url: 'https://v2.test')),
            );
        expect(save.isEmpty, isTrue);
      },
    );

    test('a setting that is the address shows it, and is stored as it, never '
        'under its own key', () {
      final form = _formOf(const {
        'baseUrl': 'https://own.test',
        'settings': [
          {'key': 'base_url'},
          {
            'key': 'site',
            'type': 'url',
            'isBaseUrl': true,
            'default': 'd.test',
          },
        ],
      });
      const none = SkyStreamFormValues(preferences: {});
      expect(none.of(form, form.fields.first), 'https://own.test');
      expect(none.of(form, form.fields.last), 'd.test');
      const set = SkyStreamFormValues(
        preferences: {},
        address: 'https://v2.test',
      );
      expect(set.of(form, form.fields.first), 'https://v2.test');
      final save = set.changesOf(
        form,
        const SkyStreamFormEdits(fields: {'base_url': ' new.test/home '}),
      );
      expect(save.values, isEmpty);
      expect(save.address, (url: 'https://new.test'));
      expect(
        set
            .changesOf(form, const SkyStreamFormEdits(fields: {'base_url': ''}))
            .address,
        (url: null),
        reason: "empty is the extension's own",
      );
    });

    for (final (typed, stored) in [
      ('site.test', 'https://site.test'),
      ('  http://site.test:8080/a/b/ ', 'http://site.test:8080'),
      ('HTTPS://Site.test', 'https://site.test'),
      ('https://name:word@site.test/x', 'https://site.test'),
      ('192.0.2.7:9000', 'https://192.0.2.7:9000'),
      ('', null),
      ('   ', null),
    ]) {
      test('typed "$typed" is kept as $stored', () {
        expect(skyStreamWebsiteOf(typed), stored);
      });
    }

    for (final typed in [
      'https://',
      'ftp://site.test',
      'javascript://x',
      'two words',
      'https://a b.test',
      ':',
    ]) {
      test('typed "$typed" is refused, without quoting it', () {
        expect(
          () => skyStreamWebsiteOf(typed),
          throwsA(
            isA<FormatException>().having(
              (error) => error.source,
              'source',
              isNull,
            ),
          ),
        );
      });
    }
  });

  group('what a save writes (6D-R3)', () {
    final form = _formOf(const {
      'settings': [
        {'key': 'name', 'default': 'none'},
        {'key': 'hd', 'type': 'toggle', 'default': true},
        {
          'key': 'quality',
          'type': 'select',
          'options': ['720p', '1080p'],
        },
        {
          'key': 'parts',
          'type': 'toggle_group',
          'options': [
            {'value': 'cast', 'default': true},
            {'value': 'score'},
          ],
        },
        {'key': 'proxy', 'type': 'url'},
      ],
      'providers': [
        {'id': 'one'},
        {'id': 'two'},
      ],
    });
    SkyStreamField field(String key) =>
        form.fields.firstWhere((field) => field.key == key);

    test('shows what is stored, a choice that is offered no more too', () {
      const none = SkyStreamFormValues(preferences: {});
      expect(form.fields.map((field) => none.of(form, field)), [
        'none',
        'true',
        '720p',
        '{"cast":true,"score":false}',
        '',
      ]);
      const stored = SkyStreamFormValues(
        preferences: {
          'name': 'me',
          'hd': 'yes',
          'quality': 'gone',
          'parts': '{"score":"on","other":true}',
          '_provider_enabled_one': 'false',
          '_provider_enabled_two': 'true',
        },
      );
      expect(form.fields.map((field) => stored.of(form, field)), [
        'me',
        'true',
        'gone',
        '{"cast":true,"score":true}',
        '',
      ]);
      expect(
        (stored.isOn('one'), stored.isOn('two'), none.isOn('one')),
        (false, true, true),
      );
    });

    test('nothing for what was touched and put back', () {
      const stored = SkyStreamFormValues(
        preferences: {'name': 'me', 'hd': '1', 'parts': '{"cast":true}'},
      );
      final save = stored.changesOf(
        form,
        const SkyStreamFormEdits(
          fields: {
            'name': 'me',
            'hd': 'true',
            'quality': '720p',
            'parts': '{"cast":true,"score":false}',
            'proxy': '',
          },
          providers: {'one': true},
        ),
      );
      expect(save.values, isEmpty);
      expect(save.isEmpty, isTrue);
    });

    test('only what changed, as v2 wrote it', () {
      final save = const SkyStreamFormValues(preferences: {'name': 'me'})
          .changesOf(
            form,
            const SkyStreamFormEdits(
              fields: {
                'name': '',
                'hd': 'false',
                'quality': '1080p',
                'parts': '{"score":true}',
                'proxy': 'proxy.test/x',
              },
              providers: {'one': false, 'two': true},
            ),
          );
      expect(save.values, {
        'name': '',
        'hd': 'false',
        'quality': '1080p',
        'parts': '{"cast":true,"score":true}',
        'proxy': 'https://proxy.test',
        '_provider_enabled_one': 'false',
      });
      expect(save.address, isNull);
    });

    test('a choice that is none any more is written when the first is picked, '
        'and left alone else', () {
      const stored = SkyStreamFormValues(preferences: {'quality': 'gone'});
      expect(
        stored
            .changesOf(form, const SkyStreamFormEdits(fields: {'name': 'x'}))
            .values,
        {'name': 'x'},
      );
      expect(
        stored
            .changesOf(
              form,
              const SkyStreamFormEdits(fields: {'quality': '720p'}),
            )
            .values,
        {'quality': '720p'},
      );
      expect(stored.of(form, field('quality')), 'gone');
      expect(
        stored
            .changesOf(
              form,
              const SkyStreamFormEdits(fields: {'quality': 'gone'}),
            )
            .isEmpty,
        isTrue,
        reason: 'put back to what it was',
      );
    });

    test('a choice nothing is stored for shows its default, or the first where '
        'the plugin offers no such one', () {
      String shown(String standard) => _formOf({
        'settings': [
          {
            'key': 'quality',
            'type': 'select',
            'options': ['720p', '1080p'],
            'default': standard,
          },
        ],
      }).fields.single.shown(null);
      expect(shown('1080p'), '1080p');
      expect(shown('4K'), '720p');
    });

    test('an address that can\'t be one saves nothing at all', () {
      expect(
        () => const SkyStreamFormValues(preferences: {}).changesOf(
          form,
          const SkyStreamFormEdits(fields: {'name': 'x', 'proxy': 'two words'}),
        ),
        throwsFormatException,
      );
    });

    test('a plugin that makes its list of providers gets a new mark at each '
        'save, and none for no change', () {
      final makes = _formOf(const {
        'providers': <Object?>[],
        'settings': [
          {'key': 'user'},
        ],
      });
      const values = SkyStreamFormValues(preferences: {});
      String mark(String user) => values
          .changesOf(makes, SkyStreamFormEdits(fields: {'user': user}))
          .values[kSkyStreamSavedKey]!;
      expect(mark('a'), isNot(mark('a')));
      expect(
        values.changesOf(makes, const SkyStreamFormEdits()).isEmpty,
        isTrue,
      );
    });
  });

  group('what looks like a password (6D-R5)', () {
    for (final (name, secret) in [
      ('apiKey', true),
      ('api_key', true),
      ('APIKey', true),
      ('apikey', true),
      ('user_password', true),
      ('userPIN', true),
      ('Password', true),
      ('Your PIN code', true),
      ('auth.token', true),
      ('session-cookies', true),
      ('token2', true),
      ('passcode', true),
      ('pwd', true),
      ('keyboard', false),
      ('monkey', false),
      ('author', false),
      ('pinned', false),
      ('tokenizer', false),
      ('username', false),
      ('', false),
    ]) {
      test('$name: $secret', () {
        expect(looksLikeSkyStreamSecret(name), secret);
      });
    }

    test('its key or its title tells, for a text alone', () {
      expect(_field({'key': 'p1', 'title': 'Password'}).secret, isTrue);
      expect(_field({'key': 'password', 'title': 'x'}).secret, isTrue);
      expect(_field({'key': 'auth', 'type': 'toggle'}).secret, isFalse);
      expect(_field({'key': 'auth', 'type': 'url'}).secret, isFalse);
      expect(
        _field({
          'key': 'token',
          'type': 'select',
          'options': ['a'],
        }).secret,
        isFalse,
      );
    });

    test('its type tells too, where the plugin says so', () {
      for (final type in ['password', 'Secret', 'pin', 'api_key']) {
        expect(
          _field({'key': 'p1', 'title': 'Login', 'type': type}).secret,
          isTrue,
          reason: type,
        );
      }
      for (final type in ['text', 'string', 'number', '']) {
        expect(
          _field({'key': 'p1', 'title': 'Login', 'type': type}).secret,
          isFalse,
          reason: type,
        );
      }
    });

    test('only a switch and a choice are known to be none: a text or an '
        'address may be one, whatever it is called', () {
      final keys = skyStreamSecretKeysOf([
        _field({'key': 'pass', 'title': 'Password'}),
        _field({'key': 'code', 'title': 'Login code'}),
        _field({'key': 'server', 'type': 'url'}),
        _field({'key': 'on', 'type': 'toggle'}),
        _field({
          'key': 'quality',
          'type': 'select',
          'options': ['a'],
        }),
        _field({
          'key': 'langs',
          'type': 'toggle_group',
          'options': ['a'],
        }),
      ]);
      expect(keys.masked, {'pass'});
      expect(keys.plain, {'on', 'quality', 'langs'});
    });
  });

  test('no toString holds a value', () {
    const secret = 'Made-Up-Pass-1';
    final form = _formOf(const {
      'settings': [
        {'key': 'password', 'default': secret},
      ],
    });
    const values = SkyStreamFormValues(
      preferences: {'password': secret},
      address: 'https://$secret.test',
    );
    const edits = SkyStreamFormEdits(
      fields: {'password': '$secret-2'},
      address: (url: 'https://$secret.test/x'),
    );
    for (final thing in <Object>[
      form,
      form.fields.single,
      values,
      edits,
      values.changesOf(form, edits),
    ]) {
      expect(
        '$thing'.contains(secret),
        isFalse,
        reason: 'in the toString of a ${thing.runtimeType}',
      );
    }
  });
}
