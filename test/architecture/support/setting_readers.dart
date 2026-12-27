/// Which files read a setting that the sync carries, and how each goes on with it
/// when another device, or a restored backup, changes it while the app is open.
///
/// A row of Settings and whatever goes through `PrefValue`, `MappedPref` or
/// `storedPrefProvider` follows by itself and stands in neither list.
library;

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:sky_data/sky_data.dart'
    show PrefKey, SettingTravel, settingHomes;

import 'dart_sources.dart';

/// The files that keep what such a setting says, and follow it.
/// `test/app/settings/travelling_settings_test.dart` opens each of them, changes
/// every setting that it reads and asks whether it says the new value.
const kSettingHolders = {
  'lib/app/bootstrap/default_home_from_prefs.dart',
  'lib/common/home/home_choice.dart',
  'lib/common/l10n/app_locale.dart',
  'lib/common/metadata/explore_feed.dart',
  'lib/features/settings/presentation/player_settings_provider.dart',
};

/// The other files that read one, each with why it has the new value all the same.
const kSettingReaders = <String, String>{
  'lib/app/bootstrap/app_startup.dart':
      'it warms the first page of a start, once',
  'lib/app/bootstrap/bootstrap.dart':
      'it reads the texts of the first language, and AppLocale follows',
  'lib/app/extensions/stremio_join.dart':
      'it follows Preferences.watch (stremio_join_test.dart)',
  'lib/app/storage/data_fates.dart': 'it names them, and reads none',
  'lib/common/data/known_channels.dart': 'it asks at each write',
  'lib/common/downloads/stream_choice.dart': 'it asks at each choice',
  'lib/common/extensions/catalog_providers.dart': 'they ask at each call',
  'lib/common/extensions/cloudstream_providers.dart':
      'it follows Preferences.watch (cloudstream_providers_test.dart)',
  'lib/common/extensions/extension_switches.dart':
      'it names them for others, who follow',
  'lib/common/extensions/listed_titles.dart': 'it asks at each write',
  'lib/common/extensions/nuvio_providers.dart':
      'it follows Preferences.watch (nuvio_providers_test.dart)',
  'lib/common/extensions/searchable_providers.dart':
      'it follows Preferences.watch (searchable_providers_test.dart)',
  'lib/common/extensions/title_service.dart': 'it asks at each call',
  'lib/common/for_you/for_you.dart': 'it asks at each reckoning',
  'lib/common/home/continue_watching.dart':
      'it follows Preferences.watch (continue_watching_test.dart)',
  'lib/common/home/home_feed.dart':
      'it hears of the name that it shows (home_feed_test.dart)',
  'lib/common/metadata/explore_search_grid_source.dart':
      'it asks at each search',
  'lib/features/library/presentation/history_provider.dart':
      'it asks at each write',
  'lib/features/player/application/player_session.dart':
      'it asks at each use, and the page tells it of a change',
  'lib/features/player/data/registry/extension_manager.dart':
      'it asks at each call',
  'lib/features/player/domain/skip_segments.dart': 'it asks for each video',
};

/// What follows a setting by itself.
const _follow = {'PrefValue', 'MappedPref', 'storedPrefProvider'};

/// What only writes one.
const _write = {'set', '_write'};

/// The names of the settings that the sync carries, as `PrefKeys` has them.
final Set<String> _travelling = {
  for (final MapEntry(:key, :value) in settingHomes.entries)
    if (value.travel == SettingTravel.everywhere) nameInPrefKeys(key),
};

/// The settings that travel, that [file] reads and doesn't follow by itself: the
/// names that `PrefKeys` has for them, with their lines.
Map<String, int> settingsReadIn(SourceFile file) {
  final keys = _Keys(file);
  file.unit.accept(keys);
  return keys.found;
}

class _Keys extends RecursiveAstVisitor<void> {
  _Keys(this.file);

  final SourceFile file;
  final Map<String, int> found = {};

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.prefix.name != 'PrefKeys') return;
    if (!_travelling.contains(node.identifier.name)) return;
    if (node.parent case PropertyAccess(:final propertyName)
        when propertyName.name == 'defaultValue') {
      return;
    }
    final user = switch (node.parent) {
      ArgumentList(:final parent) => switch (parent) {
        MethodInvocation(:final methodName) => methodName.name,
        InstanceCreationExpression(:final constructorName) =>
          constructorName.type.name.lexeme,
        _ => null,
      },
      _ => null,
    };
    if (_follow.contains(user) || _write.contains(user)) return;
    found.putIfAbsent(node.identifier.name, () => file.lineOf(node.offset));
  }

  @override
  void visitComment(Comment node) {}
}

/// The name that `PrefKeys` has for [key].
String nameInPrefKeys(PrefKey<Object?> key) =>
    _names[key.name] ??
    (throw StateError('${key.name} has no name in PrefKeys'));

final Map<String, String> _names = {
  for (final match
      in RegExp(
        r"static const PrefKey<[^=]+> (\w+) = PrefKey(?:<[^(]+>)?\(\s*'([^']+)'",
      ).allMatches(
        File('packages/sky_data/lib/src/prefs/pref_keys.dart')
            .readAsStringSync(),
      ))
    match.group(2)!: match.group(1)!,
};
