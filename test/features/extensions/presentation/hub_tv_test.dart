// An extension hub under a TV's remote (plans 6C-11 and 6D-7): the key table over
// SkyStream's and CloudStream's, where the focus is while something works, goes,
// comes or is switched off, and the way back to a row.
import 'dart:async' show Completer, scheduleMicrotask, unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, MultimediaItem, PlayerLaunch, SettingsPage;
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFaultCode, CatalogRepositoryView, CatalogSystemOff, ShelfView;
import 'package:sky_test/sky_test.dart' show press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show hubControllerProvider;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/extension_detail.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart'
    show HubListPage;

import '../../../support/app_golden.dart';
import '../domain/support/hub_shelf.dart';
import '../support/cloudstream_hub.dart';
import '../support/detail_world.dart';
import '../support/hub_fakes.dart';
import '../support/hub_keys.dart';
import '../support/hub_pump.dart'
    show hubGroup, hubStop, installedGroup, installedRow, rowStop, rowSays;
import '../support/hub_remote.dart';

const String _section = 'settings-list.skystream';
const String _search = '$hubGroup.search';
const String _check = '$hubGroup.check';
const String _add = '$hubGroup.add';

/// The stop of an extension on the page of all that is installed.
String _stop(String extension) =>
    rowStop(extensionToken(extension), group: installedGroup);

/// Those of what a search on the hub found: an installed one, and one that "one"
/// lists.
String _found(String extension) => rowStop(extensionToken(extension));
String _listed(String extension) => rowStop(listedKey('one', extension));

String _repository(String name) => rowStop(tokenOf(name));

final DateTime _today = DateTime.now().subtract(const Duration(hours: 2));

/// Alpha has a newer version, Charlie has settings, and all three are from "one",
/// which lists seven new ones. Of the other repositories three in a row can't be
/// reached, and a collection ends the list, but for a hub that has none.
ShelfView _shelf({bool isRead = true, bool hasCollection = true}) => shelfOf(
  installed: [
    installedOf('alpha', from: 'one', offered: '2'),
    installedOf('bravo', from: 'one'),
    installedOf('charlie', from: 'one'),
  ],
  repositories: isRead
      ? [
          for (final name in ['two', 'three', 'ten'])
            repositoryOf(
              name,
              items: null,
              fault: faultOf(CatalogFaultCode.timeout, host: '$name.test'),
            ),
          repositoryOf('six', checkedAt: _today, items: [itemOf('else')]),
          repositoryOf(
            'one',
            checkedAt: _today,
            items: [
              for (final id in ['alpha', 'bravo', 'charlie']) itemOf(id),
              for (var i = 0; i < 7; i++) itemOf('fresh$i', isNew: true),
            ],
          ),
          if (hasCollection) collectionOf('many', checkedAt: _today),
        ]
      : null,
);

/// The hub of [hub]'s system over that shelf. What differs between two is said by
/// [hub] and by [HubOnTv.switchRow], and here by the ids of their extensions, by
/// who says that one has settings, and by the collections.
HubOnTv _onTv(HubSystem hub) {
  final isCloudStream = hub == HubSystem.cloudstream;
  final hasCollection = !isCloudStream;
  ShelfView shelved(ShelfView view) =>
      isCloudStream ? cloudStreamed(view) : view;
  const installed = [(key: 'installed', control: false)];
  return HubOnTv(
    hub: hub,
    installed: installed,
    rows: [
      ...installed,
      (key: tokenOf('one'), control: false),
      (key: tokenOf('six'), control: false),
      for (final name in ['ten', 'three', 'two'])
        (key: tokenOf(name), control: true),
      if (hasCollection) (key: tokenOf('many'), control: false),
    ],
    stage: (scene) {
      final stage = HubStage(
        system: hub.system,
        shelf: switch (scene) {
          HubScene.failed => null,
          HubScene.firstRun || HubScene.firstRunSafe => shelfOf(),
          HubScene.reading => shelved(_shelf(isRead: false)),
          _ => shelved(_shelf(hasCollection: hasCollection)),
        },
      );
      stage.settings.know(has: {'charlie'}, none: {'alpha', 'bravo'});
      stage.cloudStream.hasWindow.value = {
        for (final name in ['alpha', 'bravo', 'charlie'])
          cloudIdOf(name): name == 'charlie',
      };
      if (scene == HubScene.failed) stage.breakShelf(StateError('made up'));
      return stage;
    },
    act: (remote, stage, scene) async {
      final group = 'settings-${hub.system.name}';
      switch (scene) {
        case HubScene.checking:
          await remote.place('$group.check');
          await remote.press('O');
          stage.pass.checked(1, 5);
          await remote.settle();
        case HubScene.offline:
          await remote.place('$group.check');
          await remote.press('O');
          stage.pass.end(checked: 0, unreached: 5);
          await remote.settle();
        case HubScene.nothingFound:
          await remote.press('R');
          await remote.type('$group.search', 'zeta');
        case HubScene.rows ||
            HubScene.reading ||
            HubScene.safeStart ||
            HubScene.firstRun ||
            HubScene.firstRunSafe ||
            HubScene.failed:
          break;
      }
    },
  );
}

/// The app over [stage] with the page of all that is installed, and the focus on
/// its first row.
Future<HubRemote> _openInstalled(WidgetTester tester, HubStage stage) async {
  final remote = await HubRemote.open(
    tester,
    stage,
    location: '/settings/${stage.catalog.system.name}/installed',
  );
  expect(find.byType(RepositoryPage), findsOneWidget);
  await remote.press('R');
  return remote;
}

