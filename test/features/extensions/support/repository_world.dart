// Repositories over an extension hub for the tests of a repository's page.
import 'dart:async';

import 'package:sky_extensions/sky_extensions.dart';

import '../domain/support/hub_shelf.dart';
import 'hub_fakes.dart';

/// Repositories whose extensions a test installs and removes: the fake catalog's
/// work changes the shelf as the app's does, a moment later.
final class RepositoryWorld {
  RepositoryWorld(this.lists, {Map<String, String> installed = const {}}) {
    this.installed.addAll(installed);
    installed.forEach((id, from) => _put(id, from));
    stage.catalog
      ..onInstall = (id, scope) async {
        final url = stage.catalog.installs
            .lastWhere((one) => one.plugin == id)
            .repositoryUrl;
        await holds[id.id]?.future;
        if (failing.contains(id.id)) {
          throw CatalogUnexpected(
            system: id.system,
            subject: id.id,
            cause: StateError('made up'),
          );
        }
        final from = lists.keys.firstWhere((name) => addressOf(name) == url);
        this.installed[id.id] = from;
        _put(id.id, from);
        scheduleMicrotask(tell);
      }
      ..onRemove = (url) async {
        lists = {...lists}..removeWhere((name, _) => addressOf(name) == url);
        scheduleMicrotask(tell);
      }
      ..onUninstall = (id) async {
        this.installed.remove(id.id);
        stage.plugins.rows.remove(id);
        scheduleMicrotask(tell);
      };
    tell();
  }

  final HubStage stage = HubStage();

  /// What each repository lists; null for a list that nobody has read.
  Map<String, List<String>?> lists;

  /// Those whose list is stored, and which the shelf is only reading.
  Set<String> coming = {};
  final Map<String, String> installed = {};
  Set<String> fresh = {};
  Set<String> failing = {};
  Map<String, CatalogFault> faults = {};
  Map<String, String> words = {};

  /// The kinds of titles and the languages that an extension names, by its id.
  Map<String, List<String>> types = const {};
  Map<String, List<String>> languages = const {};

  /// Why an installed one doesn't work, by its id.
  Map<String, ShelfFailure> failures = const {};
  final Map<String, Completer<void>> holds = {};

  void _put(String id, String from) =>
      stage.plugins.put(id, version: '1', from: from);

  void hold(Iterable<String> ids) {
    for (final id in ids) {
      holds[id] = Completer();
    }
  }

  void release(String id) => holds.remove(id)!.complete();

  void tell() => stage.shelve(
    shelfOf(
      installed: [
        for (final MapEntry(key: id, value: from) in installed.entries)
          ShelfInstalled(
            item: _itemOf(id),
            version: '1',
            enabled: true,
            repository: tokenOf(from),
            fromOwn: true,
            failure: failures[id],
          ),
      ],
      repositories: [
        for (final MapEntry(key: name, value: items) in lists.entries)
          repositoryOf(
            name,
            title: titleOf(name),
            description: words[name],
            fault: faults[name],
            checkedAt: items == null && !coming.contains(name)
                ? null
                : DateTime.utc(2026, 12, 23, 10),
            isComing: coming.contains(name),
            items: items == null
                ? null
                : [
                    for (final id in items)
                      _itemOf(id, isNew: fresh.contains(id)),
                  ],
          ),
      ],
    ),
  );

  ShelfItem _itemOf(String id, {bool isNew = false}) {
    final languages = this.languages[id] ?? const <String>[];
    return ShelfItem(
      id: idOf(id),
      token: extensionToken(id),
      name: id,
      version: '1',
      isNew: isNew,
      languages: languages,
      types: types[id] ?? const [],
      searchText: shelfSearchText(
        name: id,
        packageName: id,
        languages: languages,
      ),
    );
  }

  static String titleOf(String name) => switch (name) {
    'one' => 'Nimbus Official',
    'two' => 'Harbour',
    'six' => 'Zephyr',
    _ => name,
  };
}
