// Which titles "For you" suggests, and in which order (batch 2, part E). Every
// title is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart' show TmdbListItem, TmdbRelated;
import 'package:skystream/common/for_you/for_you_ranking.dart';

import 'support/for_you_fakes.dart';

List<String> _of(
  List<({TmdbRelated title, double weight})> seeds, {
  bool Function(TmdbListItem item)? isLeftOut,
  int max = kForYouMax,
}) => [
  for (final title in forYouTitlesOf(
    seeds,
    isLeftOut: isLeftOut ?? (_) => false,
    now: forYouNow,
    max: max,
  ))
    title.key,
];

void main() {
  test('what more seeds point to comes first, and a seed that counts more '
      'points more', () {
    expect(
      _of([
        (title: related(1, [recommended(10), recommended(11)]), weight: 1),
        (title: related(2, [recommended(12), recommended(11)]), weight: 1),
        (title: related(3, [recommended(13)]), weight: 3),
      ]),
      ['movie/13', 'movie/11', 'movie/10', 'movie/12'],
    );
  });

  test('of two that are pointed to alike, the genre and then the language '
      'decide', () {
    expect(
      _of([
        (
          title: related(
            1,
            [
              recommended(10, genres: {99}, language: 'kn'),
            ],
            genres: {18},
            language: 'kn',
          ),
          weight: 1,
        ),
        (
          title: related(
            2,
            [
              recommended(11, genres: {18}, language: 'en'),
            ],
            genres: {18},
            language: 'kn',
          ),
          weight: 1,
        ),
        (
          title: related(
            3,
            [
              recommended(12, genres: {18}, language: 'kn'),
            ],
            genres: {18},
            language: 'kn',
          ),
          weight: 1,
        ),
      ]),
      ['movie/12', 'movie/11', 'movie/10'],
    );
  });

  test('a seed itself, one without a poster, one that is not out and one that '
      'does not say when are left out', () {
    expect(
      _of([
        (
          title: related(1, [
            recommended(2),
            recommended(10, poster: null),
            recommended(11, released: DateTime.utc(2027)),
            recommended(12, hasNoDate: true),
            recommended(2, kind: TmdbKind.tv),
          ]),
          weight: 3,
        ),
        (title: related(2, [recommended(1)]), weight: 1),
      ]),
      ['tv/2'],
    );
  });

  test('what is known is left out before the list is cut to its length', () {
    expect(
      _of(
        [
          (
            title: related(1, [
              for (var id = 10; id < 20; id++) recommended(id),
            ]),
            weight: 1,
          ),
        ],
        isLeftOut: (item) => item.id == 10 || item.id == 12,
        max: 3,
      ),
      ['movie/11', 'movie/13', 'movie/14'],
    );
  });

  test('nothing recommended is nothing suggested', () {
    expect(_of([(title: related(1, const []), weight: 1)]), isEmpty);
    expect(_of(const []), isEmpty);
  });
}
