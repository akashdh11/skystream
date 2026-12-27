// Plan 2J (Task 2J-7; Rulings 2J-6 and 2J-22 (7)): the search feature's title
// words, v2's rule, as the fan-out takes them: the indices of the titles an
// answer keeps, in its order, at most 20. Each case of
// search_result_filter_test.dart gives the same titles here through
// keptTitles' indices; that file stays as it is.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchTitleFilter;
import 'package:skystream/common/search/search_title_filter.dart';

/// The titles of [titles] that keptTitles keeps for [query], in its order.
List<String> _shown(List<String> titles, String query) => [
  for (final index in keptTitles(query, titles)) titles[index],
];

/// [count] titles that hold "dune" at the even indices and not at the odd.
List<String> _mixed(int count) => [
  for (var i = 0; i < count; i++) i.isEven ? 'Dune $i' : 'Arrival $i',
];

void main() {
  test('keeps a title with Arabic vowel marks and an article for the bare '
      'word', () {
    expect(_shown(['رِحْلَةُ البَحْرِ', 'الطريق إلى المدرسة'], 'بحر'), [
      'رِحْلَةُ البَحْرِ',
    ]);
  });

  test('finds a query inside an unspaced Japanese title', () {
    expect(_shown(['君の名は', '千と千尋の神隠し'], 'の名'), ['君の名は']);
  });

  test('finds a Traditional Chinese title by a Simplified query', () {
    expect(_shown(['慶餘年 第二季', '甄嬛傳', '流浪地球'], '庆余年'), ['慶餘年 第二季']);
  });

  test('and a Simplified one by a Traditional query', () {
    expect(_shown(['甄嬛传', '庆余年', '流浪地球'], '甄嬛傳'), ['甄嬛传']);
  });

  test('also when a Traditional character is Simplified too', () {
    expect(_shown(['復仇者聯盟：終局之戰', '流浪地球'], '复仇者联盟'), ['復仇者聯盟：終局之戰']);
  });

  test('finds a title with a Turkish dotted İ by a plain i', () {
    expect(_shown(['İstanbul Hatırası', 'Ankara'], 'istanbul'), [
      'İstanbul Hatırası',
    ]);
  });

  test('matches across punctuation, case and repeated spaces', () {
    expect(_shown(['Spider-Man: Homecoming', 'Batman'], '  SPIDER   man '), [
      'Spider-Man: Homecoming',
    ]);
  });

  test("keeps the extension's order and drops titles without the query", () {
    expect(
      keptTitles('بحر', [
        'بحر الرمال',
        'An unrelated recommendation',
        'أسرار البحر',
      ]),
      [0, 2],
    );
  });

  test(
    "keeps a whole answer in other scripts than the query's (issue #36)",
    () {
      expect(
        keptTitles('هذا البحر سوف يفيض', [
          'The Sea Will Overflow',
          'Tasacak Bu Deniz',
        ]),
        [0, 1],
      );
    },
  );

  test("still filters an answer with a title in the query's script", () {
    expect(
      _shown([
        'Tasacak Bu Deniz',
        'مسلسل هذا البحر سوف يفيض الحلقة 1',
        'مسلسل الحفرة',
      ], 'هذا البحر سوف يفيض'),
      ['مسلسل هذا البحر سوف يفيض الحلقة 1'],
    );
  });

  test('an answer with no letter in it shows nothing for a query with '
      'letters', () {
    expect(_shown(['', '', ''], 'batman'), isEmpty);
    expect(_shown(['1917', '2012'], 'batman'), isEmpty);
  });

  test('an empty answer shows nothing', () {
    expect(_shown([], 'بحر'), isEmpty);
  });

  test('keeps at most max, in order', () {
    final titles = [for (var i = 0; i < 125; i++) 'Dune $i'];
    expect(keptTitles('dune', titles), [for (var i = 0; i < 100; i++) i]);
    // The cut counts the titles kept, not the titles read: the 100 kept of 220
    // read are the first 100 that hold the query, in order.
    expect(keptTitles('dune', _mixed(220)), [
      for (var i = 0; i < 200; i += 2) i,
    ]);
    expect(keptTitles('dune', titles, max: 3), [0, 1, 2]);
    // An answer in other scripts is kept whole, up to the cut.
    expect(keptTitles('بحر', [for (var i = 0; i < 125; i++) 'Sea $i']), [
      for (var i = 0; i < 100; i++) i,
    ]);
  });

  test('29 titles are judged in place; 30 go through runInWorker', () async {
    final sent = <int>[];
    Future<List<int>> recording(List<int> Function() work) async {
      final kept = work();
      sent.add(kept.length);
      return kept;
    }

    expect(await keptTitlesOf('dune', _mixed(29), runInWorker: recording), [
      for (var i = 0; i < 29; i += 2) i,
    ]);
    expect(sent, isEmpty, reason: '29 titles are judged in place');
    expect(await keptTitlesOf('dune', _mixed(30), runInWorker: recording), [
      for (var i = 0; i < 30; i += 2) i,
    ]);
    expect(sent, [15], reason: '30 titles go through the worker, once');
  });

  test('the default worker is Isolate.run, which gives the same indices; '
      'keptTitlesOf is a SearchTitleFilter', () async {
    final titles = _mixed(60);
    expect(await keptTitlesOf('dune', titles), keptTitles('dune', titles));
    const SearchTitleFilter filter = keptTitlesOf;
    expect(await filter('dune', _mixed(4)), [0, 2]);
  });
}
