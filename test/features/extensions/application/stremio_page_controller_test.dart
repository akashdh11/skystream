// What Stremio's page is told, and what it does there (plan 6G-4): Discover and
// its four ends, a visit, the search over both parts, and the person's own work.
// What a row says for what is known is the domain's tests'.
//
// Time is the test's (fakeAsync), and so is every answer.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/extension_shelves.dart'
    show kShelfKept;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/application/stremio_page_state.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';

import '../../../app/support/test_preferences.dart';
import '../domain/support/hub_shelf.dart' show faultOf;
import '../support/hub_fakes.dart';
import '../support/stremio_stage.dart';

const _nimbus = StagedAddon('Nimbus');
const _orbit = StagedAddon('Orbit');
const _quill = StagedAddon('Quill');
const _reef = StagedAddon('Reef', description: 'Films of the sea.');
const _slate = StagedAddon('Slate', needsSetup: true);

/// The page's controller over a [stage], in the test's own time.
final class _Bench {
  _Bench(
    this.time,
    this.stage, {
    SafeStartDecision decision = SafeStartDecision.normal,
    Map<String, Object> prefs = const {},
    bool chosen = true,
  }) {
    late final ProviderContainer made;
    unawaited(
      testPreferences(prefs).then(
        (prefs) => made = ProviderContainer(
          overrides: [
            ...stage.hub.overrides(prefs, decision: decision),
            ...stage.more,
          ],
          retry: (_, _) => null,
        ),
      ),
    );
    time.flushMicrotasks();
    container = made;
    addTearDown(() {
      container.dispose();
      time
        ..flushMicrotasks()
        ..elapse(const Duration(hours: 1));
    });
    open(chosen: chosen);
  }

  final FakeAsync time;
  final StremioStage stage;
  late final ProviderContainer container;
  ProviderSubscription<StremioPageState>? _page;

  /// How many states the page was given.
  int told = 0;

  StremioPageController get page =>
      container.read(stremioPageControllerProvider.notifier);
  StremioPageState get now => container.read(stremioPageControllerProvider);
  StremioRows get rows => now.rows;

  /// A page stands, and the person is on it unless [chosen] is false.
  void open({bool chosen = true}) {
    _page = container.listen(
      stremioPageControllerProvider,
      (_, _) => told++,
      fireImmediately: true,
    );
    // Every hub has this one too.
    container.listen(hubControllerProvider(HubSystem.stremio), (_, _) {});
    page.opened();
    if (chosen) page.choose();
    settle();
  }

  void close() {
    page
      ..goes()
      ..left();
    _page!.close();
    settle();
  }

  void settle() => time.elapse(const Duration(milliseconds: 20));

  /// What [work] comes to.
  T of<T>(Future<T> work) {
    late final T done;
    unawaited(work.then((it) => done = it));
    settle();
    return done;
  }

  List<String> get mine => [for (final one in rows.addons) one.name];
  List<String> get found => [for (final one in rows.entries) one.item.name];
  StremioAddonRow row(StagedAddon addon) => rows.addon(addon.token)!;

  /// The entry of [addon] in Discover.
  StremioCommunityAddon entry(StagedAddon addon) =>
      rows.entries.firstWhere((one) => one.item.name == addon.name);

  void search(String typed) {
    page.search(typed);
    time.elapse(const Duration(milliseconds: 200));
  }
}

void _test(String name, void Function(FakeAsync time) body) =>
    test(name, () => fakeAsync(body));

const _two = ['Cinemeta', 'OpenSubtitles v3'];

