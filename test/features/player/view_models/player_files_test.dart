// The rules of the options panel's Files tab, without a widget.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/view_models/player_files.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

void main() {
  final en = AppLocalizationsEn();

  test('The files keep the order of the torrent, and say their size', () {
    final content = filesContent(
      const [
        TorrentFile(index: 7, name: 'E13.mkv', sizeBytes: 1100000000),
        TorrentFile(index: 3, name: 'E12.mkv', sizeBytes: 88000000),
        TorrentFile(index: 9, name: 'Opening.mkv', sizeBytes: 0),
        TorrentFile(index: 11, name: 'Ending.mkv'),
      ],
      playing: 3,
      l10n: en,
    );
    final rows = content.rows.cast<PanelOption<PickFile>>().toList();
    expect(rows.map((row) => row.id), ['7', '3', '9', '11']);
    expect(rows.map((row) => row.title), [
      'E13.mkv',
      'E12.mkv',
      'Opening.mkv',
      'Ending.mkv',
    ]);
    expect(rows.map((row) => row.chosen), [false, true, false, false]);
    expect(rows.map((row) => row.does!.playing), [false, true, false, false]);
    expect(rows[0].tags, const [PanelTag('1.1 GB')]);
    expect(rows[1].tags, const [
      PanelTag('Playing', tone: PanelTagTone.now),
      PanelTag('88.0 MB'),
    ]);
    expect(rows[2].tags, isEmpty);
    expect(rows[3].tags, isEmpty);
    expect(content.entryRow!.id, '3');
  });

  test('It opens on the first while the server has not said which plays', () {
    final content = filesContent(
      const [
        TorrentFile(index: 7, name: 'a'),
        TorrentFile(index: 8, name: 'b'),
      ],
      playing: null,
      l10n: en,
    );
    expect(content.entryRow!.id, '7');
  });

  test('With no file it says so', () {
    final content = filesContent(const [], playing: null, l10n: en);
    expect(content.sections.single.blank!.text, en.noResultsFound);
  });
}