void main() {
  // The band's buttons stand beside the search where their words leave room.
  setUpAll(loadAppTestFonts);

  for (final hub in const [HubSystem.skystream, HubSystem.cloudstream]) {
    testHubKeys(_onTv(hub));
  }

  group("the hub's rows", () {
    final rows = [
      installedRow,
      for (final name in ['one', 'six', 'ten', 'three', 'two', 'many'])
        _repository(name),
    ];

    testWidgets('↓ goes from the band to "All installed" and through the '
        'repositories as they stand, and ↑ the same way back', (tester) async {
      final remote = await HubRemote.open(tester, HubStage(shelf: _shelf()));
      expect(await remote.to('R'), installedRow);
      expect(await remote.to('U'), _search);
      for (final row in rows) {
        expect(await remote.to('D'), row);
      }
      expect(await remote.to('D'), rows.last);
      for (final row in rows.reversed.skip(1)) {
        expect(await remote.to('U'), row);
      }
      expect(await remote.to('U'), _search);
    });

    for (final isKey in [true, false]) {
      testWidgets(
        'each has the focus again after ${isKey ? 'Back' : "Android's "
                  'own Back'} from the page it opened',
        (tester) async {
          final remote = await HubRemote.open(
            tester,
            HubStage(shelf: _shelf()),
          );
          await remote.press('R');
          for (final row in [
            installedRow,
            _repository('one'),
            _repository('six'),
            _repository('two'),
            installedRow,
          ]) {
            await remote.place(row);
            final place = remote.seen;
            await remote.press('O');
            expect(find.byType(RepositoryPage), findsOneWidget);
            expect(remote.at, startsWith('$hubGroup-'));
            await remote.press('DD');
            await (isKey ? remote.press('B') : remote.systemBack());
            expect(find.byType(RepositoryPage), findsNothing);
            expect(remote.at, row);
            expect(remote.seen, place);
          }
        },
      );
    }

    testWidgets(
      'and on the page of all that is installed the arrows go through '
      'the extensions, their gears and their switches',
      (tester) async {
        final stage = HubStage(shelf: _shelf());
        stage.settings.know(has: {'bravo', 'charlie'}, none: {'alpha'});
        final remote = await _openInstalled(tester, stage);
        final [alpha, bravo, charlie] = [
          for (final id in ['alpha', 'bravo', 'charlie']) _stop(id),
        ];
        // Each stop, and where ↑, ↓, ← and → lead from it.
        for (final (stop, up, down, back, on) in [
          (alpha, alpha, bravo, _section, '$alpha.control'),
          (
            '$alpha.control',
            '$alpha.control',
            '$bravo.control',
            alpha,
            '$alpha.toggle',
          ),
          (
            '$alpha.toggle',
            '$alpha.toggle',
            '$bravo.toggle',
            '$alpha.control',
            '$alpha.toggle',
          ),
          (bravo, alpha, charlie, _section, '$bravo.control'),
          (
            '$bravo.control',
            '$alpha.control',
            '$charlie.control',
            bravo,
            '$bravo.toggle',
          ),
          (
            '$bravo.toggle',
            '$alpha.toggle',
            '$charlie.toggle',
            '$bravo.control',
            '$bravo.toggle',
          ),
          (charlie, bravo, charlie, _section, '$charlie.control'),
          (
            '$charlie.control',
            '$bravo.control',
            '$charlie.control',
            charlie,
            '$charlie.toggle',
          ),
          (
            '$charlie.toggle',
            '$bravo.toggle',
            '$charlie.toggle',
            '$charlie.control',
            '$charlie.toggle',
          ),
        ]) {
          for (final (key, to) in [
            ('U', up),
            ('D', down),
            ('L', back),
            ('R', on),
          ]) {
            await remote.place(stop);
            expect(await remote.to(key), to, reason: '$key from $stop');
          }
        }
      },
    );
  });

  group('opened from another tab before its rows were read', () {
    Future<(HubRemote, HubStage)> open(WidgetTester tester) async {
      final stage = HubStage();
      final remote = await HubRemote.open(tester, stage, location: '/explore');
      remote.app.container
          .read(appNavigatorProvider)
          .openSettings(SettingsPage.skystream);
      await remote.settle();
      expect(remote.at, _search);
      return (remote, stage);
    }

    testWidgets('it hands the focus on to the first row', (tester) async {
      final (remote, stage) = await open(tester);
      stage.shelve(_shelf());
      await remote.settle();
      expect(remote.at, installedRow);
    });

    for (final (hub, page) in const [
      (HubSystem.skystream, SettingsPage.skystream),
      (HubSystem.cloudstream, SettingsPage.cloudstream),
      (HubSystem.nuvio, SettingsPage.nuvio),
    ]) {
      testWidgets('a ${hub.system.name} hub waits for them on its search, '
          "never on the system's switch, and then stands on the first row", (
        tester,
      ) async {
        final stage = HubStage(system: hub.system);
        final remote = await HubRemote.open(
          tester,
          stage,
          location: '/explore',
        );
        remote.app.container.read(appNavigatorProvider).openSettings(page);
        final group = 'settings-${hub.system.name}';
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(remote.at, isNot('$group.switch'));
        }
        await remote.settle();
        expect(remote.at, '$group.search');
        stage.shelve(shelfOf(repositories: [repositoryOf('one', items: [])]));
        await remote.settle();
        expect(remote.at, '$group.${tokenOf('one')}.open');
      });
    }

    testWidgets('it leaves the focus where a key has taken it', (tester) async {
      final (remote, stage) = await open(tester);
      final went = await remote.to('R');
      expect(went, isNot(_search));
      stage.shelve(_shelf());
      await remote.settle();
      expect(remote.at, went);
    });
  });

  group('work keeps the focus:', () {
    testWidgets('an install turns its button into a spinner that has it, and '
        'then it is on the row', (tester) async {
      final stage = HubStage(shelf: _shelf());
      final work = Completer<void>();
      stage.catalog.onInstall = (id, _) async {
        await work.future;
        stage.plugins.put(id.id, version: '1', from: 'one');
      };
      final remote = await HubRemote.open(tester, stage);
      await remote.press('R');
      await remote.type(_search, 'fresh');
      await remote.place('${_listed('fresh1')}.control');
      expect(await remote.to('O'), '${_listed('fresh1')}.control');
      // OK on it does nothing, the arrows go on, and its row is its row.
      expect(await remote.to('O'), '${_listed('fresh1')}.control');
      expect(stage.catalog.installs, hasLength(1));
      expect(await remote.to('U'), '${_listed('fresh0')}.control');
      expect(await remote.to('D'), '${_listed('fresh1')}.control');
      expect(await remote.to('L'), _listed('fresh1'));
      expect(await remote.to('R'), '${_listed('fresh1')}.control');
      work.complete();
      await remote.settle();
      expect(remote.at, _listed('fresh1'));
      expect(
        rowSays(tester, listedKey('one', 'fresh1')),
        contains('Installed'),
      );
    });

    testWidgets(
      'a repository that is read while the person is in the list of '
      'the sections: its "Try again" has gone, and they come back to its row',
      (tester) async {
        final stage = HubStage(shelf: _shelf());
        final remote = await HubRemote.open(tester, stage);
        await remote.press('R');
        final passes = stage.passes.length;
        await remote.place('${_repository('three')}.control');
        expect(await remote.to('O'), '${_repository('three')}.control');
        expect(stage.passes, hasLength(passes + 1));
        expect(await remote.to('B'), _section);
        stage.shelve(
          shelfOf(
            installed: _shelf().installed,
            repositories: [
              for (final one in _shelf().repositories!)
                one.name == 'three'
                    ? repositoryOf(
                        'three',
                        checkedAt: _today,
                        items: [itemOf('late')],
                      )
                    : one,
            ],
          ),
        );
        stage.pass.end();
        await remote.settle();
        expect(remote.at, _section);
        expect(await remote.to('R'), _repository('three'));
        expect(await remote.to('R'), _repository('three'));
      },
    );

    testWidgets('a check keeps it on its button, which takes no second press; '
        'its end and what it brings move nothing', (tester) async {
      final stage = HubStage(shelf: _shelf());
      final remote = await HubRemote.open(tester, stage);
      await remote.press('R');
      await remote.place(_check);
      final passes = stage.passes.length;
      expect(await remote.to('O'), _check);
      expect(await remote.to('O'), _check);
      expect(stage.passes, hasLength(passes + 1));
      stage
        ..pass.checked(1, 2)
        ..shelve(
          shelfOf(
            installed: _shelf().installed,
            repositories: [
              repositoryOf(
                'new',
                checkedAt: _today,
                items: [for (var i = 0; i < 9; i++) itemOf('x$i', isNew: true)],
              ),
              ..._shelf().repositories!,
            ],
          ),
        );
      await remote.settle();
      expect(remote.at, _check);
      stage.pass.end(fresh: 9);
      await remote.settle();
      expect(remote.at, _check);
    });

    for (final onPage in [false, true]) {
      testWidgets('lists that are read while the person is on '
          '${onPage ? 'an extension' : '"All installed"'} leave it there', (
        tester,
      ) async {
        final stage = HubStage(shelf: _shelf(isRead: false));
        final remote = onPage
            ? await _openInstalled(tester, stage)
            : await HubRemote.open(tester, stage);
        await remote.press(onPage ? 'DD' : 'R');
        final row = onPage ? _stop('charlie') : installedRow;
        expect(remote.at, row);
        final place = remote.seen;
        stage.shelve(_shelf());
        await remote.settle();
        expect(remote.at, row);
        expect(remote.seen, place);
      });
    }

    testWidgets('a repository that goes hands it to the next one, and the last '
        'one to the one before', (tester) async {
      final stage = HubStage(shelf: _shelf());
      final remote = await HubRemote.open(tester, stage);
      await remote.press('R');
      await remote.place(_repository('two'));
      Future<void> without(Set<String> gone) async {
        final all = _shelf();
        stage.shelve(
          shelfOf(
            installed: all.installed,
            repositories: [
              for (final one in all.repositories!)
                if (!gone.contains(one.name)) one,
            ],
          ),
        );
        await remote.settle();
        hubOf(tester).endVisit();
        await remote.settle();
      }

      await without({'two'});
      expect(remote.at, _repository('many'));
      await without({'two', 'many'});
      expect(remote.at, _repository('three'));
    });

    testWidgets('a dot on the section and a note on a row move nothing', (
      tester,
    ) async {
      final stage = HubStage(shelf: _shelf());
      final remote = await HubRemote.open(tester, stage);
      expect(remote.at, _section);
      stage.shelve(
        shelfOf(
          installed: [
            installedOf(
              'alpha',
              from: 'one',
              failure: failureOf(
                'load',
                CatalogFaultCode.loadFailed,
                attempts: 3,
              ),
            ),
            ..._shelf().installed.skip(1),
          ],
          repositories: _shelf().repositories,
        ),
      );
      await remote.settle();
      expect(remote.at, _section);
    });
  });

  testWidgets('a hub with a switch that is on, opened before its rows are '
      'read, starts on the search and not on the switch', (tester) async {
    final hub = _onTv(HubSystem.cloudstream);
    final remote = await HubRemote.open(
      tester,
      HubStage(system: hub.hub.system),
      location: hub.location,
    );
    expect(await remote.to('R'), hub.search);
    expect(await remote.to('U'), hub.switchRow);
    expect(await remote.to('D'), hub.search);
  });

  for (final (name, end, stop) in [
    (
      'there is nothing on it',
      (HubStage stage) => stage.shelve(shelfOf()),
      'add',
    ),
    (
      "it can't be read",
      (HubStage stage) => stage.breakShelf(StateError('made up')),
      'retry',
    ),
  ]) {
    testWidgets(
      'one entered before it was read, and $name: the focus goes from '
      'the search to what stands there, and not to the switch',
      (tester) async {
        final hub = _onTv(HubSystem.cloudstream);
        final stage = HubStage(system: hub.hub.system);
        final remote = await HubRemote.open(
          tester,
          stage,
          location: hub.location,
        );
        expect(await remote.to('R'), hub.search);
        end(stage);
        await remote.settle();
        expect(remote.at, '${hub.group}.$stop');
        expect(await remote.to('U'), hub.switchRow);
      },
    );

    testWidgets('one left for the list of the sections as the answer comes, '
        'before a frame has drawn it, and $name: the focus stays on the '
        'list', (tester) async {
      final hub = _onTv(HubSystem.cloudstream);
      final stage = HubStage(system: hub.hub.system);
      final remote = await HubRemote.open(
        tester,
        stage,
        location: hub.location,
      );
      expect(await remote.to('R'), hub.search);
      end(stage);
      await tester.idle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await remote.settle();
      expect(remote.at, hub.section);
      expect(await remote.to('R'), '${hub.group}.$stop');
    });
  }

  // The buttons go under the search where their words are too long to stand
  // beside it.
  group(
    "each stop of CloudStream's band is reached, and whole in sight, in",
    () {
      final hub = _onTv(HubSystem.cloudstream);
      for (final MapEntry(key: language, value: add) in const {
        'en': 'Add repository',
        'hi': 'रिपॉजिटरी जोड़ें',
        'kn': 'ರೆಪೊಸಿಟರಿ ಸೇರಿಸಿ',
      }.entries) {
        for (final isOn in [true, false]) {
          testWidgets('$language, switched ${isOn ? 'on' : 'off'}', (
            tester,
          ) async {
            final remote = await HubRemote.open(
              tester,
              hub.stage(HubScene.rows),
              location: hub.location,
              locale: ValueNotifier(Locale(language)),
              prefs: {if (!isOn) PrefKeys.cloudStreamEnabled.name: false},
            );
            expect(find.text(add), findsWidgets);
            await remote.press('R');
            final band = {hub.search, if (isOn) hub.check, hub.add};
            final met = <String>{}, from = [hub.switchRow!];
            while (from.isNotEmpty) {
              final stop = from.removeLast();
              for (final arrow in ['D', 'R', 'L', 'U']) {
                await remote.place(stop);
                final to = await remote.to(arrow);
                if (band.contains(to) && met.add(to)) from.add(to);
              }
            }
            expect(met, band);
            await remote.place(hub.add);
            expect(await remote.to('D'), hub.rowOf(hub.rows.first));
          });
        }
      }
    },
  );

  // It is thrown elsewhere than on the row, by an import say, or while a press
  // still waits for its end.
  group('what the switch dims is no stop, and hands the focus on:', () {
    final hub = _onTv(HubSystem.cloudstream);
    final group = hub.group, installed = '$group-installed';
    final failed = hub.rowOf(hub.rows.last);
    final charlie = '$installed.${cloudTokenOf('charlie')}.open';
    final fresh = '$group.${tokenOf('one')}-${cloudTokenOf('fresh0')}.open';

    // The hub, with the focus on its first row.
    Future<(HubRemote, HubStage)> open(WidgetTester tester) async {
      final stage = hub.stage(HubScene.rows);
      final remote = await HubRemote.open(
        tester,
        stage,
        location: hub.location,
      );
      await remote.press('R');
      expect(remote.at, hub.rowOf(hub.rows.first));
      return (remote, stage);
    }

    // The page of all that is installed.
    Future<HubRemote> openPage(WidgetTester tester) =>
        _openInstalled(tester, hub.stage(HubScene.rows));

    // The hub, with what a search found.
    Future<(HubRemote, HubStage)> openResults(WidgetTester tester) async {
      final (remote, stage) = await open(tester);
      await remote.type(hub.search, 'fresh');
      return (remote, stage);
    }

    Future<void> turnAway(HubRemote remote, {required bool on}) => remote
        .app
        .container
        .read(preferencesProvider)
        .set(PrefKeys.cloudStreamEnabled, on);

    Future<void> turn(HubRemote remote, {required bool on}) async {
      await turnAway(remote, on: on);
      await remote.settle();
    }

    // Does [act] while the person is in another tab, and brings them back.
    Future<void> away(
      WidgetTester tester,
      HubRemote remote,
      Future<void> Function() act,
    ) async {
      final navigator = remote.app.container.read(appNavigatorProvider);
      navigator.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      await act();
      navigator.goTab(AppDestination.settings);
      await tester.pumpAndSettle();
      await remote.settle();
    }

    // An installed extension has its switch beside the button, and that works
    // while the system is off: → goes past the dimmed button to it, and ← back.
    Future<void> goesPast(HubRemote remote, String stop) async {
      expect(await remote.to('R'), '$stop.toggle');
      expect(await remote.to('L'), stop);
    }

    Future<void> goesNowhere(HubRemote remote, String stop) async =>
        expect(await remote.to('R'), stop);

    for (final (name, stop, open, tryRight) in [
      ('the gear', charlie, openPage, goesPast),
      (
        'Install',
        fresh,
        (WidgetTester it) async => (await openResults(it)).$1,
        goesNowhere,
      ),
      (
        "a repository's Try again",
        failed,
        (WidgetTester it) async => (await open(it)).$1,
        goesNowhere,
      ),
    ]) {
      testWidgets('$name, to its row, and it is a stop again after', (
        tester,
      ) async {
        final remote = await open(tester);
        await remote.place(stop);
        await remote.place('$stop.control');
        await turn(remote, on: false);
        expect(remote.at, stop);
        await tryRight(remote, stop);
        await turn(remote, on: true);
        expect(remote.at, stop);
        expect(await remote.to('R'), '$stop.control');
      });

      testWidgets('$name, left for another tab: its row has the focus after', (
        tester,
      ) async {
        final remote = await open(tester);
        await remote.place(stop);
        await remote.place('$stop.control');
        await away(tester, remote, () => turnAway(remote, on: false));
        expect(remote.at, stop);
        await tryRight(remote, stop);
      });
    }

    testWidgets(
      "a repository's Try again, left for the list of the sections: → "
      'comes to its row',
      (tester) async {
        final (remote, _) = await open(tester);
        await remote.place(failed);
        await remote.place('$failed.control');
        expect(await remote.to('B'), hub.section);
        await turn(remote, on: false);
        expect(remote.at, hub.section);
        expect(await remote.to('R'), failed);
        expect(await remote.to('L'), hub.section);
        await turn(remote, on: true);
        expect(await remote.to('R'), failed);
      },
    );

    testWidgets("an extension's Retry, both ways", (tester) async {
      final stage = HubStage(
        system: hub.hub.system,
        shelf: cloudStreamed(
          shelfOf(
            installed: [
              installedOf(
                'gone',
                from: 'one',
                filesMissing: true,
                failure: failureOf(
                  ExtensionFailureKinds.install,
                  CatalogFaultCode.filesMissing,
                ),
              ),
            ],
            repositories: [
              repositoryOf('one', checkedAt: _today, items: [itemOf('gone')]),
            ],
          ),
        ),
      );
      final remote = await _openInstalled(tester, stage);
      final stop = '$installed.${cloudTokenOf('gone')}.open';
      expect(remote.at, stop);
      expect(await remote.to('R'), '$stop.control');
      await turn(remote, on: false);
      expect(remote.at, stop);
      await goesPast(remote, stop);
      await turn(remote, on: true);
      expect(await remote.to('R'), '$stop.control');
      await away(tester, remote, () => turnAway(remote, on: false));
      expect(remote.at, stop);
    });

    testWidgets('an install that the switch cuts off, to its row', (
      tester,
    ) async {
      final (remote, stage) = await openResults(tester);
      final work = Completer<void>();
      stage.catalog.onInstall = (id, _) async {
        await work.future;
        throw CatalogSystemOff(system: hub.hub.system, subject: 'fresh0');
      };
      await remote.place('$fresh.control');
      expect(await remote.to('O'), '$fresh.control');
      await turn(remote, on: false);
      work.complete();
      await remote.settle();
      expect(remote.at, fresh);
      expect(await remote.to('R'), fresh);
    });

    testWidgets('"Check for updates", which goes, to what is beside it', (
      tester,
    ) async {
      final (remote, _) = await open(tester);
      await remote.place(hub.check);
      await turn(remote, on: false);
      expect(remote.at, anyOf(hub.search, hub.add));
      expect(await remote.to('U'), hub.switchRow);
      await turn(remote, on: true);
      expect(remote.at, hub.switchRow);
    });

    testWidgets('and the switch itself keeps it, off and on', (tester) async {
      final (remote, _) = await open(tester);
      await remote.place(hub.switchRow!);
      for (final isOn in [false, true]) {
        expect(await remote.to('O'), hub.switchRow);
        expect(
          remote.app.container
              .read(preferencesProvider)
              .peek(PrefKeys.cloudStreamEnabled),
          isOn,
        );
        expect(await remote.to('D'), hub.search);
        expect(await remote.to('U'), hub.switchRow);
      }
    });

    testWidgets('in a detail, to what can be pressed', (tester) async {
      final remote = await openPage(tester);
      final detail = '$group-detail';
      await remote.place(charlie);
      expect(await remote.to('O'), '$detail.settings');
      await turn(remote, on: false);
      expect(remote.at, '$detail.enabled');
      final stops = ['$detail.enabled', '$detail.remove', '$detail.about'];
      for (final stop in stops.skip(1)) {
        expect(await remote.to('D'), stop);
      }
      for (final stop in [...stops.reversed.skip(1), '$detail.close']) {
        expect(await remote.to('U'), stop);
      }
    });

    testWidgets("on a repository's page, to Remove", (tester) async {
      final (remote, _) = await open(tester);
      final page = '$group-${tokenOf('one')}';
      await remote.place('$group.${tokenOf('one')}.open');
      await remote.press('O');
      await remote.place('$page.refresh');
      await turn(remote, on: false);
      expect(remote.at, '$page.remove');
      expect(await remote.to('L'), hub.section);
      expect(await remote.to('R'), '$page.remove');
    });
  });

  group('back to the row', () {
    const count = 1200, at = 900;
    String id(int i) => 'a${'$i'.padLeft(4, '0')}';

    ShelfView installed({int? without}) => shelfOf(
      installed: [
        for (var i = 0; i < count; i++)
          if (i != without) installedOf(id(i), from: 'one'),
      ],
      repositories: [repositoryOf('one', checkedAt: _today)],
    );

    // None of them is in use, so that they are the hub's only rows.
    ShelfView repositories({List<int> without = const []}) => shelfOf(
      repositories: [
        for (var i = 0; i < count; i++)
          if (!without.contains(i)) repositoryOf(id(i), checkedAt: _today),
      ],
    );

    // On the page of all that is installed.
    Future<(HubRemote, HubStage)> on900(WidgetTester tester) async {
      final stage = HubStage(shelf: installed());
      final remote = await _openInstalled(tester, stage);
      expect(remote.at, _stop(id(0)));
      await remote.hold('D', repeats: at - 1, wait: (_) async {});
      await remote.settle();
      expect(remote.at, _stop(id(at)));
      return (remote, stage);
    }

    // On the hub, on the repository [to].
    Future<(HubRemote, HubStage)> onRepository(
      WidgetTester tester, {
      int to = at,
    }) async {
      final stage = HubStage(shelf: repositories());
      final remote = await HubRemote.open(tester, stage);
      expect(await remote.to('R'), _repository(id(0)));
      await remote.hold('D', repeats: to - 1, wait: (_) async {});
      await remote.settle();
      expect(remote.at, _repository(id(to)));
      return (remote, stage);
    }

    // The arrow asked for a row that no frame has built yet. It would take the
    // focus back from the list that Back has gone to.
    for (final isKey in [true, false]) {
      testWidgets(
        "not once ${isKey ? 'the key' : "Android's own"} Back has left "
        'the page while a row was on its way',
        (tester) async {
          final (remote, _) = await onRepository(tester, to: 5);
          await remote.hold('D', repeats: 40, wait: (_) async {});
          await press(tester, 'B', between: Duration.zero, systemBack: !isKey);
          await remote.settle();
          expect(remote.at, _section);
          expect(await remote.to('R'), startsWith('$hubGroup.'));
        },
      );

      testWidgets(
        "not once ${isKey ? 'the key' : "Android's own"} Back has left the page "
        'while a repository that was just added was waited for',
        (tester) async {
          final (remote, stage) = await onRepository(tester, to: 2);
          tester
              .state<HubListPage>(find.byType(ExtensionHubPage))
              .goTo(tokenOf('new'));
          await press(tester, 'B', systemBack: !isKey);
          await remote.settle();
          expect(remote.at, _section);
          stage.shelve(
            shelfOf(
              repositories: [
                ...?repositories().repositories,
                repositoryOf('new', checkedAt: _today),
              ],
            ),
          );
          await remote.settle();
          expect(remote.at, _section);
          expect(find.byType(RepositoryPage), findsNothing);
          expect(await remote.to('R'), startsWith('$hubGroup.'));
        },
      );
    }

    testWidgets('from its detail, by Back, by a system Back and by Close', (
      tester,
    ) async {
      final (remote, _) = await on900(tester);
      final place = remote.seen;
      for (final leave in [
        () => remote.press('B'),
        remote.systemBack,
        () => remote.press('UUUUO'),
      ]) {
        await remote.press('O');
        expect(find.byType(ExtensionDetail), findsOneWidget);
        await leave();
        expect(find.byType(ExtensionDetail), findsNothing);
        expect(remote.at, _stop(id(at)));
        expect(remote.seen, place);
      }
    });

    testWidgets('from its detail, in which it was removed: its row says so for '
        'as long as the page is open', (tester) async {
      final (remote, stage) = await on900(tester);
      final place = remote.seen;
      await remote.press('O');
      stage.shelve(installed(without: at));
      await remote.settle();
      await remote.press('B');
      expect(remote.at, _stop(id(at)));
      expect(remote.seen, place);
      expect(
        rowSays(tester, extensionToken(id(at)), group: installedGroup),
        contains('Removed'),
      );
    });

    testWidgets(
      'from its detail, in which it was removed, when what the search '
      'found has let go of it: the next one',
      (tester) async {
        final stage = HubStage(shelf: installed());
        final remote = await HubRemote.open(tester, stage);
        await remote.press('R');
        await remote.type(_search, 'a');
        await remote.place(_search);
        expect(await remote.to('D'), _found(id(0)));
        await remote.hold('D', repeats: at - 1, wait: (_) async {});
        await remote.settle();
        expect(remote.at, _found(id(at)));
        await remote.press('O');
        stage.shelve(installed(without: at));
        await remote.settle();
        hubOf(tester).endVisit();
        await remote.settle();
        await remote.press('B');
        expect(remote.at, _found(id(at + 1)));
      },
    );

    for (final isGone in [false, true]) {
      testWidgets(
        'from another tab${isGone ? ', when it has gone: the next '
                  'one' : ''}',
        (tester) async {
          final (remote, stage) = await on900(tester);
          final navigator = remote.app.container.read(appNavigatorProvider);
          navigator.goTab(AppDestination.search);
          await tester.pumpAndSettle();
          expect(find.byType(RepositoryPage), findsNothing);
          if (isGone) stage.shelve(installed(without: at));
          await tester.pumpAndSettle();
          navigator.goTab(AppDestination.settings);
          await tester.pumpAndSettle();
          await remote.settle();
          expect(remote.at, _stop(id(isGone ? at + 1 : at)));
        },
      );
    }

    testWidgets('from the player', (tester) async {
      final (remote, _) = await on900(tester);
      final place = remote.seen;
      unawaited(
        remote.app.container
            .read(appNavigatorProvider)
            .openPlayer(
              PlayerLaunch(
                item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
                videoUrl: 'v',
              ),
            ),
      );
      await tester.pumpAndSettle();
      expect(remote.at, 'player-probe');
      await remote.press('B');
      expect(remote.at, _stop(id(at)));
      expect(remote.seen, place);
    });

    for (final (name, left, gone, lands) in [
      // Its place is another row's by now.
      (
        'with ten before it: the next one',
        at,
        [at, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        at + 1,
      ),
      ('as the last one: the one before', count - 1, [count - 1], count - 2),
    ]) {
      testWidgets('from the list of the sections, when it has gone $name', (
        tester,
      ) async {
        final (remote, stage) = await onRepository(tester, to: left);
        expect(await remote.to('L'), _section);
        stage.shelve(repositories(without: gone));
        await remote.settle();
        // What went stays on the page until its visit ends.
        hubOf(tester).endVisit();
        await remote.settle();
        expect(remote.at, _section);
        expect(await remote.to('R'), _repository(id(lands)));
      });
    }

    testWidgets('from the list of the sections', (tester) async {
      final (remote, _) = await onRepository(tester);
      expect(await remote.to('L'), _section);
      expect(await remote.to('R'), _repository(id(at)));
      expect(await remote.to('B'), _section);
      expect(await remote.to('R'), _repository(id(at)));
      // Another section in between.
      await remote.press('BD');
      await remote.settle();
      await remote.press('U');
      expect(remote.at, _section);
      expect(await remote.to('R'), _repository(id(at)));
    });

    for (final (part, name) in [
      ('control', 'an "Update" that has ended meanwhile'),
      // It says so where it stood for as long as the page is open.
      ('toggle', 'the switch of one that was removed meanwhile'),
    ]) {
      testWidgets('from the list of the sections to $name: its row', (
        tester,
      ) async {
        ShelfView installed({bool isDone = false}) => shelfOf(
          installed: [
            for (final (i, id) in ['alpha', 'bravo', 'charlie'].indexed)
              if (part == 'control' || i != 1 || !isDone)
                installedOf(
                  id,
                  from: 'one',
                  offered: part == 'control' && !isDone ? '2' : null,
                ),
          ],
          repositories: [
            repositoryOf('one', checkedAt: _today, items: [itemOf('else')]),
          ],
        );
        final stage = HubStage(shelf: installed());
        stage.settings.know(has: {}, none: {'alpha', 'bravo', 'charlie'});
        final remote = await _openInstalled(tester, stage);
        await remote.place('${_stop('bravo')}.$part');
        await remote.press('LL');
        expect(remote.at, _section);
        stage.shelve(installed(isDone: true));
        await remote.settle();
        expect(await remote.to('R'), _stop('bravo'));
      });
    }

    testWidgets('from the list of the sections to the page of all that is '
        'installed', (tester) async {
      final (remote, _) = await on900(tester);
      final place = remote.seen;
      expect(await remote.to('L'), _section);
      expect(await remote.to('R'), _stop(id(at)));
      expect(remote.seen, place);
    });

    for (final isGone in [false, true]) {
      testWidgets('from its page, one of $count repositories'
          '${isGone ? ', when it has gone: the next one' : ''}', (
        tester,
      ) async {
        final (remote, stage) = await onRepository(tester);
        stage.catalog.onRemove = (_) async {
          scheduleMicrotask(() => stage.shelve(repositories(without: [at])));
        };
        final row = _repository(id(at));
        await remote.press('O');
        expect(find.byType(RepositoryPage), findsOneWidget);
        if (!isGone) {
          expect(await remote.to('B'), row);
          await remote.press('O');
          await remote.systemBack();
          expect(find.byType(RepositoryPage), findsNothing);
          expect(remote.at, row);
          return;
        }
        final remove = '$hubGroup-${tokenOf(id(at))}.remove';
        await remote.place(remove);
        await remote.press('O');
        // The question starts on Cancel.
        await remote.press('RO');
        await remote.settle();
        expect(find.byType(RepositoryPage), findsNothing);
        expect(remote.at, _repository(id(at + 1)));
      });
    }
  });

  testWidgets(
    "a Back from the page of a repository that was just added goes to "
    'its row, and not to "Add"',
    (tester) async {
      // So many that the row isn't built as the hub comes back.
      final repositories = [
        for (var i = 0; i < 60; i++)
          repositoryOf('here${'$i'.padLeft(2, '0')}', checkedAt: _today),
      ];
      final stage = HubStage(shelf: shelfOf(repositories: repositories));
      ShelfView added() => shelfOf(
        repositories: [
          ...repositories,
          repositoryOf('new', checkedAt: _today, items: [itemOf('new-a')]),
        ],
      );
      stage.catalog.onAdd = (_, _) async {
        scheduleMicrotask(() => stage.shelve(added()));
        return CatalogRepositoryView(
          url: addressOf('new'),
          kind: 'repository',
          name: 'Orbit',
          position: 2,
          enabled: true,
        );
      };
      final remote = await HubRemote.open(tester, stage);
      await remote.press('R');
      await remote.place(_add);
      await remote.press('O');
      await remote.type('form.address', 'https://new.test/repo.json');
      await remote.place('form.add');
      await remote.press('O');
      await remote.settle();
      expect(find.byType(RepositoryPage), findsOneWidget);
      expect(await remote.to('B'), _repository('new'));
      // It stays the one to come back to.
      expect(await remote.to('B'), _section);
      expect(await remote.to('R'), _repository('new'));
    },
  );

  group('a Back does one step:', () {
    for (final isKey in [true, false]) {
      testWidgets(
        '${isKey ? 'the key' : "Android's own"}, from the list of the '
        'sections, leaves the search on the page beside it',
        (tester) async {
          final remote = await HubRemote.open(
            tester,
            HubStage(shelf: _shelf()),
          );
          await remote.press('R');
          await remote.type(_search, 'alpha');
          await remote.place(_found('alpha'));
          expect(await remote.to('L'), _section);
          await (isKey ? press(tester, 'B') : tester.binding.handlePopRoute());
          await tester.pumpAndSettle();
          expect(remote.at, 'rail.settings');
          expect(_typed(tester), 'alpha');
        },
      );

      testWidgets('${isKey ? 'the key' : "Android's own"}, out of a detail\'s '
          'step, the detail, the search and the page', (tester) async {
        final remote = await HubRemote.open(tester, HubStage(shelf: _shelf()));
        Future<String> back() async {
          await (isKey ? remote.press('B') : remote.systemBack());
          return remote.at;
        }

        await remote.press('R');
        await remote.type(_search, 'alpha');
        await remote.place(_found('alpha'));
        await remote.press('O');
        await remote.place('$hubGroup-detail.about');
        expect(await remote.to('O'), '$hubGroup-detail.about.text');
        expect(await back(), '$hubGroup-detail.about');
        expect(await back(), _found('alpha'));
        expect(find.byType(ExtensionDetail), findsNothing);
        expect(_typed(tester), 'alpha');
        // The search, and not the page as well. The hub has no row of its own for
        // an extension.
        expect(await back(), _search);
        expect(_typed(tester), isEmpty);
        expect(await back(), _section);
      });

      testWidgets('${isKey ? 'the key' : "Android's own"}, out of a '
          "repository's search and its page", (tester) async {
        final stage = HubStage(
          shelf: shelfOf(
            repositories: [
              repositoryOf(
                'one',
                checkedAt: _today,
                items: [for (var i = 0; i < 20; i++) itemOf('b$i')],
              ),
            ],
          ),
        );
        final remote = await HubRemote.open(tester, stage);
        Future<String> back() async {
          await (isKey ? remote.press('B') : remote.systemBack());
          return remote.at;
        }

        await remote.press('R');
        await remote.place(_repository('one'));
        await remote.press('O');
        final group = '$hubGroup-${tokenOf('one')}';
        await remote.type('$group.search', 'b7');
        await remote.place('$group.${listedKey('one', 'b7')}.open');
        expect(await back(), '$group.${listedKey('one', 'b7')}.open');
        expect(find.byType(RepositoryPage), findsOneWidget);
        expect(_typed(tester), isEmpty);
        expect(await back(), _repository('one'));
        expect(find.byType(RepositoryPage), findsNothing);
        expect(await back(), _section);
      });
    }

    for (final at in [0, 4, 150, 299]) {
      testWidgets('out of a search, to the row it was on: that at $at of 300', (
        tester,
      ) async {
        String id(int i) => 'a${'$i'.padLeft(4, '0')}';
        final remote = await HubRemote.open(
          tester,
          HubStage(
            shelf: shelfOf(
              repositories: [
                for (var i = 0; i < 300; i++)
                  repositoryOf(id(i), checkedAt: _today),
              ],
            ),
          ),
        );
        await remote.press('R');
        await remote.type(_search, id(at));
        await remote.place(_repository(id(at)));
        expect(await remote.to('B'), _repository(id(at)));
        expect(_typed(tester), isEmpty);
        // It is among its neighbours again.
        expect(
          await remote.to('U'),
          at == 0 ? _search : _repository(id(at - 1)),
        );
      });
    }
  });

  group('the detail on a TV', () {
    testWidgets(
      'starts on the first thing to do, ends in what the extension is, '
      'and lets the arrows out nowhere',
      (tester) async {
        final world = DetailWorld(from: 'a', lists: {'a': '1', 'b': '2'});
        final remote = await _openInstalled(tester, world.stage);
        await remote.place(_stop('x'));
        const detail = '$hubGroup-detail';
        final stops = [
          '$detail.enabled',
          '$detail.from.${tokenOf('b')}',
          '$detail.remove',
          '$detail.about',
        ];
        expect(await remote.to('O'), stops.first);
        expect(await remote.to('U'), '$detail.close');
        expect(await remote.to('U'), '$detail.close');
        for (final stop in stops) {
          expect(await remote.to('D'), stop);
          expect(await remote.to('L'), stop);
          expect(await remote.to('R'), stop);
        }
        expect(await remote.to('D'), stops.last);
        expect(find.text('About this provider'), findsOneWidget);
        expect(find.text('Mira'), findsNothing);
        await remote.press('O');
        expect(remote.at, '$detail.about.text');
        expect(find.text('Mira'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ExtensionDetail),
            matching: find.byType(NfButton),
          ),
          findsNothing,
        );
        for (final key in ['L', 'R', 'U', 'D', 'O']) {
          expect(await remote.to(key), '$detail.about.text', reason: key);
        }
        expect(await remote.to('B'), '$detail.about');
      },
    );

    testWidgets('keeps the step inside open while the extension changes, and '
        'comes back to it', (tester) async {
      final world = DetailWorld(from: 'a', lists: {'a': '1', 'b': '2'});
      final remote = await _openInstalled(tester, world.stage);
      await remote.place(_stop('x'));
      await remote.press('O');
      await remote.place('$hubGroup-detail.about');
      world
        ..enabled = false
        ..tell();
      await remote.settle();
      expect(remote.at, '$hubGroup-detail.about');
      await remote.press('O');
      world
        ..lists = {'a': '1'}
        ..tell();
      await remote.settle();
      expect(remote.at, '$hubGroup-detail.about.text');
      expect(await remote.to('B'), '$hubGroup-detail.about');
    });

    testWidgets('of a collection starts and ends the same way, and what it '
        'brought is a step inside', (tester) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [
            for (var i = 0; i < 40; i++)
              repositoryOf('r$i', from: 'many', checkedAt: _today),
            collectionOf('many', checkedAt: _today),
          ],
        ),
      );
      final remote = await HubRemote.open(tester, stage);
      const detail = '$hubGroup-detail';
      await remote.press('R');
      await remote.hold('D', repeats: 60);
      await remote.settle();
      expect(remote.at, _repository('many'));
      expect(await remote.to('O'), '$detail.refresh');
      expect(await remote.to('U'), '$detail.close');
      for (final stop in ['refresh', 'stop', 'about', 'about']) {
        expect(await remote.to('D'), '$detail.$stop');
      }
      expect(find.text('Brought these repositories'), findsNothing);
      expect(await remote.to('O'), '$detail.about.text');
      expect(find.text('Brought these repositories'), findsOneWidget);
      // Down to the last one it brought.
      expect(find.text('r39').hitTestable(), findsNothing);
      await remote.hold('D', repeats: 40);
      await remote.settle();
      expect(find.text('r39').hitTestable(), findsOneWidget);
      expect(await remote.to('B'), '$detail.about');
      expect(await remote.to('B'), _repository('many'));
    });

    for (final key in [
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.contextMenu,
    ]) {
      final name = key == LogicalKeyboardKey.select ? 'O' : 'M';
      testWidgets('${name == 'O' ? 'OK' : 'Menu'} held on a row opens it once, '
          'and presses nothing in it', (tester) async {
        final world = DetailWorld(from: 'a');
        final remote = await _openInstalled(tester, world.stage);
        await remote.place(_stop('x'));
        await remote.hold(name, repeats: 30);
        await remote.settle();
        expect(find.byType(ExtensionDetail), findsOneWidget);
        expect(world.enabled, isTrue);
        expect(await remote.to('B'), _stop('x'));
        expect(find.byType(ExtensionDetail), findsNothing);
      });
    }

    // A TV draws every text at its own size, whatever the system asks for.
    for (final (name, locale) in [
      ('English', const Locale('en')),
      ('Hindi', const Locale('hi')),
      ('Kannada', const Locale('kn')),
    ]) {
      testWidgets('$name: band, page, panel and step hold all of it, and each '
          'stop comes whole into sight', (tester) async {
        final world = DetailWorld(from: 'a', lists: {'a': '1', 'b': '2'});
        final spoken = ValueNotifier(locale);
        addTearDown(spoken.dispose);
        final remote = await HubRemote.open(
          tester,
          world.stage,
          locale: spoken,
        );
        await remote.press('R');
        // Up through the band and down again, wherever its buttons stand.
        await remote.place(_search);
        final seen = <String>{};
        for (final key in ['D', 'R', 'R', 'U']) {
          seen.add(await remote.to(key));
        }
        await remote.place(_check);
        await remote.place(_add);
        await remote.place(installedRow);
        await remote.press('O');
        await remote.place(_stop('x'));
        await remote.press('O');
        final passed = <String>[remote.at];
        while (true) {
          final next = await remote.to('D');
          if (next == passed.last) break;
          passed.add(next);
        }
        expect(passed.last, '$hubGroup-detail.about');
        expect(passed, hasLength(4));
        await remote.press('O');
        expect(remote.at, '$hubGroup-detail.about.text');
        await remote.hold('D', repeats: 20);
        await remote.settle();
        final text = tester
            .state<ScrollableState>(
              find.descendant(
                of: hubStop('$hubGroup-detail.about.text'),
                matching: find.byType(Scrollable),
              ),
            )
            .position;
        expect(text.pixels, text.maxScrollExtent);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// What the page that shows searches for, wherever its field is: it goes with
/// the rows.
String _typed(WidgetTester tester) {
  final state = ProviderScope.containerOf(
    tester.element(
      find.byWidgetPredicate(
        (it) => it is ExtensionHubPage || it is RepositoryPage,
      ),
    ),
  ).read(hubControllerProvider(HubSystem.skystream));
  return state.repository?.query ?? state.query;
}
