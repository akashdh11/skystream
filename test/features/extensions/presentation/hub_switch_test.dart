// The row that switches a whole extension system on and off (plan 6D, R13), on
// the hub of a system that has one: CloudStream's, and Nuvio's as far as the row
// needs it. What its pages do while their system is off, and what they make up
// for once it is on again. Every extension and host is made up.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, PrefKeys, Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        CatalogSkip,
        CatalogSystemOff,
        ShelfItem,
        ShelfView,
        shelfTokenOf;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press, stopNode;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/extension_shelves.dart'
    show kShelfKept;
import 'package:skystream/common/extensions/extension_updates.dart'
    show extensionUpdatesProvider;
import 'package:skystream/common/settings/settings.dart' show PrefValue;
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show HubController, hubControllerProvider;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionHubPage, RepositoryPage;
import 'package:skystream/features/extensions/presentation/extension_detail.dart'
    show ExtensionDetail;
import 'package:skystream/features/extensions/presentation/hub_texts.dart'
    show HubTexts;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../domain/support/hub_shelf.dart';
import '../support/cloudstream_hub.dart' show cloudIdOf, cloudStreamed;
import '../support/detail_world.dart' show settle;
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart'
    show HubPanes, HubPanesState, hubStop, pumpHub, statusSays;
import '../support/hub_showcase.dart' show ago;

/// Nuvio's, described as far as its switch needs it.
const _nuvio = HubSystem(
  system: ExtensionSystem.nuvio,
  noun: HubNoun.provider,
  copies: true,
  settings: true,
  switched: PrefValue(PrefKeys.nuvioEnabled),
);

final _l10n = AppLocalizationsEn();
final _one = tokenOf('one');

/// One system's hub and the page of its repository `one`, and how a test finds
/// its way on them.
final class _Hub {
  _Hub(this.tester, this.hub, {ShelfView? shelf})
    : stage = HubStage(system: hub.system) {
    shelve(shelf ?? _shelf());
    stage.settings.know(has: {'gear'}, none: {'plain', 'broken'});
    stage.cloudStream.hasWindow.value = {
      cloudIdOf('gear'): true,
      cloudIdOf('plain'): false,
      cloudIdOf('broken'): false,
    };
  }

  final WidgetTester tester;
  final HubSystem hub;
  final HubStage stage;

  String get group => 'settings-${hub.system.name}';

  /// The group of the page of `one`.
  String get own => '$group-$_one';
  String get key => hub.switched!.key.name;
  String get name =>
      hub.system == ExtensionSystem.nuvio ? 'Nuvio' : 'CloudStream';

  /// The id of [extension], as the system's own are, and its row on the page of
  /// its repository.
  ExtensionId id(String extension) =>
      _isCloudStream ? cloudIdOf(extension) : idOf(extension);
  String row(String extension) =>
      '$own.$_one-${shelfTokenOf(id(extension).key)}.open';

  /// Its row on the page of all that is installed.
  String installedRow(String extension) =>
      '$group-${RepositoryPage.installed}.'
      '${shelfTokenOf(id(extension).key)}.open';

  bool get _isCloudStream => hub == HubSystem.cloudstream;

  void shelve(ShelfView view) =>
      stage.shelve(_isCloudStream ? cloudStreamed(view) : view);
  String control(String extension) => '${row(extension)}.control';

  Future<void> open({
    bool isOn = true,
    String? page,
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
  }) async {
    await pumpHub(
      tester,
      stage,
      preset: preset,
      prefs: {key: isOn},
      page: HubPanes(hub, page: page),
    );
    await settle(tester);
  }

  /// Goes into the page, the hub or that of `one`, as a remote does from the
  /// list of sections.
  Future<void> enter() async {
    final own = find.byType(RepositoryPage);
    final isOwn = own.evaluate().isNotEmpty;
    FocusEngine.of(tester.element(isOwn ? own : find.byType(ExtensionHubPage)))
        .requestEntry(isOwn ? this.own : group);
    await settle(tester);
  }

  /// The system is switched [on] or off somewhere else.
  Future<void> throws({required bool on}) async {
    await prefs.set(hub.switched!.key, on);
    await settle(tester);
  }

  Preferences get prefs =>
      ProviderScope.containerOf(tester.element(find.byType(HubPanes)))
          .read(preferencesProvider);
  bool get isOn => prefs.peek(hub.switched!.key);

