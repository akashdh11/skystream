// What an extension hub's page is told, and what it does there (plan 6C-6):
// the visit, the one check a day, the search, and the person's own work. What
// stands on the page for what is known is test/features/extensions/domain's.
//
// Time is the test's (fakeAsync), and so is every pass, a step at a time.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/application/extension_installs.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

import '../../../app/support/test_preferences.dart';
import '../domain/support/hub_shelf.dart';
import '../support/cloudstream_hub.dart' show cloudIdOf, cloudStreamed;
import '../support/extension_page_fakes.dart' show packageView, repoView;
import '../support/hub_fakes.dart';

const _hub = HubSystem.skystream;
const _installed = HubRepositoryPage.installed;

/// A hub whose page stands, over a [stage], in the test's own time.
final class _Bench {
  _Bench(
    this.time, {
    ShelfView? shelf,
    SafeStartDecision decision = SafeStartDecision.normal,
    Map<String, Object> prefs = const {},
    void Function(HubStage stage)? before,
    this.page,
    this.system = _hub,
  }) : stage = HubStage(shelf: shelf, system: system.system) {
    before?.call(stage);
    late final ProviderContainer made;
    unawaited(
      testPreferences(prefs).then(
        (prefs) => made = ProviderContainer(
          overrides: stage.overrides(prefs, decision: decision),
          retry: (_, _) => null,
        ),
      ),
    );
    time.flushMicrotasks();
    container = made;
    addTearDown(() {
      container.dispose();
      time.flushMicrotasks();
    });
    look();
  }

  final FakeAsync time;
  final HubStage stage;
  late final ProviderContainer container;

  /// Every state the page was given, in order.
  final List<HubState> states = [];
  ProviderSubscription<HubState>? _page;

  /// The token of the page that stands in the hub's place whenever the person
  /// looks; null for the hub itself.
  final String? page;

  /// The system whose hub it is.
  final HubSystem system;

  HubController get hub =>
      container.read(hubControllerProvider(system).notifier);
  HubState get now => container.read(hubControllerProvider(system));

  /// The rows of [page].
  HubRows get rows => page == null ? now.rows : now.repository!.rows;

  /// The one row of the extension [id] on [page].
  HubExtensionRow row(String id) => [
    for (final section in rows.sections)
      for (final row in section.rows)
        if (row is HubExtensionRow && row.item.id == idOf(id)) row,
  ].single;

  /// A page stands.
  void look() {
    _page = container.listen(
      hubControllerProvider(system),
      (_, next) => states.add(next),
      fireImmediately: true,
    );
    hub.opened();
    if (page case final token?) hub.openRepository(token);
    settle();
  }

  /// The page is gone.
  void leave() {
    if (page case final token?) hub.closeRepository(token);
    hub.closed();
    _page!.close();
    settle();
  }

  /// Lets what is under way end. Riverpod reads a provider again on a timer.
  void settle() => time
    ..flushMicrotasks()
    ..elapse(Duration.zero);

  void pass(Duration duration) => time.elapse(duration);
}

void _bench(String name, void Function(FakeAsync time) body) =>
    test(name, () => fakeAsync(body, initialTime: DateTime(2026, 12, 23, 9)));

DateTime _ago(Duration duration) => clock.now().subtract(duration);

/// One repository, read [ago], with one extension that is installed.
ShelfView _calm({
  Duration ago = const Duration(hours: 2),
  List<ShelfItem>? items,
}) => shelfOf(
  installed: [installedOf('alpha', from: 'one')],
  repositories: [
    repositoryOf(
      'one',
      items: items ?? [itemOf('alpha')],
      checkedAt: _ago(ago),
    ),
  ],
);

ShelfView _old() => _calm(ago: const Duration(days: 3));

