// What the extensions of a removed repository left behind (plan 6C, 6C-14): the
// one look before the removal, what the hub's controller offers then, and the
// deletion. What a person sees of it is `left_settings_offer_test`'s.
//
// Every name is made up.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/extension_shelves.dart'
    show kShelfKept;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/left_settings.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';

import '../../../app/support/test_preferences.dart';
import '../domain/support/hub_shelf.dart';
import '../support/extension_page_fakes.dart' show FakeCatalog;
import '../support/hub_fakes.dart';

const _hub = HubSystem.skystream;

Set<ExtensionId> _ids(Iterable<String> names) => {
  for (final name in names) idOf(name),
};

CatalogUnexpected _failed(ExtensionId id) => CatalogUnexpected(
  system: id.system,
  subject: id.id,
  cause: StateError('made up'),
);

/// A hub's controller, whose page stands until it [leave]s.
typedef _Stand = ({
  HubStage stage,
  HubController hub,
  ProviderContainer container,
  void Function() leave,
});

extension on _Stand {
  HubRows get rows => container.read(hubControllerProvider(_hub)).rows;
  LeftSettings? get left => hub.leftBy(tokenOf('one'));
}

void main() {
  group('the deletion', () {
    late FakeCatalog catalog;
    late List<String> log;
    late List<Set<ExtensionId>> told;
    LeftSettings leaves(Iterable<String> names) {
      catalog = FakeCatalog(ExtensionSystem.skystream)
        ..keeping.addAll(_ids(names));
      log = [];
      told = [];
      return LeftSettings(
        HubLeft(
          name: const HubName(name: 'one'),
          of: _ids(names),
        ),
        system: ExtensionSystem.skystream,
        catalog: catalog,
        log: (line, {warning = false}) => log.add(line),
        onChanged: told.add,
      );
    }

    test(
      'takes one after another, and offers nothing from its start',
      () async {
        final left = leaves(['a', 'b', 'c']);
        var running = 0, most = 0;
        catalog.onForget = (_) async {
          running++;
          if (running > most) most = running;
          expect(left.row.of, isEmpty);
          await Future<void>.delayed(Duration.zero);
          running--;
        };
        final end = await left.delete(await left.look());
        expect(end, (deleted: 3, failed: 0, fault: null));
        expect(most, 1);
        expect(catalog.forgotten, [idOf('a'), idOf('b'), idOf('c')]);
        expect(told, [
          <ExtensionId>{},
          _ids(['a', 'b', 'c']),
        ]);
        expect(log, isEmpty);
      },
    );

    test('leaves one alone that came back, before the question and '
        'after it', () async {
      final left = leaves(['a', 'b', 'c']);
      catalog.cameBack.add(idOf('a'));
      final asked = await left.look();
      expect(asked, _ids(['b', 'c']));
      catalog.cameBack.add(idOf('b'));
      expect(await left.delete(asked), (deleted: 1, failed: 0, fault: null));
      expect(catalog.forgotten, [idOf('c')]);
      expect(catalog.keeping, _ids(['a', 'b']));
      expect(told.last, _ids(['c']));
    });

    test('goes on after one that fails, says why, offers that one again, and '
        'names nothing in the log', () async {
      final left = leaves(['a', 'secretive', 'c']);
      catalog.onForget = (id) async {
        if (id.id == 'secretive') throw _failed(id);
      };
      final end = await left.delete(await left.look());
      expect((end.deleted, end.failed), (2, 1));
      expect(end.fault?.code, CatalogFaultCode.unexpected);
      expect(left.row.of, _ids(['secretive']));
      expect(log, hasLength(1));
      expect(log.single, isNot(contains('secretive')));
    });

    test('goes by what was known where nobody answers', () {
      fakeAsync((time) {
        final left = leaves(['a', 'b']);
        catalog.onLook = () => Completer<void>().future;
        Set<ExtensionId>? found;
        unawaited(left.look().then((it) => found = it));
        time.elapse(LeftSettings.patience);
        expect(found, _ids(['a', 'b']));
        catalog.onLook = () async => throw StateError('made up');
        unawaited(left.look().then((it) => found = it));
        found = null;
        time.flushMicrotasks();
        expect(found, _ids(['a', 'b']));
        expect(log, hasLength(2));
      });
    });
  });

  group('a removal', () {
    /// A hub over three repositories, `one` with [installed]; the fake's removal
    /// takes them along.
    _Stand stand(FakeAsync time, List<String> installed) {
      final stage = HubStage();
      ShelfView shelf({required bool isThere}) => shelfOf(
        installed: [
          if (isThere)
            for (final id in installed) installedOf(id, from: 'one'),
        ],
        repositories: [
          repositoryOf('zero'),
          if (isThere) repositoryOf('one'),
          repositoryOf('two'),
        ],
      );
      stage
        ..shelve(shelf(isThere: true))
        ..catalog.onRemove = (_) async =>
            scheduleMicrotask(() => stage.shelve(shelf(isThere: false)));
      late final ProviderContainer container;
      unawaited(
        testPreferences().then(
          (prefs) => container = ProviderContainer(
            overrides: stage.overrides(prefs),
            retry: (_, _) => null,
          ),
        ),
      );
      time.flushMicrotasks();
      addTearDown(() {
        container.dispose();
        time.flushMicrotasks();
      });
      final page = container.listen(hubControllerProvider(_hub), (_, _) {});
      final hub = container.read(hubControllerProvider(_hub).notifier)
        ..opened();
      time.elapse(Duration.zero);
      return (
        stage: stage,
        hub: hub,
        container: container,
        leave: () {
          hub.closed();
          page.close();
          time.elapse(Duration.zero);
        },
      );
    }

    void remove(FakeAsync time, HubController hub, List<String> goes) {
      unawaited(
        hub.removeRepository(
          tokenOf('one'),
          planned: CatalogRemoval(goes: _ids(goes)),
        ),
      );
      time.elapse(Duration.zero);
    }

    test('looks once at 300 extensions, and offers what they left', () {
      fakeAsync((time) {
        final all = [for (var i = 0; i < 300; i++) 'n$i'];
        final it = stand(time, all);
        it.stage.catalog.keeping.addAll(_ids(all));
        remove(time, it.hub, all);
        expect(it.stage.catalog.looks, 1);
        expect(it.left!.row.of, hasLength(300));
        expect(it.rows.repository('one').left, 300);
        // It stays where it was, though nothing is installed from it.
        expect(it.rows.keys(HubSectionKind.inUse), [tokenOf('one')]);
        expect(it.rows.keys(HubSectionKind.repositories), [
          tokenOf('two'),
          tokenOf('zero'),
        ]);
      });
    });

    test('offers nothing where none keeps anything, and where none goes what '
        'was kept for it alone', () {
      fakeAsync((time) {
        final it = stand(time, ['x', 'y']);
        remove(time, it.hub, ['x', 'y']);
        expect(it.stage.catalog.looks, 1);
        expect(it.stage.catalog.removed, hasLength(1));
        expect(it.left, isNull);
      });
      fakeAsync((time) {
        final it = stand(time, const []);
        remove(time, it.hub, const []);
        expect(it.stage.catalog.looks, 1);
        expect(it.stage.catalog.removed, hasLength(1));
        expect(it.left, isNull);
      });
      fakeAsync((time) {
        final it = stand(time, const []);
        it.stage.catalog
          ..keeping.add(idOf('gone'))
          ..keptFor.add(idOf('gone'));
        remove(time, it.hub, const []);
        expect(it.stage.catalog.looks, 1);
        expect(it.left!.row.of, _ids(['gone']));
      });
    });

    test('goes on without an answer, and offers nothing', () {
      for (final look in [
        () => Completer<void>().future,
        () async => throw StateError('made up'),
      ]) {
        fakeAsync((time) {
          final it = stand(time, ['x']);
          it.stage.catalog
            ..keeping.add(idOf('x'))
            ..onLook = look;
          remove(time, it.hub, ['x']);
          time.elapse(LeftSettings.patience);
          expect(it.stage.catalog.removed, hasLength(1));
          expect(it.left, isNull);
          expect(it.stage.log, hasLength(1));
        });
      }
    });

    test('that did nothing offers nothing', () {
      fakeAsync((time) {
        final it = stand(time, ['x']);
        it.stage.catalog
          ..keeping.add(idOf('x'))
          ..onRemove = (_) async => throw _failed(idOf('x'));
        remove(time, it.hub, ['x']);
        expect(it.left, isNull);

        it.stage.catalog.onRemove = (_) async =>
            throw CatalogRemovalChanged(CatalogRemoval());
        Object? thrown;
        unawaited(
          it.hub
              .removeRepository(
                tokenOf('one'),
                planned: CatalogRemoval(goes: _ids(['x'])),
              )
              .then<void>((_) {}, onError: (Object error) => thrown = error),
        );
        time.elapse(Duration.zero);
        expect(thrown, isA<CatalogRemovalChanged>());
        expect(it.left, isNull);
      });
    });

    test('offers no more of one whose own settings were deleted, and nothing '
        'once the hub was left', () {
      fakeAsync((time) {
        final it = stand(time, ['x', 'y']);
        it.stage.catalog.keeping.addAll(_ids(['x', 'y']));
        remove(time, it.hub, ['x', 'y']);
        unawaited(it.hub.removeData(idOf('x')));
        time.elapse(Duration.zero);
        expect(it.left!.row.of, _ids(['y']));
        expect(it.rows.repository('one').left, 1);
        it.leave();
        expect(it.left, isNull);
      });
    });

    test("deletes when the hub's controller has gone", () {
      fakeAsync((time) {
        final it = stand(time, ['x', 'y']);
        it.stage.catalog.keeping.addAll(_ids(['x', 'y']));
        remove(time, it.hub, ['x', 'y']);
        final left = it.left!;
        it.leave();
        time.elapse(kShelfKept + const Duration(minutes: 1));
        expect(it.container.read(hubControllerProvider(_hub).exists), isFalse);
        LeftEnd? end;
        unawaited(left.look().then(left.delete).then((done) => end = done));
        time.elapse(Duration.zero);
        expect(end, (deleted: 2, failed: 0, fault: null));
        expect(it.stage.catalog.keeping, isEmpty);
      });
    });
  });
}
