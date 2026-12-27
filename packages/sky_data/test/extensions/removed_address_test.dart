import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart';

ExtensionRepository _repo(
  String url, {
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: ExtensionSystem.skystream,
  url: url,
  kind: ExtensionRepository.repositoryKind,
  state: state,
  addedAt: DateTime.utc(2026),
);

ExtensionRepository _removed(String url) =>
    _repo(url, state: ExtensionRepository.removedState);

void main() {
  const one = 'https://one.invalid/k3y/repo.json';
  const spelledAnew = ' HTTPS://One.Invalid:443/k3y/repo.json/ ';
  const other = 'https://one.invalid/k3y/other.json';

  group('what stands for a removed address', () {
    test('holds nothing of it, and is the same each time', () {
      final stored = removedAddressOf(one);
      expect(stored, removedAddressOf(one));
      for (final part in ['one', 'invalid', 'k3y', 'repo', 'http']) {
        expect(stored, isNot(contains(part)));
      }
      expect(isRemovedAddress(stored), isTrue);
      expect(isRemovedAddress(one), isFalse);
    });

    test('is not made of what stands for one already', () {
      final stored = removedAddressOf(one);
      expect(removedAddressOf(stored), stored);
      expect(removedKeyOf(stored), removedKeyOf(one));
      expect(removedKeyOf(removedKeyOf(one)), removedKeyOf(one));
    });

    test('has one key for every spelling, and another for another address', () {
      expect(removedKeyOf(spelledAnew), removedKeyOf(one));
      expect(removedKeyOf(other), isNot(removedKeyOf(one)));
      expect(
        removedAddressOf(spelledAnew),
        isNot(removedAddressOf(one)),
        reason: 'two rows of one address would have one key',
      );
    });

    test("keeps the slug that Nuvio's scrapers of it have", () {
      expect(
        nuvioSlugOfStored(removedAddressOf(one)),
        ExtensionIds.nuvioSlug(one),
      );
      expect(
        nuvioSlugOfStored(removedAddressOf(one, leadsTo: removedKeyOf(other))),
        ExtensionIds.nuvioSlug(one),
      );
      expect(nuvioSlugOfStored(one), ExtensionIds.nuvioSlug(one));
    });
  });

  group('the repository at an address', () {
    test('is the one that has it, before one that was removed there', () {
      final active = _repo(one);
      final rows = [_removed(removedAddressOf(spelledAnew)), active];
      expect(repositoryAt(rows, one), same(active));
      expect(repositoryAt(rows, other), isNull);
    });

    test('is the removed one, in whatever spelling it is asked for', () {
      final rows = [_removed(removedAddressOf(one)), _repo(other)];
      expect(repositoryAt(rows, one), same(rows.first));
      expect(repositoryAt(rows, spelledAnew), same(rows.first));
    });

    test('is the removed one that still has its address too', () {
      final rows = [_removed(one)];
      expect(repositoryAt(rows, one), same(rows.first));
      expect(repositoryAt(rows, spelledAnew), same(rows.first));
    });

    test('is, of two removed ones, the one that was spelled so', () {
      const link = 'https://short.invalid/sky-c0de';
      final rows = [
        _removed(removedAddressOf(one)),
        _removed(removedAddressOf(spelledAnew, leadsTo: removedKeyOf(link))),
      ];
      expect(repositoryAt(rows, one), same(rows.first));
      expect(repositoryAt(rows, spelledAnew), same(rows.last));
      expect(repositoryAt(rows, other, leadsTo: one), same(rows.first));
    });

    test('is no active one that is spelled another way', () {
      expect(repositoryAt([_repo(one)], spelledAnew), isNull);
    });

    test('is the one whose short code led there', () {
      const link = 'https://short.invalid/sky-c0de';
      final rows = [
        _removed(removedAddressOf(link, leadsTo: removedKeyOf(one))),
      ];
      expect(repositoryAt(rows, link), same(rows.first));
      expect(repositoryAt(rows, spelledAnew), same(rows.first));
      expect(repositoryAt(rows, other), isNull);
    });
  });

  group('the removed ones', () {
    test('are found among many, in either form', () {
      final removed = RemovedRepositories([
        _removed(removedAddressOf(one)),
        _removed(other),
        _repo('https://active.invalid/r.json'),
      ]);
      expect(removed.holds(spelledAnew), isTrue);
      expect(removed.holds(other), isTrue);
      expect(removed.holds('https://active.invalid/r.json'), isFalse);
      expect(RemovedRepositories(const []).holds(one), isFalse);
    });
  });
}
