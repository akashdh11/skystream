// What the Sources and the Quality tab show, as values.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/sources/source_labels.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart'
    show PanelOption;
import 'package:skystream/features/player/presentation/view_models/player_quality.dart';
import 'package:skystream/features/player/presentation/view_models/player_sources.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

StreamResult _link(String name, {String provider = 'Cloud'}) => StreamResult(
  url: 'https://a.test/${name.hashCode}',
  source: name,
  providerName: provider,
);

final _links = [
  _link('Film 720p 1.4 GB'),
  _link('Film 2160p 12 GB', provider: 'Unknown'),
  _link('Film 1080p 👤 85'),
  _link('Film'),
  _link('Another 1080p'),
];

PlayerSources _of(
  PanelData data, {
  SourceTier? wanted,
  PlayingFacts playing = const PlayingFacts(),
}) => PlayerSources.of(data, wanted: wanted, playing: playing, l10n: _l10n);

void main() {
  group('Sources:', () {
    test('a row says what is known of its link', () {
      final PlayerSources(:rows) = _of(
        PanelData(sources: _links, currentSourceIndex: 2),
      );
      expect(
        [for (final row in rows) row.height],
        [720, 2160, 1080, null, 1080],
      );
      expect(rows[0].bytes, bytesOfText('1.4 GB'));
      expect(rows[2].seeders, 85);
      expect(rows[0].provider, 'Cloud');
      expect(rows[1].provider, isNull, reason: 'nobody was named');
      expect(
        [
          for (final row in rows)
            if (row.playing) row.id,
        ],
        [2],
      );
    });

    test("a file's name is the title, and the label stands under it where the "
        "badges don't say it", () {
      StreamResult file(String label) => StreamResult(
        url: 'https://a.test/$label',
        source: label,
        fileName: 'Film.Trailer.mkv',
        providerName: 'Cloud',
      );
      final PlayerSources(:rows) = _of(
        PanelData(
          sources: [
            file('1080p · 2 GB'),
            file('Auto'),
            file('4K · HDR · Cached · 12 GB'),
          ],
          currentSourceIndex: 0,
        ),
      );
      expect({for (final row in rows) row.title}, {'Film.Trailer.mkv'});
      expect([for (final row in rows) row.height], [1080, null, 2160]);
      expect(rows[0].bytes, bytesOfText('2 GB'));
      expect(
        [for (final row in rows) row.detail],
        [null, null, 'HDR · Cached'],
      );
    });

    test('the qualities there are, best first, and none for just one', () {
      expect(_of(PanelData(sources: _links)).tiers, [
        SourceTier.p2160,
        SourceTier.p1080,
        SourceTier.p720,
      ]);
      expect(_of(PanelData(sources: [_links[2], _links[4]])).tiers, isEmpty);
      expect(_of(PanelData(sources: [_links[2], _links[3]])).tiers, isEmpty);
    });

    test('narrowed, a row keeps its place in the whole list', () {
      final data = PanelData(sources: _links, currentSourceIndex: 4);
      final PlayerSources(:rows, :tier) = _of(data, wanted: SourceTier.p1080);
      expect(tier, SourceTier.p1080);
      expect([for (final row in rows) row.id], [2, 4]);
      expect(rows.last.playing, isTrue);
    });

    test('a quality that has gone is no filter, and one again when it is '
        'back', () {
      final without = PanelData(sources: [_links[0], _links[1]]);
      final PlayerSources(:rows, :tier) = _of(
        without,
        wanted: SourceTier.p1080,
      );
      expect(tier, isNull);
      expect(rows, hasLength(2));
      expect(
        _of(PanelData(sources: _links), wanted: SourceTier.p1080).rows,
        hasLength(2),
      );
    });

    test('why links are here that the setting leaves out, until the person '
        'narrows them', () {
      final data = PanelData(sources: _links, qualityFilteredFallback: true);
      expect(_of(data).note?.text, _l10n.playerQualityFilterDropped);
      expect(_of(data, wanted: SourceTier.p1080).note, isNull);
      expect(_of(PanelData(sources: _links)).note, isNull);
    });

    test('what playing found counts before what the check found', () {
      final rows = _of(
        PanelData(
          sources: _links,
          currentSourceIndex: 1,
          probes: const {
            0: ProbeOutcome.healthy,
            1: ProbeOutcome.unhealthy,
            2: ProbeOutcome.unseekable,
            3: ProbeOutcome.notVideo,
            4: ProbeOutcome.trying,
          },
          playedSources: const {1},
          failedSources: const {0},
        ),
      ).rows;
      expect(
        [for (final row in rows) row.reach],
        [
          SourceReach.reachable,
          SourceReach.reachable,
          SourceReach.unseekable,
          SourceReach.notVideo,
          SourceReach.checking,
        ],
      );
      // A check that found nothing good is no failure: nobody has opened it.
      expect(
        [for (final row in rows) row.unplayable],
        [true, false, false, false, false],
      );
    });

    test('one that is gone says so in the words of a download', () {
      final rows = _of(
        PanelData(
          sources: _links,
          probes: const {0: ProbeOutcome.gone, 1: ProbeOutcome.unhealthy},
        ),
      ).rows;
      expect(rows[0].reason, _l10n.libraryReasonLink);
      expect(SourceLabels(_l10n).reachOf(rows[0]), isNull);
      // No answer says too little for that: a slow server gives none either.
      expect(rows[1].reason, isNull);
      expect(SourceLabels(_l10n).reachOf(rows[1]), _l10n.unknown);
      // Picked all the same, it has yet to show what it does.
      final tried = _of(
        PanelData(
          sources: _links,
          currentSourceIndex: 0,
          probes: const {0: ProbeOutcome.gone},
        ),
      ).rows;
      expect(tried[0].reason, isNull);
    });

    test('a link that nobody has checked says so', () {
      final rows = _of(
        PanelData(
          sources: [_link('Film 1080p'), _link('Film 720p')],
          probes: const {1: ProbeOutcome.trying},
        ),
      ).rows;
      expect(
        [for (final row in rows) row.reach],
        [SourceReach.notChecked, SourceReach.checking],
      );
    });

    test('a note on the link that plays, and on no other', () {
      final data = PanelData(sources: _links, currentSourceIndex: 1);
      Iterable<String?> notes(PlayingFacts playing) =>
          _of(data, playing: playing).rows.map((row) => row.note);
      expect(notes(const PlayingFacts()), everyElement(isNull));
      expect(notes(const PlayingFacts(inSoftware: true)), [
        null,
        'Decoded in software',
        null,
        null,
        null,
      ]);
      expect(
        notes(const PlayingFacts(inSoftware: true, passedCheck: true))
            .elementAt(1),
        'Decoded in software · Passed a site check',
      );
    });
  });

  group('Quality:', () {
    const ladder = [2160, 1080, 720];

    List<PanelOption<PickQuality>> rows({
      int? pick,
      double? plays,
      List<int> ladder = ladder,
    }) => qualityContent(
      PanelData(qualityLadder: ladder, qualityPick: pick),
      videoHeight: plays,
      l10n: _l10n,
    ).rows.cast<PanelOption<PickQuality>>().toList();

    String ticked(List<PanelOption<PickQuality>> rows) =>
        rows.singleWhere((row) => row.isChosen).id;

    test('Auto, then each height, tallest first', () {
      expect(
        [for (final row in rows()) (row.title, row.does)],
        const [
          ('Auto', PickQuality(null)),
          ('4K', PickQuality(2160)),
          ('1080p', PickQuality(1080)),
          ('720p', PickQuality(720)),
        ],
      );
    });

    test('Auto says what plays now, and only while it is on', () {
      expect(rows(plays: 1080).first.title, 'Auto · 1080p');
      // A wide picture is cut at its top and bottom: 1920 × 804.
      expect(rows(plays: 804, ladder: [1080, 480]).first.title, 'Auto · 1080p');
      expect(rows(pick: 720, plays: 720).first.title, 'Auto');
    });

    test('the tick is on the pick, or on what plays for it', () {
      expect(ticked(rows()), 'auto');
      expect(ticked(rows(pick: 1080)), '1080');
      expect(ticked(rows(pick: 1440)), '1080');
      expect(ticked(rows(pick: 480)), '720', reason: 'the lowest there is');
    });
  });

  test('The chips begin with one for all, and always one is on', () {
    PlayerSources of(SourceTier? wanted) => _of(
      const PanelData(
        sources: [
          StreamResult(url: 'https://a.test/1', source: 'Kestrel 1080p'),
          StreamResult(url: 'https://a.test/2', source: 'Kestrel 720p'),
        ],
      ),
      wanted: wanted,
    );
    final all = of(null).filters(_l10n);
    expect(
      [for (final chip in all) (chip.label, chip.selected)],
      [('All', true), ('1080p', false), ('720p', false)],
    );
    expect(PlayerSources.wantedBy(all[1]), SourceTier.p1080);
    expect(PlayerSources.wantedBy(all[0]), isNull);

    final one = of(SourceTier.p1080).filters(_l10n);
    expect([for (final chip in one) chip.selected], [false, true, false]);
    // Pressed again it lets all of them in, and so does the first.
    expect(PlayerSources.wantedBy(one[1]), isNull);
    expect(PlayerSources.wantedBy(one[0]), isNull);
    expect(PlayerSources.wantedBy(one[2]), SourceTier.p720);
  });
}
