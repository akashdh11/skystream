// What the options panel shows and where it opens, without a widget: another
// window can draw the same.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/features/player/presentation/view_models/player_shortcuts.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

const _sources = PlayerPanelTab.sources;
const _quality = PlayerPanelTab.quality;
const _audio = PlayerPanelTab.audio;
const _subtitles = PlayerPanelTab.subtitles;
const _episodes = PlayerPanelTab.episodes;

PanelOption<int> _row(String id, {bool? chosen, String? line}) =>
    PanelOption(id: id, does: 1, title: id, chosen: chosen, line: line);

void main() {
  group('The tab it opens on', () {
    const all = {_sources, _quality, _audio, _subtitles, _episodes};
    const film = {_audio, _subtitles};
    for (final (name, there, asked, last, opens) in [
      ('the caller names it', all, _audio, _episodes, _audio),
      ('else the last one chosen', all, null, _episodes, _episodes),
      ('the first time Sources', all, null, null, _sources),
      ('else Audio', film, null, null, _audio),
      ('the caller names one that is not there', film, _quality, null, _audio),
      (
        'the caller names none there, but one was chosen', film, _quality, //
        _subtitles, _subtitles,
      ),
      (
        'the last one chosen is not there',
        all.difference({_episodes}),
        null, //
        _episodes, _sources,
      ),
    ]) {
      test(name, () {
        expect(tabToOpen(there, asked: asked, last: last), opens);
      });
    }

    test('of none at all it is Audio, and nothing throws', () {
      expect(tabToOpen(const {}), _audio);
    });
  });

  group('The tab it shows', () {
    const all = {_sources, _quality, _audio, _subtitles};

    test('gives way to the first that is left, and comes back', () {
      final memory = PanelMemory()..last = _quality;
      final choice = PanelTabChoice(all, memory: memory);
      expect(choice.shownOf(all), _quality);
      final fewer = all.difference({_quality});
      expect(choice.shownOf(fewer), _sources);
      expect(choice.shownOf(fewer.difference({_sources})), _audio);
      expect(choice.shownOf(all), _quality);
      expect(memory.last, _quality);
    });

    test('is theirs once they choose the one that stood in', () {
      final choice = PanelTabChoice(
        all,
        asked: _quality,
        memory: PanelMemory(),
      );
      expect(choice.shownOf(all.difference({_quality})), _sources);
      choice.choose(_sources);
      expect(choice.shownOf(all), _sources);
    });

    test('is remembered when a person chose it, not when a button did', () {
      final memory = PanelMemory()..last = _subtitles;
      final choice = PanelTabChoice(all, asked: _audio, memory: memory);
      expect(choice.shownOf(all), _audio);
      expect(memory.last, _subtitles);
      choice.choose(_audio);
      expect(memory.last, _audio);
    });
  });

  test('It names the tabs there are, in their order', () {
    final l10n = AppLocalizationsEn();
    expect(PanelTab.of(PanelData.empty, l10n), [
      PanelTab(_audio, l10n.audio),
      PanelTab(_subtitles, l10n.subtitles),
    ]);
    expect(PanelTab.of(const PanelData(qualityLadder: [1080, 720]), l10n), [
      PanelTab(_quality, l10n.playerQuality),
      PanelTab(_audio, l10n.audio),
      PanelTab(_subtitles, l10n.subtitles),
    ]);
  });

  group('The row it opens on', () {
    PanelContent<int> of(List<PanelRow<int>> rows, {String? entry}) =>
        PanelContent([
          PanelSection(rows: rows.take(1).toList()),
          PanelSection(caption: 'More', rows: rows.skip(1).toList()),
        ], entry: entry);

    test('is the one the tab names', () {
      final rows = [_row('a'), _row('b', chosen: true), _row('c')];
      expect(of(rows, entry: 'c').entryRow, rows[2]);
      expect(of(rows, entry: 'gone').entryRow, rows[1]);
    });

    test('else the chosen one, else the first', () {
      final rows = [_row('a'), _row('b', chosen: true), _row('c')];
      expect(of(rows).entryRow, rows[1]);
      expect(of([_row('a', chosen: false), _row('b')]).entryRow!.id, 'a');
    });

    test('is none while there is none', () {
      expect(of(const []).entryRow, isNull);
    });
  });

  group('What stands under a name', () {
    PanelOption<int> row({
      String? line = 'White, 22',
      bool opens = false,
      bool failed = false,
      bool? toggled,
      List<PanelTag> tags = const [],
    }) => PanelOption(
      id: 'a',
      does: 1,
      title: 'Subtitle style',
      line: line,
      opens: opens,
      failed: failed,
      toggled: toggled,
      tags: tags,
    );

    test('is its line and what else there is to say, but not that it is on: '
        'its tick says that', () {
      final PanelOption(:quiet, :value) = row(
        line: 'E-AC3',
        tags: const [
          PanelTag('On', tone: PanelTagTone.now),
          PanelTag('5.1'),
        ],
      );
      expect((quiet!.text, quiet.most, value), ('E-AC3 · 5.1', 1, null));
      expect(row(line: null).quiet, isNull);
    });

    test('is nothing where a page opens: what that is set to stands at the '
        'end', () {
      final PanelOption(:quiet, :value) = row(opens: true);
      expect((quiet, value), (null, 'White, 22'));
    });

    test('is what went wrong, also where a page opens, on up to two lines', () {
      final PanelOption(:quiet, :value) = row(
        line: "Couldn't load",
        opens: true,
        failed: true,
      );
      expect(value, isNull);
      expect(quiet!.parts.single.tone, QuietTone.bad);
      expect(quiet.most, 2);
    });

    test("is a switch's sentence, on up to two lines", () {
      expect(row(toggled: true).quiet!.most, 2);
    });
  });

  test('What says the same is equal, and any other word is not', () {
    PanelContent<int> content({
      String? line,
      String more = '+50 ms',
      String tag = 'Now',
    }) => PanelContent([
      PanelSection(
        caption: 'Tracks',
        notes: const [PanelNote('Not here')],
        blank: const PanelBlank.reading(),
        rows: [
          _row('a', line: line),
          PanelStepper(
            id: 'delay',
            title: 'Delay',
            value: '0 ms',
            more: more,
            widest: const ['-10000 ms'],
          ),
          PanelEpisode(
            id: 'e1',
            does: 2,
            title: 'One',
            tags: [PanelTag(tag, tone: PanelTagTone.now)],
          ),
        ],
      ),
    ]);
    expect(content(), content());
    expect(content().hashCode, content().hashCode);
    expect(content(line: 'x'), isNot(content()));
    expect(content(more: '+100 ms'), isNot(content()));
    expect(content(tag: 'Next'), isNot(content()));
    expect(
      const PanelBlank.failed('No'),
      isNot(const PanelBlank.empty('No', icon: NfIcons.alert)),
    );
  });

  test('The keys that stay the film’s are the media keys alone', () {
    expect(filmKeysInPanel, {
      PlayerKey.playPause,
      PlayerKey.play,
      PlayerKey.pause,
      PlayerKey.fastForward,
      PlayerKey.rewind,
    });
  });
}
