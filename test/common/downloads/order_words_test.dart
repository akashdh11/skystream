// Plan 5C, R9: the name that Android's engine keeps of a film. It shows nothing
// else of it. What iOS shows is tested with iOS's downloads.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/downloads/order_words.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  String name(String title, [DownloadEpisode? episode]) => orderWordsFor(
    l10n,
    DownloadRecord(
      taskId: 'v3-1',
      title: DownloadTitle(
        url: 'http://127.0.0.1/1',
        title: title,
        posterUrl: '',
        contentType: MultimediaContentType.series,
      ),
      episode: episode,
      createdAtMs: 1,
    ),
    isNameWhole: true,
  ).name;

  DownloadEpisode episode(int season, int number, {bool isPlace = false}) =>
      DownloadEpisode(
        name: 'Finale',
        url: '',
        season: season,
        episode: number,
        numberIsPlace: isPlace,
      );

  test('a film has its name, and an episode says which one it is', () {
    expect(name(' The Long Road '), 'The Long Road');
    expect(name('A Show', episode(2, 5)), 'A Show S2 E5');
    expect(name('A Show', episode(0, 5)), 'A Show E5');
    expect(name('A Show', episode(1, 5, isPlace: true)), 'A Show: Finale');
  });

  test('a name that is a whole page is cut, never the number', () {
    final long = name('अ' * 5000, episode(12, 105));
    expect(long, endsWith('… S12 E105'));
    expect(long.length, lessThanOrEqualTo(100));
  });
}
