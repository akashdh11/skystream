// The synopsis and the tags of a title, as its page shows them (plan 4B, Task
// 4B-5).
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/title/domain/title_texts.dart';

void main() {
  group('the synopsis', () {
    void shows(String? sent, String? text) =>
        expect(synopsisOf(sent), text, reason: '$sent');

    test('is what was sent, and nothing where nothing was', () {
      shows('A pilot climbs into a storm.', 'A pilot climbs into a storm.');
      shows(null, null);
      shows(' \n\t ', null);
      shows('<p> </p>', null);
    });

    test('has lines and paragraphs where the page it came from had them', () {
      shows('One.<br>Two.<BR />Three.', 'One.\nTwo.\nThree.');
      shows('<p>One.</p><p class="a">Two.</p>', 'One.\n\nTwo.');
      shows('<div>One.</div>\n\n\n\n<div>Two.</div>', 'One.\n\nTwo.');
      shows('<ul><li>One</li><li>Two</li></ul>', 'One\nTwo');
    });

    test('has no other marks of a page in it', () {
      shows(
        'A <b>pilot</b> and <a href="x">a guide</a>.',
        'A pilot and a guide.',
      );
      shows('<span\nstyle="color: red">Red</span>', 'Red');
    });

    test('keeps what only looks like one', () {
      shows('I <3 you, 1 < 2 > 0', 'I <3 you, 1 < 2 > 0');
      shows('<Unknown> is a film', '<Unknown> is a film');
      shows('If a<b and b>c', 'If a<b and b>c');
      shows('A tag that never ends <a href=', 'A tag that never ends <a href=');
    });

    test('has no gaps of a page in it', () {
      shows(
        '  One   and\ttwo.  \n     Three.\u00a0\u00a0Four. ',
        'One and two.\nThree. Four.',
      );
      shows('One.\r\n\r\n\r\n\r\nTwo.', 'One.\n\nTwo.');
    });

    test('is read in time that grows with its length alone', () {
      final watch = Stopwatch()..start();
      for (final part in ['<', '<a ', '\n ', ' ', '<br', '</p']) {
        synopsisOf(part * 40000);
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });
  });

  test('the tags: ten at the most, each once, none empty', () {
    expect(tagsOf(null), isEmpty);
    expect(tagsOf([' Mystery ', '', '  ', 'mystery', 'Slow\n  burn']), [
      'Mystery',
      'Slow burn',
    ]);
    expect(tagsOf([for (var tag = 1; tag <= 12; tag++) '$tag']), [
      for (var tag = 1; tag <= 10; tag++) '$tag',
    ]);
  });
}
