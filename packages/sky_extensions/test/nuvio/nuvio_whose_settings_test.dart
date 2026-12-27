// Whose a Nuvio scraper's settings are (plan 6G, 6G-2s): its repository's. Those
// that were there before the app noted it go on sharing the rows that v2 left,
// for the ids they listed then; everybody else has rows of its own, which start
// empty. Each state goes through the real catalog and the runtime's own way to
// the settings, and is looked at again after the next start of the app.
//
// Every value is made up, and compared as a truth value: a failure prints none.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import '../../../sky_data/test/support/open_file.dart';
import '../catalog/catalog_rig.dart';
import 'nuvio_rig.dart' show NuvioRig, nuvioRig;
import 'were_there_before.dart';

const _nuvio = ExtensionSystem.nuvio;

/// Two that were there before, and one that is added after that.
const _first = 'https://first.test/manifest.json';
const _fork = 'https://fork.test/manifest.json';
const _later = 'https://later.test/manifest.json';

/// What v2 left, and what somebody enters for another scraper of the same id.
const _left = {'account': 'made-up-left-3f1', 'password': 'made-up-hidden-8b6'};
const _entered = {
  'account': 'made-up-entered-7a9',
  'password': 'made-up-hidden-2d4',
};

/// What a scraper has, without a word of it.
enum _Has { nothing, whatV2Left, whatWasEntered, somethingElse }

ExtensionId _id(String url, [String scraper = 'a']) =>
    ExtensionIds.nuvio(url, scraper);

Map<String, Object?> _listOf(List<String> ids) => {
  'name': 'Repo',
  'version': '1.0.0',
  'scrapers': [
    for (final id in ids)
      {
        'id': id,
        'name': id.toUpperCase(),
        'version': '1.0.0',
        'filename': 'code.js',
        'hasSettings': true,
      },
  ],
};

/// A phone, from one start of the app to its end.
final class _Phone {
  _Phone({AppDatabase? db}) : this._(nuvioRig(db: db));
  _Phone._(this.rig) : shop = catalogRig(db: rig.db);

  /// It as the next start finds it.
  _Phone again() => _Phone._(nuvioRig(after: rig));

  final NuvioRig rig;
  final CatalogRig shop;

  /// Each reading is a minute after the last one, over the starts too.
  static DateTime _time = DateTime.utc(2026, 12, 25);
  static DateTime _tick() => _time = _time.add(const Duration(minutes: 1));

  late final NuvioCatalog catalog = NuvioCatalog(
    fetcher: shop.fetcher,
    code: () => rig.code,
    repositories: () => shop.repositories,
    plugins: () => shop.plugins,
    vault: () => rig.vault,
    writes: () => shop.writes,
    enabled: () => true,
    platform: 'android',
    clock: const Clock(_tick),
  );

  /// The repositories that v2 left, each with the list it had, null for one that
  /// can't be read; and the old row of each of [saved].
  Future<void> hadFromV2(
    Map<String, List<String>?> lists, {
    List<String> saved = const ['a'],
  }) async {
    for (final (position, MapEntry(key: url, value: ids))
        in lists.entries.indexed) {
      await shop.repositories.upsert(
        ExtensionRepository(
          system: _nuvio,
          url: url,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.utc(2026, 11),
          position: position,
        ),
      );
      await shop.repositories.recordCheck(
        _nuvio,
        url,
        at: _tick(),
        listingJson: ids == null ? '{"name":' : jsonEncode(_listOf(ids)),
        updatedAt: _tick(),
      );
    }
    for (final id in saved) {
      await rig.data.setOwned(
        'nuvio/$id',
        jsonEncode(_left),
        owner: 'nuvio/$id',
      );
    }
    await wereThereBefore(rig.db);
  }

  void _serves(String url, List<String> ids) =>
      shop.http.answer(Uri.parse(url), FakeAnswer.json(_listOf(ids)));

  Future<void> adds(String url, List<String> ids) async {
    _serves(url, ids);
    await catalog.addRepository(url, scope: CallScope());
  }

  Future<void> removes(String url) => catalog.removeRepository(url);

  /// A pass in which those of [lists] answer with their list, and no other one
  /// answers.
  Future<void> checks(Map<String, List<String>> lists) async {
    for (final repository in await shop.repositories.list(_nuvio)) {
      shop.http.answer(Uri.parse(repository.url), FakeAnswer(status: 503));
    }
    lists.forEach(_serves);
    await catalog.update(
      CatalogPass(
        reach: const CatalogReachAll(),
        scope: CallScope(),
        priority: CallPriority.background,
        beforeStep: () async => true,
      ),
    );
  }

  Future<void> enters(ExtensionId scraper) =>
      rig.runtime.saveSettings(scraper, _entered);

  /// Empties the form, password and all.
  Future<void> empties(ExtensionId scraper) =>
      rig.runtime.saveSettings(scraper, const {}, remove: {'password'});

