// An extension's detail on the page (plan 6C-7): what it shows, what each button
// does, that it stays while the extension changes and keeps the focus, that every
// way out leads back to the row, what is asked first, and what is told when the
// page has been left.
import 'dart:async';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey, MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, SafeStartDecision, SettingsPage;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, removedKeyOf;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show githubFileServer;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/extension_detail.dart';
import 'package:skystream/features/extensions/presentation/repository_page.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/settings_frame.dart' show settingsPageAt;
import '../domain/support/hub_shelf.dart';
import '../support/detail_world.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';

const _group = 'settings-skystream-detail';

String _in(String id) => '$_group.$id';

String _from(String repository) => _in('from.${tokenOf(repository)}');

/// The one row of [extension] on the page that is open: of all that is
/// installed, of a repository, or of what the hub's search found installed.
Finder _rowOf(String extension) {
  final token = extensionToken(extension);
  final stops = {
    rowStop(token),
    rowStop(token, group: installedGroup),
    for (final name in ['a', 'b', 'c'])
      rowStop(listedKey(name, extension), group: '$hubGroup-${tokenOf(name)}'),
  };
  return find.byWidgetPredicate(
    (widget) => widget is FocusStop && stops.contains(widget.id),
  );
}

Finder get _row => _rowOf('x');

String _stopOf(WidgetTester tester, [String extension = 'x']) =>
    tester.widget<FocusStop>(_rowOf(extension)).id;

/// What the row of `x` says.
String _rowSays(WidgetTester tester) {
  final [group, key, _] = _stopOf(tester).split('.');
  return rowSays(tester, key, group: group);
}

/// The page that has a row of `x`, by its place under the hub's: all that is
/// installed, or the first repository that lists it.
String _pageOf(DetailWorld world) => world.from != null || world.listedNowhere
    ? RepositoryPage.installed
    : tokenOf(world.lists.keys.first);

Future<HubNavigator> _pump(
  WidgetTester tester,
  DetailWorld world, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
  SafeStartDecision decision = SafeStartDecision.normal,
  Widget? page,
}) => pumpHub(
  tester,
  world.stage,
  preset: preset,
  size: size,
  textScale: textScale,
  locale: locale,
  decision: decision,
  page: page ?? settingsPageAt('skystream/${_pageOf(world)}'),
);

Finder get _detail => find.byType(ExtensionDetail);

/// What the buttons of the detail say, in their order.
List<String> _says(WidgetTester tester) => [
  for (final element
      in find
          .descendant(
            of: _detail,
            matching: find.byWidgetPredicate(
              (widget) => widget is NfButton || widget is NfRow,
            ),
          )
          .evaluate())
    switch (element.widget) {
      NfButton(:final label) => label,
      NfRow(:final title) => title,
      _ => '',
    },
];

NfButton _button(WidgetTester tester, String id) => tester.widget<NfButton>(
  find.byWidgetPredicate(
    (widget) => widget is NfButton && widget.stopId == _in(id),
  ),
);

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pump();
  await tester.tap(what);
  await settle(tester);
}

Future<void> _open(WidgetTester tester) async {
  await _tap(tester, _row);
  expect(_detail, findsOneWidget);
}

/// Opens it with the keys, so that the focus shows.
Future<void> _openByKey(WidgetTester tester) async {
  await focusOn(tester, _stopOf(tester), page: RepositoryPage);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await settle(tester);
  expect(_detail, findsOneWidget);
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await settle(tester);
}

