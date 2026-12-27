/// The search feature's title words (plan 2J, Ruling 2J-6 and Ruling 2J-22
/// (7)): v2's `_filterItems` rule, as the search fan-out takes it, the
/// indices of the titles a SkyStream or CloudStream answer keeps.
library;

import 'dart:isolate';

import 'package:skystream/common/extensions/search_sources.dart'
    show kSearchSectionMax;
import 'package:skystream/common/search/search_words.dart';

/// How many titles an answer has before its words are judged on a worker
/// isolate: v2's threshold.
const int _workerTitles = 30;

/// Indices of the titles kept, in order, at most [max]: every one when the
/// answer came in other scripts than the query's ([answeredInOtherScripts],
/// issue #36), else those holding every query word ([titleMatches]).
///
/// The rule is `search_words.dart`'s as it is: [searchWords] makes the
/// query's words, once. It stops at [max]: the fan-out keeps no more.
List<int> keptTitles(
  String query,
  List<String> titles, {
  int max = kSearchSectionMax,
}) {
  final words = searchWords(query);
  final kept = <int>[];
  if (answeredInOtherScripts(titles, words)) {
    for (var index = 0; index < titles.length && kept.length < max; index++) {
      kept.add(index);
    }
    return kept;
  }
  for (var index = 0; index < titles.length && kept.length < max; index++) {
    if (titleMatches(titles[index], words)) kept.add(index);
  }
  return kept;
}

/// [keptTitles] in place for fewer than 30 titles, else through
/// [runInWorker] (v2's threshold): a worker isolate, `Isolate.run`, so a long
/// answer is never judged on the UI isolate.
///
/// Its shape is the fan-out's `SearchTitleFilter`. A test replaces
/// [runInWorker] with a runner of its own, which sky_data's `RunInWorker`
/// is the model of. The work sent holds the query and the titles alone.
Future<List<int>> keptTitlesOf(
  String query,
  List<String> titles, {
  Future<List<int>> Function(List<int> Function() work) runInWorker =
      Isolate.run,
}) {
  if (titles.length < _workerTitles) {
    return Future.value(keptTitles(query, titles));
  }
  return runInWorker(() => keptTitles(query, titles));
}