  Future<_Has> has(ExtensionId scraper) async {
    final saved = await rig.runtime.settingsOf(scraper);
    expect(saved.state, NuvioSettingsState.fine);
    bool isThat(Map<String, String> what) =>
        saved.values.length == what.length &&
        what.entries.every((one) => saved.values[one.key] == one.value);
    if (saved.values.isEmpty && saved.passwords.isEmpty) return _Has.nothing;
    if (isThat(_left)) return _Has.whatV2Left;
    return isThat(_entered) ? _Has.whatWasEntered : _Has.somethingElse;
  }

  /// The old row of `a`, for a test to say whether it is still the same.
  Future<String?> oldRow() => rig.data.get('nuvio/a');
  Future<bool> hasOldRow() async => await oldRow() != null;
}

void main() {
  test('one that is added later has settings of its own: none at first, and '
      'what is entered there is nobody else\'s', () async {
    var phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
    });
    await phone.adds(_later, ['a']);
    expect(await phone.has(_id(_later)), _Has.nothing);
    expect(await phone.has(_id(_first)), _Has.whatV2Left);

    final before = await phone.oldRow();
    await phone.enters(_id(_later));
    expect(await phone.oldRow() == before, isTrue, reason: 'as it was');
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_later)), _Has.whatWasEntered);
      expect(await phone.has(_id(_first)), _Has.whatV2Left);
      phone = phone.again();
    }

    // And the other way round: what the first one saves isn't the later one's.
    await phone.rig.runtime.saveSettings(_id(_first), const {
      'account': 'made-up-again-6c0',
    });
    expect(await phone.has(_id(_later)), _Has.whatWasEntered);
  });

  test('two that were there before go on sharing theirs, and nobody has to '
      'enter anything again', () async {
    var phone = _Phone();
    await phone.hadFromV2({
      _first: ['a', 'b'],
      _fork: ['a'],
    });
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_first)), _Has.whatV2Left);
      expect(await phone.has(_id(_fork)), _Has.whatV2Left);
      phone = phone.again();
    }
    await phone.enters(_id(_fork));
    expect(await phone.has(_id(_first)), _Has.whatWasEntered);
  });

  test('two that were there before have a row each where v2 left '
      'none', () async {
    var phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
      _fork: ['a'],
    }, saved: const []);
    await phone.enters(_id(_first));
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_first)), _Has.whatWasEntered);
      expect(await phone.has(_id(_fork)), _Has.nothing);
      phone = phone.again();
    }
    expect(await phone.hasOldRow(), isFalse);
  });

  test('an old row goes with the last value in it, and those that shared it '
      'have a row each', () async {
    var phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
      _fork: ['a'],
    });
    await phone.empties(_id(_first));
    expect(await phone.hasOldRow(), isFalse);
    expect(await phone.has(_id(_first)), _Has.nothing);
    expect(await phone.has(_id(_fork)), _Has.nothing);

    await phone.enters(_id(_fork));
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_fork)), _Has.whatWasEntered);
      expect(await phone.has(_id(_first)), _Has.nothing);
      phone = phone.again();
    }
  });

  test('of two saves at once, the one that comes after the old row has gone '
      'writes its own', () async {
    final phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
      _fork: ['a'],
    });
    await Future.wait([phone.empties(_id(_first)), phone.enters(_id(_fork))]);
    expect(await phone.hasOldRow(), isFalse);
    expect(await phone.has(_id(_first)), _Has.nothing);
    expect(await phone.has(_id(_fork)), _Has.whatWasEntered);
  });

  test('one that was there before gets nothing for an id that it lists '
      'later', () async {
    var phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
      _fork: ['b'],
    });
    expect(await phone.has(_id(_fork, 'b')), _Has.nothing);

    await phone.checks({
      _fork: ['b', 'a'],
    });
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_fork)), _Has.nothing);
      expect(await phone.has(_id(_first)), _Has.whatV2Left);
      phone = phone.again();
    }

    // What it had from the start is still its own to share, though it was gone
    // from its list for a while.
    await phone.checks({
      _first: ['c'],
    });
    await phone.checks({
      _first: ['c', 'a'],
    });
    expect(await phone.has(_id(_first)), _Has.whatV2Left);
  });

  test("one whose list couldn't be read has the old ones for the first list "
      'that comes, and nothing for what it lists after that', () async {
    var phone = _Phone();
    await phone.hadFromV2(
      {
        _first: ['a', 'b'],
        _fork: null,
      },
      saved: ['a', 'b'],
    );
    phone = phone.again();
    await phone.checks({
      _fork: ['a'],
    });
    expect(await phone.has(_id(_fork)), _Has.whatV2Left);

    phone = phone.again();
    await phone.checks({
      _fork: ['a', 'b'],
    });
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_fork, 'b')), _Has.nothing);
      expect(await phone.has(_id(_fork)), _Has.whatV2Left);
      expect(await phone.has(_id(_first, 'b')), _Has.whatV2Left);
      phone = phone.again();
    }
  });

  test('one that is removed and added again starts empty, also where another '
      'one still has the old ones', () async {
    var phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
      _fork: ['a'],
    });
    await phone.removes(_fork);
    expect(await phone.has(_id(_fork)), _Has.nothing);
    await phone.adds(_fork, ['a']);
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_fork)), _Has.nothing);
      expect(await phone.has(_id(_first)), _Has.whatV2Left);
      phone = phone.again();
    }

    // The same for one that has its own.
    await phone.enters(_id(_fork));
    await phone.removes(_fork);
    await phone.adds(_fork, ['a']);
    expect(await phone.has(_id(_fork)), _Has.nothing);
    expect(await phone.has(_id(_first)), _Has.whatV2Left);
  });

  test('the old ones go with the last one that shares them, whoever else '
      'lists the id by now', () async {
    final phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
      _fork: ['a'],
    });
    await phone.adds(_later, ['a']);
    await phone.enters(_id(_later));
    await phone.removes(_first);
    expect(await phone.hasOldRow(), isTrue);
    await phone.removes(_fork);
    expect(await phone.hasOldRow(), isFalse);
    expect(await phone.has(_id(_later)), _Has.whatWasEntered);
  });

  test("one that is removed while a list can't be read is out at once, and the "
      'old ones wait for that list, closed to everybody else', () async {
    var phone = _Phone();
    await phone.hadFromV2({
      _first: ['a'],
      _fork: null,
    });
    await phone.removes(_first);
    expect(await phone.hasOldRow(), isTrue, reason: 'the other may list it');
    await phone.adds(_later, ['a']);
    await phone.adds(_first, ['a']);
    for (var start = 0; start < 2; start++) {
      expect(await phone.has(_id(_first)), _Has.nothing);
      expect(await phone.has(_id(_later)), _Has.nothing);
      phone = phone.again();
    }

    // Once it has come, and doesn't name the id, nobody shares them any more.
    await phone.checks({
      _fork: ['b'],
    });
    expect(await phone.hasOldRow(), isFalse);
    expect(await phone.has(_id(_first)), _Has.nothing);
  });

  test("a slash in an id leads to nobody else's settings", () async {
    final phone = _Phone();
    final slug = ExtensionIds.nuvioSlug(_later);
    // Written after `nuvio/`, these are what a row of the later one's could be
    // called, and what a row of its own is.
    final ids = ['$slug/a', 'a/b', '/nuvio/$slug/a'];
    await phone.hadFromV2({_first: ids}, saved: ids);
    await phone.adds(_later, ['a', 'b', 'a/b']);
    for (final id in ['a', 'b', 'a/b']) {
      expect(await phone.has(_id(_later, id)), _Has.nothing, reason: id);
    }
    await phone.enters(_id(_later, 'a/b'));
    await phone.enters(_id(_later));
    for (final id in ids) {
      expect(await phone.has(_id(_first, id)), _Has.whatV2Left, reason: id);
    }
    expect(await phone.has(_id(_later, 'a/b')), _Has.whatWasEntered);
    expect(await phone.has(_id(_later, 'b')), _Has.nothing);
  });

  test('what a removed one had leaves the disk, also when the note about the '
      'others can not be written', () async {
    final db = openFile('whose.db');
    final phone = _Phone(db: db);
    await phone.hadFromV2({
      _first: ['a'],
    });
    await phone.adds(_later, ['a']);
    await phone.enters(_id(_later));
    final names = await db.customSelect('PRAGMA database_list').get();
    final path = names.first.read<String>('file');
    bool isOnDisk(String text) => [path, '$path-wal']
        .map(File.new)
        .any(
          (one) =>
              one.existsSync() &&
              latin1.decode(one.readAsBytesSync()).contains(text),
        );
    expect(isOnDisk(_entered['account']!), isTrue, reason: 'before');
    for (final write in ['INSERT', 'UPDATE']) {
      await db.customStatement(
        'CREATE TRIGGER no_$write BEFORE $write ON extension_data '
        "WHEN NEW.\"key\" = '/shared/${ExtensionIds.nuvioSlug(_first)}' "
        "BEGIN SELECT RAISE(ABORT, 'made up'); END",
      );
    }
    await phone.removes(_later);
    expect(isOnDisk(_entered['account']!), isFalse);
    expect(isOnDisk(_left['account']!), isTrue, reason: 'the other shares it');
    expect(await phone.has(_id(_first)), _Has.whatV2Left);
  });

  test('a save on its way while its repository is removed writes nothing, '
      'nor into the one that is added again', () async {
    for (final isAddedAgain in [false, true]) {
      final phone = _Phone();
      await phone.hadFromV2({
        _first: ['b'],
      });
      await phone.adds(_later, ['a']);
      // It waits for the key.
      final silence = phone.rig.secrets.silence = Completer<void>();
      final saving = phone.enters(_id(_later));
      await phone.rig.eventually(() => phone.rig.secrets.calls.isNotEmpty);
      await phone.removes(_later);
      if (isAddedAgain) await phone.adds(_later, ['a']);
      silence.complete();
      await expectLater(saving, throwsA(isA<ExtensionFailed>()));
      expect(await phone.has(_id(_later)), _Has.nothing);
      final rows = await phone.rig.db
          .customSelect(
            "SELECT count(*) AS n FROM extension_data WHERE instr(key, 'nuvio') "
            "AND substr(key, -2) = '/a' AND key <> 'nuvio/a'",
          )
          .getSingle();
      expect(rows.data['n'], 0);
    }
  });
}
