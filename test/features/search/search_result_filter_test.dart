import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/search/search_words.dart';

/// The titles search shows for [query] when one extension answers [titles]: all of them when
/// it answered in other scripts than the query's, otherwise those with the query's words.
List<String> _shown(List<String> titles, String query) {
  final words = searchWords(query);
  if (answeredInOtherScripts(titles, words)) return titles;
  return [
    for (final title in titles)
      if (titleMatches(title, words)) title,
  ];
}

/// How search filters what an extension answers: the titles that have the
/// query's words, in the extension's order; or, when the extension answered
/// in other scripts only, everything it answered.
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

  test('keeps the extension\'s order and drops titles without the query', () {
    expect(
      _shown([
        'بحر الرمال',
        'An unrelated recommendation',
        'أسرار البحر',
      ], 'بحر'),
      ['بحر الرمال', 'أسرار البحر'],
    );
  });

  test('keeps a whole answer in other scripts than the query\'s, in the '
      'extension\'s order (issue #36)', () {
    expect(
      _shown([
        'The Sea Will Overflow',
        'Tasacak Bu Deniz',
      ], 'هذا البحر سوف يفيض'),
      ['The Sea Will Overflow', 'Tasacak Bu Deniz'],
    );
  });

  test('still filters an answer with a title in the query\'s script', () {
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
    // A broken extension's blank titles or bare years have none of the
    // query's words, and are in no other script either.
    expect(_shown(['', '', ''], 'batman'), isEmpty);
    expect(_shown(['1917', '2012'], 'batman'), isEmpty);
  });

  test('an empty answer shows nothing', () {
    expect(_shown([], 'بحر'), isEmpty);
  });
}
