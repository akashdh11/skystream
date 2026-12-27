// The catalog batch (plan 2H-2, Ruling 2H-10's commit rule, Review Focus 3):
// what a pass's steps staged is re-checked against the rows at the commit,
// put in place when it still holds, and taken back when the write fails.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'catalog_rig.dart';

const _repo = 'https://a.test/r';
final _alpha = ExtensionIds.skyStream('com.example.alpha');
final _at = DateTime.utc(2026, 11, 18, 12);

const _oldFiles = {'plugin.js': 'old', 'plugin.json': '{"version":1}'};
const _newFiles = {'plugin.js': 'new', 'plugin.json': '{"version":2}'};

void main() {
  /// An update of alpha to `2` from [_repo], made from its row as it read:
  /// at [expectedVersion], from [expectedRepositoryUrl].
  ExtensionPluginInstall update({
    String? expectedVersion = '1',
    String? expectedRepositoryUrl = _repo,
  }) => ExtensionPluginInstall(
    id: _alpha,
    expectedVersion: expectedVersion,
    expectedRepositoryUrl: expectedRepositoryUrl,
    version: '2',
    repositoryUrl: _repo,
    name: 'Alpha',
  );

  /// An install of the CloudStream plugin [id] at `13` from [_repo], made
  /// from its row as it read: at [expectedVersion], from
  /// [expectedRepositoryUrl] (none, unless given).
  ExtensionPluginInstall fileInstall(
    ExtensionId id, {
    String? expectedVersion,
    String? expectedRepositoryUrl,
  }) => ExtensionPluginInstall(
    id: id,
    expectedVersion: expectedVersion,
    expectedRepositoryUrl: expectedRepositoryUrl,
    version: '13',
    repositoryUrl: _repo,
  );

  /// An active SkyStream repository at [url].
  ExtensionRepository repository(String url) => ExtensionRepository(
    system: ExtensionSystem.skystream,
    url: url,
    kind: ExtensionRepository.repositoryKind,
    state: ExtensionRepository.activeState,
    addedAt: _at,
  );

  /// Alpha's live folder, with the old files unless [live] is false, and the
  /// folder a step staged its new files in.
  ({Directory live, Directory staged}) folders(
    CatalogRig rig, {
    bool live = true,
  }) {
    final staged = rig.folder(
      'extensions/plugin/.tmp-install-com.example.alpha-1000',
      _newFiles,
    );
    return (
      live: live
          ? rig.folder('extensions/plugin/com.example.alpha', _oldFiles)
          : Directory('${rig.root.path}/extensions/plugin/com.example.alpha'),
      staged: staged,
    );
  }

  Future<ExtensionCatalogApplied> commit(
    CatalogRig rig,
    CatalogBatch batch, {
    ExtensionCatalogStore? store,
  }) => batch.commit(
    store: store ?? rig.writes,
    repositories: rig.repositories,
    plugins: rig.plugins,
    at: _at,
  );

  test('a stale install is dropped and its staged files deleted', () async {
    final rig = catalogRig();
    await rig.plugins.setInstalled(_alpha, version: '1', repositoryUrl: _repo);
    final (:live, :staged) = folders(rig);
    final batch = CatalogBatch(ExtensionSystem.skystream)
      ..install(update(), staged: staged, live: live);

    // The person uninstalls it between the step and the commit.
    await rig.plugins.setUninstalled(_alpha);
    final applied = await commit(rig, batch);

    expect(applied.installed, isEmpty);
    expect(staged.existsSync(), isFalse);
    expect((await rig.plugins.get(_alpha))?.installedVersion, isNull);
    expect(filesIn(live), _oldFiles, reason: 'the live folder is untouched');
    expect(namesIn(live.parent), ['com.example.alpha']);
  });

  test('a kept install swaps its staged folder in', () async {
    final rig = catalogRig();
    await rig.plugins.setInstalled(_alpha, version: '1', repositoryUrl: _repo);
    final (:live, :staged) = folders(rig);
    final batch = CatalogBatch(ExtensionSystem.skystream)
      ..install(update(), staged: staged, live: live);

    final applied = await commit(rig, batch);

    expect(applied.installed, {_alpha});
    final row = await rig.plugins.get(_alpha);
    expect((row?.installedVersion, row?.repositoryUrl), ('2', _repo));
    expect(filesIn(live), _newFiles);
    expect(namesIn(live.parent), ['com.example.alpha']);

    // A first install has no live folder to move aside.
    final bravo = ExtensionIds.skyStream('com.example.bravo');
    final bravoLive = Directory(
      '${rig.root.path}/extensions/plugin/com.example.bravo',
    );
    final bravoStaged = rig.folder(
      'extensions/plugin/.tmp-install-com.example.bravo-1000',
      _newFiles,
    );
    final first = CatalogBatch(ExtensionSystem.skystream)
      ..install(
        ExtensionPluginInstall(
          id: bravo,
          expectedVersion: null,
          expectedRepositoryUrl: null,
          version: '1',
          repositoryUrl: _repo,
        ),
        staged: bravoStaged,
        live: bravoLive,
      );
    expect((await commit(rig, first)).installed, {bravo});
    expect(filesIn(bravoLive), _newFiles);
    expect(namesIn(live.parent), ['com.example.alpha', 'com.example.bravo']);
  });

  test(
    'an install over an uninstalled row expects the repository it kept',
    () async {
      final rig = catalogRig();
      await rig.plugins.setInstalled(
        _alpha,
        version: '1',
        repositoryUrl: _repo,
      );
      await rig.plugins.setUninstalled(_alpha);
      final before = await rig.plugins.get(_alpha);
      expect((before?.installedVersion, before?.repositoryUrl), (null, _repo));
      final (:live, :staged) = folders(rig, live: false);

      final applied = await commit(
        rig,
        CatalogBatch(ExtensionSystem.skystream)..install(
          update(expectedVersion: null, expectedRepositoryUrl: _repo),
          staged: staged,
          live: live,
        ),
      );

      expect(applied.installed, {_alpha});
      expect((await rig.plugins.get(_alpha))?.installedVersion, '2');
      expect(filesIn(live), _newFiles);
    },
  );

  test('a failed apply puts the old folder back', () async {
    final rig = catalogRig();
    await rig.plugins.setInstalled(_alpha, version: '1', repositoryUrl: _repo);
    final (:live, :staged) = folders(rig);
    final batch = CatalogBatch(ExtensionSystem.skystream)
      ..install(update(), staged: staged, live: live);

    // The rows are read from the rig's database, and written to the other
    // one, closed: the commit fails at its write, after the swap.
    await rig.closeOther();
    await expectLater(
      commit(rig, batch, store: rig.otherWrites),
      throwsA(anything),
    );

    expect(filesIn(live), _oldFiles);
    expect(namesIn(live.parent), ['com.example.alpha']);
    expect((await rig.plugins.get(_alpha))?.installedVersion, '1');
  });

  test('a throw before the swap deletes the staged files', () async {
    final rig = catalogRig();
    final (:live, :staged) = folders(rig);
    final batch = CatalogBatch(ExtensionSystem.skystream)
      ..install(update(), staged: staged, live: live);

    // The rows cannot be read.
    await rig.closeOther();
    await expectLater(
      batch.commit(
        store: rig.writes,
        repositories: ExtensionRepositoryStore(rig.otherDb),
        plugins: ExtensionPluginStore(rig.otherDb),
        at: _at,
      ),
      throwsA(anything),
    );

    expect(filesIn(live), _oldFiles);
    expect(namesIn(live.parent), ['com.example.alpha']);
  });

  test('discard deletes what was staged and writes nothing', () async {
    final rig = catalogRig();
    await rig.plugins.setInstalled(_alpha, version: '1', repositoryUrl: _repo);
    await rig.repositories.upsert(
      ExtensionRepository(
        system: ExtensionSystem.skystream,
        url: _repo,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: _at,
      ),
    );
    final (:live, :staged) = folders(rig);
    // Another install's file is at the final path already; the staged copy
    // sits beside it.
    final target = rig.file('plugins/0123456789/Test@13.cs3', "another's");
    final plugin = CatalogBatch.stagedFileFor(target)
      ..writeAsStringSync('a CloudStream plugin');
    final batch = CatalogBatch(ExtensionSystem.skystream)
      ..install(update(), staged: staged, live: live)
      ..check(
        ExtensionRepositoryCheck(url: _repo, at: _at, listingJson: '{}'),
        readState: ExtensionRepository.activeState,
        readCheckedAt: null,
      )
      ..seen([ExtensionIds.skyStream('com.example.new')])
      ..fail(
        ExtensionFailureWrite(
          id: _alpha,
          kind: ExtensionFailureKinds.update,
          message: 'failed',
        ),
      );
    final cloud = CatalogBatch(ExtensionSystem.cloudstream)
      ..install(
        ExtensionPluginInstall(
          id: ExtensionIds.cloudStream(_repo, 'Test'),
          expectedVersion: null,
          expectedRepositoryUrl: null,
          version: '13',
        ),
        file: plugin,
      );
    final rowsBefore = await rig.repositories.withListings(
      ExtensionSystem.skystream,
    );
    final pluginsBefore = await rig.plugins.list(ExtensionSystem.skystream);

    await batch.discard();
    await cloud.discard();

    expect(staged.existsSync(), isFalse);
    expect(plugin.existsSync(), isFalse);
    expect(filesIn(live), _oldFiles);
    expect(namesIn(live.parent), ['com.example.alpha']);
    expect(namesIn(target.parent), ['Test@13.cs3']);
    expect(target.readAsStringSync(), "another's");
    expect(
      await rig.repositories.withListings(ExtensionSystem.skystream),
      rowsBefore,
    );
    expect(await rig.plugins.list(ExtensionSystem.skystream), pluginsBefore);
    expect(await rig.plugins.list(ExtensionSystem.cloudstream), isEmpty);
    expect(await rig.failures.list(), isEmpty);

    // A discarded batch commits nothing more; a second discard does nothing.
    await expectLater(() => commit(rig, batch), throwsStateError);
    await batch.discard();
  });

  test('a kept file install is renamed into place, and a dropped one leaves '
      'the final file untouched', () async {
    final rig = catalogRig();
    final kept = ExtensionIds.cloudStream(_repo, 'Kept');
    final dropped = ExtensionIds.cloudStream(_repo, 'Dropped');
    final there = ExtensionIds.cloudStream(_repo, 'There');
    await rig.plugins.setInstalled(
      dropped,
      version: '12',
      repositoryUrl: _repo,
    );
    await rig.plugins.setInstalled(there, version: '12', repositoryUrl: _repo);
    await rig.plugins.setUninstalled(there);
    final folder = rig.folder('plugins/0123456789');
    File target(String name) => File('${folder.path}/$name@13.cs3');
    File staged(String name, String text) =>
        CatalogBatch.stagedFileFor(target(name))..writeAsStringSync(text);
    // The person's install of 13 wrote its file, and moved the row on.
    target('Dropped').writeAsStringSync("the person's");
    // An uninstall's file waits for the engine to let it go.
    target('There').writeAsStringSync('there');

    final applied = await commit(
      rig,
      CatalogBatch(ExtensionSystem.cloudstream)
        ..install(fileInstall(kept), file: staged('Kept', 'kept'))
        ..install(
          // Read at 11, but the row is at 12 now.
          fileInstall(
            dropped,
            expectedVersion: '11',
            expectedRepositoryUrl: _repo,
          ),
          file: staged('Dropped', 'new'),
        )
        ..install(
          fileInstall(there, expectedRepositoryUrl: _repo),
          file: staged('There', 'again'),
        ),
    );

    expect(applied.installed, {kept, there});
    expect(target('Kept').readAsStringSync(), 'kept');
    expect(target('Dropped').readAsStringSync(), "the person's");
    expect(target('There').readAsStringSync(), 'there');
    expect(namesIn(folder), ['Dropped@13.cs3', 'Kept@13.cs3', 'There@13.cs3']);
    expect((await rig.plugins.get(dropped))?.installedVersion, '12');
    expect((await rig.plugins.get(there))?.installedVersion, '13');
  });

  test('a rollback after the rename restores what was there', () async {
    final rig = catalogRig();
    final fresh = ExtensionIds.cloudStream(_repo, 'Fresh');
    final there = ExtensionIds.cloudStream(_repo, 'There');
    final thereFile = rig.file('plugins/0123456789/There@13.cs3', 'there');
    final freshFile = File('${thereFile.parent.path}/Fresh@13.cs3');
    final batch = CatalogBatch(ExtensionSystem.cloudstream)
      ..install(
        fileInstall(fresh),
        file: CatalogBatch.stagedFileFor(freshFile)..writeAsStringSync('new'),
      )
      ..install(
        fileInstall(there),
        file: CatalogBatch.stagedFileFor(thereFile)..writeAsStringSync('new'),
      );

    // The write fails after the staged file was renamed to Fresh@13.cs3.
    await rig.closeOther();
    await expectLater(
      commit(rig, batch, store: rig.otherWrites),
      throwsA(anything),
    );

    expect(namesIn(thereFile.parent), ['There@13.cs3']);
    expect(thereFile.readAsStringSync(), 'there');
  });

  test('a staged file is named beside its final path', () {
    final rig = catalogRig();
    final target = File('${rig.root.path}/plugins/0123456789/Test@13.cs3');

    final one = CatalogBatch.stagedFileFor(target);
    final two = CatalogBatch.stagedFileFor(target);

    expect(one.parent.path, target.parent.path);
    expect(one.uri.pathSegments.last, startsWith('.Test@13.cs3.staged-'));
    expect(one.uri.pathSegments.last, contains(kCatalogStagedMark));
    expect(one.path, isNot(two.path));
    // A file not staged so is refused: a dropped install would delete it.
    expect(
      () => CatalogBatch(ExtensionSystem.cloudstream).install(
        fileInstall(ExtensionIds.cloudStream(_repo, 'T')),
        file: target,
      ),
      throwsArgumentError,
    );
  });

  test('a commit writes every part it holds', () async {
    final rig = catalogRig();
    const other = 'https://b.test/r';
    final moved = ExtensionIds.skyStream('com.example.moved');
    final removed = ExtensionIds.skyStream('com.example.removed');
    final seen = ExtensionIds.skyStream('com.example.seen');
    final cleared = ExtensionIds.skyStream('com.example.cleared');
    for (final url in [_repo, other]) {
      await rig.repositories.upsert(repository(url));
    }
    // The row the batch removes holds a listing and an etag, which it drops
    // (Ruling 2H-82).
    await rig.repositories.recordCheck(
      ExtensionSystem.skystream,
      other,
      at: _at,
      etag: '"o1"',
      listingJson: '{"other":true}',
    );
    await rig.plugins.setInstalled(moved, version: '1', repositoryUrl: _repo);
    await rig.plugins.setInstalled(removed, version: '1', repositoryUrl: _repo);
    await rig.failures.record(cleared, ExtensionFailureKinds.load, 'old');
    await rig.failures.record(cleared, ExtensionFailureKinds.install, 'kept');

    final applied = await commit(
      rig,
      CatalogBatch(ExtensionSystem.skystream)
        ..setState(other, ExtensionRepository.removedState)
        ..dropListing(other)
        ..check(
          ExtensionRepositoryCheck(
            url: _repo,
            at: _at,
            etag: '"e1"',
            listingJson: '{"plugins":[]}',
            updatedAt: _at,
            name: 'Repo A',
          ),
          readState: ExtensionRepository.activeState,
          readCheckedAt: null,
        )
        ..move(
          ExtensionSourceMove(
            id: moved,
            from: _repo,
            to: other,
            detailsJson: '{"moved":true}',
          ),
        )
        ..remove(ExtensionPluginRemoval(id: removed, expectedVersion: '1'))
        ..seen([seen])
        ..clear(cleared, kind: ExtensionFailureKinds.load)
        ..fail(
          ExtensionFailureWrite(
            id: _alpha,
            kind: ExtensionFailureKinds.update,
            message: 'no room on the disk',
          ),
        ),
    );

    expect(applied.moved, {moved});
    expect(applied.removed, {removed});
    final rows = {
      for (final (:row, :listingJson) in await rig.repositories.withListings(
        ExtensionSystem.skystream,
      ))
        row.url: (row: row, listing: listingJson),
    };
    final checked = rows[_repo]!;
    final gone = rows[removedAddressOf(other)]!;
    expect(
      [
        checked.listing,
        checked.row.etag,
        checked.row.name,
        checked.row.lastCheckedAt,
        checked.row.lastUpdatedAt,
      ],
      ['{"plugins":[]}', '"e1"', 'Repo A', _at, _at],
    );
    expect(gone.row.state, ExtensionRepository.removedState);
    expect(gone.listing, isNull);
    expect(gone.row.etag, isNull);
    // Its repository is removed in the same write.
    expect((await rig.plugins.get(moved))?.repositoryUrl, removedKeyOf(other));
    expect(await rig.plugins.details(moved), '{"moved":true}');
    expect((await rig.plugins.get(removed))?.installed, isFalse);
    expect((await rig.plugins.get(seen))?.seenAt, _at);
    expect(
      {
        for (final failure in await rig.failures.list())
          (failure.id, failure.kind): failure.message,
      },
      {
        (cleared, ExtensionFailureKinds.install): 'kept',
        (_alpha, ExtensionFailureKinds.update): 'no room on the disk',
      },
    );
  });

  test('a stale move and a stale removal are dropped', () async {
    final rig = catalogRig();
    const other = 'https://b.test/r';
    ExtensionId id(String name) => ExtensionIds.skyStream('com.example.$name');
    for (final name in ['moveFresh', 'removeFresh', 'pinned']) {
      await rig.plugins.setInstalled(
        id(name),
        version: '1',
        repositoryUrl: _repo,
      );
    }
    await rig.plugins.setInstalled(
      id('moveStale'),
      version: '1',
      repositoryUrl: other,
    );
    await rig.plugins.setInstalled(
      id('removeStale'),
      version: '2',
      repositoryUrl: _repo,
    );
    final batch = CatalogBatch(ExtensionSystem.skystream)
      ..move(ExtensionSourceMove(id: id('moveFresh'), from: _repo, to: other))
      ..move(ExtensionSourceMove(id: id('moveStale'), from: _repo, to: other))
      ..move(
        ExtensionSourceMove(
          id: id('pinned'),
          from: _repo,
          to: other,
          detailsJson: '{"repositoryUrl":"$other"}',
        ),
      )
      ..remove(
        ExtensionPluginRemoval(id: id('removeFresh'), expectedVersion: '1'),
      )
      ..remove(
        ExtensionPluginRemoval(id: id('removeStale'), expectedVersion: '1'),
      );
    // The person uninstalls the pinned plugin before the commit: its row
    // keeps the repository, but a move is for an installed row alone.
    await rig.plugins.setUninstalled(id('pinned'));

    final applied = await commit(rig, batch);

    expect(applied.moved, {id('moveFresh')});
    expect(applied.removed, {id('removeFresh')});
    expect((await rig.plugins.get(id('moveFresh')))?.repositoryUrl, other);
    expect((await rig.plugins.get(id('moveStale')))?.repositoryUrl, other);
    final pinned = await rig.plugins.get(id('pinned'));
    expect((pinned?.installedVersion, pinned?.repositoryUrl), (null, _repo));
    expect(await rig.plugins.details(id('pinned')), isNull);
    expect((await rig.plugins.get(id('removeFresh')))?.installed, isFalse);
    expect((await rig.plugins.get(id('removeStale')))?.installedVersion, '2');
  });

  group("a check is re-checked against its row's state and check time", () {
    final read = DateTime.utc(2026, 11, 17);
    final theirs = DateTime.utc(2026, 11, 18, 11);

    /// A pass's check of [_repo], made from the row as the step read it,
    /// the row checked at [read] with the listing `old`.
    Future<CatalogBatch> stepOf(CatalogRig rig) async {
      await rig.repositories.upsert(repository(_repo));
      await rig.repositories.recordCheck(
        ExtensionSystem.skystream,
        _repo,
        at: read,
        listingJson: 'old',
      );
      final row = (await rig.repositories.list(ExtensionSystem.skystream))
          .single;
      return CatalogBatch(ExtensionSystem.skystream)..check(
        ExtensionRepositoryCheck(url: _repo, at: _at, listingJson: 'new'),
        readState: row.state,
        readCheckedAt: row.lastCheckedAt,
      );
    }

    Future<ExtensionRepository> rowOf(CatalogRig rig) async =>
        (await rig.repositories.list(ExtensionSystem.skystream)).single;

    test('a check whose row was removed during the pass is dropped', () async {
      final rig = catalogRig();
      final batch = await stepOf(rig);

      // The person removes the repository before the commit.
      await rig.repositories.setState(
        ExtensionSystem.skystream,
        _repo,
        ExtensionRepository.removedState,
      );
      await commit(rig, batch);

      expect(batch.checked, isEmpty);
      final row = await rowOf(rig);
      expect(
        (row.state, row.lastCheckedAt),
        (ExtensionRepository.removedState, read),
      );
      expect(
        await rig.repositories.listing(ExtensionSystem.skystream, _repo),
        isNull,
        reason: 'the old one went with the removal, and no new one came',
      );
    });

    test('a check whose row was checked again is dropped', () async {
      final rig = catalogRig();
      final batch = await stepOf(rig);

      // A newer check of the person's lands first: the older answer must
      // not overwrite it.
      await rig.repositories.recordCheck(
        ExtensionSystem.skystream,
        _repo,
        at: theirs,
        listingJson: 'theirs',
      );
      await commit(rig, batch);

      expect(batch.checked, isEmpty);
      expect((await rowOf(rig)).lastCheckedAt, theirs);
      expect(
        await rig.repositories.listing(ExtensionSystem.skystream, _repo),
        'theirs',
      );
    });

    test('an untouched check is applied', () async {
      final rig = catalogRig();
      final batch = await stepOf(rig);

      await commit(rig, batch);

      expect(batch.checked, {_repo});
      expect((await rowOf(rig)).lastCheckedAt, _at);
      expect(
        await rig.repositories.listing(ExtensionSystem.skystream, _repo),
        'new',
      );

      // A check of a row the batch adds itself is read against that row.
      const added = 'https://c.test/r';
      final adding = CatalogBatch(ExtensionSystem.skystream)
        ..add(repository(added))
        ..check(
          ExtensionRepositoryCheck(url: added, at: _at, listingJson: 'first'),
          readState: ExtensionRepository.activeState,
          readCheckedAt: null,
        );
      await commit(rig, adding);
      expect(adding.checked, {added});
      expect(
        await rig.repositories.listing(ExtensionSystem.skystream, added),
        'first',
      );
    });

    test('a check of a row the batch adds is kept, whatever it read', () async {
      // The row is this batch's own: a step that read no row passes no read
      // time, though the row it adds carries one (Ruling 2H-28).
      final rig = catalogRig();
      const added = 'https://c.test/r';
      final batch = CatalogBatch(ExtensionSystem.skystream)
        ..add(
          ExtensionRepository(
            system: ExtensionSystem.skystream,
            url: added,
            kind: ExtensionRepository.repositoryKind,
            state: ExtensionRepository.activeState,
            addedAt: _at,
            lastCheckedAt: _at,
          ),
        )
        ..check(
          ExtensionRepositoryCheck(url: added, at: _at, listingJson: 'first'),
          readState: ExtensionRepository.activeState,
          readCheckedAt: null,
        );

      await commit(rig, batch);

      expect(batch.checked, {added});
      expect(
        await rig.repositories.listing(ExtensionSystem.skystream, added),
        'first',
      );
    });

    test('a local time and a UTC time of one instant agree', () async {
      final rig = catalogRig();
      await stepOf(rig);
      final row = await rowOf(rig);
      final batch = CatalogBatch(ExtensionSystem.skystream)
        ..check(
          ExtensionRepositoryCheck(url: _repo, at: _at, listingJson: 'new'),
          readState: row.state,
          readCheckedAt: row.lastCheckedAt!.toLocal(),
        );

      await commit(rig, batch);

      expect(batch.checked, {_repo});
      expect(
        await rig.repositories.listing(ExtensionSystem.skystream, _repo),
        'new',
      );
    });

    test('a check with neither a row nor an add is dropped', () async {
      final rig = catalogRig();
      const none = 'https://none.test/r';
      final batch = CatalogBatch(ExtensionSystem.skystream)
        ..check(
          ExtensionRepositoryCheck(url: none, at: _at, listingJson: 'x'),
          readState: ExtensionRepository.activeState,
          readCheckedAt: null,
        );

      await commit(rig, batch);

      expect(batch.checked, isEmpty);
      expect(await rig.repositories.list(ExtensionSystem.skystream), isEmpty);
    });

    test("someone else's row comes before the batch's own add", () async {
      final rig = catalogRig();
      const added = 'https://c.test/r';
      // Someone else made the row, and checked it, while the step ran.
      await rig.repositories.upsert(repository(added));
      await rig.repositories.recordCheck(
        ExtensionSystem.skystream,
        added,
        at: theirs,
        listingJson: 'theirs',
      );
      final batch = CatalogBatch(ExtensionSystem.skystream)
        ..add(repository(added))
        ..check(
          ExtensionRepositoryCheck(url: added, at: _at, listingJson: 'ours'),
          readState: ExtensionRepository.activeState,
          readCheckedAt: null,
        );

      final applied = await commit(rig, batch);

      expect(applied.added, isEmpty);
      expect(batch.checked, isEmpty);
      expect(
        await rig.repositories.listing(ExtensionSystem.skystream, added),
        'theirs',
      );
    });

    test('checked stays empty after a failed commit', () async {
      final rig = catalogRig();
      final batch = await stepOf(rig);

      await rig.closeOther();
      await expectLater(
        commit(rig, batch, store: rig.otherWrites),
        throwsA(anything),
      );

      expect(batch.checked, isEmpty);
    });
  });

  test('a second entry for one plugin is refused', () async {
    final rig = catalogRig();
    await rig.plugins.setInstalled(_alpha, version: '1', repositoryUrl: _repo);
    final (:live, :staged) = folders(rig);
    final again = rig.folder(
      'extensions/plugin/.tmp-install-com.example.alpha-2000',
      {'plugin.js': 'three'},
    );
    final batch = CatalogBatch(ExtensionSystem.skystream)
      ..install(update(), staged: staged, live: live);

    expect(
      () => batch.install(update(), staged: again, live: live),
      throwsStateError,
    );

    // The first entry stands, and commits alone. The refused entry's staged
    // folder was never the batch's: it is its caller's to delete.
    final applied = await commit(rig, batch);
    expect(applied.installed, {_alpha});
    expect(filesIn(live), _newFiles);
    expect(again.existsSync(), isTrue);
  });

  test('a cancelled failure is refused at once', () async {
    final rig = catalogRig();
    final batch = CatalogBatch(ExtensionSystem.skystream);

    expect(
      () => batch.fail(
        ExtensionFailureWrite(id: _alpha, kind: 'cancelled', message: 'gone'),
      ),
      throwsArgumentError,
    );

    // The batch goes on, with what else it holds.
    batch.fail(
      ExtensionFailureWrite(
        id: _alpha,
        kind: ExtensionFailureKinds.update,
        message: 'failed',
      ),
    );
    await commit(rig, batch);
    expect(
      [for (final failure in await rig.failures.list()) failure.kind],
      [ExtensionFailureKinds.update],
    );
  });

  test(
    'an appended repository takes the next position at the commit',
    () async {
      final rig = catalogRig();
      ExtensionRepository row(String url, {int position = 0, String? state}) =>
          ExtensionRepository(
            system: ExtensionSystem.skystream,
            url: url,
            kind: ExtensionRepository.repositoryKind,
            state: state ?? ExtensionRepository.activeState,
            addedAt: _at,
            position: position,
          );
      await rig.repositories.upsert(row('https://a.test/1', position: 0));
      await rig.repositories.upsert(
        row(
          'https://a.test/2',
          position: 4,
          state: ExtensionRepository.removedState,
        ),
      );
      // Another system's positions are its own.
      await rig.repositories.upsert(
        ExtensionRepository(
          system: ExtensionSystem.nuvio,
          url: 'https://n.test/manifest.json',
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: _at,
          position: 9,
        ),
      );

      final applied = await commit(
        rig,
        CatalogBatch(ExtensionSystem.skystream)
          ..add(row('https://a.test/3'))
          // The one that was removed, spelled another way: it takes no place.
          ..add(row('https://a.test/2/'))
          ..add(row('https://a.test/kept', position: 2), append: false)
          ..add(row('https://a.test/1'))
          ..add(row('https://a.test/4')),
      );

      expect(applied.added, {
        'https://a.test/3',
        'https://a.test/kept',
        'https://a.test/4',
      });
      expect(
        {
          for (final r in await rig.repositories.list(
            ExtensionSystem.skystream,
          ))
            r.url: r.position,
        },
        {
          'https://a.test/1': 0,
          'https://a.test/kept': 2,
          removedAddressOf('https://a.test/2'): 4,
          'https://a.test/3': 5,
          'https://a.test/4': 6,
        },
      );
    },
  );
}
