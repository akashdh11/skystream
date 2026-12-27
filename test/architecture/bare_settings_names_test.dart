// Which files reach the settings by a bare name, and why each may (plan 6E,
// ruling 6E-R5).
//
// The settings can hold a plain copy of a secret that the platform's secure
// store refused: a raw entry under the secret's own name (`AppSecrets`). No
// `PrefKey` has such a name, so code that goes by the keys never meets a copy.
// Code that takes any name can, and code that takes every entry does: an export
// of the settings, say, or a diagnostics file. The app has none, and a copy may
// never be in one. So that none comes unseen, [kBareNameFiles] lists the files
// that reach the settings without a key, and the test fails in both directions:
//  - a file that does and isn't listed: go by a key, or add a line that says
//    why no plain copy can leave the app through it;
//  - a listed file that no longer does, or is gone: its line goes.
//
// Two things count. One is the name of a member that takes a bare name, or of
// the plugin's that gives every entry (`getAll`), called or handed on as a
// function. The other is an import of the settings plugin, in any of its
// packages, which goes past `Preferences` altogether.
//
// Three more ways lead past the secrets' own class, and have a list each. A file
// that spells a secret's name can ask for it by that name ([kSecretNameFiles]),
// through v2's service or a key made at run time; who asks the platform's store
// without `AppSecrets` misses the plain copies, or writes under them
// ([kBareStoreFiles]); and who asks for the copies themselves gets a secret in
// the clear ([kCopiesFiles]).
//
// The scan reads the syntax tree, so a comment or a string is no finding. It
// reads every hand-written file under lib/ and under a package's lib/, v2's and
// the player's too: a copy would leave through those as well.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show SecureKeys;

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';

/// The members that reach a setting without a key.
const _members = {'peekRaw', 'containsRaw', 'setRaw', 'getAll'};

/// How the packages of the settings plugin begin.
const _plugin = 'package:shared_preferences';

/// The plugin of the platform's store.
const _storePlugin = 'package:flutter_secure_storage';

/// The class over it, and the provider of its one instance.
const _bareStoreClass = 'FlutterSecureStore';
const _bareStore = 'platformSecureStoreProvider';

/// The files that reach the settings without a key, each with why it may.
const kBareNameFiles = <String, String>{
  'packages/sky_data/lib/src/prefs/preferences.dart': 'the settings themselves',
  'packages/sky_data/lib/src/secure/secret_copies.dart':
      'the plain copies are its own, and it gives one name at a time',
  'packages/sky_data/lib/src/import/v2_importer.dart':
      "it writes v2's settings and the copies, and its reports hold counts",
  'packages/sky_data/lib/src/prefs/settings_file_store.dart':
      "it takes the plugins' place under the settings, on Windows and Linux",
  'packages/sky_data/lib/src/prefs/profile_preferences.dart':
      "it puts a profile's own names in the place of the keys' names",
  'packages/sky_data/lib/src/profiles/profile_data.dart':
      'it takes the settings of a deleted profile away, and reads none',
  'packages/sky_data/lib/src/profiles/profiles_to_erase.dart':
      "it takes its own note away, by the key's name",
  'packages/sky_data/lib/src/portable/shared_records.dart':
      'a backup and a sync carry the names that settingHomeOf gives a way '
      'out, and a secret has none there',
  'lib/app/bootstrap/bootstrap.dart':
      "three facts of the device, by their keys' names",
  'lib/common/home/home_choice.dart':
      "whether two of Home's settings are there, by their keys' names",
  'lib/common/data/legacy_prefs_source.dart':
      'the import asks for one entry of an extension at a time',
  'lib/app/storage/reset_note.dart':
      'it takes every setting away, by the names it finds, and reads none',
};

/// The files that spell the name of a secret, each with why it may.
const kSecretNameFiles = <String, String>{
  'packages/sky_data/lib/src/secure/secure_store.dart': 'the names themselves',
};

/// The files that name the platform's store itself, each with why it may.
const kBareStoreFiles = <String, String>{
  'packages/sky_data/lib/src/secure/secure_store.dart': 'the store itself',
  'lib/common/data/data_providers.dart':
      'it makes the store, and gives it to the class and to the importer',
  'lib/app/storage/factory_reset.dart':
      'it empties the store, and has to know what the store refused',
};