  /// What stands behind the page, for a test that comes and goes.
  HubController get hubOf =>
      ProviderScope.containerOf(tester.element(find.byType(HubPanes)))
          .read(hubControllerProvider(hub).notifier);

  NfRow get said => tester.widget<NfRow>(
    find.byWidgetPredicate(
      (widget) => widget is NfRow && widget.stopId == '$group.switch',
    ),
  );

  Future<void> tap(String stop) async {
    final what = hubStop(stop);
    await tester.ensureVisible(what);
    await tester.pump();
    await tester.tap(what);
    await settle(tester);
  }

  Future<void> flip() => tap('$group.switch');

  String get status => statusSays(tester, group: group);

  /// Ends each pass that was asked for, and those that follow.
  Future<void> endPasses() async {
    for (var ended = 0; ended < stage.passes.length; ended++) {
      stage.passes[ended].end();
      await settle(tester);
    }
  }
}

/// An extension with settings, one without, one whose update failed twice, and
/// one that isn't installed; their repository was checked [age] ago. With
/// [isUnread] nobody has read its list yet.
ShelfView _shelf({
  Duration age = const Duration(hours: 2),
  bool isUnread = false,
  String? offered,
}) => shelfOf(
  installed: [
    installedOf('gear', from: 'one', offered: offered),
    installedOf('plain', from: 'one'),
    installedOf(
      'broken',
      from: 'one',
      failure: failureOf(
        ExtensionFailureKinds.update,
        CatalogFaultCode.serverError,
        attempts: 2,
      ),
    ),
  ],
  repositories: [
    repositoryOf(
      'one',
      checkedAt: ago(age),
      items: isUnread
          ? null
          : <ShelfItem>[
              for (final id in ['gear', 'plain', 'broken']) itemOf(id),
              itemOf('new', isNew: true),
            ],
    ),
  ],
);

const _old = Duration(days: 3);

/// Whether the keyboard and the remote can land on [stop]: a button that can't be
/// used keeps its place, and is passed over.
bool _takesFocus(String stop) => stopNode(stop)?.canRequestFocus ?? false;

