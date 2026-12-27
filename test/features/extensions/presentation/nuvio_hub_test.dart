// Nuvio's hub (plan 6G, 6G-2) and the pages under it, of all that is on and of a
// repository: a scraper's row and its switch, the marks, Test,
// the page of a repository with "Turn all on" and "Turn all off", what a check
// changed and what a removal says. Every scraper, site and address is made up.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        CatalogListChange,
        CatalogUnexpected,
        NuvioSavedSettings,
        NuvioSettingsState,
        ShelfFailure,
        ShelfItem,
        ShelfMark;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press, stopNode;
import 'package:skystream/common/extensions/extension_updates.dart'
    show extensionUpdatesProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionHubPage, RepositoryPage;
import 'package:skystream/features/extensions/presentation/extension_detail.dart';
import 'package:skystream/features/extensions/presentation/extension_form.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/settings_frame.dart' show settingsPageAt;
import '../domain/support/hub_shelf.dart'
    show addressOf, faultOf, repositoryOf, tokenOf;
import '../support/detail_world.dart' show settle;
import '../support/extension_page_fakes.dart' show packageView, repoView;
import '../support/hub_fakes.dart' show hubSafeStart;
import '../support/hub_pump.dart' show hubStop, typeInSearch;
import '../support/nuvio_form_stage.dart' show NuvioFormStage, keptHidden;
import '../support/scraper_page.dart';
import '../support/scraper_stage.dart';

final _l10n = AppLocalizationsEn();
final _texts = HubTexts.of(_l10n, HubSystem.nuvio);

final _a = scraperId('a');
final _b = scraperId('b');

/// `Alpha` with what a scraper can say of itself, `Beta`, `Gamma`, and `Delta`
/// that this device can't run.
Map<String, List<ShelfItem>> _lists() => {
  'orbit': [
    scraperOf(
      'a',
      title: 'Alpha',
      languages: ['en'],
      types: ['movie', 'tv'],
      formats: ['mp4', 'mkv'],
      description: 'Films from a made-up place',
      marks: {ShelfMark.limited},
    ),
    scraperOf('b', title: 'Beta', marks: {ShelfMark.offByDefault}),
    scraperOf('c', title: 'Gamma'),
    scraperOf('d', title: 'Delta', marks: {ShelfMark.notHere}),
  ],
};

ScraperPage _page(WidgetTester tester, {Set<String> on = const {'a', 'b'}}) =>
    ScraperPage(
      tester,
      ScraperStage(_lists(), on: {for (final name in on) scraperId(name)}),
    );

ShelfFailure _failure({int attempts = 1}) => ShelfFailure(
  kind: ExtensionFailureKinds.load,
  fault: faultOf(CatalogFaultCode.hung),
  attempts: attempts,
);

bool _takesFocus(String stop) => stopNode(stop)?.canRequestFocus ?? false;

NfButton _button(WidgetTester tester, String stop) => tester.widget<NfButton>(
  find.byWidgetPredicate((one) => one is NfButton && one.stopId == stop),
);

const _test = '${ScraperPage.detail}.test';

/// The hub's row that opens the page of all that is on.
const _enabled = '${ScraperPage.group}.${ScraperPage.enabled}.open';

