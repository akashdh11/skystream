// The rows of a sources list as data (phase 4, contract 1): their values, the
// quality tiers, and how a size is read out of a text.

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/sources/source_row.dart';

const _mb = 1024 * 1024;
const _gb = 1024 * _mb;

/// Rows numbered from 1, one for each of [heights].
List<SourceRow> _rows(List<int?> heights) => [
  for (final (i, height) in heights.indexed)
    SourceRow(id: i + 1, title: 'Link ${i + 1}', height: height),
];

List<int> _ids(List<SourceRow> rows) => [for (final row in rows) row.id];

void main() {
  group('a row', () {
    // Every field given, none at its default.
    SourceRow full({
      int id = 1,
      String title = 'Lumentrio',
      String? provider = 'Lumentrio',
      String? detail = 'Film.2024.1080p',
      int? height = 1080,
      int? bytes = _gb,
      int? seeders = 12,
      String? language = 'Hindi',
      Set<SourceTag>? tags,
      String? system = 'Stremio',
      SourceReach reach = SourceReach.unreachable,
      String? reason = 'Blocked (403)',
      String? note = 'Trying…',
      bool playing = true,
      bool unplayable = true,
      bool opensApp = true,
      SourceDownload download = SourceDownload.offered,
    }) => SourceRow(
      id: id,
      title: title,
      provider: provider,
      detail: detail,
      height: height,
      bytes: bytes,
      seeders: seeders,
      language: language,
      // A set of its own each time, as a view makes one.
      tags: tags ?? {SourceTag.hdr, SourceTag.torrent},
      system: system,
      reach: reach,
      reason: reason,
      note: note,
      playing: playing,
      unplayable: unplayable,
      opensApp: opensApp,
      download: download,
    );

    test('that says the same is equal, whatever order its tags came in, so it '
        'is not built again', () {
      expect(full(), full());
      expect(full().hashCode, full().hashCode);
      final turned = full(tags: {SourceTag.torrent, SourceTag.hdr});
      expect(turned, full());
      expect(turned.hashCode, full().hashCode);
    });

    test('that differs in any one thing is not equal', () {
      final others = <String, SourceRow>{
        'id': full(id: 2),
        'title': full(title: 'Other'),
        'provider': full(provider: null),
        'detail': full(detail: 'Film.2024.720p'),
        'height': full(height: 720),
        'bytes': full(bytes: null),
        'seeders': full(seeders: 13),
        'language': full(language: null),
        'tags': full(tags: {SourceTag.hdr}),
        'system': full(system: null),
        'reach': full(reach: SourceReach.checking),
        'reason': full(reason: null),
        'note': full(note: null),
        'playing': full(playing: false),
        'unplayable': full(unplayable: false),
        'opensApp': full(opensApp: false),
        'download': full(download: SourceDownload.hidden),
      };
      for (final MapEntry(key: field, value: other) in others.entries) {
        expect(other, isNot(full()), reason: field);
      }
    });

    test('starts as a plain link: no facts, no tags, unchecked, no '
        'download', () {
      const row = SourceRow(id: 7, title: 'Server 1');
      expect(row.height, isNull);
      expect(row.tags, isEmpty);
      expect(row.reach, SourceReach.notChecked);
      expect(row.playing || row.unplayable || row.opensApp, isFalse);
      expect(row.download, SourceDownload.hidden);
    });

    test('says what a check found by the player\'s own six names, which its '
        'tab maps by name', () {
      expect(
        {for (final reach in SourceReach.values) reach.name},
        {
          'notChecked',
          'checking',
          'reachable',
          'unseekable',
          'unreachable',
          'notVideo',
        },
      );
    });

    test('never shows an address, which can hold a person\'s key', () {
      const row = SourceRow(
        id: 7,
        title: 'See https://cdn.invalid/private/film.mkv',
      );
      expect('$row', contains('7'));
      expect('$row', contains('cdn.invalid'));
      expect('$row', isNot(contains('private')));
    });
  });

  group('a download on a row', () {
    test('is hidden, offered, or shown but off with its reason', () {
      expect(SourceDownload.hidden.isShown, isFalse);
      expect(SourceDownload.hidden.isOffered, isFalse);
      expect(SourceDownload.offered.isShown, isTrue);
      expect(SourceDownload.offered.isOffered, isTrue);
      expect(SourceDownload.offered.reason, isNull);
      const off = SourceDownload.off("Torrents can't be downloaded");
      expect(off.isShown, isTrue);
      expect(off.isOffered, isFalse);
      expect(off.reason, "Torrents can't be downloaded");
    });

    test(
      'is looked into, or there and how it goes: the button stays a stop',
      () {
        const runs = DownloadShown(DownloadLook.running, percent: 40);
        const begun = SourceDownload.begun(runs);
        for (final download in const [SourceDownload.checking, begun]) {
          expect(download.isShown, isTrue);
          expect(download.isOffered, isTrue);
          expect(download, isNot(SourceDownload.offered));
        }
        expect(SourceDownload.checking.isChecking, isTrue);
        expect(begun.begun, runs);
        expect(begun, isNot(SourceDownload.checking));
        expect(
          begun,
          // ignore: prefer_const_constructors
          SourceDownload.begun(
            // ignore: prefer_const_constructors
            DownloadShown(DownloadLook.running, percent: 40),
          ),
        );
        expect(
          begun,
          isNot(const SourceDownload.begun(DownloadShown(DownloadLook.done))),
        );
      },
    );

    test('is equal by value', () {
      SourceDownload off(String reason) => SourceDownload.off(reason);
      expect(off('No space'), off('No space'));
      expect(off('No space').hashCode, off('No space').hashCode);
      expect(off('No space'), isNot(off('Live')));
      expect(off('No space'), isNot(SourceDownload.offered));
      expect(SourceDownload.hidden, isNot(SourceDownload.offered));
    });
  });

  test('a section is equal by value, its rows included', () {
    SourceSection section({
      String id = 'ready',
      String? heading = 'Ready to play (2)',
      SourceSectionTone tone = SourceSectionTone.faded,
      List<int?> heights = const [1080, 720],
      bool? open = false,
    }) => SourceSection(
      id: id,
      heading: heading,
      tone: tone,
      rows: _rows(heights),
      open: open,
    );
    expect(section(), section());
    expect(section().hashCode, section().hashCode);
    for (final other in [
      section(id: 'top'),
      section(heading: null),
      section(tone: SourceSectionTone.plain),
      section(heights: const [1080]),
      section(open: null),
      section(open: true),
    ]) {
      expect(other, isNot(section()));
    }
  });

  group('tiers', () {
    test('come in a fixed order, those there are, whatever order the rows are '
        'in', () {
      final tiers = tiersOf(_rows([360, 720, null, 2160, 480, 1440, 1080]));
      expect(
        [for (final tier in tiers) tier.label],
        ['4K', '2K', '1080p', '720p', '480p', '360p'],
      );
      expect(
        [
          for (final tier in tiersOf(_rows([720, 2160, 720]))) tier.label,
        ],
        ['4K', '720p'],
      );
      expect(tiersOf(_rows([null])), isEmpty);
      expect(tiersOf(const []), isEmpty);
    });

    test('take an odd height to the nearest, as the player\'s do', () {
      String? tierOf(int? height) => SourceTier.ofHeight(height)?.label;
      expect(tierOf(1600), '2K');
      expect(tierOf(1036), '1080p');
      expect(tierOf(800), '720p');
      expect(tierOf(576), '480p');
      expect(tierOf(240), '360p');
      expect(tierOf(0), isNull);
      expect(tierOf(null), isNull);
    });

    test('filter the rows, in their order, and keep their ids', () {
      final rows = _rows([1080, 720, 1036, null, 720]);
      expect(_ids(rowsOfTier(rows, SourceTier.p1080)), [1, 3]);
      expect(_ids(rowsOfTier(rows, SourceTier.p720)), [2, 5]);
      expect(_ids(rowsOfTier(rows, null)), [1, 2, 3, 4, 5]);
    });

    test('a tier that has gone is no filter', () {
      final rows = _rows([1080, null]);
      expect(_ids(rowsOfTier(rows, SourceTier.p2160)), [1, 2]);
      expect(rowsOfTier(const [], SourceTier.p2160), isEmpty);
    });
  });
}