void main() {
  group('Discover', () {
    _test('is asked for once the person is on the page, and once', (time) {
      final stage = StremioStage(addons: [_nimbus]);
      final bench = _Bench(time, stage, chosen: false);
      expect(stage.asks, isEmpty);
      bench.page.choose();
      bench.page.choose();
      bench.settle();
      expect(stage.asks, hasLength(1));
      expect(stage.asks.single.refresh, isFalse);
      expect(bench.rows.directory, isNull);
      // The two the app knows stand there already.
      expect(bench.found, _two);
      stage.asks.single.answer(directoryOf([_reef, _slate]));
      bench.settle();
      expect(bench.found, [..._two, 'Reef', 'Slate']);
    });

    _test('leaves out what is there, by the id of its manifest', (time) {
      // The person's setup of it has another address.
      const own = StagedAddon('Reef', at: 'https://reef.test/other/x.json');
      final stage = StremioStage(addons: [own, const StagedAddon.cinemeta()])
        ..lists([_reef, _slate, const StagedAddon.cinemeta()]);
      expect(_Bench(time, stage).found, ['OpenSubtitles v3', 'Slate']);
    });

    _test('leaves out one that is off, and one whose server never answered', (
      time,
    ) {
      final silent = StagedAddon(
        'Slate',
        isRead: false,
        fault: faultOf(CatalogFaultCode.timeout, host: 'slate.test'),
      );
      final stage = StremioStage(
        addons: [const StagedAddon('Reef', on: false), silent],
      )..lists([_reef, _slate]);
      expect(_Bench(time, stage).found, _two);
    });

    _test("shows the directory's own entry of the app's two first, once", (
      time,
    ) {
      final stage = StremioStage()
        ..lists([_reef, const StagedAddon.cinemeta(), _slate]);
      expect(_Bench(time, stage).found, [..._two, 'Reef', 'Slate']);
    });

    // A manifest says itself what its id is. Whoever lists one with Cinemeta's
    // at an address of their own mustn't stand in its place.
    _test(
      "never offers another's add-on that says it is one of the app's two",
      (time) {
        const copy = StagedAddon('Cinemeta', id: 'com.linvo.cinemeta');
        const other = StagedAddon(
          'Better subtitles',
          id: 'org.stremio.opensubtitlesv3',
        );
        final stage = StremioStage()..lists([copy, other, _reef]);
        final bench = _Bench(time, stage);
        expect(bench.found, [..._two, 'Reef']);
        expect(
          [
            for (final (at, one) in bench.rows.entries.take(2).indexed)
              one.transportUrl ==
                  [
                    StremioBuiltIns.cinemetaUrl,
                    StremioBuiltIns.openSubtitlesUrl,
                  ][at],
          ],
          [true, true],
          reason: 'the first two are at the app\'s own addresses',
        );
      },
    );

    for (final (name, end) in [
      ('empty', const StremioDirectoryEmpty()),
      ('offline', const StremioDirectoryOffline()),
      ('failed', StremioDirectoryFailed(faultOf(CatalogFaultCode.timeout))),
    ]) {
      _test('that ends $name leaves the rest as it is, and asks anew', (time) {
        final stage = StremioStage(addons: [_nimbus], directory: end);
        final bench = _Bench(time, stage);
        expect(bench.rows.directory, same(end));
        expect(bench.found, _two);
        expect(bench.mine, ['Nimbus']);
        expect(
          bench.of(bench.page.setEnabled(bench.row(_nimbus), on: false)),
          isNull,
        );
        expect(bench.row(_nimbus).isOn, isFalse);
        // Retry: its rows stand still until the answer.
        stage.directory = null;
        unawaited(bench.page.askDirectory(refresh: true));
        bench.settle();
        expect(bench.rows.directory, isNull);
        stage.asks.last.answer(directoryOf([_reef]));
        bench.settle();
        expect(bench.found, [..._two, 'Reef']);
      });
    }

    _test('that is asked anew keeps its list until a better one comes', (time) {
      final stage = StremioStage()..lists([_reef]);
      final bench = _Bench(time, stage);
      stage.directory = null;
      bench.page.refresh();
      bench.settle();
      expect(stage.asks.last.refresh, isTrue);
      expect(bench.found, [..._two, 'Reef']);
      // A second press while it is asked is answered by the first.
      bench.page.refresh();
      bench.settle();
      expect(stage.asks, hasLength(2));
      stage.asks.last.answer(const StremioDirectoryOffline());
      bench.settle();
      expect(bench.rows.directory, isA<StremioDirectoryList>());
      expect(bench.found, [..._two, 'Reef']);
      bench.page.refresh();
      bench.settle();
      stage.asks.last.answer(directoryOf([_slate]));
      bench.settle();
      expect(bench.found, [..._two, 'Slate']);
    });

    _test('is asked for nothing on a start without extensions', (time) {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef]);
      final bench = _Bench(time, stage, decision: hubSafeStart);
      bench.page.refresh();
      bench.settle();
      expect((stage.asks.length, bench.found.length), (0, 0));
      expect(bench.mine, ['Nimbus']);
      expect(
        bench.of(bench.page.add(_reef.url, scope: CallScope())).outcome,
        isA<AddDropped>(),
      );
      expect(stage.hub.catalog.added.length, 0);
    });

    // The device's memory class is known a while after the start.
    _test('that a new runtime cut off is asked for again', (time) {
      final stage = StremioStage(addons: [_nimbus]);
      final bench = _Bench(time, stage);
      expect(stage.asks, hasLength(1));
      stage.renew(bench.container);
      bench.settle();
      expect(stage.asks, hasLength(2));
      stage.asks.last.answer(directoryOf([_reef]));
      bench.settle();
      expect(bench.found, [..._two, 'Reef']);
    });

    _test(
      'that a new runtime cut off is not asked for by a page that has gone',
      (time) {
        final stage = StremioStage(addons: [_nimbus]);
        final bench = _Bench(time, stage)..close();
        stage.renew(bench.container);
        bench.settle();
        expect(stage.asks, hasLength(1));
      },
    );

    _test('is asked nothing more by a page that has gone', (time) {
      final stage = StremioStage();
      final bench = _Bench(time, stage);
      bench.close();
      time.elapse(kShelfKept + const Duration(seconds: 1));
      expect(stage.asks.single.scope.isCancelled, isTrue);
    });
  });

  group('a visit', () {
    _test('leaves what is added where it stands, and says so', (time) {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef, _slate]);
      final bench = _Bench(time, stage);
      final hold = stage.hold = Completer<void>();
      final reef = bench.entry(_reef);
      StremioAdded? added;
      unawaited(bench.page.install(reef).then((it) => added = it));
      bench.settle();
      expect(bench.now.works.runs(reef.item.token), isTrue);
      // A second press while it runs does nothing.
      expect(bench.of(bench.page.install(reef)).outcome, isA<AddDropped>());
      hold.complete();
      bench.settle();
      expect((added!.outcome as AddDone).token, _reef.token);
      expect(bench.now.works, isEmpty);
      expect(bench.found, [..._two, 'Reef', 'Slate']);
      expect(bench.rows.added, {reef.item.token: _reef.token});
      expect(bench.rows.offered, 3);
      expect(bench.mine, ['Nimbus', 'Reef']);
    });

    // The shelf and the runtime hear of it a moment after the add.
    _test('never offers what was just added once more', (time) {
      final stage = StremioStage(addons: [_nimbus])
        ..lists([_reef])
        ..tells = const Duration(milliseconds: 400);
      final bench = _Bench(time, stage);
      final reef = bench.entry(_reef);
      bench.of(bench.page.install(reef));
      expect(bench.mine, ['Nimbus']);
      expect(bench.now.works, isEmpty);
      expect(bench.rows.added, {reef.item.token: _reef.token});
      time.elapse(const Duration(seconds: 1));
      expect(bench.mine, ['Nimbus', 'Reef']);
      expect(bench.rows.addonOfEntry(reef.item.token)!.name, 'Reef');
      // Removed, it can be added from there again.
      stage.tells = null;
      bench.of(bench.page.remove(_reef.token));
      expect(bench.rows.added, isEmpty);
    });

    _test("leads from an entry to the person's own setup of it", (time) {
      const own = StagedAddon('Reef', at: 'https://reef.test/other/x.json');
      final stage = StremioStage(addons: [_nimbus])
        ..lists([_reef])
        ..known.add(own);
      final bench = _Bench(time, stage);
      final reef = bench.entry(_reef);
      bench.of(bench.page.add(own.url, scope: CallScope()));
      expect(bench.rows.addonOfEntry(reef.item.token)!.token, own.token);
    });

    // Its server alone says which add-on it is.
    _test("never puts a listed one in the place of the person's own", (time) {
      const listed = StagedAddon('Reef', id: 'test.nimbus');
      final stage = StremioStage(addons: [_nimbus])
        ..directory = directoryOf([_reef])
        ..known.add(listed);
      final bench = _Bench(time, stage);
      final reef = bench.entry(_reef);
      final added = bench.of(bench.page.install(reef));
      expect((added.outcome as AddAlready).token, _nimbus.token);
      expect(added.replaced, isFalse);
      expect(bench.mine, ['Nimbus']);
      expect(stage.forgotten, isEmpty);
      expect(bench.rows.added, {reef.item.token: _nimbus.token});
    });

    _test('offers an entry again whose own setup was put in its place, and '
        'removed', (time) {
      const own = StagedAddon('Reef', at: 'https://reef.test/other/x.json');
      final stage = StremioStage(addons: [_nimbus])
        ..lists([_reef])
        ..known.add(own);
      final bench = _Bench(time, stage);
      bench.of(bench.page.install(bench.entry(_reef)));
      bench.of(bench.page.add(own.url, scope: CallScope()));
      expect(bench.rows.added.values.single, own.token);
      bench.of(bench.page.remove(own.token));
      expect(bench.rows.added, isEmpty);
    });

    _test('offers an entry again whose removal ends after the shelf has '
        'spoken', (time) {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef]);
      final bench = _Bench(time, stage);
      bench.of(bench.page.install(bench.entry(_reef)));
      final forget = stage.hub.catalog.onForgetAddon!;
      final written = Completer<void>();
      stage.hub.catalog.onForgetAddon = (url) async {
        final gone = await forget(url);
        await written.future;
        return gone;
      };
      unawaited(bench.page.remove(_reef.token));
      bench.settle();
      written.complete();
      bench.settle();
      expect(bench.rows.added, isEmpty);
    });

    _test('that is over sorts Discover anew', (time) {
      final stage = StremioStage()..lists([_reef, _slate]);
      final bench = _Bench(time, stage);
      bench.of(bench.page.install(bench.entry(_reef)));
      bench
        ..close()
        ..open();
      expect(bench.found, [..._two, 'Slate']);
      expect(bench.rows.added, isEmpty);
    });

    _test('goes on where one page takes the place of another', (time) {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef]);
      final bench = _Bench(time, stage);
      bench.of(bench.page.remove(_nimbus.token));
      // As a window turns to two panes: the new page is there before the old one
      // goes.
      bench.page
        ..opened()
        ..goes()
        ..left();
      bench.settle();
      expect(bench.row(_nimbus).isGone, isTrue);
      // And to one: it comes a frame later. A toast is due where no page stands.
      bench.page.goes();
      expect(bench.page.hasPage(), isFalse);
      expect(bench.page.isVisited(), isTrue);
      bench.settle();
      bench.page
        ..opened()
        ..left();
      bench.settle();
      expect(bench.row(_nimbus).isGone, isTrue);
      bench.page
        ..goes()
        ..left();
      bench.settle();
      expect(bench.page.isVisited(), isFalse);
      expect(bench.rows.addon(_nimbus.token), isNull);
    });

    _test('that ends in a failure to add says so on the entry, until it is '
        'over', (time) {
      final stage = StremioStage()..lists([_reef]);
      final bench = _Bench(time, stage);
      stage.error = CatalogUnreachable(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        code: CatalogFaultCode.timeout,
        host: _reef.host,
      );
      final reef = bench.entry(_reef);
      expect(bench.of(bench.page.install(reef)).outcome, isA<AddRefused>());
      final work = bench.now.works[reef.item.token]! as HubWorkFailed;
      expect(work.fault.code, CatalogFaultCode.timeout);
      stage.error = null;
      expect(bench.of(bench.page.install(reef)).outcome, isA<AddDone>());
      expect(bench.now.works, isEmpty);
    });
  });

  group("the person's own", () {
    _test('that is removed stands on in its row, and comes back whole', (time) {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill]);
      final bench = _Bench(time, stage);
      expect(bench.of(bench.page.remove(_orbit.token)), isNull);
      expect(stage.forgotten.single == _orbit.url, isTrue);
      expect(bench.mine, ['Nimbus', 'Orbit', 'Quill']);
      expect(bench.row(_orbit).isGone, isTrue);
      expect(bench.rows.count, 2);

      final added = bench.of(bench.page.addAgain(_orbit.token));
      expect((added.outcome as AddDone).name, 'Orbit');
      expect(stage.givenBack.single == _orbit.url, isTrue);
      expect(bench.mine, ['Nimbus', 'Orbit', 'Quill']);
      expect(bench.row(_orbit).isGone, isFalse);
    });

    // The store goes on to clean its file after the row has gone.
    _test('that the shelf lets go of first stands on all the same', (time) {
      final stage = StremioStage(addons: [_nimbus, _orbit]);
      final bench = _Bench(time, stage);
      final forget = stage.hub.catalog.onForgetAddon!;
      final written = Completer<void>();
      stage.hub.catalog.onForgetAddon = (url) async {
        final gone = await forget(url);
        await written.future;
        return gone;
      };
      unawaited(bench.page.remove(_nimbus.token));
      bench.settle();
      expect(bench.mine, ['Nimbus', 'Orbit'], reason: 'it may not blink');
      expect(bench.row(_nimbus).isBusy, isTrue);
      written.complete();
      bench.settle();
      expect(bench.row(_nimbus).isGone, isTrue);
      // Added by its link, and not with its row's button.
      bench.of(bench.page.add(_nimbus.url, scope: CallScope()));
      expect(bench.row(_nimbus).isGone, isFalse);
      expect(bench.mine, hasLength(2));
    });

    _test('that is removed comes back into Discover with the next visit', (
      time,
    ) {
      final stage = StremioStage(addons: [_reef])..lists([_reef]);
      final bench = _Bench(time, stage);
      expect(bench.found, _two);
      bench
        ..of(bench.page.remove(_reef.token))
        ..close()
        ..open();
      expect(bench.found, [..._two, 'Reef']);
      expect(bench.mine, isEmpty);
    });

    _test('that could not be removed stays, and says why', (time) {
      final stage = StremioStage(addons: [_nimbus])
        ..error = CatalogUnexpected(
          system: ExtensionSystem.stremio,
          subject: 'made up',
          cause: StateError('made up'),
        );
      final bench = _Bench(time, stage);
      expect(bench.of(bench.page.remove(_nimbus.token)), isA<CatalogError>());
      expect(bench.row(_nimbus).isGone, isFalse);
      expect(bench.row(_nimbus).isBusy, isFalse);
    });

    _test('that could not be added again can be tried once more', (time) {
      final stage = StremioStage(addons: [_nimbus]);
      final bench = _Bench(time, stage);
      bench.of(bench.page.remove(_nimbus.token));
      stage.error = const CatalogUnreachable(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        code: CatalogFaultCode.timeout,
      );
      final page = bench.page;
      expect(bench.of(page.addAgain(_nimbus.token)).outcome, isA<AddRefused>());
      expect(bench.row(_nimbus).isGone, isTrue);
      stage.error = null;
      expect(bench.of(page.addAgain(_nimbus.token)).outcome, isA<AddDone>());
    });

    _test('shows a switch at once, and takes it back where it fails', (time) {
      final stage = StremioStage(addons: [_nimbus]);
      final bench = _Bench(time, stage);
      final hold = stage.hold = Completer<void>();
      CatalogError? wrong;
      unawaited(
        bench.page
            .setEnabled(bench.row(_nimbus), on: false)
            .then((it) => wrong = it),
      );
      expect(bench.row(_nimbus).isOn, isFalse);
      stage.error = CatalogUnexpected(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        cause: StateError('made up'),
      );
      hold.complete();
      bench.settle();
      expect(wrong, isNotNull);
      expect(bench.row(_nimbus).isOn, isTrue);
    });

    _test('keeps the last of two presses on a switch, though the first fails', (
      time,
    ) {
      final stage = StremioStage(addons: [_nimbus]);
      final bench = _Bench(time, stage);
      final presses = <Completer<void>>[];
      stage.hub.catalog.onSetEnabled = (_, _) {
        presses.add(Completer<void>());
        return presses.last.future;
      };
      for (final on in [false, true, false]) {
        unawaited(bench.page.setEnabled(bench.row(_nimbus), on: on));
      }
      presses.first.completeError(StateError('made up'));
      bench.settle();
      expect(bench.row(_nimbus).isOn, isFalse);
      presses.last.completeError(StateError('made up'));
      bench.settle();
      expect(bench.row(_nimbus).isOn, isTrue);
    });

    _test('moves by one place, and says where it is then', (time) {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill]);
      final bench = _Bench(time, stage);
      final page = bench.page;
      expect(bench.of(page.move(_quill.token, by: -1)), (
        at: (place: 2, of: 3),
        error: null,
      ));
      expect(bench.mine, ['Nimbus', 'Quill', 'Orbit']);
      expect(bench.of(page.move(_nimbus.token, by: 1)).at, (place: 2, of: 3));
      expect(bench.mine, ['Quill', 'Nimbus', 'Orbit']);
      expect(bench.of(page.move('nobody', by: 1)), (at: null, error: null));
      stage.error = CatalogUnexpected(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        cause: StateError('made up'),
      );
      final (:at, :error) = bench.of(page.move(_nimbus.token, by: 1));
      expect(at, isNull);
      expect(error, isNotNull);
      expect(bench.mine, ['Quill', 'Nimbus', 'Orbit']);
    });

    _test('moves by several places, and stands there before the store has it, '
        'also under a view that is older', (time) {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill, _reef]);
      final bench = _Bench(time, stage);
      final hold = stage.hold = Completer<void>();
      final move = bench.page.move(_nimbus.token, by: 2);
      const now = ['Orbit', 'Quill', 'Nimbus', 'Reef'];
      expect(bench.mine, now);
      expect(bench.rows.placeOf(_nimbus.token), (place: 3, of: 4));
      // Something else is told of meanwhile.
      stage.put([_nimbus.turned(on: false), _orbit, _quill, _reef]);
      bench.settle();
      expect(bench.mine, now);
      expect(bench.row(_nimbus).isOn, isFalse);
      hold.complete();
      expect(bench.of(move).at, (place: 3, of: 4));
      expect(bench.mine, now);
      expect([for (final one in stage.addons) one.name], now);
      // From here on the shelf's own order counts again.
      stage.put([_reef, _nimbus]);
      bench.settle();
      expect(bench.mine, ['Reef', 'Nimbus']);
    });

    _test('two moves one after the other end where the second says', (time) {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill])
        ..tells = const Duration(milliseconds: 5);
      final bench = _Bench(time, stage);
      unawaited(bench.page.move(_nimbus.token, by: 2));
      unawaited(bench.page.move(_orbit.token, by: 1));
      const now = ['Quill', 'Orbit', 'Nimbus'];
      expect(bench.mine, now);
      for (var i = 0; i < 20; i++) {
        time.elapse(const Duration(milliseconds: 1));
        expect(bench.mine, now, reason: '$i ms');
      }
      expect([for (final one in stage.addons) one.name], now);
    });

    _test('past one that is being removed it moves by one less in the store', (
      time,
    ) {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill, _reef]);
      final bench = _Bench(time, stage);
      final hold = stage.hold = Completer<void>();
      final removal = bench.page.remove(_orbit.token);
      final move = bench.page.move(_nimbus.token, by: 2);
      expect(bench.mine, ['Orbit', 'Quill', 'Nimbus', 'Reef']);
      hold.complete();
      bench
        ..of(removal)
        ..of(move)
        ..settle();
      expect(stage.moves, [('Nimbus', 1)]);
      expect(
        [for (final one in stage.addons) one.name],
        ['Quill', 'Nimbus', 'Reef'],
      );
      expect(
        [
          for (final one in bench.rows.addons)
            if (!one.isGone) one.name,
        ],
        ['Quill', 'Nimbus', 'Reef'],
      );
      // Past that one alone, nothing is left for the store to do.
      final next = stage.hold = Completer<void>();
      unawaited(bench.page.remove(_nimbus.token));
      expect(bench.of(bench.page.move(_nimbus.token, by: 1)).at, isNull);
      unawaited(bench.page.move(_quill.token, by: 1));
      expect(stage.moves, hasLength(1));
      next.complete();
      bench.settle();
      expect([for (final one in stage.addons) one.name], ['Quill', 'Reef']);
    });

    _test('one that could not be moved takes no later one back with it', (
      time,
    ) {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill])
        // Longer than the bench waits for a move.
        ..tells = const Duration(milliseconds: 30);
      final bench = _Bench(time, stage);
      final holds = [Completer<void>(), Completer<void>()];
      stage.hold = holds.first;
      final first = bench.page.move(_quill.token, by: -1);
      stage.hold = holds.last;
      final second = bench.page.move(_nimbus.token, by: 2);
      const now = ['Quill', 'Orbit', 'Nimbus'];
      expect(bench.mine, now);
      holds.first.completeError(
        CatalogUnexpected(
          system: ExtensionSystem.stremio,
          subject: 'made up',
          cause: StateError('made up'),
        ),
      );
      expect(bench.of(first).error, isNotNull);
      expect(bench.mine, now, reason: 'the second is on its way');
      holds.last.complete();
      expect(bench.of(second).error, isNull);
      expect(bench.mine, now, reason: 'the shelf has not said it yet');
      time.elapse(const Duration(milliseconds: 30));
      expect(bench.mine, ['Orbit', 'Quill', 'Nimbus'], reason: "the store's");
    });

    _test('one that could not be moved goes back at once', (time) {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill])
        ..error = CatalogUnexpected(
          system: ExtensionSystem.stremio,
          subject: 'made up',
          cause: StateError('made up'),
        );
      final bench = _Bench(time, stage);
      final move = bench.page.move(_nimbus.token, by: 2);
      expect(bench.mine, ['Orbit', 'Quill', 'Nimbus']);
      expect(bench.of(move).error, isNotNull);
      expect(bench.mine, ['Nimbus', 'Orbit', 'Quill']);
    });

    _test('is asked alone, and its row says so meanwhile', (time) {
      final stage = StremioStage(addons: [_nimbus, _orbit]);
      final bench = _Bench(time, stage);
      final before = stage.hub.passes.length;
      unawaited(bench.page.check(_orbit.token));
      bench.settle();
      expect(stage.hub.passes, hasLength(before + 1));
      final reach = stage.hub.pass.asked.reach;
      expect(reach is CatalogReachOne && reach.url == _orbit.url, isTrue);
      expect(bench.row(_orbit).note, const StremioAsked());
      expect(bench.row(_nimbus).note, isNot(const StremioAsked()));
      stage.hub.pass.end();
      bench.settle();
      expect(bench.row(_orbit).note, isNot(const StremioAsked()));
    });

    _test('asked alone while all are asked joins them, and its row says so', (
      time,
    ) {
      final stage = StremioStage(addons: [_nimbus, _orbit]);
      final bench = _Bench(time, stage);
      final hub = hubControllerProvider(HubSystem.stremio);
      unawaited(bench.container.read(hub.notifier).check());
      bench.settle();
      final passes = stage.hub.passes.length;
      expect(bench.row(_orbit).note, isNot(const StremioAsked()));
      unawaited(bench.page.check(_orbit.token));
      bench.settle();
      expect(stage.hub.passes, hasLength(passes));
      expect(bench.row(_orbit).note, const StremioAsked());
      expect(bench.row(_nimbus).note, isNot(const StremioAsked()));
      stage.hub.pass.end();
      bench.settle();
      expect(bench.row(_orbit).note, isNot(const StremioAsked()));
    });

    _test("at its site's check is asked again once the person passed it", (
      time,
    ) {
      final addon = StagedAddon(
        'Nimbus',
        fault: faultOf(CatalogFaultCode.needsPerson, host: _nimbus.host),
      );
      final stage = StremioStage(addons: [addon]);
      stage.hub.siteCheck(_nimbus.host, HostCheckState.needsPerson);
      final bench = _Bench(time, stage);
      expect(bench.row(addon).note, isA<StremioAtSite>());
      final passes = stage.hub.passes.length;
      // Not passed: nothing is asked.
      bench.of(bench.page.verify(addon.token).then((_) => true));
      expect(stage.hub.passes, hasLength(passes));
      stage.hub.checks.verifyAnswer = (_) async => true;
      unawaited(bench.page.verify(addon.token));
      bench.settle();
      expect(stage.hub.checks.verifyCalls, [_nimbus.host, _nimbus.host]);
      expect(stage.hub.passes, hasLength(passes + 1));
      // It is wanted while a page is there to come back to.
      final wanted = stage.hub.checks.verifyWanted[_nimbus.host]!;
      expect(wanted(), isTrue);
      bench.close();
      expect(wanted(), isFalse);
    });

    _test("whose site's check is met again and again builds no row", (time) {
      final addon = StagedAddon(
        'Nimbus',
        fault: faultOf(CatalogFaultCode.needsPerson, host: _nimbus.host),
      );
      final stage = StremioStage(addons: [addon]);
      stage.hub.siteCheck(_nimbus.host, HostCheckState.needsPerson);
      final bench = _Bench(time, stage);
      final before = bench.now;
      stage.hub.siteCheck(_nimbus.host, HostCheckState.needsPerson);
      bench.settle();
      expect(bench.now, same(before));
      stage.hub.siteCheck(_nimbus.host, HostCheckState.blocked);
      bench.settle();
      expect(bench.now, isNot(same(before)));
    });

    _test('Cinemeta that is off says that it helps, as the setting stands', (
      time,
    ) {
      const cinemeta = StagedAddon.cinemeta(on: false);
      for (final helps in [true, false]) {
        final bench = _Bench(
          time,
          StremioStage(addons: [cinemeta]),
          prefs: {PrefKeys.stremioCinemetaHelps.name: helps},
        );
        expect(bench.row(cinemeta).note, StremioOff(helps: helps));
        bench.close();
      }
    });
  });

  group('adding by an address', () {
    _test('tells apart what came of it', (time) {
      final stage = StremioStage(addons: [_nimbus])
        ..known.addAll([_nimbus, _reef, _slate]);
      final bench = _Bench(time, stage);
      StremioAdded add(String address) =>
          bench.of(bench.page.add(address, scope: CallScope()));
      expect((add(' ${_reef.url} ').outcome as AddDone).name, 'Reef');
      expect(bench.mine, ['Nimbus', 'Reef']);
      expect(add(_slate.url).needsSetup, isTrue);
      final again = add(_nimbus.url).outcome as AddAlready;
      expect((again.token, again.name), (_nimbus.token, 'Nimbus'));
      expect(add('https://nothing.test/x').outcome, isA<AddRefused>());
      expect(bench.mine, ['Nimbus', 'Reef', 'Slate']);
    });
  });

  group('the search', () {
    _test('looks through both parts, a moment after the last key', (time) {
      final stage = StremioStage(
        addons: [_nimbus, const StagedAddon('Sea Films')],
      )..lists([_reef, _slate]);
      final bench = _Bench(time, stage);
      expect(bench.now.searchable, 2);
      bench.page.show(StremioTab.discover);
      expect(bench.now.searchable, 4);
      bench.page.search('sea');
      expect(bench.now.query, 'sea');
      expect(bench.rows.finds, isNull);
      time.elapse(const Duration(milliseconds: 200));
      final finds = bench.rows.finds!;
      expect(finds.query, 'sea');
      expect(
        [for (final one in bench.rows.shownAddons) one.name],
        ['Sea Films'],
      );
      expect([for (final one in finds.entries) one.item.name], ['Reef']);
      // Emptied, the whole page is back at once.
      bench.page.search('  ');
      expect(bench.rows.finds, isNull);
    });

    _test('that finds nothing says so', (time) {
      final bench = _Bench(time, StremioStage(addons: [_nimbus]));
      bench.search('zeta');
      expect(bench.rows.foundNothingIn(StremioTab.discover), isTrue);
    });

    _test('goes through what comes later too', (time) {
      final stage = StremioStage(addons: [_nimbus]);
      final bench = _Bench(time, stage)..search('reef');
      expect(bench.rows.foundNothingIn(StremioTab.discover), isTrue);
      stage.asks.single.answer(directoryOf([_reef]));
      bench.settle();
      time.elapse(const Duration(milliseconds: 200));
      expect(bench.rows.shownEntries.single.item.name, 'Reef');
      stage.put([_nimbus, const StagedAddon('Reefs of the south')]);
      bench.settle();
      time.elapse(const Duration(milliseconds: 200));
      expect(bench.rows.shownAddons.single.name, 'Reefs of the south');
    });

    _test(
      'and a kind of titles leave what is of both, and the kind stays as the '
      'search goes',
      (time) {
        List<String> shown(_Bench bench) => [
          for (final one in bench.rows.shownEntries) one.item.name,
        ];
        final films = [
          for (var i = 0; i < 6; i++)
            StagedAddon('Film $i', types: const ['movie']),
        ];
        const sea = StagedAddon('Sea Films', types: ['movie']);
        const live = StagedAddon('Sea Live', types: ['tv']);
        const waves = StagedAddon('Waves', types: ['tv']);
        final stage = StremioStage(
          addons: const [
            _nimbus,
            StagedAddon.cinemeta(),
            StagedAddon.openSubtitles(),
          ],
        )..lists([...films, sea, live, waves, _reef, _slate]);
        final bench = _Bench(time, stage);
        expect(bench.rows.kinds, ['movie', 'tv', 'series']);
        bench.page.narrow('live');
        expect(shown(bench), ['Sea Live', 'Waves']);
        expect(
          identical(bench.rows.shownEntries, bench.rows.shownEntries),
          isTrue,
        );
        // The tab still says how many there are.
        expect(bench.rows.countIn(StremioTab.discover, isSearched: true), 11);
        bench.search('sea');
        expect(shown(bench), ['Sea Live']);
        bench.page.narrow('movie');
        expect(shown(bench), ['Sea Films', 'Reef']);
        bench.page.narrow('series');
        expect(shown(bench), ['Reef']);
        bench.search('waves');
        expect(bench.rows.foundNothingIn(StremioTab.discover), isTrue);
        bench.page.search('');
        expect(shown(bench), ['Reef', 'Slate']);
        // Another list without that kind shows all it has.
        stage.lists([for (final one in films) one, waves]);
        bench.page.refresh();
        bench.settle();
        expect(bench.rows.kind, isNull);
        expect(shown(bench), [for (final one in films) one.name, 'Waves']);
      },
    );

    _test('is still there when the person comes back soon', (time) {
      final bench = _Bench(time, StremioStage(addons: [_nimbus, _orbit]))
        ..search('orbit')
        ..close()
        ..open();
      expect(bench.now.query, 'orbit');
      expect(bench.rows.shownAddons.single.name, 'Orbit');
      bench.close();
      time.elapse(kShelfKept + const Duration(seconds: 1));
      bench.open();
      expect(bench.now.query, isEmpty);
    });

    _test('so is the kind of titles, and it narrows nothing while there is no '
        'list to narrow', (time) {
      const live = StagedAddon('Live', types: ['tv']);
      const waves = StagedAddon('Waves', types: ['tv']);
      final stage = StremioStage(addons: const [_nimbus]);
      List<String> shown(_Bench bench) => [
        for (final one in bench.rows.shownEntries) one.item.name,
      ];
      final bench = _Bench(time, stage)..page.narrow('live');
      expect(bench.rows.kind, isNull);
      expect(shown(bench), isNotEmpty);
      stage.asks.single.answer(
        directoryOf([
          for (var i = 0; i < 9; i++)
            StagedAddon('Film $i', types: const ['movie']),
          live,
          waves,
        ]),
      );
      bench.settle();
      expect(bench.rows.kind, 'live');
      expect(shown(bench), ['Live', 'Waves']);
      bench
        ..close()
        ..open();
      expect(bench.rows.kind, 'live');
      expect(shown(bench), ['Live', 'Waves']);
    });
  });

  _test('what others do is no news to a page it changes nothing on', (time) {
    final stage = StremioStage(addons: [_nimbus, _orbit])..lists([_reef]);
    final bench = _Bench(time, stage);
    final rows = bench.rows;
    bench.told = 0;
    stage.put(stage.addons);
    stage.hub.checks.emit();
    bench.settle();
    expect(bench.told, 0);
    expect(bench.rows, same(rows));
  });

  // Its address can hold a key (6G-R8).
  _test('no address is in what it says or logs', (time) {
    final stage = StremioStage(addons: [_nimbus, _orbit])..lists([_reef]);
    final bench = _Bench(time, stage);
    bench
      ..of(bench.page.install(bench.entry(_reef)))
      ..of(bench.page.remove(_orbit.token));
    stage.error = CatalogUnexpected(
      system: ExtensionSystem.stremio,
      subject: 'made up',
      cause: StateError(_nimbus.url),
    );
    bench
      ..of(bench.page.remove(_nimbus.token))
      ..search('nimbus');
    for (final (where, said) in [
      ('the state', '${bench.now}'),
      ('the rows', '${bench.rows.addons}'),
      ('the works', '${bench.now.works}'),
      ('the log', stage.hub.log.join('\n')),
    ]) {
      expect(said.contains(StagedAddon.key), isFalse, reason: where);
    }
  });
}