/// Presses [action] in the "…" menu of the page of `orbit`.
Future<void> _choose(ScraperPage page, String action) async {
  await page.tap('${ScraperPage.orbit}.options');
  await page.tester.tap(find.text(action));
  await settle(page.tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("Settings opens Nuvio's hub", (tester) async {
    final page = _page(tester);
    await page.open(body: settingsPageAt('nuvio'));
    expect(
      tester.widget<ExtensionHubPage>(find.byType(ExtensionHubPage)).hub,
      HubSystem.nuvio,
    );
    expect(hubStop('settings-nuvio.switch'), findsOneWidget);
    expect(hubStop(_enabled), findsOneWidget);
  });

  group('a row', () {
    testWidgets("says that its repository couldn't be checked", (tester) async {
      final stage = ScraperStage(
        _lists(),
        on: {_a},
        make: (name, items) => repositoryOf(
          name,
          items: items,
          checkedAt: DateTime(2026, 12, 20),
          fault: faultOf(CatalogFaultCode.serverError),
        ),
      );
      final page = ScraperPage(tester, stage);
      await page.open(page: ScraperPage.enabled);
      expect(
        page.part(page.onRow('a'), 'line'),
        contains(_l10n.extNotCheckedNow),
      );
    });

    testWidgets('says where it is from and what it is, and ends in its '
        'switch', (tester) async {
      final page = _page(tester);
      await page.open();
      expect(page.part(_enabled, 'name'), 'Enabled');
      expect(page.part(_enabled, 'line'), '2 scrapers');
      expect(page.part(page.repositoryRow(), 'line'), '2 of 4 on');
      expect(page.says, isNot(contains('provider')));

      await page.go(ScraperPage.enabled);
      final row = page.onRow('a');
      expect(page.part(row, 'name'), contains('Alpha'));
      expect(page.part(row, 'line'), 'orbit · Movies · Series · EN · mp4, mkv');
      expect(page.part(row, 'note'), 'Films from a made-up place');
      expect(page.isOn(row), isTrue);
      expect(find.text('LIMITED'), findsOneWidget);
      expect(find.text('OFF BY DEFAULT'), findsOneWidget);
      // What is off stands on its repository's page.
      expect(hubStop(page.onRow('b')), findsOneWidget);
      expect(hubStop(page.onRow('c')), findsNothing);
      expect(page.says, isNot(contains('provider')));
    });

    for (final (where, isOwn) in [
      (ScraperPage.enabled, false),
      ('orbit', true),
    ]) {
      testWidgets(
        'flips under the finger, stays where it is, and opens '
        'nothing, on the page of ${isOwn ? 'its repository' : 'what is on'}',
        (tester) async {
          final page = _page(tester);
          await page.open(page: where);
          final row = isOwn ? page.own('a') : page.onRow('a');

          /// The repository's own page counts them.
          void count(int on) {
            if (isOwn) expect(page.says, contains('$on of 4 on'));
          }

          count(2);
          final top = tester.getTopLeft(hubStop(row));
          final passes = page.stage.hub.passes.length;
          page.stage.hold = Completer();
          await tester.tap(hubStop(page.toggle(row)));
          await tester.pump();
          expect(page.isOn(row), isFalse);
          page.stage.hold!.complete();
          await settle(tester);
          count(1);
          expect(page.stage.hub.catalog.switched, [
            (plugin: _a, enabled: false),
          ]);
          expect(page.isOn(row), isFalse);
          expect(tester.getTopLeft(hubStop(row)), top);
          expect(find.byType(ExtensionDetail), findsNothing);
          expect(page.stage.hub.passes, hasLength(passes));

          page.stage.hold = null;
          await page.tap(page.toggle(row));
          expect(page.isOn(row), isTrue);
          count(2);
          expect(tester.getTopLeft(hubStop(row)), top);
        },
      );
    }

    testWidgets('goes back when its switch could not be written, and says '
        'why', (tester) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      page.stage.switchError = CatalogUnexpected(
        system: ExtensionSystem.nuvio,
        subject: 'a',
        cause: StateError('made up'),
      );
      await page.tap(page.toggle(page.onRow('a')));
      expect(page.isOn(page.onRow('a')), isTrue);
      expect(page.says, contains(_l10n.catalogErrorUnexpected));
    });

    testWidgets('is two stops, and a key switches it', (tester) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled, preset: FormFactorPreset.tv);
      final row = page.onRow('a');
      FocusEngine.of(tester.element(hubStop(row)))
          .focusStop(FocusMemory.routeKeyOf(tester.element(hubStop(row))), row);
      await tester.pump();
      expectFocus(row);
      await press(tester, 'R');
      expectFocus(page.toggle(row));
      await press(tester, 'O');
      await settle(tester);
      expect(page.isOn(row), isFalse);
      expectFocus(page.toggle(row));
      await press(tester, 'D');
      expect(focusedStopId(), startsWith(page.onRow('b')));
    });

    testWidgets('is a button to a screen reader, and its control a switch that '
        'names it', (tester) async {
      final handle = tester.ensureSemantics();
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      expect(
        tester.getSemantics(hubStop(page.toggle(page.onRow('a')))),
        isSemantics(
          label: 'Alpha',
          hasToggledState: true,
          isToggled: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('while Nuvio is off', () {
    testWidgets("a scraper's own switch works, and the page says that updates "
        'pause', (tester) async {
      final page = _page(tester);
      await page.open(isOn: false);
      expect(page.status, 'Updates pause while Nuvio is off');
      await page.go(ScraperPage.enabled);
      expect(page.says, contains(_l10n.extensionSystemOff('Nuvio')));
      final control = page.toggle(page.onRow('a'));
      expect(_takesFocus(control), isTrue);
      await page.tap(control);
      expect(page.isOn(page.onRow('a')), isFalse);
      expect(page.stage.hub.catalog.switched, [(plugin: _a, enabled: false)]);
    });

    testWidgets('Test rests and "Turn all on" too, and "Turn all off" '
        'works', (tester) async {
      final page = _page(tester);
      await page.open(isOn: false, page: 'orbit', size: const Size(1200, 800));
      await page.openDetail(page.own('a'));
      expect(_button(tester, _test).onPressed, isNull);
      expect(page.says, contains(_l10n.extensionSystemOff('Nuvio')));
      unawaited(page.controller.test(_a));
      await settle(tester);
      expect(page.stage.tests, isEmpty);
      await page.tap('${ScraperPage.detail}.close');

      expect(
        _button(tester, '${ScraperPage.orbit}.install-all').onPressed,
        isNull,
      );
      expect(
        await page.controller.setAllEnabled(tokenOf('orbit'), true),
        isNull,
      );
      expect(page.stage.switchedAll, isEmpty);
      await _choose(page, _l10n.extTurnAllOff);
      expect(page.stage.on, isEmpty);
      expect(find.text('2 scrapers switched off'), findsOneWidget);
    });
  });

  group('a mark', () {
    testWidgets('has a sentence in the detail', (tester) async {
      for (final (name, badge, means) in [
        ('a', _l10n.extBadgeLimited, _l10n.extMarkLimited),
        ('b', _l10n.extBadgeOffByDefault, _l10n.extMarkOffByDefault),
        ('d', _l10n.extBadgeNotHere, _l10n.extMarkNotHere),
      ]) {
        final page = _page(tester);
        await page.open(page: 'orbit');
        await page.openDetail(page.own(name));
        final detail = find.byType(ExtensionDetail);
        for (final text in [badge.toUpperCase(), means]) {
          expect(
            find.descendant(of: detail, matching: find.text(text)),
            findsOneWidget,
            reason: text,
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('of what can not run here leaves its switch without a use, in '
        'the row and in the detail', (tester) async {
      final page = _page(tester, on: {'a', 'd'});
      await page.open(page: 'orbit');
      final row = page.own('d');
      expect(page.isOn(row), isFalse);
      expect(_takesFocus(page.toggle(row)), isFalse);
      // A press on it is a press on the row's end, and switches nothing.
      await tester.ensureVisible(hubStop(row));
      await tester.tap(hubStop(page.toggle(row)), warnIfMissed: false);
      await settle(tester);
      expect(page.stage.hub.catalog.switched, isEmpty);
      if (find.byType(ExtensionDetail).evaluate().isEmpty) {
        await page.openDetail(row);
      }
      expect(hubStop(_test), findsNothing);
      expect(_takesFocus('${ScraperPage.detail}.enabled'), isFalse);
      expect(page.says, contains('1 of 4 on'));
    });
  });

  group('Test', () {
    testWidgets('runs until it is cancelled, by the same button', (
      tester,
    ) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      await page.openDetail(page.onRow('a'));
      expect(_button(tester, _test).label, 'Test');
      await page.tap(_test);
      expect(page.stage.tests.single.id, _a);
      expect(_button(tester, _test).label, _l10n.cancel);
      expect(page.part(page.onRow('a'), 'note'), _l10n.extTesting);
      await page.tap(_test);
      expect(page.stage.tests.single.scope.isCancelled, isTrue);
      expect(_button(tester, _test).label, 'Test');
      expect(page.part(page.onRow('a'), 'note'), 'Films from a made-up place');
    });

    for (final (what, test, row, more) in <(String, HubTest, String, String?)>[
      (
        'what it found',
        const HubTestGave(8, height: 1080),
        '8 sources · up to 1080p',
        null,
      ),
      (
        'that it found nothing',
        const HubTestNone(),
        _l10n.extTestNone,
        _l10n.extTestNoneWhy,
      ),
      (
        'its own words',
        HubTestFailed(
          faultOf(CatalogFaultCode.loadFailed),
          words: 'x is not defined',
        ),
        'The test failed: x is not defined',
        'x is not defined',
      ),
      (
        'that it took too long',
        HubTestFailed(faultOf(CatalogFaultCode.timeout)),
        HubTexts.firstSentence(
          _texts.reason(faultOf(CatalogFaultCode.timeout)),
        ),
        _l10n.extTestFailed,
      ),
      (
        'that its password is missing',
        const HubTestLocked(),
        _l10n.extPasswordMissing,
        _l10n.extPasswordMissingWhy,
      ),
      (
        "that its password can't be read just now",
        const HubTestLocked(isLost: false),
        _l10n.extFormPasswordShut,
        _l10n.extFormPasswordShut,
      ),
      (
        'beside which one it can not run',
        const HubTestBeside('Zeta'),
        "Can't run beside Zeta",
        _l10n.extLeftOutWhy,
      ),
    ]) {
      testWidgets('says $what, in the row and in the detail', (tester) async {
        final page = _page(tester, on: {'b'});
        // One that is off can be tried as well.
        await page.open(page: 'orbit');
        final stop = page.own('a');
        await page.openDetail(stop);
        await page.tap(_test);
        page.stage.tests.single.end(test);
        await settle(tester);
        expect(page.part(stop, 'note'), startsWith(row));
        final detail = find.byType(ExtensionDetail);
        expect(detail, findsOneWidget);
        if (more != null) {
          expect(
            find.descendant(of: detail, matching: find.text(more)),
            findsOneWidget,
          );
        }
        // Only a password that is lost has to be typed again.
        expect(
          find.text(_l10n.extPasswordMissingWhy),
          more == _l10n.extPasswordMissingWhy ? findsOneWidget : findsNothing,
        );
        // It is off as it was, and can be tried again.
        expect(page.stage.on, {_b});
        expect(_button(tester, _test).onPressed, isNotNull);
      });
    }

    testWidgets('ends when the person leaves, and nothing is said then or as '
        'they come back', (tester) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      await page.openDetail(page.onRow('a'));
      await page.tap(_test);
      final test = page.stage.tests.single;
      final container = page.container;
      // Keeps the hub's state, as Settings does for a while.
      final kept = container.listen(
        hubControllerProvider(HubSystem.nuvio),
        (_, _) {},
      );
      addTearDown(kept.close);
      expect(test.scope.isCancelled, isFalse);

      final own = tester.element(find.byType(RepositoryPage));
      Navigator.of(own, rootNavigator: true).popUntil((route) => route.isFirst);
      await settle(tester);
      // The detail alone was closed: it runs on.
      expect(test.scope.isCancelled, isFalse);
      expect(page.part(page.onRow('a'), 'note'), _l10n.extTesting);

      await page.leave();
      expect(test.scope.isCancelled, isTrue);
      await page.come();
      expect(page.part(page.onRow('a'), 'note'), 'Films from a made-up place');
      expect(find.byType(NfToast), findsNothing);
    });

    testWidgets("runs on while a site's check lies over the page", (
      tester,
    ) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled, preset: FormFactorPreset.tv);
      unawaited(page.controller.test(_a));
      await settle(tester);
      final over = tester.element(find.byType(RepositoryPage));
      unawaited(
        showDialog<void>(
          context: over,
          builder: (_) => const Dialog(child: Text('the check of a site')),
        ),
      );
      await settle(tester);
      expect(page.stage.tests.single.scope.isCancelled, isFalse);
      page.stage.hub.siteCheck(
        'films.test',
        HostCheckState.needsPerson,
        met: {'nuvio:${_a.id}'},
      );
      await settle(tester);
      Navigator.of(over, rootNavigator: true).pop();
      await settle(tester);
      expect(page.stage.tests.single.scope.isCancelled, isFalse);
      // Its button is Verify meanwhile, as on every row.
      expect(
        find.descendant(
          of: hubStop(page.control(page.onRow('a'))),
          matching: find.text(_l10n.clearanceVerify),
        ),
        findsOneWidget,
      );
      page.stage.tests.single.end(const HubTestGave(2));
      page.stage.hub.siteCheck(
        'films.test',
        HostCheckState.cleared,
        met: {'nuvio:${_a.id}'},
      );
      await settle(tester);
      expect(page.part(page.onRow('a'), 'note'), '2 sources');
      expect(page.isOn(page.onRow('a')), isTrue);
    });

    testWidgets('stops as Nuvio is switched off', (tester) async {
      final page = _page(tester);
      await page.open();
      unawaited(page.controller.test(_a));
      await settle(tester);
      await page.tap('${ScraperPage.group}.switch');
      expect(page.stage.tests.single.scope.isCancelled, isTrue);
      await page.go(ScraperPage.enabled);
      expect(page.part(page.onRow('a'), 'note'), 'Films from a made-up place');
    });
  });

  group('what a test gave', () {
    const own = 'Films from a made-up place';

    void site(ScraperPage page, HostCheckState state, [String names = 'a']) =>
        page.stage.hub.siteCheck(
          'films.test',
          state,
          met: {
            for (final name in names.split('')) 'nuvio:${scraperId(name).id}',
          },
        );

    testWidgets("before its site's check was passed is tried again by Verify", (
      tester,
    ) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      await page.endPasses();
      final row = page.onRow('a');
      await page.tries('a', const HubTestNone());
      expect(page.part(row, 'note'), startsWith(_l10n.extTestNone));
      site(page, HostCheckState.needsPerson);
      await settle(tester);
      page.stage.hub.checks.verifyAnswer = (_) async {
        site(page, HostCheckState.cleared);
        return true;
      };
      await page.tap(page.control(row));
      expect(page.stage.tests, hasLength(2));
      expect(page.part(row, 'note'), _l10n.extTesting);
      page.stage.tests.last.end(const HubTestGave(3));
      await settle(tester);
      expect(page.part(row, 'note'), '3 sources');
    });

    testWidgets(
      'is no longer said once the check was passed elsewhere, but for '
      'the sources it had',
      (tester) async {
        final page = _page(tester);
        await page.open(page: ScraperPage.enabled);
        await page.tries('a', const HubTestNone());
        await page.tries('b', const HubTestGave(2));
        site(page, HostCheckState.needsPerson, 'ab');
        await settle(tester);
        site(page, HostCheckState.cleared, 'ab');
        await settle(tester);
        expect(page.part(page.onRow('a'), 'note'), own);
        expect(page.part(page.onRow('b'), 'note'), '2 sources');
        expect(page.stage.tests, hasLength(2));
      },
    );

    testWidgets('is no longer said that another stands in its way, once one of '
        'them is switched', (tester) async {
      final page = _page(tester, on: {'b'});
      await page.open(page: 'orbit');
      await page.tries('a', const HubTestBeside('Beta'));
      expect(
        page.part(page.own('a'), 'note'),
        startsWith("Can't run beside Beta"),
      );
      await page.tap(page.toggle(page.own('b')));
      expect(page.part(page.own('a'), 'note'), isNot(contains('beside')));
    });

    testWidgets('is of the version that was tried', (tester) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      await page.tries('a', HubTestFailed(faultOf(CatalogFaultCode.hung)));
      final row = page.onRow('a');
      expect(page.part(row, 'note'), startsWith('It stopped answering'));
      // A list that says the same again takes nothing of it away.
      page.stage.lists('orbit', _lists()['orbit']!);
      await settle(tester);
      expect(page.part(row, 'note'), startsWith('It stopped answering'));
      page.stage.lists('orbit', [
        scraperOf('a', title: 'Alpha', version: '1.1', description: own),
        ..._lists()['orbit']!.skip(1),
      ]);
      await settle(tester);
      expect(page.part(row, 'note'), own);
    });

    for (final worksFirst in [true, false]) {
      testWidgets('is older than the same failure once more, after it worked '
          '${worksFirst ? 'before' : 'after'} the test ended', (tester) async {
        final page = _page(tester);
        page.stage
          ..failures = {_a: _failure()}
          ..shelve();
        await page.open(page: ScraperPage.enabled);
        unawaited(page.controller.test(_a));
        await settle(tester);
        Future<void> works() async {
          page.stage
            ..failures = const {}
            ..shelve();
          await settle(tester);
        }

        if (worksFirst) await works();
        page.stage.tests.single.end(const HubTestGave(8));
        await settle(tester);
        expect(page.part(page.onRow('a'), 'note'), '8 sources');
        if (!worksFirst) await works();
        page.stage
          ..failures = {_a: _failure()}
          ..shelve();
        await settle(tester);
        expect(
          page.part(page.onRow('a'), 'note'),
          isNot(contains('8 sources')),
        );
      });
    }

    testWidgets('is of the settings it was run with: one that runs as others '
        'are saved ends', (tester) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      void save() => page.container
          .read(hubWorksProvider(ExtensionSystem.nuvio).notifier)
          .saved(_a);
      unawaited(page.controller.test(_a));
      await settle(tester);
      save();
      await settle(tester);
      expect(page.stage.tests.single.scope.isCancelled, isTrue);
      expect(page.part(page.onRow('a'), 'note'), isNot(_l10n.extTesting));

      await page.tries('a', const HubTestGave(2));
      expect(page.part(page.onRow('a'), 'note'), '2 sources');
      save();
      await settle(tester);
      expect(page.part(page.onRow('a'), 'note'), isNot('2 sources'));
    });

    testWidgets(
      'a save forgets the test of its namesakes too, whose settings may '
      'be the same',
      (tester) async {
        final twin = scraperId('a', repository: 'nova');
        final page = ScraperPage(
          tester,
          ScraperStage(
            {
              ..._lists(),
              'nova': [scraperOf('a', repository: 'nova')],
            },
            on: {_a, _b, twin},
          ),
        );
        await page.open(page: ScraperPage.enabled);
        for (final id in [_a, _b, twin]) {
          unawaited(page.controller.test(id));
          page.stage.tests.last.end(const HubTestGave(2));
          await settle(tester);
        }
        Iterable<String> tested() => [
          for (final row in [
            page.onRow('a'),
            page.onRow('b'),
            page.onRow('a', repository: 'nova'),
          ])
            if (page.part(row, 'note') == '2 sources') row,
        ];
        expect(tested(), hasLength(3));
        page.container
            .read(hubWorksProvider(ExtensionSystem.nuvio).notifier)
            .saved(_a);
        await settle(tester);
        expect(tested(), [page.onRow('b')]);
      },
    );

    testWidgets('goes with its repository, and a test that runs ends', (
      tester,
    ) async {
      final page = _page(tester);
      await page.open(page: 'orbit');
      await page.tries('b', const HubTestNone());
      unawaited(page.controller.test(_a));
      await settle(tester);
      await page.tap('${ScraperPage.orbit}.options');
      await tester.tap(find.text(_l10n.cloudStreamRemove));
      await settle(tester);
      await tester.tap(find.text(_l10n.cloudStreamRemove).last);
      await settle(tester);
      expect(page.stage.tests.last.scope.isCancelled, isTrue);

      // The same repository, added once more in this visit.
      page.stage.lists('orbit', _lists()['orbit']!);
      await settle(tester);
      await page.tap('${ScraperPage.group}.${tokenOf('orbit')}.open');
      expect(page.part(page.own('a'), 'note'), isNot(_l10n.extTesting));
      expect(
        page.part(page.own('b'), 'note'),
        isNot(startsWith(_l10n.extTestNone)),
      );
    });
  });

  group('the page of a repository', () {
    final turnOn = '${ScraperPage.orbit}.install-all';
    final turnOff = '${ScraperPage.orbit}.turn-all-off';

    testWidgets('has what is off among what is on, and turns all on in one '
        'step', (tester) async {
      final page = _page(tester, on: {'b'});
      await page.open(page: 'orbit', size: const Size(1200, 800));
      expect(page.says, contains('1 of 4 on'));
      final names = ['a', 'b', 'c', 'd'];
      List<Offset> places() => [
        for (final name in names) tester.getTopLeft(hubStop(page.own(name))),
      ];
      final stood = places();
      expect(
        [for (final at in stood) at.dy],
        [for (final at in stood) at.dy]..sort(),
        reason: 'as the shelf lists them, and not what is on first',
      );

      await page.tap(turnOn);
      expect(page.stage.switchedAll, [
        (url: addressOf('orbit'), enabled: true),
      ]);
      expect(find.text('2 scrapers switched on'), findsOneWidget);
      expect(page.stage.on, {_a, _b, scraperId('c')});
      expect(places(), stood);
      expect(page.isOn(page.own('a')), isTrue);
      expect(page.says, contains('3 of 4 on'));
      // Only what can't run here is left.
      expect(_button(tester, turnOn).onPressed, isNull);

      // One toast at a time.
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      await _choose(page, _l10n.extTurnAllOff);
      expect(page.stage.on, isEmpty);
      expect(find.text('3 scrapers switched off'), findsOneWidget);
      expect(_button(tester, turnOn).onPressed, isNotNull);
      expect(places(), stood);
      expect(page.says, isNot(contains('of 4 on')));
      await page.tap('${ScraperPage.orbit}.options');
      expect(find.text(_l10n.extTurnAllOff), findsNothing);
    });

    testWidgets('keeps the focus on "Turn all on" as nothing is left to turn '
        'on', (tester) async {
      final page = _page(tester, on: const {});
      await page.open(page: 'orbit', preset: FormFactorPreset.tv);
      final head = tester.element(hubStop(turnOn));
      FocusEngine.of(head).focusStop(FocusMemory.routeKeyOf(head), turnOn);
      await tester.pump();
      expectFocus(turnOn);
      await press(tester, 'O');
      await settle(tester);
      expect(page.stage.on, hasLength(3));
      expectFocus(turnOn);
      await press(tester, 'R');
      expectFocus(turnOff);
    });

    testWidgets('has "Turn all off" in its menu on a phone', (tester) async {
      final page = _page(tester);
      await page.open(page: 'orbit');
      expect(hubStop(turnOff), findsNothing);
      await page.tap('${ScraperPage.orbit}.options');
      await tester.tap(find.text('Turn all off'));
      await settle(tester);
      expect(page.stage.on, isEmpty);
      await page.tap('${ScraperPage.orbit}.options');
      expect(find.text('Turn all off'), findsNothing);
    });

    testWidgets('takes back a switch that was pressed a moment before, also '
        'when the shelf tells of both writes at once', (tester) async {
      final page = _page(tester, on: {'b'});
      await page.open(page: 'orbit');
      final hold = page.stage.hold = Completer();
      page.stage.isStill = true;
      await page.tap(page.toggle(page.own('b')));
      expect(page.isOn(page.own('b')), isFalse);
      await page.tap(turnOn);
      hold.complete();
      page.stage.hold = null;
      await settle(tester);
      page.stage
        ..isStill = false
        ..shelve();
      await settle(tester);
      expect(page.stage.on, {_a, _b, scraperId('c')});
      for (final name in ['a', 'b', 'c']) {
        expect(page.isOn(page.own(name)), isTrue, reason: name);
      }
    });

    testWidgets('at a safe start can still be turned off', (tester) async {
      final page = _page(tester);
      await page.open(
        page: 'orbit',
        size: const Size(1200, 800),
        decision: hubSafeStart,
      );
      expect(hubStop(turnOn), findsNothing);
      await _choose(page, _l10n.extTurnAllOff);
      expect(page.stage.on, isEmpty);
      await page.tap(page.toggle(page.own('a')));
      expect(page.stage.on, {_a});
    });

    testWidgets('says as many are on, before it is removed, as its row does: '
        'none that this device cannot run', (tester) async {
      final page = _page(tester, on: {'a', 'd'});
      await page.open(page: 'orbit');
      await page.tap('${ScraperPage.orbit}.options');
      await tester.tap(find.text(_l10n.cloudStreamRemove));
      await settle(tester);
      expect(page.says, contains(_l10n.extRemoveScrapersOn(1)));
    });

    testWidgets('removes it with what it says goes with it', (tester) async {
      final page = _page(tester);
      await page.open(page: 'orbit');
      await page.tap('${ScraperPage.orbit}.options');
      await tester.tap(find.text(_l10n.cloudStreamRemove));
      await settle(tester);
      expect(
        page.says,
        contains('${_l10n.extRemoveScrapers} ${_l10n.extRemoveScrapersOn(2)}'),
      );
      // What is true of a provider isn't of a scraper.
      expect(page.says, isNot(contains(_l10n.extRemoveRepoSettings)));
      await tester.tap(find.text(_l10n.cloudStreamRemove).last);
      await settle(tester);
      expect(page.stage.hub.catalog.removed, [addressOf('orbit')]);
      expect(find.text(_l10n.extFirstRunScrapersTitle), findsOneWidget);
    });
  });

  testWidgets(
    'an address adds a repository, whose page opens, and a toast says '
    'how many scrapers it has',
    (tester) async {
      final page = _page(tester);
      await page.open();
      final stage = page.stage;
      stage.hub.catalog.onAdd = (address, _) async => repoView(
        addressOf('nova'),
        name: 'Nova',
        packages: [
          for (final name in ['x', 'y'])
            packageView(scraperId(name, repository: 'nova'), name: name),
        ],
      );
      await page.tap('${ScraperPage.group}.add-new');
      await tester.enterText(find.byType(EditableText).last, addressOf('nova'));
      await tester.pump();
      await tester.tap(hubStop('form.add'));
      await settle(tester);
      expect(find.text('Added Nova · 2 scrapers'), findsOneWidget);
      stage.lists('nova', [
        for (final name in ['x', 'y']) scraperOf(name, repository: 'nova'),
      ]);
      await settle(tester);
      expect(
        hubStop('${ScraperPage.group}-${tokenOf('nova')}.install-all'),
        findsOneWidget,
      );
    },
  );

  group('what a check changed', () {
    testWidgets('stands on its repository and on each row, until the person '
        'leaves', (tester) async {
      final page = _page(tester);
      await page.open();
      await page.endPasses();
      await page.check();
      page.stage.hub.pass.end(
        changes: [
          CatalogListChange(
            url: addressOf('orbit'),
            updated: {_a: '2.0'},
            added: {scraperId('e'), scraperId('f')},
            removed: {scraperId('c')},
          ),
        ],
      );
      await settle(tester);
      final orbit = page.repositoryRow();
      await tester.ensureVisible(hubStop(orbit));
      await tester.pump();
      expect(page.part(orbit, 'note'), '1 updated · 2 new · 1 removed');

      // A second check that finds nothing takes nothing of it away.
      await page.check();
      page.stage.hub.pass.end();
      await settle(tester);
      expect(page.part(orbit, 'note'), '1 updated · 2 new · 1 removed');
      await page.go(ScraperPage.enabled);
      expect(page.part(page.onRow('a'), 'note'), 'Updated to v2.0');

      final kept = page.container.listen(
        hubControllerProvider(HubSystem.nuvio),
        (_, _) {},
      );
      addTearDown(kept.close);
      await page.leave();
      await page.come();
      expect(page.part(page.onRow('a'), 'note'), 'Films from a made-up place');
      await page.go(null);
      expect(page.part(orbit, 'note'), isEmpty);
    });

    /// A check nobody waits for, which finds [change] in the list of `orbit`.
    Future<void> check(ScraperPage page, CatalogListChange change) async {
      final passes = page.stage.hub.passes;
      final before = passes.length;
      unawaited(
        page.container
            .read(extensionUpdatesProvider)
            .checkForUpdates(ExtensionSystem.nuvio, byPerson: false),
      );
      await settle(page.tester);
      passes[before].end(changes: [change]);
      await settle(page.tester);
    }

    testWidgets('by two checks is all said to who comes then, also after they '
        'only passed by, and once', (tester) async {
      final page = _page(tester);
      await page.open(isThere: false);
      await check(
        page,
        CatalogListChange(url: addressOf('orbit'), updated: {_a: '2.0'}),
      );
      await check(
        page,
        CatalogListChange(url: addressOf('orbit'), added: {scraperId('e')}),
      );
      final orbit = page.repositoryRow();
      for (final chosen in [false, true]) {
        await page.come(chosen: chosen);
        await tester.ensureVisible(hubStop(orbit));
        await tester.pump();
        expect(page.part(orbit, 'note'), '1 updated · 1 new');
        await page.go(ScraperPage.enabled);
        expect(page.part(page.onRow('a'), 'note'), 'Updated to v2.0');
        await page.go(null);
        await page.leave();
      }
      await page.come();
      expect(page.part(orbit, 'note'), isEmpty);
    });

    testWidgets('goes with its repository', (tester) async {
      final page = _page(tester);
      await page.open(page: ScraperPage.enabled);
      await page.endPasses();
      await check(
        page,
        CatalogListChange(url: addressOf('orbit'), updated: {_a: '2.0'}),
      );
      expect(page.part(page.onRow('a'), 'note'), 'Updated to v2.0');
      await page.controller.removeRepository(tokenOf('orbit'));
      await settle(tester);
      page.stage
        ..lists('orbit', _lists()['orbit']!)
        ..turnOn('a');
      await settle(tester);
      expect(page.part(page.onRow('a'), 'note'), 'Films from a made-up place');
    });
  });

  group('what waits for the person', () {
    testWidgets('is counted, and each has a way out', (tester) async {
      final page = _page(tester, on: {'a', 'b', 'c'});
      page.stage
        ..failures = {scraperId('c'): _failure(attempts: 2)}
        ..shelve();
      await page.open();
      await page.endPasses();
      page.stage.passwordsMissing = {_b};
      page.stage.hub.siteCheck(
        'films.test',
        HostCheckState.needsPerson,
        met: {'nuvio:${_a.id}'},
      );
      await settle(tester);
      // `test/features/extensions/domain/hub_scrapers_test.dart` compares it with
      // the dot's own count.
      expect(page.status, startsWith(_l10n.extHubAttention(3)));
      expect(
        page.part(_enabled, 'line'),
        '3 scrapers · ${_l10n.extHubAttention(3)}',
      );
      await page.go(ScraperPage.enabled);

      // A site's check: Verify, which shows it.
      await page.tap(page.control(page.onRow('a')));
      expect(page.stage.hub.checks.verifyCalls, isNotEmpty);
      // One that doesn't work: tried again in its detail, or switched off.
      await page.openDetail(page.onRow('c'));
      expect(_button(tester, _test).label, _l10n.retry);
      await page.tap(_test);
      page.stage.tests.single.end(const HubTestGave(1));
      await settle(tester);
      await page.tap('${ScraperPage.detail}.enabled');
      expect(page.stage.on, isNot(contains(scraperId('c'))));
    });
  });

  // After a move to another phone this is the one thing to press.
  testWidgets('a password that is missing leads to its settings', (
    tester,
  ) async {
    final form = NuvioFormStage(
      saved: const NuvioSavedSettings(
        passwords: {'pass'},
        unread: {'pass'},
        state: NuvioSettingsState.missing,
      ),
    );
    final page = _page(tester);
    page.stage.overrides.addAll(form.overrides(runs: true));
    page.stage.passwordsMissing = {_b};
    await page.open(page: ScraperPage.enabled);
    expect(
      page.part(page.onRow('b'), 'note'),
      startsWith(_l10n.extPasswordMissing),
    );
    await page.tap(page.control(page.onRow('b')));
    await settle(tester);
    expect(find.byType(ExtensionFormView), findsOneWidget);
  });

  testWidgets("a password that couldn't be read just now is said no more once "
      'its settings were open, which asked for it anew', (tester) async {
    final form = NuvioFormStage(
      saved: const NuvioSavedSettings(
        values: {'pass': keptHidden},
        passwords: {'pass'},
      ),
    );
    final page = _page(tester, on: {'a', 'b', 'c'});
    page.stage.overrides.addAll(form.overrides(runs: true));
    await page.open(page: ScraperPage.enabled);
    final row = page.onRow('a');
    final other = page.onRow('b');
    final third = page.onRow('c');
    final before = page.part(row, 'note');
    for (final name in ['a', 'c']) {
      await page.tries(name, const HubTestLocked(isLost: false));
      expect(
        page.part(page.onRow(name), 'note'),
        startsWith(_l10n.extFormPasswordShut),
      );
    }
    await page.tries('b', const HubTestLocked());
    expect(find.byKey(ValueKey('$row.switch')), findsOneWidget);

    // Nothing to change in either.
    for (final one in [row, other]) {
      await page.tap(page.control(one));
      expect(find.byType(ExtensionFormView), findsOneWidget);
      await page.tap('${ScraperPage.group}.form.close');
      expect(find.byType(ExtensionFormView), findsNothing);
    }
    expect(page.part(row, 'note'), before);
    expect(page.isOn(row), isTrue);
    // One key opens all the passwords there are.
    expect(
      page.part(third, 'note'),
      isNot(startsWith(_l10n.extFormPasswordShut)),
    );
    // One that is lost has to be typed: only a save says otherwise.
    expect(page.part(other, 'note'), startsWith(_l10n.extPasswordMissing));
  });

  group('the words are true', () {
    testWidgets('of an empty hub, of one with nothing on, and of a search', (
      tester,
    ) async {
      final empty = ScraperPage(tester, ScraperStage(const {}));
      await empty.open();
      expect(find.text(_l10n.extFirstRunScrapersTitle), findsOneWidget);
      expect(empty.says.toLowerCase(), isNot(contains('provider')));
      await empty.tap('${ScraperPage.group}.add');
      expect(find.text(_l10n.extAddHelpAddress), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      final page = _page(tester, on: const {});
      await page.open();
      expect(find.text(_l10n.extNothingOn), findsOneWidget);
      await typeInSearch(tester, 'qqq', group: ScraperPage.group);
      await settle(tester);
      expect(find.text(_l10n.extNoMatchScrapers('qqq')), findsOneWidget);
      await typeInSearch(tester, 'gam', group: ScraperPage.group);
      await settle(tester);
      await page.tap(
        page.toggle('${ScraperPage.group}.${scraperListedKey('c')}.open'),
      );
      expect(page.stage.on, {scraperId('c')});
    });
  });

  testWidgets("on a page from right to left an author's sentence ends where it "
      'does by itself', (tester) async {
    const said = 'Films and series from many places.';
    final page = ScraperPage(
      tester,
      ScraperStage(
        {
          'orbit': [scraperOf('a', title: 'Alpha', description: said)],
        },
        on: {_a},
      ),
    );
    await page.open(page: ScraperPage.enabled, locale: const Locale('ar'));
    expect(page.part(page.onRow('a'), 'note'), '\u2068$said\u2069');
  });

  for (final (name, scale, locale, size) in [
    ('at 100 % text', 1.0, null, const Size(360, 800)),
    ('at 200 % text', 2.0, null, const Size(360, 800)),
    ('from right to left', 1.0, const Locale('ar'), const Size(360, 800)),
    ('in Hindi at 200 % text', 2.0, const Locale('hi'), const Size(360, 800)),
    ('in Kannada at 200 % text', 2.0, const Locale('kn'), const Size(360, 800)),
    ('in a wide window', 1.0, null, const Size(1200, 800)),
  ]) {
    testWidgets('$name every state of a row fits, and a target is 48 dp', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final names = ['a', 'b', 'c', 'e', 'f', 'g', 'h', 'i'];
      final list = {
        'orbit': [
          for (final name in names)
            scraperOf(
              name,
              title: 'A scraper with quite a long name $name',
              marks: {
                ShelfMark.limited,
                if (name == 'i') ShelfMark.notHere else ShelfMark.offByDefault,
              },
              description:
                  'What it says of itself, on more than one line of a '
                  'phone, so that it has to end somewhere',
            ),
        ],
      };
      final stage = ScraperStage(
        list,
        on: {for (final name in names) scraperId(name)},
        failures: {scraperId('b'): _failure()},
      );
      final page = ScraperPage(tester, stage);
      for (final where in [null, ScraperPage.enabled, 'orbit']) {
        await page.open(
          page: where,
          textScale: scale,
          locale: locale,
          size: size,
        );
        stage
          ..passwordsMissing = {scraperId('c')}
          ..leftOut = {scraperId('e'): 'Another one with a long name'};
        stage.hub.siteCheck(
          'films.test',
          HostCheckState.needsPerson,
          met: {'nuvio:${_a.id}'},
        );
        final tests = <(String, HubTest?)>[
          ('f', null),
          ('g', const HubTestGave(12, height: 2160)),
          (
            'h',
            HubTestFailed(
              faultOf(CatalogFaultCode.loadFailed),
              words:
                  'TypeError: cannot read the property of something that '
                  'is not there at all',
            ),
          ),
        ];
        for (final (name, test) in tests) {
          unawaited(page.controller.test(scraperId(name)));
          if (test != null) stage.tests.last.end(test);
        }
        await settle(tester);
        final scroll = tester
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byType(ScraperPanes),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        while (true) {
          for (final element in find.byType(FocusStop).evaluate()) {
            final id = (element.widget as FocusStop).id;
            if (!id.startsWith(ScraperPage.group)) continue;
            final box = element.renderObject! as RenderBox;
            expect(box.size.height, greaterThanOrEqualTo(48), reason: id);
            expect(box.size.width, greaterThanOrEqualTo(48), reason: id);
          }
          if (scroll.pixels >= scroll.maxScrollExtent) break;
          scroll.jumpTo((scroll.pixels + 400).clamp(0, scroll.maxScrollExtent));
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
      handle.dispose();
    });
  }
}