void main() {
  setUpAll(loadAppTestFonts);

  for (final hub in const [HubSystem.cloudstream, _nuvio]) {
    final (title, on, off) = hub == _nuvio
        ? (_l10n.extNuvioSwitch, _l10n.extNuvioOn, _l10n.extNuvioOff)
        : ('CloudStream', _l10n.cloudStreamOn, _l10n.cloudStreamOff);

    group(hub.system.name, () {
      testWidgets('its switch is the first row, says what it does, and flips '
          'under the finger', (tester) async {
        final page = _Hub(tester, hub);
        await page.open();
        expect((page.said.title, page.said.line), (title, on));
        expect(page.said.value, isTrue);
        final top = tester.getTopLeft(hubStop('${page.group}.switch')).dy;
        const under = '${RepositoryPage.installed}.open';
        expect(
          tester.getTopLeft(hubStop('${page.group}.$under')).dy,
          greaterThan(top),
        );

        await tester.tap(hubStop('${page.group}.switch'));
        await tester.pump();
        expect((page.said.value, page.said.line), (false, off));
        await settle(tester);
        expect(page.isOn, isFalse);
        await page.flip();
        expect((page.said.value, page.isOn), (true, true));
      });

      testWidgets('off, everything stays in its place and can be removed, and '
          'what needs the system is dimmed and no stop', (tester) async {
        final page = _Hub(tester, hub);
        await page.open();
        Map<String, Offset> placesOf(Iterable<String> stops) => {
          for (final stop in stops) stop: tester.getTopLeft(hubStop(stop)),
        };
        List<String> inOrder(Map<String, Offset> at) =>
            at.keys.toList()..sort((a, b) => at[a]!.dy.compareTo(at[b]!.dy));
        final onHub = placesOf([
          '${page.group}.${RepositoryPage.installed}.open',
          '${page.group}.$_one.open',
        ]);
        expect(hubStop('${page.group}.check'), findsOneWidget);
        await page.flip();
        expect(page.status, 'Updates pause while ${page.name} is off');
        expect(hubStop('${page.group}.check'), findsNothing);
        expect(inOrder(placesOf(onHub.keys)), inOrder(onHub));
        await page.flip();
        expect(hubStop('${page.group}.check'), findsOneWidget);

        await page.tap('${page.group}.$_one.open');
        final controls = [
          for (final id in ['gear', 'broken', 'new']) page.control(id),
        ];
        final where = placesOf([
          for (final id in ['gear', 'plain', 'broken', 'new']) page.row(id),
        ]);
        for (final stop in controls) {
          expect(_takesFocus(stop), isTrue, reason: stop);
        }
        page.stage.catalog.installs.clear();

        await page.throws(on: false);
        expect(inOrder(placesOf(where.keys)), inOrder(where));
        for (final stop in controls) {
          expect(hubStop(stop), findsOneWidget, reason: stop);
          expect(_takesFocus(stop), isFalse, reason: stop);
        }
        for (final word in ['Install', 'Retry']) {
          await tester.tap(find.text(word).first, warnIfMissed: false);
          await settle(tester);
        }
        expect(page.stage.catalog.installs, isEmpty);
        expect(page.stage.passes, isEmpty);

        // Its own switch, and Remove.
        await tester.longPress(hubStop(page.row('plain')));
        await settle(tester);
        await tester.tap(find.text('Switch off'));
        await settle(tester);
        expect(page.stage.catalog.switched, [
          (plugin: page.id('plain'), enabled: false),
        ]);
        await tester.longPress(hubStop(page.row('plain')));
        await settle(tester);
        await tester.tap(find.text('Remove'));
        await settle(tester);
        await tester.tap(hubStop('confirm.ok'));
        await settle(tester);
        expect(page.stage.catalog.uninstalled, [page.id('plain')]);

        await page.throws(on: true);
        for (final stop in controls) {
          expect(_takesFocus(stop), isTrue, reason: stop);
        }
      });

      testWidgets(
        "off, an extension's menu has what works without the system",
        (tester) async {
          final page = _Hub(tester, hub);
          await page.open(isOn: false, page: _one);
          Future<void> hold(String id) async {
            await tester.longPress(hubStop(page.row(id)));
            await settle(tester);
          }

          await hold('gear');
          expect(find.text('Switch off'), findsOneWidget);
          expect(find.text('Remove'), findsOneWidget);
          // The word of the row behind it, dimmed.
          expect(find.byType(NfMenuRow), findsNWidgets(2));
          await tester.tapAt(Offset.zero);
          await settle(tester);
          await hold('new');
          expect(
            find.byType(NfMenuRow),
            findsNothing,
            reason: 'nothing is left',
          );

          await page.throws(on: true);
          await hold('new');
          expect(find.byType(NfMenuRow), findsOneWidget);
        },
      );

      testWidgets('an install that the switch cuts off is no failure: its row '
          'says Install again once it is on', (tester) async {
        final page = _Hub(tester, hub);
        await page.open(page: _one);
        final goesOn = Completer<void>();
        page.stage.catalog.onInstall = (plugin, _) async {
          await goesOn.future;
          throw CatalogSystemOff(system: hub.system, subject: 'new');
        };
        await page.tap(page.control('new'));
        await page.throws(on: false);
        goesOn.complete();
        await settle(tester);
        expect(find.textContaining("Couldn't install"), findsNothing);

        await page.throws(on: true);
        page.stage.catalog
          ..onInstall = null
          ..installs.clear();
        expect(_takesFocus(page.control('new')), isTrue);
        await page.tap(page.control('new'));
        expect(page.stage.catalog.installs.single.plugin, page.id('new'));
      });

      testWidgets("a pass that looked at nothing, for it was off, isn't the "
          "day's check", (tester) async {
        final page = _Hub(tester, hub, shelf: _shelf(age: _old));
        await page.open(isOn: false);
        // The app's own, half a minute after its start.
        unawaited(
          ProviderScope.containerOf(tester.element(find.byType(HubPanes)))
              .read(extensionUpdatesProvider)
              .checkForUpdates(hub.system, byPerson: false),
        );
        await settle(tester);
        page.stage.pass.end(checked: 0, skipped: CatalogSkip.switchedOff);
        await settle(tester);
        expect(page.stage.passes, hasLength(1));

        await page.flip();
        expect(page.stage.passes, hasLength(2));
        await page.endPasses();
      });

      testWidgets('off, a pull checks nothing, and a dimmed button is told as '
          'one that can\'t be used', (tester) async {
        final page = _Hub(tester, hub);
        await page.open(isOn: false);
        Future<void> pull(String stop) async {
          await tester.fling(hubStop(stop), const Offset(0, 400), 1200);
          await tester.pump(const Duration(seconds: 1));
          await settle(tester);
          expect(page.stage.passes, isEmpty, reason: stop);
        }

        final row = '${page.group}.$_one.open';
        await pull(row);
        await page.tap(row);
        await pull(page.row('gear'));
        expect(
          tester.getSemantics(hubStop(page.control('new'))),
          isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
        );
      });

      testWidgets("a page that couldn't be read has it as well, and a remote "
          'goes from it to what stands there, and starts on that while it is '
          'on', (tester) async {
        for (final isOn in [true, false]) {
          final page = _Hub(tester, hub);
          page.stage.breakShelf(StateError('a broken shelf'));
          await page.open(isOn: isOn, preset: FormFactorPreset.tv);
          expect(page.said.value, isOn);
          await page.enter();
          expectFocus('${page.group}.${isOn ? 'retry' : 'switch'}');
          await press(tester, 'U');
          expectFocus('${page.group}.switch');
          await press(tester, 'D');
          expectFocus('${page.group}.retry');

          final first = _Hub(tester, hub, shelf: shelfOf());
          await first.open(isOn: isOn, preset: FormFactorPreset.tv);
          await first.enter();
          expectFocus('${first.group}.${isOn ? 'add' : 'switch'}');
          await press(tester, 'U');
          expectFocus('${first.group}.switch');
          await press(tester, 'D');
          expectFocus('${first.group}.add');
        }
      });

      testWidgets('off, it asks nobody for anything; on again, it reads what '
          'nobody read and checks when a day has passed', (tester) async {
        final page = _Hub(
          tester,
          hub,
          shelf: _shelf(age: _old, isUnread: true),
        );
        await page.open(isOn: false);
        await tester.pump(const Duration(seconds: 10));
        expect(page.stage.passes, isEmpty);

        await page.flip();
        expect(page.stage.passes, hasLength(1));
        expect(page.stage.pass.isReading, isTrue);
        await page.endPasses();
        expect(page.stage.passes, hasLength(2));
        expect(page.stage.pass.isReading, isFalse);
      });

      testWidgets(
        'switched off and on again within the day, it checks nothing',
        (tester) async {
          final page = _Hub(tester, hub);
          await page.open();
          await page.flip();
          await page.flip();
          expect(page.stage.passes, isEmpty);
        },
      );

      testWidgets('a newer version that waited is fetched as it is switched on, '
          'also within the day', (tester) async {
        final page = _Hub(tester, hub, shelf: _shelf(offered: '2'));
        await page.open();
        expect(page.stage.passes, isEmpty);
        await page.flip();
        expect(page.stage.passes, isEmpty);
        await page.flip();
        expect(page.stage.passes, hasLength(1));
        expect(page.stage.pass.isReading, isFalse);
        await page.endPasses();
        // Still offered, as after a failure: once for each time it is switched.
        await tester.pump(const Duration(minutes: 1));
        expect(page.stage.passes, hasLength(1));
      });

      testWidgets('a newer version that waits, for the person left while the '
          'lists were read, is fetched the next time they are here', (
        tester,
      ) async {
        final page = _Hub(
          tester,
          hub,
          shelf: _shelf(offered: '2', isUnread: true),
        );
        await page.open(isOn: false);
        await page.flip();
        expect(page.stage.passes.single.isReading, isTrue);

        final visits = page.hubOf..closed();
        await tester.pump();
        page.shelve(_shelf(offered: '2'));
        page.stage.pass.end();
        await settle(tester);
        expect(page.stage.passes, hasLength(1), reason: 'nobody is here');

        visits
          ..opened()
          ..choose();
        await settle(tester);
        expect(page.stage.passes, hasLength(2));
        expect(page.stage.pass.isReading, isFalse);
        page.stage.pass.end();
        await settle(tester);

        // It was promised for the switch, not for every visit.
        visits.closed();
        await tester.pump();
        visits
          ..opened()
          ..choose();
        await settle(tester);
        expect(page.stage.passes, hasLength(2));
      });

      testWidgets('it is fetched also for a person who comes back after the '
          'page was let go', (tester) async {
        final page = _Hub(
          tester,
          hub,
          shelf: _shelf(offered: '2', isUnread: true),
        );
        await page.open(isOn: false);
        await page.flip();
        expect(page.stage.passes.single.isReading, isTrue);

        final panes = tester.state<HubPanesState>(find.byType(HubPanes))
          ..leave();
        // Whether another page takes its place shows two frames later.
        await settle(tester);
        page.shelve(_shelf(offered: '2'));
        page.stage.pass.end();
        await tester.pump(kShelfKept * 2);
        await tester.pump();
        expect(
          ProviderScope.containerOf(tester.element(find.byType(HubPanes)))
              .read(hubControllerProvider(hub).exists),
          isFalse,
        );
        expect(page.stage.passes, hasLength(1), reason: 'nobody is here');

        panes.comeBack();
        await settle(tester);
        expect(page.stage.passes, hasLength(2));
        expect(page.stage.pass.isReading, isFalse);
        page.stage.pass.end();
        await settle(tester);
      });

      testWidgets('thrown elsewhere while a check runs, the page follows, and '
          'the check is done again once it is on', (tester) async {
        final page = _Hub(tester, hub, shelf: _shelf(age: _old));
        await page.open();
        expect(page.stage.passes, hasLength(1));
        await page.prefs.set(page.hub.switched!.key, false);
        await settle(tester);
        expect(page.said.value, isFalse);
        expect(page.status, contains('Updates pause'));
        page.stage.pass.end(stopped: true);
        await settle(tester);
        expect(page.stage.passes, hasLength(1));

        await page.prefs.set(page.hub.switched!.key, true);
        await settle(tester);
        expect(page.stage.passes, hasLength(2));
        await page.endPasses();
      });

      testWidgets('it stands on the first run too, on or off', (tester) async {
        for (final isOn in [true, false]) {
          final page = _Hub(tester, hub, shelf: shelfOf());
          await page.open(isOn: isOn);
          expect(page.said.value, isOn);
          expect(
            find.text(HubTexts.of(_l10n, hub).firstRun.title),
            findsOneWidget,
          );
          expect(hubStop('${page.group}.add'), findsOneWidget);
          expect(hubStop('${page.group}.check'), findsNothing);
          // Its card stands clear of the page's header.
          expect(
            tester.getTopLeft(find.byWidget(page.said)).dy -
                tester.getBottomLeft(find.byType(NfPageHeader)).dy,
            16,
          );
        }
      });

      for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
        testWidgets("a repository's page says that it is off, and removes; its "
            'list is read once it is on, on a ${preset.name}', (tester) async {
          final page = _Hub(tester, hub, shelf: _shelf(isUnread: true));
          await page.open(isOn: false, page: _one, preset: preset);
          final group = page.own;
          expect(
            find.text(_l10n.extensionSystemOff(page.name)),
            findsOneWidget,
          );
          expect(page.stage.passes, isEmpty);
          page.shelve(_shelf());
          await settle(tester);
          final buttons = ['install-all', if (preset.isTv) 'refresh'];
          for (final id in buttons) {
            expect(hubStop('$group.$id'), findsOneWidget, reason: id);
            expect(_takesFocus('$group.$id'), isFalse, reason: id);
          }
          expect(find.text(_l10n.extInstallAll(1)), findsOneWidget);

          /// Whether the menu beside "Install all" has each of the two.
          Future<void> menuHas({required bool refresh}) async {
            await page.tap('$group.options');
            expect(
              find.text(_l10n.refreshRepository),
              refresh ? findsOneWidget : findsNothing,
            );
            expect(find.text(_l10n.cloudStreamRemove), findsOneWidget);
            await tester.tapAt(Offset.zero);
            await settle(tester);
          }

          if (preset.isTv) {
            expect(_takesFocus('$group.remove'), isTrue);
          } else {
            await menuHas(refresh: false);
          }

          page.shelve(_shelf(isUnread: true));
          await settle(tester);
          await page.throws(on: true);
          expect(page.stage.pass.isReading, isTrue);
          page.shelve(_shelf());
          await page.endPasses();
          for (final id in buttons) {
            expect(_takesFocus('$group.$id'), isTrue, reason: id);
          }
          if (!preset.isTv) await menuHas(refresh: true);
        });
      }

      testWidgets("an extension's detail says that it is off, and removes", (
        tester,
      ) async {
        final page = _Hub(tester, hub);
        await page.open(isOn: false, page: RepositoryPage.installed);
        await page.tap(page.installedRow('broken'));
        final detail = '${page.group}-detail';
        expect(
          find.descendant(
            of: find.byType(ExtensionDetail),
            matching: find.text(_l10n.extensionSystemOff(page.name)),
          ),
          findsOneWidget,
        );
        expect(_takesFocus('$detail.again'), isFalse);
        expect(find.text('Retry'), findsWidgets);
        expect(_takesFocus('$detail.enabled'), isTrue);
        expect(_takesFocus('$detail.remove'), isTrue);
      });

      testWidgets('on, a remote comes to the first row, and up to it past the '
          'buttons', (tester) async {
        final page = _Hub(tester, hub);
        await page.open(preset: FormFactorPreset.tv);
        await page.enter();
        // Two presses of OK too many must not switch the whole system off.
        final first = focusedStopId();
        expect(first, endsWith('.open'));
        final walked = <String>[];
        for (
          var i = 0;
          i < 4 && focusedStopId() != '${page.group}.switch';
          i++
        ) {
          await press(tester, 'U');
          walked.add(focusedStopId()!);
        }
        expect(walked.last, '${page.group}.switch');
        expect(walked, hasLength(2), reason: 'the line of buttons is one step');
        await press(tester, 'U');
        expectFocus('${page.group}.switch');
        await press(tester, 'DD');
        expectFocus(first!);

        await press(tester, 'UUO');
        await settle(tester);
        expect(page.isOn, isFalse);
        expectFocus('${page.group}.switch');
      });

      testWidgets("off, the detail of a TV starts on the extension's own "
          'switch, and on what it says of itself where there is none', (
        tester,
      ) async {
        for (final (extension, start) in [
          ('gear', 'settings-${hub.system.name}-detail.enabled'),
          ('new', 'settings-${hub.system.name}-detail.about'),
        ]) {
          final page = _Hub(tester, hub);
          await page.open(isOn: false, page: _one, preset: FormFactorPreset.tv);
          await page.enter();
          for (
            var i = 0;
            i < 12 && focusedStopId() != page.row(extension);
            i++
          ) {
            await press(tester, 'D');
          }
          expectFocus(page.row(extension));
          await press(tester, 'O');
          await settle(tester);
          expectFocus(start);
          await press(tester, 'B');
          await settle(tester);
          expectFocus(page.row(extension));
        }
      });

      testWidgets('a remote comes to it first, and goes on past every button '
          'that is dimmed', (tester) async {
        final page = _Hub(tester, hub);
        await page.open(isOn: false, preset: FormFactorPreset.tv);
        await page.enter();
        expectFocus('${page.group}.switch');

        /// Where Down and then Right lead, from where the focus is.
        Future<List<String>> walk() async {
          final walked = <String>[];
          for (var i = 0; i < 12; i++) {
            await press(tester, 'D');
            await press(tester, 'R');
            final at = focusedStopId()!;
            if (walked.lastOrNull != at) walked.add(at);
          }
          expect(walked.where((stop) => stop.endsWith('.control')), isEmpty);
          return walked;
        }

        final repository = '${page.group}.$_one.open';
        expect(
          await walk(),
          containsAll([
            '${page.group}.${RepositoryPage.installed}.open',
            repository,
          ]),
        );

        expectFocus(repository);
        await press(tester, 'O');
        await settle(tester);
        expect(find.byType(RepositoryPage), findsOneWidget);
        await page.enter();
        expectFocus(page.row('gear'));
        await press(tester, 'U');
        expectFocus('${page.own}.remove');
        // Its own switch works while the system is off.
        expect(
          await walk(),
          containsAll(['${page.row('gear')}.toggle', page.row('new')]),
        );
      });
    });
  }

  testWidgets("SkyStream's hub has no such row", (tester) async {
    final stage = HubStage(shelf: _shelf());
    await pumpHub(tester, stage);
    expect(hubStop('settings-skystream.find'), findsOneWidget);
    expect(hubStop('settings-skystream.switch'), findsNothing);
  });
}