/// The class that has the plain copies, the provider of its one instance, and
/// the file they lie in on Android.
const _copies = {
  'SecretCopies',
  'secretCopiesProvider',
  'CopiesFile',
  'CopiesShelf',
};

/// The files that can ask for a plain copy, each with why it may.
const kCopiesFiles = <String, String>{
  'packages/sky_data/lib/src/secure/copies_file.dart':
      'the file they lie in on Android',
  'packages/sky_data/lib/src/secure/secret_copies.dart':
      'the copies themselves',
  'packages/sky_data/lib/src/secure/app_secrets.dart':
      'the class of the secrets, which the copies are for',
  'packages/sky_data/lib/src/import/v2_importer.dart':
      "it brings v2's secrets over, and its reports hold counts",
  'lib/common/data/data_providers.dart':
      'it hands them to the class and to the importer',
  'lib/app/bootstrap/bootstrap.dart': 'it makes the one instance of a launch',
  'lib/app/storage/data_fates.dart':
      'it says what a reset leaves, and holds names alone',
  'lib/app/storage/reset_note.dart':
      'it writes empty ones, for the deletions the store still owes',
};

/// A way past the secrets' own class: the files that may go it, the list that
/// has them, and what is wrong with it anywhere else.
enum _Way {
  bareName(
    kBareNameFiles,
    'kBareNameFiles',
    'reaches the settings without a key, where a plain copy of a secret can '
        'lie: go by a PrefKey',
  ),
  secretName(
    kSecretNameFiles,
    'kSecretNameFiles',
    "is a secret's name, which SecureKeys has: go by that, and by AppSecrets",
  ),
  bareStore(
    kBareStoreFiles,
    'kBareStoreFiles',
    "is the platform's own store, which knows no plain copy: ask "
        'secureStoreProvider',
  ),
  copies(
    kCopiesFiles,
    'kCopiesFiles',
    'has the plain copies of the secrets, which nobody may show or send: ask '
        'secureStoreProvider',
  );

  const _Way(this.files, this.list, this.wrong);

  final Map<String, String> files;
  final String list;
  final String wrong;
}

/// A place that goes one of the ways: its line, and what it names.
typedef _Finding = ({int line, _Way way, String what});

/// Every such place in [file].
List<_Finding> _findingsIn(SourceFile file) {
  final names = _Names(file);
  file.unit.accept(names);
  return [
    for (final directive in directivesOf(file))
      if (directive.target case final target? when target.startsWith(_plugin))
        (line: directive.line, way: _Way.bareName, what: target)
      else if (directive.target case final target?
          when target.startsWith(_storePlugin))
        (line: directive.line, way: _Way.bareStore, what: target),
    ...names.found,
  ];
}

class _Names extends RecursiveAstVisitor<void> {
  _Names(this.file);

  final SourceFile file;
  final List<_Finding> found = [];

  void _add(AstNode node, _Way way, String what) =>
      found.add((line: file.lineOf(node.offset), way: way, what: what));

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (_members.contains(node.name)) _add(node, _Way.bareName, node.name);
    if (node.name == _bareStore || node.name == _bareStoreClass) {
      _add(node, _Way.bareStore, node.name);
    }
    if (_copies.contains(node.name)) _add(node, _Way.copies, node.name);
  }

  /// A type is no identifier in the tree.
  @override
  void visitNamedType(NamedType node) {
    if (node.name.lexeme case final name when _copies.contains(name)) {
      _add(node, _Way.copies, name);
    }
    super.visitNamedType(node);
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (SecureKeys.all.contains(node.value)) {
      _add(node, _Way.secretName, node.value);
    }
  }

  /// A doc comment's `[Preferences.setRaw]` is in the tree, and is no use.
  @override
  void visitComment(Comment node) {}
}

/// What is wrong with [way] between [found], the places of each file, and
/// [listed], the files that may go it: a line for each.
List<String> _problems(
  _Way way,
  Map<String, List<_Finding>> found,
  Iterable<String> listed,
) => [
  for (final MapEntry(key: path, value: places) in found.entries)
    if (!listed.contains(path))
      for (final place in places)
        if (place.way == way)
          '$path:${place.line}: ${place.what} ${way.wrong}, or say in '
              '${way.list} why no copy can leave the app here',
  for (final path in listed)
    if (!(found[path] ?? const []).any((place) => place.way == way))
      '$path does nothing any more that ${way.list} is for: take it out there',
];