/// Goes to the stop [id] of the detail with Tab.
Future<void> _tabTo(WidgetTester tester, String id) async {
  for (var i = 0; i < 12 && focusedStopId() != _in(id); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expectFocus(_in(id));
}

CatalogUnreachable _down(String repository) => CatalogUnreachable(
  system: ExtensionSystem.skystream,
  subject: '$repository.test',
  code: CatalogFaultCode.timeout,
  host: '$repository.test',
);

/// The page of the repository `a` in a tab that a test turns away from, as the
/// app's own do.
class _Tab extends StatefulWidget {
  const _Tab({super.key});

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool isShown = true;
  bool isThere = true;

  void show(bool shown) => setState(() => isShown = shown);

  void leave() => setState(() => isThere = false);

  @override
  Widget build(BuildContext context) => isThere
      ? Offstage(
          offstage: !isShown,
          child: TickerMode(
            enabled: isShown,
            child: HubPanes(HubSystem.skystream, page: tokenOf('a')),
          ),
        )
      : const SizedBox.expand();
}

void main() {
  setUpAll(loadAppTestFonts);

  group('of one of which nobody knows whether it has anything to set', () {
    DetailWorld unknown({
      bool enabled = true,
      ShelfFailure? failure,
      Completer<void>? until,
    }) {
      final world = DetailWorld(from: 'a', enabled: enabled, failure: failure);
      world.stage.settings
        ..know()
        ..onAsk = (_) async => until?.future;
      return world;
    }

    testWidgets('it has the script asked once, and dims Settings until it '
        'closes when there is nothing', (tester) async {
      final asked = Completer<void>();
      final world = unknown(until: asked);
      final known = world.stage.settings;
      await _pump(tester, world);
      expect(known.questions, isEmpty, reason: 'no row asks');
      await _open(tester);
      expect(known.questions.single.id, DetailWorld.x);
      final settings = hubStop(_in('settings'));
      final at = tester.getTopLeft(settings);
      expect(_button(tester, 'settings').onPressed, isNotNull);

      known.know(none: {'x'});
      asked.complete();
      await settle(tester);
      expect(tester.getTopLeft(settings), at);
      expect(_button(tester, 'settings').onPressed, isNull);
      expect(
        _button(tester, 'settings').semanticLabel,
        'Settings, There is nothing to set here.',
      );

      await _tap(tester, hubStop(_in('close')));
      await _open(tester);
      expect(settings, findsNothing);
      expect(known.questions, hasLength(1), reason: 'it is known by now');
    });

    testWidgets('it gives the question up as it closes, and asks anew', (
      tester,
    ) async {
      final never = Completer<void>();
      final world = unknown(until: never);
      final questions = world.stage.settings.questions;
      await _pump(tester, world);
      await _open(tester);
      expect(questions.single.scope.isCancelled, isFalse);
      await _tap(tester, hubStop(_in('close')));
      expect(questions.single.scope.isCancelled, isTrue);
      await _open(tester);
      expect(questions, hasLength(2));
      never.complete();
      await settle(tester);
    });

    testWidgets("it asks nobody where there is no answer, or it isn't needed", (
      tester,
    ) async {
      Future<int> asked(
        DetailWorld world, {
        SafeStartDecision decision = SafeStartDecision.normal,
      }) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await _pump(tester, world, decision: decision);
        await _open(tester);
        return world.stage.settings.questions.length;
      }

      expect(await asked(unknown()), 1);
      expect(await asked(unknown(enabled: false)), 0);
      expect(
        await asked(
          unknown(
            failure: failureOf(
              ExtensionFailureKinds.load,
              CatalogFaultCode.loadFailed,
            ),
          ),
        ),
        0,
      );
      expect(await asked(unknown(), decision: hubSafeStart), 0);
      final known = unknown()..stage.settings.know(has: {'x'});
      expect(await asked(known), 0);
    });
  });

  group('it shows', () {
    for (final (code, says, buttons) in [
      (
        CatalogFaultCode.memory,
        'It needs more memory than this device can give it',
        ['Retry', 'Enabled', 'Remove'],
      ),
      (
        CatalogFaultCode.hung,
        'It stopped answering twice. It gets another try when the app starts '
            'again.',
        ['Enabled', 'Remove'],
      ),
    ]) {
      testWidgets('that it does not load, for ${code.name}', (tester) async {
        final world = DetailWorld(
          from: 'a',
          failure: failureOf(ExtensionFailureKinds.load, code),
        );
        await _pump(tester, world);
        await _open(tester);
        expect(
          find.descendant(of: _detail, matching: find.text(says)),
          findsOneWidget,
        );
        expect(_says(tester), buttons);
        await _tap(tester, hubStop(_in('enabled')));
        expect(world.stage.catalog.switched.single.enabled, isFalse);
      });
    }

    testWidgets('what is installed: its facts, and what can be done', (
      tester,
    ) async {
      final world = DetailWorld(lists: {'a': '3', 'b': '2'}, from: 'a');
      await _pump(tester, world);
      await _open(tester);
      expect(_says(tester), [
        'Update',
        'Enabled',
        'Install from Nimbus Official',
        'Remove',
      ]);
      Finder text(String says) =>
          find.descendant(of: _detail, matching: find.text(says));
      expect(text('Nimbus Movies'), findsOneWidget);
      expect(text('Version 3 is available'), findsOneWidget);
      expect(text('Updates from'), findsOneWidget);
      expect(text('Community Picks'), findsNWidgets(2));
      expect(text('Nimbus Official · v2'), findsOneWidget);
      expect(text('1 (3 available)'), findsOneWidget);
      expect(text('Mira'), findsOneWidget);
    });

    testWidgets('why something failed, whole, with its way on', (tester) async {
      final world = DetailWorld(
        lists: {'a': '2'},
        from: 'a',
        failure: failureOf(
          ExtensionFailureKinds.update,
          CatalogFaultCode.timeout,
          host: 'a.test',
        ),
      );
      await _pump(tester, world);
      await _open(tester);
      expect(_says(tester), ['Retry', 'Enabled', 'Remove']);
      expect(find.text('Update to v2 failed'), findsWidgets);
      expect(
        find.text('a.test takes too long to answer. Try again later.'),
        findsOneWidget,
      );
    });

    testWidgets('that no repository lists it', (tester) async {
      final world = DetailWorld(lists: {}, listedNowhere: true);
      await _pump(tester, world);
      await _open(tester);
      expect(
        find.text('It keeps working, but gets no more updates'),
        findsOneWidget,
      );
      expect(_says(tester), ['Enabled', 'Remove']);
    });

    testWidgets('under a safe start what still can be done, and why nothing '
        'else', (tester) async {
      final world = DetailWorld(lists: {'a': '2', 'b': '2'}, from: 'a');
      await _pump(tester, world, decision: hubSafeStart);
      await _open(tester);
      expect(_says(tester), ['Enabled', 'Remove']);
      expect(
        find.descendant(of: _detail, matching: find.byType(NfInfoNote)),
        findsOneWidget,
      );
    });
  });

  group('a press', () {
    testWidgets('on Install installs it once, however often it comes', (
      tester,
    ) async {
      final world = DetailWorld()..hold = Completer();
      await _pump(tester, world);
      await _open(tester);
      final install = hubStop(_in('install'));
      await tester.tap(install);
      await tester.tap(install, warnIfMissed: false);
      await settle(tester);
      expect(world.stage.catalog.installs, hasLength(1));
      expect(_button(tester, 'install').busy, isTrue);
      expect(_says(tester), ['Installing…']);
      world.hold!.complete();
      await settle(tester);
      expect(_says(tester), ['Enabled', 'Remove']);
      expect(
        find.descendant(of: _detail, matching: find.text('Installed')),
        findsOneWidget,
      );
    });

    testWidgets('on the switch switches it, and stays', (tester) async {
      final world = DetailWorld(from: 'a');
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_in('enabled')));
      expect(world.stage.catalog.switched, [
        (plugin: DetailWorld.x, enabled: false),
      ]);
      expect(_says(tester), ['Enabled', 'Remove']);
      await _tap(tester, hubStop(_in('enabled')));
      expect(world.stage.catalog.switched.last.enabled, isTrue);
    });

    testWidgets('on Update fetches it from its own repository', (tester) async {
      final world = DetailWorld(lists: {'b': '9', 'a': '2'}, from: 'a')
        ..hold = Completer();
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_in('update')));
      expect(world.stage.catalog.installs.single.repositoryUrl, addressOf('a'));
      expect(_says(tester), [
        'Updating to v2…',
        'Enabled',
        'Install from Nimbus Official',
        'Remove',
      ]);
      expect(_button(tester, 'remove').onPressed, isNull);
      expect(_button(tester, 'remove').semanticLabel, contains('Updating'));
      world.hold!.complete();
      await settle(tester);
      expect(find.text('Updated to v2'), findsWidgets);
      expect(_says(tester), [
        'Enabled',
        'Install from Nimbus Official',
        'Remove',
      ]);
    });

    testWidgets('on Network closes it and opens that page', (tester) async {
      final world = DetailWorld()
        ..error = const CatalogUnreachable(
          system: ExtensionSystem.skystream,
          subject: githubFileServer,
          code: CatalogFaultCode.noConnection,
          host: githubFileServer,
        );
      final navigator = await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_in('install')));
      expect(_says(tester), ['Network', 'Retry']);
      await _tap(tester, hubStop(_in('network')));
      expect(navigator.opened, [SettingsPage.network]);
      expect(_detail, findsNothing);
    });

    testWidgets("that can't succeed says why, whole", (tester) async {
      const sky = ExtensionSystem.skystream;
      for (final (error, says, button) in <(CatalogError, String, String)>[
        (
          const CatalogBadArchive(
            system: sky,
            subject: 'x',
            code: CatalogFaultCode.wrongPlugin,
          ),
          "The download is another extension than the one listed, so it wasn't "
              'installed',
          'Install',
        ),
        (
          const CatalogIncompatible(
            system: sky,
            subject: 'x',
            code: CatalogFaultCode.reservedName,
          ),
          "Its name belongs to this app, so it can't be installed",
          'Install',
        ),
        (
          const CatalogIncompatible(system: sky, subject: 'x'),
          "It doesn't work with this version of the app",
          'Install',
        ),
        (
          const CatalogNameClash(system: sky, subject: 'x'),
          'An installed extension uses the same folder name',
          'Install',
        ),
        (
          const CatalogNotListed(system: sky, subject: 'x'),
          'Its repository no longer lists it',
          'Install',
        ),
        (
          const CatalogBadArchive(system: sky, subject: 'x'),
          'The download is damaged',
          'Retry',
        ),
      ]) {
        await tester.pumpWidget(const SizedBox.shrink());
        final world = DetailWorld()..error = error;
        await _pump(tester, world);
        await _open(tester);
        await _tap(tester, hubStop(_in('install')));
        expect(_rowSays(tester), contains("Couldn't install"), reason: says);
        expect(
          find.descendant(of: _detail, matching: find.text(says)),
          findsOneWidget,
          reason: says,
        );
        expect(_says(tester), [button], reason: says);
      }
    });
  });

  // Plan 6C, 6C-13. The address holds a made-up key, which is shown nowhere.
  group('settings that are kept for another source', () {
    const old = 'https://old.test/made-up-key/repo.json';
    final useOld = hubStop(_in('kept.${shelfTokenOf(old)}'));

    testWidgets('are said, and used here once the person agrees', (
      tester,
    ) async {
      final world = DetailWorld(from: 'a');
      world.stage.catalog.kept[DetailWorld.x] = [old];
      await _pump(tester, world);
      await _open(tester);
      expect(
        find.text(
          "Its settings from old.test are kept. This copy can't read them.",
        ),
        findsOneWidget,
      );
      expect(_says(tester), [
        'Enabled',
        'Use its settings from old.test',
        'Remove',
      ]);
      expect(find.textContaining('made-up-key'), findsNothing);

      await _tap(tester, useOld);
      expect(find.text('Use these settings of Nimbus Movies here?'), findsOne);
      expect(
        find.text(
          'This copy of Nimbus Movies can then read what you set for old.test, '
          'passwords too, and what you set in this copy goes. Do it only if you '
          'trust Community Picks (a.test).',
        ),
        findsOneWidget,
      );
      await _tap(tester, hubStop('confirm.cancel'));
      expect(world.stage.catalog.taken, isEmpty);

      await _tap(tester, useOld);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.taken.single == (DetailWorld.x, old), isTrue);
      expect(_says(tester), ['Enabled', 'Remove']);
      expect(find.text('Nimbus Movies uses them now'), findsOne);
      expect(world.stage.log.join().contains('made-up-key'), isFalse);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
    });

    testWidgets(
      'are named by the repository that is here, and else by nobody',
      (tester) async {
        final world = DetailWorld(lists: {'a': '1', 'b': '1'}, from: 'a');
        world.stage.catalog.kept[DetailWorld.x] = ['', addressOf('b')];
        await _pump(tester, world);
        await _open(tester);
        expect(
          find.textContaining("it isn't known which repository they are for"),
          findsOneWidget,
        );
        expect(
          find.text(
            'Its settings from Nimbus Official (b.test) are kept. This copy '
            "can't read them.",
          ),
          findsOneWidget,
        );
      },
    );

    // Plan 6C, 6C-R20: only a hash of its address is left, which says nothing.
    testWidgets('are nobody\'s once their repository was removed, and can be '
        'used all the same', (tester) async {
      final world = DetailWorld(from: 'a');
      final gone = removedKeyOf(old);
      world.stage.catalog.kept[DetailWorld.x] = [gone];
      await _pump(tester, world);
      await _open(tester);
      expect(
        find.textContaining("it isn't known which repository they are for"),
        findsOneWidget,
      );
      expect(find.textContaining('removed:'), findsNothing);

      await _tap(tester, hubStop(_in('kept.${shelfTokenOf(gone)}')));
      expect(find.textContaining('removed:'), findsNothing);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.taken.single == (DetailWorld.x, gone), isTrue);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
    });

    // What a crash in a swap leaves. The folder has
    // the new code, the row names the old source, and the stamp names nobody.
    testWidgets('are not offered to code that nobody can name', (tester) async {
      final world = DetailWorld(from: 'a');
      world.stage.catalog
        ..kept[DetailWorld.x] = [old]
        ..codes.remove(DetailWorld.x);
      await _pump(tester, world);
      await _open(tester);
      expect(useOld, findsNothing);
    });

    // The question names what is handed over, and to which copy.
    testWidgets('are left alone when others are kept by the time of the yes', (
      tester,
    ) async {
      final world = DetailWorld(from: 'a');
      final catalog = world.stage.catalog;
      catalog.kept[DetailWorld.x] = [old, addressOf('c')];
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, useOld);
      // Its next version comes, and another one's settings are the first now.
      catalog.kept[DetailWorld.x] = [addressOf('c'), addressOf('d')];
      world
        ..lists = {'a': '2'}
        ..version = '2'
        ..tell();
      await settle(tester);
      await _tap(tester, hubStop('confirm.ok'));
      expect(catalog.taken, isEmpty);
      expect(find.textContaining('uses them now'), findsNothing);
      expect(find.textContaining('from old.test'), findsNothing);
      expect(find.textContaining('from c.test are kept'), findsOneWidget);
    });

    testWidgets('are left alone when the copy is another source\'s by the time '
        'of the yes', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      final catalog = world.stage.catalog;
      catalog.kept[DetailWorld.x] = [old];
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, useOld);
      expect(
        find.textContaining('if you trust Community Picks (a.test)'),
        findsOneWidget,
      );
      world
        ..from = 'b'
        ..version = '2'
        ..tell();
      await settle(tester);
      await _tap(tester, hubStop('confirm.ok'));
      expect(catalog.taken, isEmpty);
      expect(find.textContaining('uses them now'), findsNothing);
      // They are offered to this one, by its own name.
      await _tap(tester, useOld);
      expect(
        find.textContaining('if you trust Nimbus Official (b.test)'),
        findsOneWidget,
      );
    });

    testWidgets('are said after a swap in the open detail, and in the menu', (
      tester,
    ) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      await _pump(tester, world);
      await _open(tester);
      expect(find.textContaining('are kept'), findsNothing);
      world.stage.catalog.kept[DetailWorld.x] = [addressOf('a')];
      await _tap(tester, hubStop(_from('b')));
      await _tap(tester, hubStop('confirm.ok'));
      expect(
        find.text(
          'Its settings from Community Picks (a.test) are kept. This copy '
          "can't read them.",
        ),
        findsOneWidget,
      );
      await _tap(tester, hubStop(_in('close')));
      await tester.longPress(_row);
      await settle(tester);
      expect(
        find.text('Use its settings from Community Picks (a.test)'),
        findsOneWidget,
      );
    });
  });

  group('another repository\'s copy', () {
    testWidgets('is asked about first: what goes, and where updates come from '
        'then', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_from('b')));
      expect(
        find.text(
          'The copy you have came from Community Picks (a.test). This installs '
          'version 2 from Nimbus Official (b.test) in its place, and from then '
          'on its updates come from Nimbus Official (b.test) only.\n\n'
          'What you set in it, passwords too, stays with the copy you have now, '
          'and comes back if you go back. The new copy starts from scratch. '
          'Install it only if you trust Nimbus Official (b.test).',
        ),
        findsOneWidget,
      );
      await _tap(tester, hubStop('confirm.cancel'));
      expect(world.stage.catalog.installs, isEmpty);
      await _tap(tester, hubStop(_from('b')));
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.installs.single.repositoryUrl, addressOf('b'));
      expect(_says(tester), [
        'Enabled',
        'Install from Community Picks',
        'Remove',
      ]);
    });

    testWidgets('is asked about on its row in the search too', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      await pumpHub(tester, world.stage);
      await typeInSearch(tester, 'nimbus');
      await settle(tester);
      await _tap(tester, hubStop('${rowStop(listedKey('b', 'x'))}.control'));
      expect(world.stage.catalog.installs, isEmpty);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.installs.single.repositoryUrl, addressOf('b'));
    });

    // Second look at 6C-13, N3: its settings are known to be a.test's, which
    // lists it no more, and nothing is kept for another source.
    testWidgets('of one whose repository lists it no more says that what was '
        'set in it stays', (tester) async {
      final world = DetailWorld(lists: {'b': '2'}, from: 'a');
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_from('b')));
      expect(
        find.textContaining('The copy you have came from a.test. This'),
        findsOneWidget,
      );
      expect(find.textContaining('comes back if you go back'), findsOneWidget);
      expect(
        find.textContaining("It isn't known which repository"),
        findsNothing,
      );
    });

    // 6C-13's review, N6: v2's copy, whose row names the repository a pass took
    // it from, added since the import: its settings go nowhere they come back
    // from.
    testWidgets('of one whose settings have no known source says so, though '
        'its updates have one', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      world.stage.catalog.homes[DetailWorld.x] = null;
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_from('b')));
      expect(find.textContaining('comes back if you go back'), findsNothing);
      expect(
        find.textContaining("It isn't known which repository"),
        findsOneWidget,
      );
      // Its updates' source is known all the same, and named.
      expect(
        find.textContaining('came from Community Picks (a.test)'),
        findsOneWidget,
      );
    });

    // And the other way round: the store knows it by the import's own row, and
    // the code's own address is not on record.
    testWidgets('of one whose settings have a source that its code does not '
        'name says that they come back', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      world.stage.catalog
        ..codes.remove(DetailWorld.x)
        ..homes[DetailWorld.x] = addressOf('a');
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_from('b')));
      expect(find.textContaining('comes back if you go back'), findsOneWidget);
    });

    // 6C-13c's review, 1: its source was moved to b.test, and no version came
    // from there yet: its code and what it has are still a.test's.
    group('of one whose source was moved since', () {
      Future<void> asks(
        WidgetTester tester,
        Map<String, String> lists, {
        required String to,
        String from = 'Community Picks (a.test)',
      }) async {
        final world = DetailWorld(lists: lists, from: 'b');
        world.stage.catalog
          ..codes[DetailWorld.x] = addressOf('a')
          ..homes[DetailWorld.x] = addressOf('a');
        await _pump(tester, world);
        await _open(tester);
        await _tap(tester, hubStop(_from(to)));
        expect(
          find.textContaining('The copy you have came from $from. This'),
          findsOneWidget,
        );
      }

      final comesBack = find.textContaining('comes back if you go back');

      testWidgets('says for which source they are kept', (tester) async {
        await asks(tester, {'a': '1', 'b': '1', 'c': '2'}, to: 'c');
        expect(
          find.textContaining(
            'What you set in it, passwords too, is kept for the copy from '
            "Community Picks (a.test). The new copy can't read it. Install it "
            'only if you trust c (c.test).',
          ),
          findsOneWidget,
        );
        expect(comesBack, findsNothing, reason: 'at b.test it would not');
      });

      testWidgets('says it by the host alone where that one is gone', (
        tester,
      ) async {
        await asks(tester, {'b': '1', 'c': '2'}, to: 'c', from: 'a.test');
        expect(
          find.textContaining('is kept for the copy from a.test. The new copy'),
          findsOneWidget,
        );
        expect(comesBack, findsNothing);
        expect(find.textContaining('k3y7q2m9x'), findsNothing);
      });

      testWidgets('says that the copy from their own source gets them', (
        tester,
      ) async {
        await asks(tester, {'a': '1', 'b': '1'}, to: 'a');
        expect(
          find.textContaining(
            'What you set in it, passwords too, was for the copy from Community '
            'Picks (a.test), so the new copy gets it. Install it only if you '
            'trust Community Picks (a.test).',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('starts from scratch'), findsNothing);
        expect(comesBack, findsNothing);
      });

      // b.test is switched off, or lists it no more: nothing names it.
      testWidgets('names the one it came from where the new one lists it no '
          'more', (tester) async {
        await asks(tester, {'a': '1', 'c': '2'}, to: 'c');
        expect(comesBack, findsOneWidget);
      });
    });

    testWidgets('that the person had before says that it gets back what is '
        'kept for it, however its address is spelled', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'b');
      world.stage.catalog.kept[DetailWorld.x] = [
        addressOf('a').replaceFirst('a.test', 'A.TEST'),
      ];
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_from('a')));
      expect(
        find.textContaining(
          'What you set in it, passwords too, stays with the copy you have now. '
          'The new copy gets back what you set when it was from Community Picks '
          '(a.test). Install it only if you trust Community Picks (a.test).',
        ),
        findsOneWidget,
      );
    });

    testWidgets('waits for what the store says of its settings, and is one '
        'question however often it is asked for, in the search', (
      tester,
    ) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      final hold = world.stage.catalog.keptHold = Completer();
      await pumpHub(tester, world.stage);
      await typeInSearch(tester, 'nimbus');
      await settle(tester);
      final install = hubStop('${rowStop(listedKey('b', 'x'))}.control');
      await _tap(tester, install);
      await _tap(tester, install);
      expect(hubStop('confirm.ok'), findsNothing);
      hold.complete();
      await settle(tester);
      expect(find.textContaining('comes back if you go back'), findsOneWidget);
      expect(hubStop('confirm.ok'), findsOneWidget);
    });

    testWidgets('waits for it in the detail too', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      final catalog = world.stage.catalog..homes[DetailWorld.x] = null;
      final hold = catalog.keptHold = Completer();
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_from('b')));
      await _tap(tester, hubStop(_from('b')));
      expect(hubStop('confirm.ok'), findsNothing);
      hold.complete();
      await settle(tester);
      expect(find.textContaining('comes back if you go back'), findsNothing);
      expect(hubStop('confirm.ok'), findsOneWidget);
    });

    testWidgets('of one whose source nobody knows is asked about without it', (
      tester,
    ) async {
      final world = DetailWorld(lists: {}, listedNowhere: true);
      await _pump(tester, world);
      await _open(tester);
      world.lists = {'b': '2'};
      world.tell();
      await settle(tester);
      await _tap(tester, hubStop(_from('b')));
      expect(
        find.text(
          'This installs version 2 from Nimbus Official (b.test) in place of '
          'the copy you have, and from then on its updates come from Nimbus '
          'Official (b.test) only.\n\n'
          "It isn't known which repository its settings are for, so the new copy "
          'may read them, passwords too. Install it only if you trust Nimbus '
          'Official (b.test).',
        ),
        findsOneWidget,
      );
    });
  });

  group('a removal', () {
    testWidgets('is asked about, and then it can be undone', (tester) async {
      final world = DetailWorld(from: 'a');
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_in('remove')));
      expect(find.text('Remove Nimbus Movies?'), findsOneWidget);
      expect(
        find.text(
          'Bookmarks from Nimbus Movies stay. What you set in it, passwords too, '
          'stays on this device until you delete it.',
        ),
        findsOneWidget,
      );
      expect(world.stage.catalog.uninstalled, isEmpty);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.uninstalled, [DetailWorld.x]);
      expect(_says(tester), ['Install']);
      expect(
        find.text('Install it again from Community Picks to undo that'),
        findsOneWidget,
      );
      await _tap(tester, hubStop(_in('install')));
      expect(_says(tester), ['Enabled', 'Remove']);
    });

    testWidgets('leaves what it stored: another repository\'s copy is asked '
        'about, in the detail and on its row in the search', (tester) async {
      final world = DetailWorld(lists: {'a': '1', 'b': '2'}, from: 'a');
      await pumpHub(tester, world.stage);
      await typeInSearch(tester, 'nimbus');
      await settle(tester);
      await _open(tester);
      await _tap(tester, hubStop(_in('remove')));
      await _tap(tester, hubStop('confirm.ok'));
      expect(_says(tester), ['Install', 'Install from Nimbus Official']);
      final asks = find.text(
        'This installs version 2 from Nimbus Official (b.test), and from then '
        'on its updates come from Nimbus Official (b.test) only.\n\n'
        'What the removed copy left on this device, passwords too, stays its '
        "own, and the new copy can't read it. Install it only if you trust "
        'Nimbus Official (b.test).',
      );
      await _tap(tester, hubStop(_from('b')));
      expect(asks, findsOneWidget);
      await _tap(tester, hubStop('confirm.cancel'));
      expect(asks, findsNothing);

      Navigator.of(tester.element(_detail)).pop();
      await settle(tester);
      await _tap(tester, hubStop('${rowStop(listedKey('b', 'x'))}.control'));
      expect(asks, findsOneWidget);
      expect(world.stage.catalog.installs, isEmpty);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.installs.single.repositoryUrl, addressOf('b'));
    });

    testWidgets('of a copy that isn\'t known to be from there is undone by no '
        'install: each is asked about', (tester) async {
      final world = DetailWorld(
        lists: {'a': '1', 'b': '2'},
        from: 'a',
        isOwn: false,
      );
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_in('remove')));
      await _tap(tester, hubStop('confirm.ok'));
      expect(_says(tester), [
        'Install from Community Picks',
        'Install from Nimbus Official',
      ]);
      expect(find.textContaining('to undo that'), findsNothing);
      await _tap(tester, hubStop(_from('a')));
      expect(
        find.textContaining("stays its own, and the new copy can't read it"),
        findsOneWidget,
      );
      expect(world.stage.catalog.installs, isEmpty);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.installs.single.repositoryUrl, addressOf('a'));
      expect(_says(tester), [
        'Enabled',
        'Install from Nimbus Official',
        'Remove',
      ]);
    });

    testWidgets('holds the switch, which says why and keeps the focus', (
      tester,
    ) async {
      final world = DetailWorld(from: 'a')..hold = Completer();
      await _pump(tester, world, preset: FormFactorPreset.desktop);
      await _openByKey(tester);
      await _tabTo(tester, 'enabled');
      NfRow row() => tester.widget<NfRow>(
        find.byWidgetPredicate(
          (widget) => widget is NfRow && widget.stopId == _in('enabled'),
        ),
      );
      expect(row().line, isNull);
      unawaited(
        hubControllerOf(tester, page: RepositoryPage).remove(DetailWorld.x),
      );
      await settle(tester);
      expect(row().line, 'Removing…');
      expectFocus(_in('enabled'));
      await _key(tester, LogicalKeyboardKey.enter);
      expect(world.stage.catalog.switched, isEmpty);
      world.hold!.complete();
      await settle(tester);
      expectFocus(_in('install'));
    });

    testWidgets('leaves settings that can be deleted, after a question, and '
        'only then', (tester) async {
      final world = DetailWorld(from: 'a');
      world.stage.catalog.keeping.add(DetailWorld.x);
      await _pump(tester, world);
      await _open(tester);
      expect(_says(tester), isNot(contains('Delete its settings')));
      await _tap(tester, hubStop(_in('remove')));
      await _tap(tester, hubStop('confirm.ok'));
      expect(_says(tester), ['Install', 'Delete its settings']);
      await _tap(tester, hubStop(_in('forget')));
      expect(world.stage.catalog.forgotten, isEmpty);
      expect(find.textContaining('passwords too'), findsOneWidget);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.forgotten, [DetailWorld.x]);
      expect(_says(tester), ['Install']);
      expect(find.text('Deleted the settings of Nimbus Movies'), findsOne);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
    });

    testWidgets(
      'of one that nobody lists any more makes no main button of what '
      'deletes its settings',
      (tester) async {
        final world = DetailWorld(from: 'a');
        world.stage.catalog.keeping.add(DetailWorld.x);
        await _pump(tester, world, preset: FormFactorPreset.desktop);
        await _openByKey(tester);
        await _tap(tester, hubStop(_in('remove')));
        await _tap(tester, hubStop('confirm.ok'));
        expect(_button(tester, 'install').style, NfButtonStyle.filled);
        world
          ..lists = const {}
          ..tell();
        await settle(tester);
        expect(_says(tester), ['Delete its settings']);
        expect(_button(tester, 'forget').style, NfButtonStyle.text);
        expect(_button(tester, 'forget').autofocus, isFalse);
      },
    );

    testWidgets('of one that left nothing offers nothing to delete', (
      tester,
    ) async {
      final world = DetailWorld(from: 'a');
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_in('remove')));
      await _tap(tester, hubStop('confirm.ok'));
      expect(_says(tester), ['Install']);
    });
  });

  group("a site's check", () {
    testWidgets('is shown by Verify, and what it stood before is done once it '
        'is passed, with the detail open', (tester) async {
      final world = DetailWorld(
        lists: {'a': '2'},
        from: 'a',
        failure: failureOf(
          ExtensionFailureKinds.update,
          CatalogFaultCode.needsPerson,
          host: 'a.test',
        ),
      );
      final passed = Completer<bool>();
      world.stage
        ..siteCheck('a.test', HostCheckState.needsPerson)
        ..checks.verifyAnswer = (_) => passed.future;
      await _pump(tester, world);
      await _open(tester);
      expect(_says(tester), ['Verify', 'Retry', 'Enabled', 'Remove']);
      await _tap(tester, hubStop(_in('verify')));
      expect(world.stage.checks.verifyCalls, ['a.test']);
      final isWanted = world.stage.checks.verifyWanted['a.test']!;
      expect(isWanted(), isTrue, reason: 'the detail covers no hub');
      world.stage.siteCheck('a.test', HostCheckState.opening);
      await settle(tester);
      expect(_button(tester, 'verify').busy, isTrue);
      world.stage.siteCheck('a.test', HostCheckState.cleared);
      passed.complete(true);
      await settle(tester);
      expect(world.stage.catalog.installs.single.repositoryUrl, addressOf('a'));
      expect(_says(tester), ['Enabled', 'Remove']);
      expect(find.text('Updated to v2'), findsWidgets);
    });

    testWidgets('that nobody can pass leaves Retry', (tester) async {
      final world = DetailWorld(
        lists: {'a': '2'},
        from: 'a',
        failure: failureOf(
          ExtensionFailureKinds.update,
          CatalogFaultCode.needsPerson,
          host: 'a.test',
        ),
      );
      world.stage.siteCheck('a.test', HostCheckState.needsPerson);
      await _pump(tester, world);
      await _open(tester);
      world.stage.siteCheck('a.test', HostCheckState.blocked);
      await settle(tester);
      expect(_says(tester), ['Retry', 'Enabled', 'Remove']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('that this browser is too old for opens the store, and Retry '
        'stands beside it', (tester) async {
      const store = MethodChannel('skystream/browser_update');
      final asked = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(store, (
        call,
      ) async {
        asked.add(call.method);
        return false;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          store,
          null,
        ),
      );
      final world = DetailWorld(
        lists: {'a': '2'},
        from: 'a',
        failure: failureOf(
          ExtensionFailureKinds.update,
          CatalogFaultCode.needsPerson,
          host: 'a.test',
        ),
      );
      world.stage.siteCheck('a.test', HostCheckState.outdated, canUpdate: true);
      await _pump(tester, world);
      // The row's own button too.
      await _tap(tester, find.text('Update WebView'));
      expect(asked, ['open']);
      await _open(tester);
      expect(_says(tester), ['Update WebView', 'Retry', 'Enabled', 'Remove']);
      await _tap(
        tester,
        find.descendant(of: _detail, matching: find.text('Update WebView')),
      );
      expect(asked, ['open', 'open']);
      expect(world.stage.catalog.installs, isEmpty);
      expect(_detail, findsOneWidget);
    });
  });

  testWidgets('a detail that slides out shows no other one', (tester) async {
    final world = DetailWorld(from: 'a');
    await _pump(tester, world, preset: FormFactorPreset.desktop);
    await _open(tester);
    Navigator.of(tester.element(_detail)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(_rowOf('z'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(
      [
        for (final one in _detail.evaluate())
          find
              .descendant(
                of: find.byElementPredicate((element) => element == one),
                matching: find.text('Zebra'),
              )
              .evaluate()
              .length,
      ],
      [0, 1],
    );
    await settle(tester);
    expect(_detail, findsOneWidget);
  });

  group('the focus', () {
    for (final (name, preset, size) in [
      ('a desktop', FormFactorPreset.desktop, null),
      ('a tablet', FormFactorPreset.tabletPortrait, null),
      ('a phone', FormFactorPreset.phonePortrait, const Size(360, 800)),
    ]) {
      testWidgets('stays in the detail from Install to Remove and back, on '
          '$name', (tester) async {
        final world = DetailWorld()..hold = Completer();
        await _pump(tester, world, preset: preset, size: size);
        await _openByKey(tester);
        // It starts on what its state asks for.
        expectFocus(_in('install'));
        await _key(tester, LogicalKeyboardKey.enter);
        expectFocus(_in('install'));
        expect(_button(tester, 'install').busy, isTrue);
        world.hold!.complete();
        await settle(tester);
        expectFocus(_in('enabled'));
        world.hold = Completer();
        await _tabTo(tester, 'remove');
        await _key(tester, LogicalKeyboardKey.enter);
        expectFocus('confirm.cancel');
        await _key(tester, LogicalKeyboardKey.tab);
        expectFocus('confirm.ok');
        await _key(tester, LogicalKeyboardKey.enter);
        expectFocus(_in('remove'));
        world.hold!.complete();
        await settle(tester);
        expectFocus(_in('install'));
      });
    }

    // The kit alone gives it to what takes the place of the one that went.
    for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
      testWidgets('goes back to the switch, and not on to Remove, when the '
          'repository it is on lists the extension no more, on '
          '${preset.name}', (tester) async {
        final world = DetailWorld(lists: {'a': '1', 'b': '1'}, from: 'a');
        await _pump(tester, world, preset: preset);
        if (preset == FormFactorPreset.tv) {
          await focusOn(tester, _stopOf(tester), page: RepositoryPage);
          await press(tester, 'O');
          await settle(tester);
          for (var i = 0; i < 6 && focusedStopId() != _from('b'); i++) {
            await press(tester, 'D');
          }
          expectFocus(_from('b'));
        } else {
          await _openByKey(tester);
          await _tabTo(tester, 'from.${tokenOf('b')}');
        }
        world
          ..lists = {'a': '1'}
          ..tell();
        await settle(tester);
        expect(_says(tester), [
          'Enabled',
          'Remove',
          if (preset == FormFactorPreset.tv) 'About this provider',
        ]);
        expectFocus(_in('enabled'));
      });
    }

    testWidgets('a held OK opens it on a TV, and presses nothing in it', (
      tester,
    ) async {
      final world = DetailWorld();
      await _pump(tester, world, preset: FormFactorPreset.tv);
      await focusOn(tester, _stopOf(tester), page: RepositoryPage);
      await hold(
        tester,
        'O',
        repeats: 20,
        initialDelay: const Duration(milliseconds: 400),
      );
      await settle(tester);
      expect(_detail, findsOneWidget);
      expectFocus(_in('install'));
      expect(world.stage.catalog.installs, isEmpty);
      await press(tester, 'O');
      await settle(tester);
      expect(world.stage.catalog.installs, hasLength(1));
      await press(tester, 'B');
      await settle(tester);
      expect(_detail, findsNothing);
      expectFocus(_stopOf(tester));
    });

    testWidgets('on a TV nothing cuts the sides of a button with the focus', (
      tester,
    ) async {
      final world = DetailWorld();
      await _pump(tester, world, preset: FormFactorPreset.tv);
      await focusOn(tester, _stopOf(tester), page: RepositoryPage);
      await press(tester, 'O');
      await settle(tester);
      expectFocus(_in('install'));
      Finder around(Type type) => find.descendant(
        of: _detail,
        matching: find.ancestor(
          of: hubStop(_in('install')),
          matching: find.byType(type),
        ),
      );
      // It scrolls between the head and the edge of the sheet, and is cut there.
      expect(
        tester
            .widget<SingleChildScrollView>(around(SingleChildScrollView))
            .clipBehavior,
        Clip.none,
      );
      final cuts = find.descendant(
        of: _detail,
        matching: find.ancestor(
          of: around(SingleChildScrollView),
          matching: find.byType(ClipRect),
        ),
      );
      expect(
        tester.widget<ClipRect>(cuts).clipper!.getClip(const Size(100, 50)),
        const Rect.fromLTRB(-100, 0, 200, 50),
      );
    });

    testWidgets('a pointer that opens it leaves none in it', (tester) async {
      final world = DetailWorld();
      await _pump(tester, world);
      await _open(tester);
      expect(focusedStopId(), isNot(startsWith(_group)));
    });

    final ways = <String, Future<void> Function(WidgetTester)>{
      'Close': (tester) async {
        await _tabTo(tester, 'close');
        await _key(tester, LogicalKeyboardKey.enter);
      },
      'Esc': (tester) async {
        // On Close the first Esc takes its tooltip, but for the app's own
        // shortcut, which isn't here.
        await _tabTo(
          tester,
          _says(tester).first == 'Install' ? 'install' : 'enabled',
        );
        await settle(tester);
        await _key(tester, LogicalKeyboardKey.escape);
      },
      'Back': (tester) => press(tester, 'B'),
      'a click beside it': (tester) async {
        await tester.tapAt(const Offset(20, 20));
        // The pointer hid it, and a key shows it again.
        await settle(tester);
        InputModalityScope.revealFocus(
          tester.element(find.byType(RepositoryPage)),
        );
      },
    };
    for (final MapEntry(key: way, value: leave) in ways.entries) {
      testWidgets('goes back to the row by $way', (tester) async {
        final world = DetailWorld(from: 'a');
        await _pump(tester, world, preset: FormFactorPreset.desktop);
        await _openByKey(tester);
        await leave(tester);
        await settle(tester);
        expect(_detail, findsNothing);
        expectFocus(_stopOf(tester));
      });

      testWidgets('goes to the next row by $way, when its own has gone', (
        tester,
      ) async {
        final world = DetailWorld(from: 'a');
        await _pump(tester, world, preset: FormFactorPreset.desktop);
        await _openByKey(tester);
        await _tabTo(tester, 'remove');
        await _key(tester, LogicalKeyboardKey.enter);
        await _key(tester, LogicalKeyboardKey.tab);
        await _key(tester, LogicalKeyboardKey.enter);
        expect(world.stage.catalog.uninstalled, hasLength(1));
        expect(_row, findsOneWidget, reason: 'it says so where it stands');
        // The end of a check that the person asked for has the rows anew.
        unawaited(hubControllerOf(tester, page: RepositoryPage).check());
        await settle(tester);
        world.stage.pass.end();
        await settle(tester);
        expect(_detail, findsOneWidget, reason: 'it stays');
        expect(_says(tester), ['Install']);
        expect(_row, findsNothing);
        await leave(tester);
        await settle(tester);
        expect(_detail, findsNothing);
        expectFocus(_stopOf(tester, 'z'));
      });
    }
  });

  group('the menu', () {
    testWidgets('has what the detail has, by a long press', (tester) async {
      final world = DetailWorld(lists: {'a': '2', 'b': '2'}, from: 'a');
      await _pump(tester, world);
      await tester.longPress(_row);
      await settle(tester);
      expect(_detail, findsNothing);
      for (final (at, says) in [
        'Update',
        'Switch off',
        'Install from Nimbus Official',
        'Remove',
      ].indexed) {
        expect(
          find.descendant(of: hubStop('menu.$at'), matching: find.text(says)),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('Remove'));
      await settle(tester);
      expect(find.text('Remove Nimbus Movies?'), findsOneWidget);
      await _tap(tester, hubStop('confirm.ok'));
      expect(world.stage.catalog.uninstalled, [DetailWorld.x]);
    });

    testWidgets('of one that was removed has its settings to delete', (
      tester,
    ) async {
      final world = DetailWorld(from: 'a');
      world.stage.catalog.keeping.add(DetailWorld.x);
      await _pump(tester, world);
      await tester.longPress(_row);
      await settle(tester);
      expect(find.text('Delete its settings'), findsNothing);
      await tester.tap(find.text('Remove'));
      await settle(tester);
      await _tap(tester, hubStop('confirm.ok'));
      await tester.longPress(_row);
      await settle(tester);
      expect(find.text('Install'), findsOneWidget);
      expect(find.text('Delete its settings'), findsOneWidget);
    });

    for (final (name, open) in [
      (
        'Shift+F10',
        (WidgetTester tester) async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.f10);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        },
      ),
      (
        'the Menu key',
        (WidgetTester tester) =>
            tester.sendKeyEvent(LogicalKeyboardKey.contextMenu),
      ),
    ]) {
      testWidgets('opens by $name, and gives the focus back', (tester) async {
        final world = DetailWorld(from: 'a');
        await _pump(tester, world, preset: FormFactorPreset.desktop);
        await focusOn(tester, _stopOf(tester), page: RepositoryPage);
        await open(tester);
        await settle(tester);
        expect(find.text('Switch off'), findsOneWidget);
        await _key(tester, LogicalKeyboardKey.escape);
        expectFocus(_stopOf(tester));
      });
    }
  });

  group('when an install ends', () {
    Future<_TabState> start(WidgetTester tester, DetailWorld world) async {
      final tab = GlobalKey<_TabState>();
      await _pump(tester, world, page: _Tab(key: tab));
      await _tap(tester, hubStop('${_stopOf(tester)}.control'));
      expect(world.stage.catalog.begun, hasLength(1));
      return tab.currentState!;
    }

    testWidgets('with the page open, its row says it, and no toast', (
      tester,
    ) async {
      final world = DetailWorld()..hold = Completer();
      await start(tester, world);
      world.hold!.complete();
      await settle(tester);
      expect(_rowSays(tester), contains('Installed'));
      expect(find.text('Installed Nimbus Movies'), findsNothing);
    });

    testWidgets("with the app's tab switched, a toast says it, once", (
      tester,
    ) async {
      final world = DetailWorld()..hold = Completer();
      (await start(tester, world)).show(false);
      await tester.pump();
      world.hold!.complete();
      await settle(tester);
      expect(find.text('Installed Nimbus Movies'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(find.text('Installed Nimbus Movies'), findsNothing);
    });

    testWidgets('with the page left, a toast says why it failed, without what '
        'has no room there', (tester) async {
      final world = DetailWorld()
        ..hold = Completer()
        ..error = const CatalogUnreachable(
          system: ExtensionSystem.skystream,
          subject: githubFileServer,
          code: CatalogFaultCode.noConnection,
          host: githubFileServer,
        );
      (await start(tester, world)).leave();
      await tester.pump();
      world.hold!.complete();
      await settle(tester);
      expect(find.text("Couldn't install Nimbus Movies"), findsOneWidget);
      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(find.textContaining('GitHub proxy'), findsNothing);
      expect(
        tester.binding.rootElement!.toStringDeep(),
        isNot(contains('k3y7q2m9x')),
      );
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
    });

    testWidgets('that failed, the row keeps it when the page is opened again', (
      tester,
    ) async {
      final world = DetailWorld()..error = _down('a');
      final tab = GlobalKey<_TabState>();
      await _pump(tester, world, page: _Tab(key: tab));
      await _tap(tester, hubStop('${_stopOf(tester)}.control'));
      expect(_rowSays(tester), contains("Couldn't install"));
      world.error = null;
      await _open(tester);
      expect(_says(tester), ['Retry']);
      await _tap(tester, hubStop(_in('again')));
      expect(world.stage.catalog.installs, hasLength(2));
      expect(_says(tester), ['Enabled', 'Remove']);
    });
  });

  group('for everybody', () {
    testWidgets('a screen reader hears its name, what is under way and why the '
        'rest waits', (tester) async {
      final handle = tester.ensureSemantics();
      final world = DetailWorld(lists: {'a': '1', 'b': '1'})
        ..hold = Completer();
      await _pump(tester, world);
      await _open(tester);
      final title = tester.getSemantics(
        find.descendant(of: _detail, matching: find.text('Nimbus Movies')),
      );
      expect(title, isSemantics(isHeader: true, namesRoute: true));
      expect(title.headingLevel, 1);
      await _tap(tester, hubStop(_in('install')));
      expect(
        tester.getSemantics(hubStop(_in('install'))),
        isSemantics(label: 'Installing…', isLiveRegion: true),
      );
      expect(
        tester.getSemantics(hubStop(_from('b'))),
        isSemantics(label: 'Install from Nimbus Official, Installing…'),
      );
      world.hold!.complete();
      await settle(tester);
      expect(
        tester.getSemantics(
          find.descendant(of: _detail, matching: find.text('Installed')),
        ),
        isSemantics(label: 'Installed', isLiveRegion: true),
      );
      handle.dispose();
    });

    for (final (name, size, locale, scale) in [
      ('a small phone', const Size(360, 800), null, 1.0),
      ('a small phone at 200 %', const Size(360, 640), null, 2.0),
      ('a small phone at 200 % in Kannada', const Size(360, 640), 'kn', 2.0),
      ('a small phone at 200 % in Hindi', const Size(360, 640), 'hi', 2.0),
      ('a small phone from right to left', const Size(360, 800), 'ar', 1.0),
    ]) {
      testWidgets('nothing is cut off, and every target is 48 dp, on $name', (
        tester,
      ) async {
        final world = DetailWorld(
          lists: {'a': '2', 'b': '2'},
          from: 'a',
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.timeout,
            host: 'a.test',
          ),
        );
        await _pump(
          tester,
          world,
          size: size,
          textScale: scale,
          locale: locale == null ? null : Locale(locale),
        );
        await _open(tester);
        expect(tester.takeException(), isNull);
        for (final id in ['close', 'again', 'enabled', 'remove']) {
          final stop = hubStop(_in(id));
          await tester.ensureVisible(stop);
          await tester.pump();
          final box = tester.getSize(stop);
          expect(box.height, greaterThanOrEqualTo(48), reason: id);
          expect(box.width, greaterThanOrEqualTo(48), reason: id);
        }
        final whole = find.descendant(
          of: _detail,
          matching: find.textContaining('Nimbus Official'),
        );
        expect(whole, findsWidgets);
        for (final element in whole.evaluate()) {
          final words = element.findRenderObject();
          if (words is RenderParagraph) {
            expect(words.didExceedMaxLines, isFalse, reason: '${words.text}');
          }
        }
        // The sheet leaves some of the page to see and to tap.
        expect(
          tester.getSize(_detail).height,
          lessThanOrEqualTo(size.height * 0.9),
        );
      });
    }

    testWidgets('no address is in it, in a label or in a stop', (tester) async {
      final handle = tester.ensureSemantics();
      final world = DetailWorld(lists: {'a': '2', 'b': '2'}, from: 'a')
        ..error = _down('a');
      await _pump(tester, world);
      await _open(tester);
      await _tap(tester, hubStop(_in('update')));
      final tree = tester.binding.rootElement!.toStringDeep();
      final spoken = tester
          .binding
          .renderViews
          .first
          .owner!
          .semanticsOwner!
          .rootSemanticsNode!
          .toStringDeep();
      for (final said in [tree, spoken, world.stage.log.join('\n')]) {
        expect(said, isNot(contains('k3y7q2m9x')));
        expect(said, isNot(contains('repo.json')));
      }
      handle.dispose();
    });
  });

  group('the pictures', () {
    for (final (where, preset, size) in [
      ('phone', FormFactorPreset.phonePortrait, const Size(360, 800)),
      ('tablet', FormFactorPreset.tabletPortrait, const Size(800, 1280)),
      ('desktop', FormFactorPreset.desktop, const Size(1440, 900)),
    ]) {
      for (final (what, worldOf) in [
        (
          'failed',
          () => DetailWorld(
            lists: {'a': '2', 'b': '2'},
            from: 'a',
            failure: failureOf(
              ExtensionFailureKinds.update,
              CatalogFaultCode.timeout,
              host: 'a.test',
            ),
          ),
        ),
        ('newer', () => DetailWorld(lists: {'a': '2'}, from: 'a')),
        ('install', () => DetailWorld(lists: {'a': '1', 'b': '1'})),
        ('unlisted', () => DetailWorld(lists: {}, listedNowhere: true)),
      ]) {
        testWidgets('$what on a $where', (tester) async {
          final world = worldOf();
          await _pump(tester, world, preset: preset, size: size);
          await _open(tester);
          expect(tester.takeException(), isNull);
          await takePicture(tester, 'detail-$where-$what');
        });
      }
    }

    for (final (name, locale, scale) in [
      ('hi', 'hi', 1.0),
      ('kn', 'kn', 1.0),
      ('ar', 'ar', 1.0),
      ('large', 'en', 2.0),
    ]) {
      testWidgets('on a phone, $name', (tester) async {
        final world = DetailWorld(
          lists: {'a': '2', 'b': '2'},
          from: 'a',
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.timeout,
            host: 'a.test',
          ),
        );
        await _pump(
          tester,
          world,
          size: const Size(360, 800),
          locale: Locale(locale),
          textScale: scale,
        );
        await _open(tester);
        await takePicture(tester, 'detail-phone-failed-$name');
      });
    }

    testWidgets('on a phone, at work, removed and asked', (tester) async {
      final world = DetailWorld(lists: {'a': '2', 'b': '2'}, from: 'a')
        ..hold = Completer();
      world.stage.catalog.keeping.add(DetailWorld.x);
      await _pump(tester, world, size: const Size(360, 800));
      await _open(tester);
      await _tap(tester, hubStop(_in('update')));
      await takePicture(tester, 'detail-phone-work');
      world.hold!.complete();
      await settle(tester);
      await takePicture(tester, 'detail-phone-updated');
      await _tap(tester, hubStop(_from('b')));
      await takePicture(tester, 'detail-phone-swap');
      await _tap(tester, hubStop('confirm.cancel'));
      await _tap(tester, hubStop(_in('remove')));
      await takePicture(tester, 'detail-phone-remove');
      await _tap(tester, hubStop('confirm.ok'));
      await takePicture(tester, 'detail-phone-removed');
    });
  });
}
