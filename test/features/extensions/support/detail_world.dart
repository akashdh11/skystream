// An extension a test installs, swaps and removes through the hub's page (plan
// 6C-7): the fake catalog's work changes the shelf as the app's does, a moment
// later, so that the page and the detail go through every state by themselves.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart' show WidgetTester;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart';

import '../domain/support/hub_shelf.dart';
import 'hub_fakes.dart';

/// `x`, listed by [lists], beside `z`, which is installed and stays.
final class DetailWorld {
  DetailWorld({
    this.lists = const {'a': '1'},
    this.from,
    this.isOwn = true,
    this.version = '1',
    this.enabled = true,
    this.isNew = true,
    this.failure,
    this.listedNowhere = false,
  }) {
    // What is offered says nothing of Settings, but where a test wants them.
    stage.settings.know(none: {'x', 'z'});
    stage.plugins.put('z', version: '1', from: lists.keys.firstOrNull);
    if (from case final from?) {
      stage.plugins.put('x', version: version, from: from);
    }
    stage.catalog
      ..onInstall = (id, scope) async {
        final url = stage.catalog.installs.last.repositoryUrl;
        await _worked();
        if (scope.isCancelled) throw ExtensionCancelled(id);
        from = lists.keys.firstWhere((name) => addressOf(name) == url);
        isOwn = true;
        version = lists[from]!;
        failure = null;
        stage.plugins.put(id.id, version: version, from: from);
        _tellLater();
      }
      ..onUninstall = (id) async {
        await _worked();
        from = null;
        listedNowhere = false;
        enabled = true;
        stage.plugins.rows.remove(id);
        _tellLater();
      }
      ..onSetEnabled = (id, on) async {
        enabled = on;
        _tellLater();
      };
    tell();
  }

  final HubStage stage = HubStage();

  /// The version of `x` that each repository lists.
  Map<String, String> lists;

  /// The repository it is installed from; null while it isn't.
  String? from;

  /// Whether it is known to be from there: else that one only lists it.
  bool isOwn;
  String version;
  bool enabled;
  bool isNew;
  ShelfFailure? failure;
  bool listedNowhere;

  /// Holds each work until the test lets it go; [error] ends it in that.
  Completer<void>? hold;
  CatalogError? error;

  static ExtensionId get x => idOf('x');

  Future<void> _worked() async {
    await hold?.future;
    if (error case final error?) throw error;
  }

  void _tellLater() => scheduleMicrotask(tell);

  /// Puts what there is on the shelf.
  void tell() {
    if (from case final from?) stage.catalog.codes[x] = addressOf(from);
    _shelve();
  }

  void _shelve() => stage.shelve(
    shelfOf(
      installed: [
        if (from != null || listedNowhere)
          installedOf(
            'x',
            name: 'Nimbus Movies',
            from: from,
            own: isOwn,
            version: version,
            enabled: enabled,
            listedNowhere: listedNowhere,
            offered: switch (lists[from]) {
              final listed? when listed != version => listed,
              _ => null,
            },
            failure: failure,
            authors: const ['Mira'],
          ),
        installedOf('z', name: 'Zebra', from: lists.keys.firstOrNull),
      ],
      repositories: [
        for (final MapEntry(key: name, value: version) in lists.entries)
          repositoryOf(
            name,
            title: titleOf(name),
            checkedAt: DateTime.utc(2026, 12, 23, 10),
            items: [
              itemOf(
                'x',
                name: 'Nimbus Movies',
                version: version,
                isNew: isNew && from == null,
                authors: const ['Mira'],
                languages: const ['en', 'hi'],
                description: 'Films and series in English, with subtitles.',
              ),
              if (name == lists.keys.first) itemOf('z', name: 'Zebra'),
            ],
          ),
      ],
    ),
  );

  /// What the repository [name] is called.
  static String titleOf(String name) => switch (name) {
    'a' => 'Community Picks',
    'b' => 'Nimbus Official',
    _ => name,
  };
}

/// Frames for what was asked to be done and seen. Not `pumpAndSettle`: a spinner
/// never settles.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