/// The hand-written code of the app and of its packages.
final _shipping = RegExp('^(packages/[^/]+/)?lib/');

/// A case to a line: the source, and what the scan finds in it, or null.
// dart format off
const _cases = <(String source, String? what)>[
  ("import 'package:shared_preferences/shared_preferences.dart';", 'package:shared_preferences'),
  ("import 'package:shared_preferences_android/a.dart' show A;", 'package:shared_preferences_android'),
  ("export 'a.dart' if (dart.library.io) 'package:shared_preferences/a.dart';", 'package:shared_preferences'),
  ("import 'package:sky_data/sky_data.dart' show Preferences;", null),
  ("// import 'package:shared_preferences/shared_preferences.dart';", null),
  ("final a = prefs.peekRaw('a');", 'peekRaw'),
  ("final b = ref.read(preferencesProvider).containsRaw('a');", 'containsRaw'),
  ("final c = prefs?.setRaw('a', null);", 'setRaw'),
  ("final d = prefs..setRaw('a', null);", 'setRaw'),
  ('final e = names.where(prefs.containsRaw);', 'containsRaw'),
  ('final f = ref.read(preferencesProvider).peekRaw;', 'peekRaw'),
  ('final g = SharedPreferencesAsync().getAll();', 'getAll'),
  ('final h = prefs.peek(PrefKeys.a);', null),
  ("const i = 'prefs.peekRaw';", null),
  ('/// Reads through [Preferences.peekRaw].\nfinal j = 0;', null),
  ("final k = storage.getString('trakt_access_token');", 'trakt_access_token'),
  ("const l = PrefKey<String>('trakt_access_token');", 'trakt_access_token'),
  ("final m = storage.getString('trakt_access_tokens');", null),
  ('final n = secrets.read(SecureKeys.traktAccessToken);', null),
  ('final o = ref.read(platformSecureStoreProvider);', 'platformSecureStoreProvider'),
  ('final p = ref.read(secureStoreProvider);', null),
  ("import 'package:flutter_secure_storage/flutter_secure_storage.dart';", 'package:flutter_secure_storage'),
  ('final q = FlutterSecureStore();', 'FlutterSecureStore'),
  ('Future<void> r(SecureStore store) async {}', null),
  ('class A { final SecretCopies copies; }', 'SecretCopies'),
  ('final copies = SecretCopies.among(prefs);', 'SecretCopies'),
  ('final text = ref.watch(secretCopiesProvider)[name];', 'secretCopiesProvider'),
  ('/// The [SecretCopies].\nclass A {}', null),
];
// dart format on

void main() {
  test(
    "the scan finds each way past the secrets' own class, and nothing else",
    () {
      for (final (source, what) in _cases) {
        expect(
          [
            for (final finding in _findingsIn(
              parseSource('lib/a.dart', source),
            ))
              finding.what,
          ],
          [?what],
          reason: source,
        );
      }
    },
  );

  test('a file that is not listed is a problem, and so is a line without its '
      'file', () {
    final problems = _problems(
      _Way.bareName,
      {
        'lib/export.dart': [(line: 7, way: _Way.bareName, what: 'getAll')],
        'lib/listed.dart': [(line: 1, way: _Way.bareName, what: 'peekRaw')],
        'lib/moved.dart': [(line: 1, way: _Way.bareStore, what: _bareStore)],
      },
      ['lib/listed.dart', 'lib/moved.dart', 'lib/gone.dart'],
    );
    expect(problems, [
      startsWith('lib/export.dart:7: getAll '),
      startsWith('lib/moved.dart '),
      startsWith('lib/gone.dart '),
    ]);
  });

  group('only the listed files', () {
    late final found = {
      for (final file in loadSources(
        CodeScope(Directory.current)
            .dartFiles()
            .where(_shipping.hasMatch)
            .toList(),
      ))
        if (_findingsIn(file) case final places when places.isNotEmpty)
          file.path: places,
    };
    for (final (way, what) in [
      (_Way.bareName, 'reach the settings without a key'),
      (_Way.secretName, "spell a secret's name"),
      (_Way.bareStore, "ask the platform's store itself"),
      (_Way.copies, 'ask for a plain copy'),
    ]) {
      test(what, () => expect(_problems(way, found, way.files.keys), isEmpty));
    }
  });
}
