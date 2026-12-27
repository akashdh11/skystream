// Every text of a sources row (phase 4, contract 1), in the three languages
// the app is written in.

import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/sources/quiet_line.dart';
import 'package:skystream/common/sources/source_labels.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const _gb = 1024 * 1024 * 1024;

SourceLabels _labels(String language) =>
    SourceLabels(lookupAppLocalizations(Locale(language)));

/// A row with everything a badge can say.
const _full = SourceRow(
  id: 1,
  title: 'Lumentrio',
  provider: 'Lumentrio',
  detail: 'Film.2024.2160p.WEB-DL.HDR',
  height: 2160,
  bytes: 9019431322, // 8.4 GB
  seeders: 210,
  language: 'Hindi',
  tags: {SourceTag.cached, SourceTag.hdr, SourceTag.torrent},
  system: 'Stremio',
  opensApp: true,
);

List<String> _texts(SourceLabels labels, SourceRow row) => [
  for (final badge in labels.badgesOf(row)) badge.text,
];

void main() {
  final en = _labels('en');

  group('the badges', () {
    test('stand in one order, in each language', () {
      expect(_texts(en, _full), [
        '4K',
        'Stremio',
        'HDR',
        'Torrent',
        'Cached',
        'Opens app',
        '8.4 GB',
        '210 seeders',
        'Hindi',
      ]);
      expect(_texts(_labels('hi'), _full), [
        '4K',
        'Stremio',
        'HDR',
        'टोरेंट',
        'कैश्ड',
        'ऐप खोलता है',
        '8.4 GB',
        '210 सीडर',
        'Hindi',
      ]);
      expect(_texts(_labels('kn'), _full), [
        '4K',
        'Stremio',
        'HDR',
        'ಟೊರೆಂಟ್',
        'ಕ್ಯಾಶ್ಡ್',
        'ಆ್ಯಪ್ ತೆರೆಯುತ್ತದೆ',
        '8.4 GB',
        '210 ಸೀಡರ್\u200cಗಳು',
        'Hindi',
      ]);
    });

    test('say what kind each is, so a look can draw it its own way', () {
      expect(
        [for (final badge in en.badgesOf(_full)) badge.kind],
        [
          SourceBadgeKind.quality,
          SourceBadgeKind.system,
          SourceBadgeKind.tag,
          SourceBadgeKind.tag,
          SourceBadgeKind.tag,
          SourceBadgeKind.opensApp,
          SourceBadgeKind.size,
          SourceBadgeKind.seeders,
          SourceBadgeKind.language,
        ],
      );
      // Equal by value, as the row is.
      expect(en.badgesOf(_full), en.badgesOf(_full));
      expect(
        const SourceBadge(SourceBadgeKind.tag, 'HDR'),
        isNot(const SourceBadge(SourceBadgeKind.quality, 'HDR')),
      );
    });

    test(
      'of a row with no facts are none: an unknown quality is not "Auto"',
      () {
        expect(_texts(en, const SourceRow(id: 1, title: 'Server 1')), isEmpty);
      },
    );

    test('are the ones today\'s player tab shows, in its order', () {
      const row = SourceRow(
        id: 3,
        title: 'WEB-DL x264',
        provider: 'Lumentrio',
        height: 1080,
        bytes: 2254857830, // 2.1 GB
        seeders: 1,
      );
      expect(_texts(en, row), ['1080p', '2.1 GB', '1 seeder']);
    });

    test('count seeders: none below 0, and 0 on a torrent alone', () {
      List<String> badges(int seeders, {Set<SourceTag> tags = const {}}) =>
          _texts(
            en,
            SourceRow(id: 1, title: 't', seeders: seeders, tags: tags),
          );
      expect(badges(3), ['3 seeders']);
      expect(badges(0), isEmpty);
      expect(badges(-1), isEmpty);
      const torrent = {SourceTag.torrent};
      expect(badges(0, tags: torrent), ['Torrent', '0 seeders']);
      expect(badges(-1, tags: torrent), ['Torrent']);
    });

    test('name a height as people do', () {
      String? quality(int? height) =>
          _texts(en, SourceRow(id: 1, title: 't', height: height)).firstOrNull;
      expect(quality(4320), '4K');
      expect(quality(2160), '4K');
      expect(quality(1440), '2K');
      expect(quality(1080), '1080p');
      expect(quality(576), '576p');
      expect(quality(0), isNull);
    });

    test('show a size as it was written', () {
      String? size(int? bytes) =>
          _texts(en, SourceRow(id: 1, title: 't', bytes: bytes)).firstOrNull;
      for (final text in ['8.4 GB', '2.1 GB', '2 GB', '700 MB', '1.5 TB']) {
        expect(size(bytesOfText(text)), text);
      }
      expect(size(bytesOfText('2.0GiB')), '2 GB');
      expect(size(850 * 1024), '850 KB');
      expect(size(bytesOfText('66.39GB')), '66.4 GB');
      expect(size(bytesOfText('820.7 MB')), '821 MB');
      // A server's exact count, a few bytes past.
      expect(size(2 * _gb + 5), '2 GB');
      expect(size(12), '12 B');
      expect(size(0), isNull);
      expect(size(null), isNull);
    });
  });

  group('what a check found', () {
    test('is said in the player\'s own words, and a check with no answer is '
        '"Unknown"', () {
      final words = {
        'en': [
          'Not checked',
          'Checking…',
          'Reachable',
          "Can't seek",
          'Unknown',
          'Not a video',
        ],
        'hi': [
          'जाँचा नहीं गया',
          'जाँच हो रही है…',
          'उपलब्ध',
          'सीक नहीं हो सकता',
          'अज्ञात',
          'वीडियो नहीं',
        ],
        'kn': [
          'ಪರಿಶೀಲಿಸಿಲ್ಲ',
          'ಪರಿಶೀಲಿಸಲಾಗುತ್ತಿದೆ…',
          'ಲಭ್ಯವಿದೆ',
          'ಸೀಕ್ ಆಗುವುದಿಲ್ಲ',
          'ಅಜ್ಞಾತ',
          'ವೀಡಿಯೊ ಅಲ್ಲ',
        ],
      };
      for (final MapEntry(key: language, value: expected) in words.entries) {
        final labels = _labels(language);
        expect([
          for (final reach in SourceReach.values)
            labels.reachOf(SourceRow(id: 1, title: 't', reach: reach)),
        ], expected);
      }
    });

    test('is nothing for a link another app opens: nobody checks it', () {
      expect(
        en.reachOf(const SourceRow(id: 1, title: 't', opensApp: true)),
        isNull,
      );
    });
  });

  test('the words for a row on the screen, and for one that would not play, '
      'are the player\'s', () {
    expect([en.nowPlaying, en.unplayable], ['Now playing', 'Unplayable']);
    final hi = _labels('hi');
    expect([hi.nowPlaying, hi.unplayable], ['अभी चल रहा है', 'चल नहीं सका']);
    final kn = _labels('kn');
    expect(
      [kn.nowPlaying, kn.unplayable],
      ['ಈಗ ಪ್ಲೇ ಆಗುತ್ತಿದೆ', 'ಪ್ಲೇ ಆಗಲಿಲ್ಲ'],
    );
  });

  group('the one line of a row over a film', () {
    /// The facts of [row]'s line, those that aren't quiet with their tone.
    List<Object> facts(SourceRow row, {bool whileOpening = false}) => [
      for (final QuietPart(:text, :tone)
          in en.lineOf(row, whileOpening: whileOpening).parts)
        tone == QuietTone.quiet ? text : (text, tone),
    ];

    test(
      'has what people choose by first, and who found it before the rest',
      () {
        const row = SourceRow(
          id: 1,
          title: 'Kestrel 2160p',
          provider: 'Heron',
          detail: 'HEVC',
          height: 2160,
          bytes: 9019431322,
          seeders: 210,
          language: 'Hindi',
          tags: {SourceTag.hdr},
          reach: SourceReach.reachable,
        );
        expect(facts(row), [
          ('4K', QuietTone.strong),
          'HDR',
          '8.4 GB',
          'Heron',
          '210 seeders',
          'Hindi',
          'HEVC',
        ]);
        final line = en.lineOf(row);
        expect((line.isGood, line.most), (true, 1));
        // The title says it already.
        expect(facts(_full), isNot(contains('Lumentrio')));
      },
    );

    test('says of a check only what matters to who chooses', () {
      for (final (reach, facts: said, :good) in [
        (SourceReach.notChecked, facts: <Object>[], good: false),
        (SourceReach.checking, facts: ['Checking…'], good: false),
        // A dot alone says nothing, so it has its word.
        (SourceReach.reachable, facts: ['Reachable'], good: true),
        (SourceReach.unseekable, facts: ["Can't seek"], good: false),
        (SourceReach.unreachable, facts: <Object>[], good: false),
        (
          SourceReach.notVideo,
          facts: [('Not a video', QuietTone.bad)],
          good: false,
        ),
      ]) {
        final row = SourceRow(id: 1, title: 'Kestrel', reach: reach);
        expect(facts(row), said, reason: reach.name);
        expect(en.lineOf(row).isGood, good, reason: reach.name);
      }
      // One fact is enough to stand beside the dot, and its word is in the way.
      for (final row in const [
        SourceRow(
          id: 1,
          title: 'Kestrel',
          height: 1080,
          reach: SourceReach.reachable,
        ),
        SourceRow(
          id: 1,
          title: 'Kestrel',
          detail: 'WEB-DL',
          reach: SourceReach.reachable,
        ),
      ]) {
        expect(facts(row), hasLength(1));
        expect(facts(row), isNot(contains('Reachable')));
        expect(en.lineOf(row).isGood, isTrue);
      }
      // The loading screen says it as the panel does.
      const bare = SourceRow(
        id: 1,
        title: 'Kestrel',
        reach: SourceReach.reachable,
      );
      expect(facts(bare, whileOpening: true), ['Reachable']);
      // Nobody checks what another app opens.
      const other = SourceRow(
        id: 1,
        title: 'Kestrel',
        reach: SourceReach.reachable,
        opensApp: true,
      );
      expect((facts(other).length, en.lineOf(other).isGood), (1, false));
    });

    test('begins with why it cannot be used, which has two lines', () {
      SourceRow row({String? reason, String? note}) => SourceRow(
        id: 1,
        title: 'Kestrel',
        height: 1080,
        reach: SourceReach.reachable,
        unplayable: true,
        reason: reason,
        note: note,
      );
      for (final (row, said, lines) in [
        (row(), 'Unplayable', 1),
        (row(reason: 'Blocked (403)'), 'Blocked (403)', 2),
        (row(note: 'Stopped after a minute'), 'Stopped after a minute', 2),
      ]) {
        expect(facts(row), [(said, QuietTone.bad), '1080p']);
        final line = en.lineOf(row);
        expect((line.isGood, line.most), (false, lines), reason: said);
      }
    });

    test('says last what there is to know about one that plays', () {
      const row = SourceRow(
        id: 1,
        title: 'Kestrel',
        height: 1080,
        note: 'Decoded in software',
        playing: true,
      );
      expect(facts(row), [('1080p', QuietTone.strong), 'Decoded in software']);
      expect(en.lineOf(row).most, 2);
    });

    test('before the film is there says first how far a link has come, and '
        'leaves a reason to the row', () {
      const opening = SourceRow(
        id: 1,
        title: 'Kestrel',
        height: 1080,
        note: 'Opening…',
      );
      expect(facts(opening, whileOpening: true), [
        ('Opening…', QuietTone.strong),
        ('1080p', QuietTone.strong),
      ]);
      const failed = SourceRow(
        id: 1,
        title: 'Kestrel',
        height: 1080,
        reason: 'Blocked (403)',
        unplayable: true,
      );
      // As the panel has it once the film plays, and here in as many lines as the
      // longest reason needs.
      expect(facts(failed, whileOpening: true), [
        ('Blocked (403)', QuietTone.bad),
        '1080p',
      ]);
      expect(en.lineOf(failed, whileOpening: true).most, 3);
      expect(en.lineOf(failed).most, 2);
    });
  });

  group('to a screen reader', () {
    test('a row is one sentence: who found it, its badges, then its text', () {
      expect(
        en.semanticsOf(_full),
        'Lumentrio, 4K, Stremio, HDR, Torrent, Cached, Opens app, 8.4 GB, '
        '210 seeders, Hindi, Film.2024.2160p.WEB-DL.HDR',
      );
    });

    test('who found it is said when the title does not say so', () {
      const row = SourceRow(
        id: 1,
        title: 'WEB-DL x264',
        provider: 'Lumentrio',
        height: 1080,
      );
      expect(en.semanticsOf(row), 'WEB-DL x264, Lumentrio, 1080p');
      const named = SourceRow(
        id: 1,
        title: 'Bridge · MovieUrn',
        provider: 'Bridge',
      );
      expect(en.semanticsOf(named), 'Bridge · MovieUrn');
    });

    test('its state is said before its text, and a check nobody made is '
        'not', () {
      SourceRow row({
        SourceReach reach = SourceReach.notChecked,
        String? reason,
        bool playing = false,
        bool unplayable = false,
      }) => SourceRow(
        id: 1,
        title: 'Kestrel',
        detail: 'Film.WEB',
        reach: reach,
        reason: reason,
        playing: playing,
        unplayable: unplayable,
      );
      expect(en.semanticsOf(row()), 'Kestrel, Film.WEB');
      expect(
        en.semanticsOf(row(reach: SourceReach.checking)),
        'Kestrel, Checking…, Film.WEB',
      );
      expect(
        en.semanticsOf(row(playing: true, reach: SourceReach.unseekable)),
        "Kestrel, Now playing, Can't seek, Film.WEB",
      );
      // That it answered is no comfort once it wouldn't play, and that it didn't
      // is no news.
      for (final reach in [
        SourceReach.reachable,
        SourceReach.unseekable,
        SourceReach.unreachable,
      ]) {
        expect(
          en.semanticsOf(row(unplayable: true, reach: reach)),
          'Kestrel, Unplayable, Film.WEB',
        );
      }
      expect(
        en.semanticsOf(row(unplayable: true, reach: SourceReach.notVideo)),
        'Kestrel, Unplayable, Not a video, Film.WEB',
      );
      // How it is right now comes first: it is what has just changed.
      expect(
        en.semanticsOf(
          const SourceRow(
            id: 1,
            title: 'Kestrel',
            provider: 'Heron',
            detail: 'Film.WEB',
            height: 1080,
            note: 'Trying…',
            playing: true,
          ),
        ),
        'Kestrel, Heron, Trying…, 1080p, Now playing, Film.WEB',
      );
      // The reason says more than the word for what the check found.
      expect(
        en.semanticsOf(
          row(reach: SourceReach.unreachable, reason: 'Blocked (403)'),
        ),
        'Kestrel, Blocked (403), Film.WEB',
      );
      // Nor does "Unknown" stand beside it.
      expect(
        en.reachOf(
          row(reach: SourceReach.unreachable, reason: 'Blocked (403)'),
        ),
        isNull,
      );
    });
  });
}