void main() {
  group('the first frame', () {
    _bench('has nothing yet, and says so', (time) {
      final bench = _Bench(time);
      expect(bench.states, hasLength(1));
      expect(bench.now.rows.isReading, isTrue);
      expect(bench.now.status, isNull);
      expect(bench.now.hasFailed, isFalse);
    });

    _bench('has the installed ones, before the repositories are read', (time) {
      final bench = _Bench(
        time,
        page: _installed,
        shelf: shelfOf(
          installed: [installedOf('alpha'), installedOf('beta')],
          repositories: null,
        ),
      );
      expect(bench.rows.names(HubSectionKind.installed), ['alpha', 'beta']);
      // The repositories are still to come, and what is installed is all there.
      expect((bench.now.rows.isReading, bench.rows.isReading), (true, false));
      expect(bench.now.searchable, 2);
    });

    _bench('says what failed when nothing could be read, and Retry reads '
        'again', (time) {
      final bench = _Bench(
        time,
        page: _installed,
        before: (stage) => stage.breakShelf(StateError('no database')),
      );
      expect(bench.now.hasFailed, isTrue);
      expect(bench.rows.sections, isEmpty);

      final reads = bench.stage.shelfReads;
      bench.stage.shelve(_calm());
      bench.hub.retry();
      bench.settle();
      expect(bench.stage.shelfReads, reads + 1);
      expect(bench.now.hasFailed, isFalse);
      expect(bench.rows.names(HubSectionKind.installed), ['alpha']);
    });

    _bench('keeps what stands when a later reading fails', (time) {
      final bench = _Bench(time, page: _installed, shelf: _calm());
      bench.stage.breakShelf(StateError('locked'));
      bench.settle();
      expect(bench.now.hasFailed, isFalse);
      expect(bench.rows.names(HubSectionKind.installed), ['alpha']);
    });

    _bench('counts each extension once, however many list it', (time) {
      final bench = _Bench(
        time,
        shelf: shelfOf(
          installed: [installedOf('alpha', from: 'one')],
          repositories: [
            repositoryOf('one', items: [itemOf('alpha'), itemOf('beta')]),
            repositoryOf('two', items: [itemOf('beta'), itemOf('gamma')]),
            repositoryOf('off', items: [itemOf('delta')], enabled: false),
          ],
        ),
      );
      expect(bench.now.searchable, 3);
    });
  });

  group('by itself', () {
    _bench('shown, it starts nothing, and asks nobody', (time) {
      final bench = _Bench(
        time,
        shelf: shelfOf(
          repositories: [
            repositoryOf('one', items: null),
            repositoryOf('two', checkedAt: _ago(const Duration(days: 9))),
          ],
        ),
      );
      bench.pass(const Duration(minutes: 5));
      expect(bench.stage.passes, isEmpty);
    });

    _bench('chosen, it checks once, when the last check is over a day '
        'old', (time) {
      final bench = _Bench(time, shelf: _old());
      bench.hub.choose();
      bench.settle();
      expect(bench.stage.passes, hasLength(1));
      expect(bench.stage.pass.isReading, isFalse);
      // Nobody asked: a site's check doesn't come up over what they do.
      expect(bench.stage.pass.asked.priority, CallPriority.background);
      expect(bench.stage.pass.asked.retryFailed, isFalse);

      bench.stage.pass.end();
      bench.settle();
      bench.hub.choose();
      bench.stage.shelve(_old());
      bench.pass(const Duration(minutes: 5));
      expect(bench.stage.passes, hasLength(1));
    });

    _bench('one of today is not checked again', (time) {
      final bench = _Bench(time, shelf: _calm());
      bench.hub.choose();
      bench.pass(const Duration(minutes: 5));
      expect(bench.stage.passes, isEmpty);
    });

    _bench('chosen before the lists are there, it waits for them', (time) {
      final bench = _Bench(time, shelf: shelfOf(repositories: null));
      bench.hub.choose();
      bench.settle();
      expect(bench.stage.passes, isEmpty);
      bench.stage.shelve(_old());
      bench.settle();
      expect(bench.stage.passes, hasLength(1));
    });

    _bench('lists that nobody has read are fetched right after an import too, '
        'and that is all', (time) {
      final bench = _Bench(
        time,
        shelf: shelfOf(
          repositories: [
            repositoryOf('one', items: null),
            repositoryOf('two', items: null),
          ],
        ),
      );
      bench.hub.choose();
      bench.settle();
      expect(bench.stage.passes, hasLength(1));
      expect(bench.stage.pass.isReading, isTrue);
      expect(bench.now.isChecking, isFalse);

      bench.stage.pass.end(checked: 2);
      bench.settle();
      bench.pass(const Duration(minutes: 5));
      expect(bench.stage.passes, hasLength(1));
    });

    _bench('a check of its own says what it brought, and moves no row: nobody '
        'asked for a new page', (time) {
      ShelfView view({bool failing = false}) => shelfOf(
        installed: [
          installedOf('alpha', from: 'one'),
          installedOf(
            'zulu',
            from: 'one',
            failure: failing
                ? failureOf(
                    ExtensionFailureKinds.update,
                    CatalogFaultCode.badDownload,
                    attempts: 2,
                  )
                : null,
          ),
        ],
        repositories: [
          repositoryOf(
            'one',
            items: [itemOf('alpha'), itemOf('zulu')],
            checkedAt: failing ? clock.now() : _ago(const Duration(days: 3)),
          ),
        ],
      );
      final bench = _Bench(time, page: _installed, shelf: view());
      bench.hub.choose();
      bench.settle();
      bench.stage.pass.end(updated: ['alpha'], fresh: 2);
      bench.settle();
      expect(bench.now.status, isA<HubBrought>());
      bench.stage.shelve(view(failing: true));
      bench.settle();
      expect(bench.rows.names(HubSectionKind.installed), ['alpha', 'zulu']);
    });

    _bench('its own check leaves the button to the person, whose press makes '
        'it theirs', (time) {
      final bench = _Bench(time, page: _installed, shelf: _old());
      bench.hub.choose();
      bench.settle();
      bench.stage.pass
        ..checked(0, 2)
        ..updating('alpha', '2');
      bench.settle();
      expect(bench.now.isChecking, isFalse);
      expect(bench.now.status, isA<HubChecking>());

      unawaited(bench.hub.check());
      bench.settle();
      expect(bench.stage.passes, hasLength(2));
      expect(bench.stage.passes.first.isOver, isTrue);
      expect(bench.stage.pass.asked.priority, CallPriority.onScreen);
      expect(bench.stage.pass.asked.retryFailed, isTrue);
      expect(bench.now.isChecking, isTrue);
      // It was given up in the middle of that one.
      expect(bench.row('alpha').control, isA<HubNoControl>());

      bench.stage.pass.end(updated: ['alpha']);
      bench.settle();
      expect(bench.now.isChecking, isFalse);
      expect(bench.now.status, isA<HubBrought>());
    });

    _bench('without a repository there is nothing to check, and no button '
        'for it', (time) {
      final alone = shelfOf(installed: [installedOf('alpha')]);
      final bench = _Bench(
        time,
        shelf: ShelfView(installed: alone.installed, repositories: null),
      );
      expect(bench.now.canCheck, isTrue, reason: 'nobody knows yet');
      bench.stage.shelve(alone);
      bench.settle();
      expect(bench.now.canCheck, isFalse);
      expect(bench.now.status, isNull);
      unawaited(bench.hub.check());
      bench.settle();
      expect(bench.stage.passes, isEmpty);

      bench.stage.shelve(_calm());
      bench.settle();
      expect(bench.now.canCheck, isTrue);
    });

    _bench('at a safe start it starts nothing, and says so', (time) {
      final bench = _Bench(time, shelf: _old(), decision: hubSafeStart);
      bench.hub.choose();
      bench.settle();
      unawaited(bench.hub.check());
      bench.settle();
      expect(bench.stage.passes, isEmpty);
      expect(bench.now.isSafeStart, isTrue);
      expect(bench.now.canCheck, isFalse);
      expect(bench.now.status, isA<HubSafeStart>());
    });

    _bench('a check that reached nobody is not the one of the day: who comes '
        'later, with a line, has it checked again', (time) {
      ShelfView failed() => shelfOf(
        installed: [installedOf('alpha', from: 'one')],
        repositories: [
          repositoryOf(
            'one',
            items: [itemOf('alpha')],
            checkedAt: clock.now(),
            fault: faultOf(CatalogFaultCode.noHost, host: 'one.test'),
          ),
        ],
      );
      final bench = _Bench(time, shelf: _old());
      bench.hub.choose();
      bench.settle();
      bench.stage.pass.end(unreached: 1);
      bench.stage.shelve(failed());
      bench.settle();
      expect(bench.now.status, const HubOffline());
      bench.hub.choose();
      bench.pass(const Duration(hours: 1));
      expect(bench.stage.passes, hasLength(1), reason: 'not before their eyes');
      expect(bench.now.status, const HubOffline());

      bench.leave();
      bench.pass(const Duration(hours: 1));
      bench.look();
      expect(bench.now.status, isA<HubNotChecked>());
      expect(bench.stage.passes, hasLength(1), reason: 'only shown');
      bench.hub.choose();
      bench.settle();
      expect(bench.stage.passes, hasLength(2));

      // This one reaches its host, and is the day's.
      bench.stage.pass.end();
      bench.stage.shelve(_calm(ago: Duration.zero));
      bench.settle();
      bench.leave();
      bench.pass(const Duration(hours: 1));
      bench.look();
      bench.hub.choose();
      bench.settle();
      expect(bench.stage.passes, hasLength(2));
    });

    _bench('comes back a day later, it checks once more', (time) {
      final bench = _Bench(time, shelf: _old());
      bench.hub.choose();
      bench.settle();
      bench.stage.pass.end();
      bench.stage.shelve(_calm(ago: Duration.zero));
      bench.settle();
      bench.leave();
      bench.pass(const Duration(hours: 25));
      bench.look();
      bench.hub.choose();
      bench.settle();
      expect(bench.stage.passes, hasLength(2));
    });
  });

  group('a check', () {
    _bench('counts its lists, then what it brings, and leaves the button to '
        'itself', (time) {
      final bench = _Bench(time, page: _installed, shelf: _calm());
      bench.hub.choose();
      unawaited(bench.hub.check());
      bench.settle();
      expect(bench.now.isChecking, isTrue);

      bench.stage.pass.checked(0, 3);
      bench.settle();
      expect(bench.now.status, const HubChecking(total: 3));
      bench.stage.pass.checked(3, 3);
      bench.stage.pass.updating('alpha', '2');
      bench.settle();
      expect(bench.now.status, const HubUpdating(1));
      expect(bench.row('alpha').note, isA<HubWorking>());

      bench.stage.pass.updated('alpha', '2');
      bench.stage.pass.end(updated: ['alpha']);
      bench.settle();
      expect(bench.now.isChecking, isFalse);
      expect(bench.now.status, isA<HubBrought>());
    });

    _bench('says how many repositories it brought, whoever brought them', (
      time,
    ) {
      final bench = _Bench(time, shelf: _calm());
      bench.hub.choose();
      unawaited(bench.hub.check());
      bench.settle();
      bench.stage.pass.end(
        repositories: {
          'Reef': ['Tide', 'Foam'],
          'Dune': ['Cliff'],
        },
      );
      bench.settle();
      expect(
        bench.now.status,
        isA<HubBrought>().having((it) => it.repositories, 'repositories', 3),
      );
    });

    _bench('a step makes the status and one row anew, and nothing else', (
      time,
    ) {
      final bench = _Bench(
        time,
        page: _installed,
        shelf: shelfOf(
          installed: [
            for (var i = 0; i < 40; i++) installedOf('e$i', from: 'one'),
          ],
          repositories: [
            repositoryOf(
              'one',
              items: [for (var i = 0; i < 40; i++) itemOf('e$i')],
              checkedAt: _ago(const Duration(hours: 1)),
            ),
          ],
        ),
      );
      unawaited(bench.hub.check());
      bench.settle();
      bench.stage.pass.checked(1, 1);
      bench.settle();
      final (before, hub) = (bench.rows, bench.now.rows);
      bench.stage.pass.updating('e7', '2');
      bench.settle();
      final after = bench.rows;
      final changed = [
        for (final (at, row)
            in after.section(HubSectionKind.installed)!.rows.indexed)
          if (!identical(
            row,
            before.section(HubSectionKind.installed)!.rows[at],
          ))
            row.key,
      ];
      expect(changed, [extensionToken('e7')]);
      expect(
        bench.now.rows.sections,
        same(hub.sections),
        reason: 'its repositories are none of it',
      );
    });

    /// What a check leaves: `zulu` needs the person now, and goes first.
    ShelfView brought() => shelfOf(
      installed: [
        installedOf('alpha', from: 'one'),
        installedOf(
          'zulu',
          from: 'one',
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.badDownload,
            attempts: 2,
          ),
        ),
      ],
      repositories: [
        repositoryOf(
          'one',
          items: [itemOf('alpha'), itemOf('zulu')],
          checkedAt: clock.now(),
        ),
      ],
    );
    ShelfView stood() => shelfOf(
      installed: [
        installedOf('alpha', from: 'one'),
        installedOf('zulu', from: 'one'),
      ],
      repositories: [
        repositoryOf(
          'one',
          items: [itemOf('alpha'), itemOf('zulu')],
          checkedAt: _ago(const Duration(hours: 1)),
        ),
      ],
    );

    _bench('that ends at the top begins a new visit, also for the shelf that '
        'tells of it a moment later', (time) {
      final bench = _Bench(time, page: _installed, shelf: stood());
      unawaited(bench.hub.check());
      bench.settle();
      bench.stage.pass.end();
      bench.settle();
      expect(bench.rows.names(HubSectionKind.installed), ['alpha', 'zulu']);
      bench.pass(const Duration(milliseconds: 60));
      bench.stage.shelve(brought());
      bench.settle();
      expect(bench.rows.names(HubSectionKind.installed), ['zulu', 'alpha']);
    });

    _bench('that ends further down moves nothing', (time) {
      final bench = _Bench(time, page: _installed, shelf: stood());
      unawaited(bench.hub.check());
      bench.settle();
      bench.hub.pageScrolled(atTop: false);
      bench.stage.pass.end();
      bench.settle();
      bench.stage.shelve(brought());
      bench.settle();
      expect(bench.rows.names(HubSectionKind.installed), ['alpha', 'zulu']);
    });

    _bench('moves nothing once the person has touched the page since', (time) {
      final bench = _Bench(time, page: _installed, shelf: stood());
      unawaited(bench.hub.check());
      bench.settle();
      bench.stage.pass.end();
      bench.settle();
      bench.hub.touched();
      bench.stage.shelve(brought());
      bench.settle();
      expect(bench.rows.names(HubSectionKind.installed), ['alpha', 'zulu']);
    });

    _bench('of one repository asks for that one alone', (time) {
      final bench = _Bench(time, shelf: _calm());
      unawaited(bench.hub.check(repository: tokenOf('one')));
      bench.settle();
      expect(
        bench.stage.pass.asked.reach,
        isA<CatalogReachOne>().having(
          (reach) => reach.url,
          'its address',
          addressOf('one'),
        ),
      );
      // One that isn't there any more is nothing to check, and not all.
      bench.stage.pass.end();
      bench.settle();
      unawaited(bench.hub.check(repository: tokenOf('gone')));
      bench.settle();
      expect(bench.stage.passes, hasLength(1));
    });
  });

  group('the visit', () {
    _bench('left, it is over: what was done is not said again', (time) {
      final bench = _Bench(time, page: _installed, shelf: _calm());
      bench.stage.shelve(
        shelfOf(
          installed: [
            installedOf('alpha', from: 'one'),
            installedOf('aaron', from: 'one'),
          ],
          repositories: [
            repositoryOf(
              'one',
              items: [itemOf('alpha'), itemOf('aaron')],
              checkedAt: _ago(const Duration(hours: 1)),
            ),
          ],
        ),
      );
      bench.settle();
      expect(bench.rows.names(HubSectionKind.installed), ['alpha', 'aaron']);
      expect(bench.row('aaron').note, isA<HubSaid>());

      bench.leave();
      bench.look();
      expect(bench.rows.names(HubSectionKind.installed), ['aaron', 'alpha']);
      expect(bench.row('aaron').note, isNull);
    });

    _bench('goes on when another page takes the place at once, as a window '
        'turns', (time) {
      ShelfView shelf(List<ShelfInstalled> installed) => shelfOf(
        installed: installed,
        repositories: [
          for (final name in ['one', 'two'])
            repositoryOf(
              name,
              items: [itemOf('in-$name')],
              checkedAt: _ago(const Duration(hours: 1)),
            ),
        ],
      );
      final first = installedOf('in-one', from: 'one');
      final bench = _Bench(time, shelf: shelf([first]));
      bench.hub.choose();
      bench.hub.search('in');
      final old = bench._page!;
      bench.hub.closed();
      bench.look();
      old.close();
      bench.settle();
      bench.stage.shelve(shelf([first, installedOf('in-two', from: 'two')]));
      bench.settle();
      expect(bench.now.query, 'in');
      // It moves up to those in use at the next visit.
      expect(bench.now.rows.keys(HubSectionKind.inUse), [tokenOf('one')]);
      expect(bench.now.rows.keys(HubSectionKind.repositories), [
        tokenOf('two'),
      ]);
    });

    _bench('is kept with its query for a while, and then let go', (time) {
      final bench = _Bench(time, shelf: _calm());
      bench.hub.search('alp');
      bench.pass(const Duration(seconds: 1));
      final hub = bench.hub;
      bench.leave();
      bench.pass(kShelfKept - const Duration(seconds: 1));
      bench.look();
      expect(identical(bench.hub, hub), isTrue);
      expect(bench.now.query, 'alp');
      // It is kept again, for as long, after it was looked at again.
      bench.leave();
      bench.pass(kShelfKept - const Duration(seconds: 1));
      final provider = hubControllerProvider(_hub);
      expect(bench.container.read(provider.exists), isTrue);
      bench.pass(const Duration(seconds: 2));
      expect(bench.container.read(provider.exists), isFalse);
    });

    // 6C-13c. What the row says is test/features/extensions/domain's.
    group('says that updates come from another source since', () {
      HubNote? note(_Bench bench) => bench.row('alpha').note;
      final one = {idOf('alpha').id: tokenOf('one')};

      /// The person has the page on the screen: its section, and nothing over it.
      void see(_Bench bench) {
        bench.hub
          ..choose()
          ..shows(bench, isShown: true);
        bench.settle();
      }

      _bench('for as long as it lasts, and never again', (time) {
        final bench = _Bench(
          time,
          page: _installed,
          shelf: _calm(),
          before: (stage) => stage.sources.moves('alpha', to: 'one'),
        );
        expect(note(bench), isA<HubNewSource>());
        bench.hub.shows(bench, isShown: true);
        bench.settle();
        expect(
          bench.stage.sources.seen,
          isEmpty,
          reason: 'it only stands beside the list of the sections',
        );

        see(bench);
        expect(bench.stage.sources.seen, [one]);
        expect(note(bench), isA<HubNewSource>(), reason: 'the store forgot it');
        // A check that ends takes nothing from it.
        bench.stage.shelve(_calm(ago: Duration.zero));
        bench.settle();
        expect(note(bench), isA<HubNewSource>());

        bench.hub.shows(bench, isShown: false);
        bench.leave();
        bench.look();
        see(bench);
        expect(note(bench), isNull);
        expect(bench.stage.sources.seen, [one]);
      });

      _bench('when a check found it before the person\'s eyes', (time) {
        final bench = _Bench(time, page: _installed, shelf: _calm());
        see(bench);
        expect(note(bench), isNull);
        bench.stage.sources.moves('alpha', to: 'one');
        bench.settle();
        expect(note(bench), isA<HubNewSource>());
        expect(bench.stage.sources.seen, [one]);
      });

      _bench('and has told nobody while another page is over the hub', (time) {
        final bench = _Bench(time, page: _installed, shelf: _calm());
        see(bench);
        bench.hub.shows(bench, isShown: false);
        bench.stage.sources.moves('alpha', to: 'one');
        bench.settle();
        expect(note(bench), isA<HubNewSource>());
        expect(bench.stage.sources.seen, isEmpty);
        bench.hub.shows(bench, isShown: true);
        bench.settle();
        expect(bench.stage.sources.seen, [one]);
      });

      _bench('and has told nobody while the app is away', (time) {
        final bench = _Bench(time, page: _installed, shelf: _calm());
        see(bench);
        bench.stage.isInFront.value = false;
        // The check goes on without them.
        bench.stage.sources.moves('alpha', to: 'one');
        bench.settle();
        expect(note(bench), isA<HubNewSource>());
        expect(
          bench.stage.sources.seen,
          isEmpty,
          reason: 'the system may end the app before they come back',
        );
        bench.stage.isInFront.value = true;
        bench.settle();
        expect(bench.stage.sources.seen, [one]);
        expect(note(bench), isA<HubNewSource>());
      });

      _bench('and has told nobody while the hub stands, or the page of a '
          'repository: neither has its row', (time) {
        final bench = _Bench(time, shelf: _calm());
        see(bench);
        bench.stage.sources.moves('alpha', to: 'one');
        bench.settle();
        expect(bench.stage.sources.seen, isEmpty);
        bench.hub.openRepository(tokenOf('one'));
        bench.settle();
        expect(bench.stage.sources.seen, isEmpty);
        bench.hub.closeRepository(tokenOf('one'));
        bench.settle();

        bench.hub.openRepository(_installed);
        bench.settle();
        bench.hub.shows(bench, isShown: true);
        bench.settle();
        expect(bench.stage.sources.seen, [one]);
      });

      _bench('and a search that finds it tells it too', (time) {
        final bench = _Bench(time, shelf: _calm());
        see(bench);
        bench.stage.sources.moves('alpha', to: 'one');
        bench.hub.search('alp');
        bench.pass(const Duration(seconds: 1));
        expect(note(bench), isA<HubNewSource>());
        expect(bench.stage.sources.seen, [one]);
      });

      _bench('and has told nobody while another line stands in front of it', (
        time,
      ) {
        ShelfView shelf({String? offered}) => shelfOf(
          installed: [installedOf('alpha', from: 'one', offered: offered)],
          repositories: [
            repositoryOf(
              'one',
              items: [itemOf('alpha', version: offered ?? '1')],
              checkedAt: _ago(const Duration(hours: 2)),
            ),
          ],
        );
        final bench = _Bench(
          time,
          page: _installed,
          shelf: shelf(offered: '2'),
          before: (stage) => stage.sources.moves('alpha', to: 'one'),
        );
        see(bench);
        expect(note(bench), isA<HubNewer>());
        expect(bench.stage.sources.seen, isEmpty);

        bench.leave();
        bench.stage.shelve(shelf());
        bench.look();
        see(bench);
        expect(note(bench), isA<HubNewSource>());
        expect(bench.stage.sources.seen, [one]);
      });

      _bench('though the store cannot forget it, whose fault goes to the log '
          'without a name or an address', (time) {
        final bench = _Bench(
          time,
          page: _installed,
          shelf: _calm(),
          before: (stage) => stage.sources
            ..moves('alpha', to: 'one')
            ..fault = StateError(addressOf('one')),
        );
        see(bench);
        expect(note(bench), isA<HubNewSource>());
        final line = bench.stage.log.singleWhere(
          (line) => line.contains('new source'),
        );
        expect(line, contains('StateError'));
        expect(line.contains('one.test') || line.contains('alpha'), isFalse);
      });
    });

    _bench('stands still in its minutes while nobody looks', (time) {
      final bench = _Bench(time, shelf: _calm());
      bench.pass(const Duration(minutes: 3));
      expect(bench.time.periodicTimerCount, 1);
      bench.leave();
      expect(bench.time.periodicTimerCount, 0);
      bench.pass(const Duration(seconds: 90));
      bench.look();
      expect(bench.time.periodicTimerCount, 1);
      expect(bench.container.read(hubMinuteProvider), clock.now());
    });
  });

  group('the search', () {
    ShelfView many() => shelfOf(
      installed: [installedOf('alpha', from: 'one')],
      repositories: [
        repositoryOf(
          'one',
          items: [
            itemOf('alpha'),
            itemOf('alpine'),
            for (var i = 0; i < 300; i++) itemOf('beta$i'),
          ],
        ),
      ],
    );

    _bench('waits for the next key, and finds what the last one says', (time) {
      final bench = _Bench(time, shelf: many());
      bench.hub.search('b');
      bench.pass(const Duration(milliseconds: 60));
      bench.hub.search('beta299');
      bench.pass(const Duration(milliseconds: 60));
      expect(bench.now.rows.section(HubSectionKind.listed), isNull);
      expect(bench.now.query, '', reason: 'only a result is a new state');
      bench.pass(const Duration(seconds: 1));
      expect(bench.now.rows.names(HubSectionKind.listed), ['beta299']);
      expect(bench.now.query, 'beta299');
      expect(
        [for (final state in bench.states) state.rows]
            .expand((rows) => rows.section(HubSectionKind.listed)?.rows ?? [])
            .length,
        1,
        reason: 'the first query never came through',
      );
    });

    _bench('cleared, it brings the hub back at once', (time) {
      final bench = _Bench(time, shelf: many());
      bench.hub.search('alp');
      bench.pass(const Duration(seconds: 1));
      expect(bench.now.rows.names(HubSectionKind.listed), ['alpine']);
      bench.hub.search('  ');
      expect(bench.now.rows.section(HubSectionKind.listed), isNull);
      expect(bench.now.rows.section(HubSectionKind.installed), isNull);
      expect(bench.now.rows.keys(HubSectionKind.inUse), [tokenOf('one')]);
      expect(bench.now.query, '  ');
    });

    _bench('looks again when the shelf is another', (time) {
      final bench = _Bench(time, shelf: many());
      bench.hub.search('gamma');
      bench.pass(const Duration(seconds: 1));
      expect(bench.now.rows.foundNothing, isTrue);
      bench.stage.shelve(
        shelfOf(
          repositories: [
            repositoryOf('one', items: [itemOf('gamma')]),
          ],
        ),
      );
      bench.pass(const Duration(seconds: 1));
      expect(bench.now.rows.names(HubSectionKind.listed), ['gamma']);
    });
  });

  group("the person's work", () {
    ShelfView offered({String? installed}) => shelfOf(
      installed: [
        if (installed != null)
          installedOf(
            'alpha',
            version: installed,
            listed: '3',
            offered: installed == '3' ? null : '3',
            from: 'one',
          ),
      ],
      repositories: [
        repositoryOf(
          'one',
          items: [itemOf('alpha', version: '3', isNew: installed == null)],
          checkedAt: _ago(const Duration(hours: 1)),
        ),
      ],
    );

    _bench('two presses of Install are one, and it says what it did', (time) {
      final bench = _Bench(time, page: tokenOf('one'), shelf: offered());
      final gate = Completer<void>();
      bench.stage.catalog.onInstall = (_, _) => gate.future;
      final row = bench.row('alpha');
      expect(row.control, isA<HubInstall>());
      unawaited(bench.hub.press(row));
      unawaited(bench.hub.press(row));
      bench.settle();
      expect(bench.stage.catalog.installs, hasLength(1));
      expect(
        bench.stage.catalog.installs.single.repositoryUrl,
        addressOf('one'),
      );
      expect(bench.row('alpha').control, isA<HubBusy>());

      // The page goes, and comes back while the work is still at it.
      bench.leave();
      bench.look();
      expect(bench.row('alpha').control, isA<HubBusy>());

      bench.stage.plugins.put('alpha', version: '3', from: 'one');
      gate.complete();
      bench.settle();
      final done = bench.row('alpha');
      expect(done.control, isA<HubNoControl>());
      expect(
        done.note,
        isA<HubSaid>().having((note) => note.done, 'done', HubDone.installed),
      );
    });

    _bench('saved settings are told each time, and of nothing that is at '
        'work', (time) {
      final bench = _Bench(time, page: _installed, shelf: _calm());
      HubExtensionRow row() => bench.row('alpha');
      expect(row().control, const HubNoControl());
      bench.stage.settings.know(has: {'alpha'});
      bench.settle();
      expect(row().control, const HubSettings());
      // Its form is the page's to open.
      unawaited(bench.hub.press(row()));
      bench.settle();
      expect(row().note, isNull);

      final works = bench.container.read(hubWorksProvider(_hub.system).notifier)
        ..saved(idOf('alpha'));
      bench.settle();
      expect(row().note, const HubSaid(HubDone.saved));
      bench
        ..leave()
        ..pass(const Duration(hours: 1))
        ..look();
      expect(row().note, isNull, reason: 'a new visit');
      works.saved(idOf('alpha'));
      bench.settle();
      expect(row().note, const HubSaid(HubDone.saved));

      final gate = Completer<void>();
      bench.stage.catalog.onInstall = (_, _) => gate.future;
      unawaited(bench.hub.install(row(), from: tokenOf('one')));
      bench.settle();
      works.saved(idOf('alpha'));
      bench.settle();
      expect(row().control, const HubBusy());
      gate.complete();
      bench.settle();
    });

    _bench('one whose page was left goes on: the next page has it at work, '
        'takes no second press, and says what it did', (time) {
      final bench = _Bench(time, page: tokenOf('one'), shelf: offered());
      final work = Completer<void>();
      bench.stage.catalog.onInstall = (_, _) async {
        await work.future;
        bench.stage.plugins.put('alpha', version: '3', from: 'one');
      };
      HubExtensionRow alpha() => bench.row('alpha');
      unawaited(bench.hub.press(alpha()));
      bench
        ..settle()
        ..leave()
        // Past the time that what the page knew is kept.
        ..pass(const Duration(minutes: 10));
      final asked = bench.stage.catalog.installs.single;
      expect(asked.scope.isCancelled, isFalse);
      bench.look();
      expect(alpha().control, isA<HubBusy>());
      unawaited(bench.hub.press(alpha()));
      bench.settle();
      expect(bench.stage.catalog.installs, hasLength(1));
      work.complete();
      bench.settle();
      expect(alpha().note, isA<HubSaid>());
    });

    _bench('an install that something overtook says nothing', (time) {
      final bench = _Bench(time, page: tokenOf('one'), shelf: offered());
      unawaited(bench.hub.press(bench.row('alpha')));
      bench.settle();
      final row = bench.row('alpha');
      expect(row.note, isNull);
      expect(row.control, isA<HubInstall>());
    });

    _bench('one that fails says so, with its way on, also after the page was '
        'left, and Retry installs again', (time) {
      final bench = _Bench(time, page: tokenOf('one'), shelf: offered());
      bench.stage.catalog.onInstall = (id, _) async =>
          throw CatalogUnreachable(system: id.system, subject: 'one.test');
      unawaited(bench.hub.press(bench.row('alpha')));
      bench.settle();
      bench.leave();
      bench.look();
      final failed = bench.row('alpha');
      expect(failed.note, isA<HubFailed>());
      expect(
        failed.control,
        isA<HubWay>().having((way) => way.again, 'again', HubAgain.install),
      );

      bench.stage.catalog.onInstall = (_, _) async =>
          bench.stage.plugins.put('alpha', version: '3', from: 'one');
      unawaited(bench.hub.press(failed));
      bench.settle();
      expect(bench.stage.catalog.installs, hasLength(2));
      expect(bench.row('alpha').note, isA<HubSaid>());
    });

    _bench('what fails for no reason we know is logged by its type alone', (
      time,
    ) {
      final bench = _Bench(time, page: tokenOf('one'), shelf: offered());
      bench.stage.catalog.onInstall = (_, _) async =>
          throw FormatException('no JSON at ${addressOf('one')}');
      unawaited(bench.hub.press(bench.row('alpha')));
      bench.settle();
      expect(bench.row('alpha').note, isA<HubFailed>());
      expect(bench.stage.log.join('\n'), contains('FormatException'));
      expect(bench.stage.log.join('\n'), isNot(contains('k3y')));
      expect('${bench.states}', isNot(contains('k3y')));
      expect('${bench.states}', isNot(contains('one.test/')));
    });

    _bench('a newer version takes the place of the one that is there', (time) {
      final bench = _Bench(
        time,
        page: _installed,
        shelf: offered(installed: '1'),
      );
      bench.stage.catalog.onInstall = (_, _) async =>
          bench.stage.plugins.put('alpha', version: '3', from: 'one');
      final row = bench.row('alpha');
      unawaited(bench.hub.install(row, from: tokenOf('one')));
      bench.settle();
      expect(
        bench.row('alpha').note,
        isA<HubSaid>()
            .having((note) => note.done, 'done', HubDone.updated)
            .having((note) => note.version, 'version', '3'),
      );
    });

    _bench('one whose files are damaged is installed again from its own '
        'repository', (time) {
      final bench = _Bench(
        time,
        page: _installed,
        shelf: shelfOf(
          installed: [
            installedOf(
              'alpha',
              from: 'one',
              failure: failureOf(
                ExtensionFailureKinds.load,
                CatalogFaultCode.badDownload,
              ),
            ),
          ],
          repositories: [
            repositoryOf(
              'one',
              items: [itemOf('alpha')],
              checkedAt: _ago(const Duration(hours: 1)),
            ),
          ],
        ),
      );
      unawaited(bench.hub.press(bench.row('alpha')));
      bench.settle();
      expect(bench.stage.catalog.installs.single.plugin, idOf('alpha'));
    });

    _bench('one that does not load is loaded again, and not installed', (time) {
      final bench = _Bench(
        time,
        page: _installed,
        shelf: shelfOf(
          installed: [
            installedOf(
              'alpha',
              from: 'one',
              failure: failureOf(
                ExtensionFailureKinds.load,
                CatalogFaultCode.loadFailed,
              ),
            ),
          ],
        ),
      );
      final row = bench.row('alpha');
      expect(
        row.control,
        isA<HubWay>().having((way) => way.again, 'again', HubAgain.load),
      );
      unawaited(bench.hub.press(row));
      bench.settle();
      expect(bench.stage.catalog.installs, isEmpty);
      // The test's runtime has no such package, so it says that it failed.
      expect(bench.stage.log.single, contains('load failed (StateError)'));
    });

    _bench('an uninstall says so where the row stands', (time) {
      final bench = _Bench(time, page: _installed, shelf: _calm());
      unawaited(bench.hub.remove(idOf('alpha')));
      bench.settle();
      expect(bench.stage.catalog.uninstalled, [idOf('alpha')]);
      expect(
        bench.row('alpha').note,
        isA<HubSaid>().having((note) => note.done, 'done', HubDone.removed),
      );
    });
  });

  group('a window on its way', () {
    final alpha = cloudIdOf('alpha');
    _Bench at(FakeAsync time, String? page) {
      final bench = _Bench(
        time,
        system: HubSystem.cloudstream,
        page: page,
        shelf: cloudStreamed(_calm()),
        prefs: {PrefKeys.cloudStreamEnabled.name: true},
      );
      bench.hub
        ..opened()
        ..choose();
      return bench;
    }

    _bench('goes with the page it was asked for on, and with no other', (time) {
      final bench = at(time, _installed);
      final windows = bench.stage.cloudStream.windows;
      final (under, over) = (Object(), Object());
      bench.hub.shows(over, of: _installed, isShown: true);
      unawaited(bench.hub.openWindow(alpha));
      bench.settle();
      expect(windows.asked.single.id, alpha);

      // A back swipe that is given up shows the hub's page under it for a moment.
      bench.hub
        ..shows(under, isShown: true)
        ..shows(under, isShown: false);
      bench.settle();
      expect(windows.cancelled, isEmpty);
      // A window that turns takes the hub's page away.
      bench.hub
        ..goes(under)
        ..left();
      bench.settle();
      expect(windows.cancelled, isEmpty);

      bench.hub
        ..goes(over)
        ..left(of: _installed);
      bench.settle();
      expect(windows.cancelled, [alpha]);
    });

    _bench('goes on while its page stands anew, and not for another '
        "repository's", (time) {
      final bench = at(time, _installed);
      final windows = bench.stage.cloudStream.windows;
      final (first, second) = (Object(), Object());
      bench.hub.shows(first, of: _installed, isShown: true);
      unawaited(bench.hub.openWindow(alpha));
      bench.settle();

      bench.hub
        ..shows(second, of: _installed, isShown: true)
        ..goes(first)
        ..left(of: _installed);
      bench.settle();
      expect(windows.cancelled, isEmpty);

      bench.hub
        ..shows(Object(), of: tokenOf('one'), isShown: true)
        ..goes(second)
        ..left(of: _installed);
      bench.settle();
      expect(windows.cancelled, [alpha]);
    });

    _bench("goes with the hub's page as another covers it", (time) {
      final bench = at(time, null);
      final windows = bench.stage.cloudStream.windows;
      final hub = Object();
      bench.hub.shows(hub, isShown: true);
      unawaited(bench.hub.openWindow(alpha));
      bench.settle();
      expect(windows.asked.single.id, alpha);

      bench.hub.shows(hub, isShown: false);
      bench.settle();
      expect(windows.cancelled, [alpha]);
    });
  });

  group('a site that checks', () {
    ShelfView met(String host) => shelfOf(
      repositories: [
        repositoryOf(
          'one',
          items: [itemOf('alpha')],
          checkedAt: _ago(const Duration(hours: 1)),
          fault: faultOf(CatalogFaultCode.needsPerson, host: host),
        ),
      ],
    );

    _bench('once it is passed, what it stood in the way of is done', (time) {
      final bench = _Bench(time, shelf: met('one.test'));
      bench.stage.siteCheck('one.test', HostCheckState.needsPerson);
      bench.settle();
      final row = bench.now.rows.repository('one');
      expect(
        row.control,
        isA<HubWay>().having((way) => way.way, 'way', FaultWay.verify),
      );
      final answer = Completer<bool>();
      bench.stage.checks.verifyAnswer = (_) => answer.future;
      unawaited(bench.hub.press(row));
      bench.settle();
      expect(bench.stage.checks.verifyCalls, ['one.test']);
      expect(bench.stage.passes, isEmpty);
      answer.complete(true);
      bench.settle();
      expect(bench.stage.pass.asked.reach, isA<CatalogReachOne>());
    });

    _bench('is met again and again by a search, which builds no row', (time) {
      final bench = _Bench(time, shelf: met('one.test'));
      bench.stage.siteCheck('one.test', HostCheckState.needsPerson);
      bench.settle();
      final before = bench.now;
      for (var i = 0; i < 3; i++) {
        bench.stage.siteCheck('one.test', HostCheckState.needsPerson);
        bench.settle();
      }
      expect(bench.now, same(before));
      bench.stage.siteCheck('one.test', HostCheckState.cleared);
      bench.settle();
      expect(bench.now, isNot(same(before)));
    });

    _bench('left alone, it does nothing more', (time) {
      final bench = _Bench(time, shelf: met('one.test'));
      bench.stage.siteCheck('one.test', HostCheckState.needsPerson);
      bench.settle();
      unawaited(bench.hub.press(bench.now.rows.repository('one')));
      bench.settle();
      expect(bench.stage.checks.verifyCalls, ['one.test']);
      expect(bench.stage.passes, isEmpty);
    });

    _bench('a host whose name was kept back is not opened: the same again '
        'instead', (time) {
      final bench = _Bench(time, shelf: met('….one.test'));
      final row = bench.now.rows.repository('one');
      unawaited(bench.hub.press(row));
      bench.settle();
      expect(bench.stage.checks.verifyCalls, isEmpty);
      expect(bench.stage.pass.asked.reach, isA<CatalogReachOne>());
    });
  });

  group("a site's check that names an extension", () {
    void registers(_Bench bench, String id) {
      unawaited(
        bench.container
            .read(skyStreamRuntimeProvider)
            .register(
              SkyStreamPluginSource(
                packageName: id,
                version: 1,
                manifest: {'packageName': id, 'name': id, 'version': 1},
                script: '',
              ),
            ),
      );
      bench.settle();
    }

    _bench("stands on that one's row alone, and once it is passed there is "
        'nothing to do again', (time) {
      final bench = _Bench(
        time,
        page: _installed,
        shelf: shelfOf(
          installed: [
            installedOf('alpha', from: 'one'),
            installedOf('beta', from: 'one'),
          ],
          repositories: [
            repositoryOf(
              'one',
              items: [itemOf('alpha'), itemOf('beta')],
              checkedAt: _ago(const Duration(hours: 1)),
            ),
          ],
        ),
      );
      registers(bench, 'alpha');
      // By the name the JS bridge files a search's request under.
      bench.stage.siteCheck(
        'site.test',
        HostCheckState.needsPerson,
        met: {'js:alpha'},
      );
      bench.settle();
      final alpha = bench.row('alpha');
      expect(
        alpha.note,
        isA<HubAtSite>().having((note) => note.host, 'host', 'site.test'),
      );
      expect(
        alpha.control,
        isA<HubWay>().having((way) => way.way, 'way', FaultWay.verify),
      );
      expect(bench.row('beta').note, isNull);
      expect(bench.now.rows.repository('one').control, isA<HubNoControl>());

      bench.stage.checks.verifyAnswer = (_) async => true;
      unawaited(bench.hub.press(alpha));
      bench.settle();
      expect(bench.stage.checks.verifyCalls, ['site.test']);
      expect(bench.stage.passes, isEmpty);
      expect(bench.stage.catalog.installs, isEmpty);
    });
  });

  group('what the person sets', () {
    _bench('the switch, an address and a removal reach the catalog', (time) {
      final bench = _Bench(time, shelf: _calm());
      unawaited(bench.hub.setEnabled(idOf('alpha'), false));
      unawaited(
        bench.hub.add('  https://two.test/repo.json ', scope: CallScope()),
      );
      unawaited(bench.hub.removeRepository(tokenOf('one')));
      bench.settle();
      expect(bench.stage.catalog.switched.single.enabled, isFalse);
      expect(
        bench.stage.catalog.added.single.address,
        'https://two.test/repo.json',
      );
      expect(bench.stage.catalog.removed, [addressOf('one')]);
    });

    _bench(
      'a switch is moved before the catalog has it, and moves back when it '
      'could not be written',
      (time) {
        final bench = _Bench(time, page: _installed, shelf: _calm());
        final writes = <Completer<void>>[];
        bench.stage.catalog.onSetEnabled = (_, _) =>
            (writes..add(Completer())).last.future;
        bool? isOn() => bench.row('alpha').toggle?.isOn;
        CatalogError? error;
        void press(bool enabled) => unawaited(
          bench.hub
              .setEnabled(idOf('alpha'), enabled)
              .then((it) => error = it ?? error),
        );
        bench.settle();
        expect(isOn(), isTrue);
        press(false);
        bench.settle();
        expect(isOn(), isFalse);
        writes.single.completeError(StateError('full'));
        bench.settle();
        expect(error, isA<CatalogUnexpected>());
        expect(isOn(), isTrue);

        press(false);
        bench.settle();
        expect(isOn(), isFalse);
        // The shelf says the old one a moment longer.
        writes.last.complete();
        bench.settle();
        expect(isOn(), isFalse);
      },
    );

    _bench('what goes wrong comes back as an error, a cancel as none', (time) {
      final bench = _Bench(time, shelf: _calm());
      CatalogError? error;
      bench.stage.catalog.onRemove = (url) async =>
          throw StateError('no row at $url');
      unawaited(
        bench.hub
            .removeRepository(tokenOf('one'))
            .then((it) => error = it.error),
      );
      bench.settle();
      expect(error, isA<CatalogUnexpected>());
      expect(bench.stage.log.join('\n'), isNot(contains('k3y')));
      expect('${bench.states}', isNot(contains('k3y')));
      bench.stage.catalog.onRemove = (_) async =>
          throw ExtensionCancelled(idOf('x'));
      unawaited(
        bench.hub
            .removeRepository(tokenOf('one'))
            .then((it) => error = it.error),
      );
      bench.settle();
      expect(error, isNull);
    });

    _bench('what came of an address is said by a name and a token, and never '
        'with the address', (time) {
      const typed = 'https://two.test/k3y-of-mine/repo.json';
      final bench = _Bench(time, shelf: _calm());
      AddOutcome? outcome;
      final read = <(int, int)>[];
      AddOutcome add(
        Future<CatalogRepositoryView> Function(CallScope scope) answer,
      ) {
        outcome = null;
        bench.stage.catalog.onAdd = (_, scope) => answer(scope);
        unawaited(
          bench.hub
              .add(
                typed,
                scope: CallScope(),
                onRead: (done, of) => read.add((done, of)),
              )
              .then((it) => outcome = it),
        );
        bench.settle();
        return outcome!;
      }

      final outcomes = [
        add(
          (_) async => repoView(
            typed,
            name: '  Orbit\n Anime ',
            packages: [packageView(idOf('a')), packageView(idOf('b'))],
          ),
        ),
        add((_) async => repoView(typed)),
        add((_) async {
          bench.stage.catalog.tellStep!(const CatalogChecked(1, 3));
          return CatalogRepositoryView(
            url: typed,
            kind: 'collection',
            name: 'Faraway',
            position: 0,
            enabled: true,
            brought: const ['https://a.test/k3y/repo.json'],
            skipped: [
              (
                host: 'b.test',
                fault: CatalogFault(
                  kind: CatalogErrorKind.notARepository,
                  code: CatalogFaultCode.notFound,
                ),
              ),
            ],
          );
        }),
        add(
          (_) async => throw const CatalogAlreadyAdded(
            system: ExtensionSystem.skystream,
            subject: 'skystream:two.test',
            url: typed,
            name: 'Orbit',
          ),
        ),
        add(
          (_) async => throw const CatalogUnreachable(
            system: ExtensionSystem.skystream,
            subject: 'skystream:two.test',
            code: CatalogFaultCode.noHost,
            host: 'two.test',
          ),
        ),
        add((_) async => throw StateError('no $typed')),
        add((_) async => throw ExtensionCancelled(idOf('x'))),
      ];

      final token = shelfTokenOf(typed);
      expect(outcomes[0], isA<AddDone>());
      final done = outcomes[0] as AddDone;
      expect(
        (done.token, done.name, done.lists, done.isCollection),
        (token, 'Orbit Anime', 2, false),
      );
      expect((outcomes[1] as AddDone).name, 'two.test');
      final followed = outcomes[2] as AddDone;
      expect(followed.isCollection, isTrue);
      expect(followed.brought, [shelfTokenOf('https://a.test/k3y/repo.json')]);
      expect(followed.skipped.single.host, 'b.test');
      expect(read, [(1, 3)]);
      final already = outcomes[3] as AddAlready;
      expect((already.token, already.name), (token, 'Orbit'));
      expect((outcomes[4] as AddRefused).fault.code, CatalogFaultCode.noHost);
      expect(
        (outcomes[5] as AddRefused).fault.code,
        CatalogFaultCode.unexpected,
      );
      expect(outcomes[6], isA<AddDropped>());
      expect(
        [...outcomes.map((one) => '$one'), ...bench.stage.log].join('\n'),
        isNot(contains('k3y')),
      );
    });

    _bench('a collection that is followed already says so, unless it brought '
        "something, or couldn't", (time) {
      final bench = _Bench(
        time,
        shelf: shelfOf(repositories: [collectionOf('sky')]),
      );
      AddOutcome? add({
        List<String> brought = const [],
        List<CatalogSkipped> skipped = const [],
      }) {
        bench.stage.catalog.onAdd = (_, _) async => CatalogRepositoryView(
          url: addressOf('sky'),
          kind: 'collection',
          name: 'Faraway',
          position: 0,
          enabled: true,
          brought: brought,
          skipped: skipped,
        );
        AddOutcome? outcome;
        unawaited(
          bench.hub
              .add(addressOf('sky'), scope: CallScope())
              .then((it) => outcome = it),
        );
        bench.settle();
        return outcome;
      }

      expect(add(), isA<AddAlready>());
      expect(add(brought: ['https://a.test/repo.json']), isA<AddDone>());
      expect(
        add(
          skipped: [
            (host: 'b.test', fault: faultOf(CatalogFaultCode.notFound)),
          ],
        ),
        isA<AddDone>(),
      );
    });

    _bench("the GitHub proxy is a row's way on while it is off", (time) {
      final bench = _Bench(
        time,
        shelf: shelfOf(
          repositories: [
            repositoryOf(
              'one',
              items: null,
              fault: faultOf(CatalogFaultCode.noHost, host: githubFileServer),
            ),
          ],
        ),
      );
      final row = bench.now.rows.repository('one');
      expect(
        row.control,
        isA<HubWay>().having((way) => way.way, 'way', FaultWay.network),
      );
      // The page opens Settings: there is nothing to do here.
      unawaited(bench.hub.press(row));
      bench.settle();
      expect(bench.stage.passes, isEmpty);

      unawaited(
        bench.container
            .read(preferencesProvider)
            .set(PrefKeys.githubProxyEnabled, true),
      );
      bench.settle();
      expect(
        bench.now.rows.repository('one').control,
        isA<HubWay>().having((way) => way.way, 'way', FaultWay.retry),
      );
    });
  });

  group("a person's installs in the app's queue", () {
    ShelfView listing(
      List<String> names, {
      List<String> installed = const [],
      List<String> repositories = const ['one'],
    }) => shelfOf(
      installed: [for (final name in installed) installedOf(name, from: 'one')],
      repositories: [
        for (final repository in repositories)
          repositoryOf(
            repository,
            items: [
              for (final name in names) itemOf(name, version: '3', isNew: true),
            ],
            checkedAt: _ago(const Duration(hours: 1)),
          ),
      ],
    );

    HubWorks worksOf(_Bench bench) =>
        bench.container.read(hubWorksProvider(_hub.system).notifier);

    Map<String, HubWork> workOf(_Bench bench) => {
      for (final MapEntry(:key, :value)
          in bench.container.read(hubWorksProvider(_hub.system)).entries)
        key.id: value,
    };

    /// What "Install all" asks for [name].
    Future<InstallEnd> all(
      _Bench bench,
      String name, {
      bool Function()? isWanted,
    }) => worksOf(bench).install(
      idOf(name),
      url: addressOf('one'),
      from: tokenOf('one'),
      version: '3',
      isOwn: false,
      isWanted: isWanted,
    );

    _bench('a row is at work from the press on, and one of "Install all" from '
        'its turn on, so that it can still be pressed', (time) {
      final names = ['a', 'b', 'c', 'd'];
      final bench = _Bench(time, page: tokenOf('one'), shelf: listing(names));
      final gates = {for (final name in names) name: Completer<void>()};
      bench.stage.catalog.onInstall = (id, _) => gates[id.id]!.future;
      final ends = <String, InstallEnd>{};
      for (final name in names) {
        unawaited(all(bench, name).then((end) => ends[name] = end));
      }
      bench.settle();
      expect(workOf(bench).keys, ['a', 'b']);
      expect(bench.stage.catalog.begun, [idOf('a'), idOf('b')]);

      unawaited(bench.hub.press(bench.row('d')));
      bench.settle();
      expect(workOf(bench).keys, ['a', 'b', 'd']);
      expect(bench.stage.catalog.installs, hasLength(4), reason: 'one of d');

      bench.stage.plugins.put('a', version: '3', from: 'one');
      gates['a']!.complete();
      bench.settle();
      expect(bench.stage.catalog.begun.last, idOf('d'), reason: 'before c');
      expect(ends, {'a': const InstallDone('3')});

      gates['d']!.completeError(
        CatalogUnreachable(system: _hub.system, subject: 'one.test'),
      );
      bench.settle();
      expect(workOf(bench)['d'], isA<HubWorkFailed>());
      expect(ends['d'], isA<InstallFailed>(), reason: 'both askers hear it');
    });

    _bench('what fails after its repository went is no failure', (time) {
      final bench = _Bench(
        time,
        page: tokenOf('one'),
        shelf: listing(['a'], repositories: ['one', 'two']),
      );
      final gate = Completer<void>();
      bench.stage.catalog.onInstall = (_, _) => gate.future;
      unawaited(bench.hub.press(bench.row('a')));
      bench.settle();
      unawaited(bench.hub.removeRepository(tokenOf('one')));
      bench.settle();
      bench.stage.shelve(listing(['a'], repositories: ['two']));
      bench.settle();
      expect(bench.stage.catalog.installs.single.scope.isCancelled, isTrue);
      gate.completeError(
        CatalogUnreachable(system: _hub.system, subject: 'one.test'),
      );
      bench.settle();
      expect(workOf(bench), isEmpty);
    });

    _bench('a repository that goes gives the turns of its installs back', (
      time,
    ) {
      final bench = _Bench(
        time,
        page: tokenOf('one'),
        shelf: listing(['a', 'b', 'c'], repositories: ['one', 'two']),
      );
      bench.stage.catalog.onInstall = (_, _) => Completer<void>().future;
      for (final name in ['a', 'b']) {
        unawaited(bench.hub.press(bench.row(name)));
      }
      bench.settle();
      unawaited(bench.hub.removeRepository(tokenOf('one')));
      bench.settle();
      bench.stage.shelve(listing(['a', 'b', 'c'], repositories: ['two']));
      bench.settle();
      unawaited(
        worksOf(bench).install(idOf('c'), url: addressOf('two'), version: '3'),
      );
      bench.settle();
      expect(bench.stage.catalog.begun, contains(idOf('c')));
    });

    _bench('added again, a press is another install', (time) {
      final bench = _Bench(time, shelf: listing(['a']));
      bench.stage.catalog.onInstall = (id, scope) =>
          scope.whenCancelled.then((_) => throw ExtensionCancelled(id));
      void install() => unawaited(
        worksOf(bench).install(idOf('a'), url: addressOf('one'), version: '3'),
      );
      install();
      bench.settle();
      unawaited(bench.hub.removeRepository(tokenOf('one')));
      bench.settle();
      expect(workOf(bench), isEmpty);
      install();
      bench.settle();
      expect(
        [for (final one in bench.stage.catalog.installs) one.scope.isCancelled],
        [true, false],
      );
      expect(workOf(bench)['a'], isA<HubWorkRuns>());
    });

    _bench('the row of one that was given up is free at once, and its late end '
        "says nothing on the next one's", (time) {
      final bench = _Bench(time, shelf: listing(['a']));
      // Neither ends with its cancel: they wait for the catalog's lock, say.
      final gates = <Completer<void>>[];
      bench.stage.catalog.onInstall = (_, _) {
        gates.add(Completer());
        return gates.last.future;
      };
      final ends = <InstallEnd>[];
      void install() => unawaited(
        worksOf(bench)
            .install(idOf('a'), url: addressOf('one'), version: '3')
            .then(ends.add),
      );
      install();
      bench.settle();
      unawaited(bench.hub.removeRepository(tokenOf('one')));
      bench.settle();
      expect(gates, hasLength(1));
      expect(workOf(bench), isEmpty);

      install();
      bench.settle();
      expect(gates, hasLength(2));
      gates.first.completeError(ExtensionCancelled(idOf('a')));
      bench.settle();
      expect(ends, [const InstallDropped()]);
      expect(workOf(bench)['a'], isA<HubWorkRuns>());

      bench.stage.plugins.put('a', version: '3', from: 'one');
      gates.last.complete();
      bench.settle();
      expect(ends.last, const InstallDone('3'));
      expect(workOf(bench)['a'], isNot(isA<HubWorkRuns>()));
    });

    _bench('a removal that fails gives nothing up', (time) {
      final bench = _Bench(time, page: tokenOf('one'), shelf: listing(['a']));
      bench.stage.catalog
        ..onInstall = ((_, _) => Completer<void>().future)
        ..onRemove = (_) async => throw StateError('busy');
      unawaited(bench.hub.press(bench.row('a')));
      bench.settle();
      unawaited(bench.hub.removeRepository(tokenOf('one')));
      bench.settle();
      expect(bench.stage.catalog.installs.single.scope.isCancelled, isFalse);
      expect(workOf(bench)['a'], isA<HubWorkRuns>());
    });

    _bench('what nobody wants any more is neither done nor a failure', (time) {
      final bench = _Bench(time, shelf: listing(['a', 'b', 'c']));
      final gate = Completer<void>();
      bench.stage.catalog.onInstall = (_, _) => gate.future;
      final ends = <String, InstallEnd>{};
      for (final name in ['a', 'b', 'c']) {
        unawaited(
          all(bench, name, isWanted: () => false).then((end) {
            ends[name] = end;
          }),
        );
      }
      bench.settle();
      expect(ends.values, everyElement(const InstallDropped()));
      expect(workOf(bench), isEmpty);
      expect(bench.stage.catalog.begun, isEmpty);
    });

    _bench('closing the app ends them all without a failure', (time) {
      final bench = _Bench(
        time,
        page: tokenOf('one'),
        shelf: listing(['a', 'b', 'c']),
      );
      bench.stage.catalog.onInstall = (id, scope) =>
          scope.whenCancelled.then((_) => throw ExtensionCancelled(id));
      final ends = <InstallEnd>[];
      for (final name in ['a', 'b', 'c']) {
        unawaited(all(bench, name).then(ends.add));
      }
      bench.settle();
      final before = bench.stage.log.length;
      bench.container.dispose();
      bench.settle();
      expect(ends, List.filled(3, const InstallDropped()));
      expect(bench.stage.log, hasLength(before));
    });

    /// [name]'s install fails.
    void fail(_Bench bench, String name) {
      bench.stage.catalog.onInstall = (id, _) async =>
          throw CatalogUnreachable(system: id.system, subject: 'one.test');
      unawaited(bench.hub.press(bench.row(name)));
      bench.settle();
      expect(workOf(bench)[name], isA<HubWorkFailed>());
    }

    _bench('a failure goes when its repository goes, and stays when another '
        'one does', (time) {
      final bench = _Bench(
        time,
        page: tokenOf('one'),
        shelf: listing(['a'], repositories: ['one', 'two']),
      );
      fail(bench, 'a');
      bench.stage.shelve(listing(['a']));
      bench.settle();
      expect(workOf(bench)['a'], isA<HubWorkFailed>());
      bench.stage.shelve(listing(['a'], repositories: ['two']));
      bench.settle();
      expect(workOf(bench), isEmpty);
    });

    _bench('a failed update goes when its extension is removed', (time) {
      ShelfView installed({required bool isThere}) => shelfOf(
        installed: [
          if (isThere) installedOf('a', listed: '3', offered: '3', from: 'one'),
        ],
        repositories: [
          repositoryOf(
            'one',
            items: [itemOf('a', version: '3')],
            checkedAt: _ago(const Duration(hours: 1)),
          ),
        ],
      );
      final bench = _Bench(
        time,
        page: _installed,
        shelf: installed(isThere: true),
      );
      bench.stage.catalog.onInstall = (id, _) async =>
          throw CatalogUnreachable(system: id.system, subject: 'one.test');
      unawaited(bench.hub.install(bench.row('a'), from: tokenOf('one')));
      bench.settle();
      expect(
        workOf(bench)['a'],
        isA<HubWorkFailed>().having(
          (work) => work.action,
          'action',
          HubAction.update,
        ),
      );
      bench.stage.shelve(installed(isThere: false));
      bench.settle();
      expect(workOf(bench), isEmpty);
    });
  });
}
