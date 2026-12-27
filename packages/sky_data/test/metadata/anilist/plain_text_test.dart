// AniList's descriptions as plain text (plan 3A, Ruling 3A-22, as Ruling
// 3A-46 amends it; Review Focus 5): a newline for each <br>, <p> and </p>, any
// other tag removed, the entities decoded once, after the tags, so that an
// encoded tag stays text; then white space beside a newline removed, no more
// than one blank line, and trimmed. Malformed markup neither throws nor leaves
// a tag. Pure.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show plainTextOf;
import 'package:sky_test/thread_time.dart';

void main() {
  test('<br>, <br/> and <BR /> become a newline, as <p> and </p> do, and other '
      'tags are removed', () {
    expect(
      plainTextOf('one<br>two<br/>three<BR />four'),
      'one\ntwo\nthree\nfour',
    );
    // Any case and any slash, a closing one and one with an attribute too.
    expect(
      plainTextOf('a<br >b<Br/>c</br>d<bR\tclear="all">e'),
      'a\nb\nc\nd\ne',
    );
    expect(
      plainTextOf(
        '<i>Italic</i>, <b>bold</b>, <p>a paragraph</p> and '
        '<a href="https://anilist.test/anime/1?a=1&amp;b=2">a link</a>.',
      ),
      'Italic, bold,\na paragraph\nand a link.',
    );
    // A description as AniList writes one: the stand-in's.
    expect(
      plainTextOf(
        '<i>Stand-in Anime 1</i> is a made-up anime, served to tests &amp; '
        'nothing else.<br><br>It&#039;s テスト作品1 in Japanese.',
      ),
      'Stand-in Anime 1 is a made-up anime, served to tests & nothing else.'
      "\n\nIt's テスト作品1 in Japanese.",
    );
    // A tag whose name only starts with br is no break.
    expect(plainTextOf('x<brief>y<bra/>z</brx>!'), 'xyz!');
    // Trimmed: white space and breaks at either end go.
    expect(plainTextOf(' \n<br><p>Text</p><br/>\n '), 'Text');
    expect(plainTextOf('<br><br>'), '');
    expect(plainTextOf(''), '');
    // Malformed markup neither throws nor leaves a tag. A < that opens no tag
    // is text, as in HTML; a quoted value may hold >; a tag, a comment or a
    // declaration the text ends inside is removed.
    expect(plainTextOf('5 < 6 and 7 > 3'), '5 < 6 and 7 > 3');
    expect(plainTextOf('<3 and <テスト>'), '<3 and <テスト>');
    expect(plainTextOf('a <i title="1 > 0">b</i>'), 'a b');
    expect(plainTextOf("a <i title='x>y'>b</i>"), 'a b');
    expect(plainTextOf('a <i title="never closed>b'), 'a b');
    expect(
      plainTextOf('a<!-- x > y -->b<!DOCTYPE html>c<?xml version="1.0"?>d'),
      'abcd',
    );
    expect(plainTextOf('cut off <i class="x'), 'cut off');
    expect(plainTextOf('cut off <br'), 'cut off');
    expect(plainTextOf('cut off <!-- never closed'), 'cut off');
    expect(plainTextOf('<<i>>'), '<>');
    // An empty comment closed at once, as HTML reads <!--> and <!--->, ends
    // there and keeps the rest of the text.
    expect(plainTextOf('before<!-->after'), 'beforeafter');
    expect(plainTextOf('before<!--->after'), 'beforeafter');
    expect(plainTextOf('before<!---->after'), 'beforeafter');
  });

  test('<p> and </p> break as <br> does; white space beside a newline goes, '
      'and no more than one line is blank', () {
    // First, so that a slow pass fails here and nowhere else: each run of
    // white space is read once, so a run that no newline ends costs time in
    // its length alone. 50,000 spaces take milliseconds, where Ruling B's two
    // passes took about 17 s (Ruling 3A-47).
    expect(
      threadTime(() => expect(plainTextOf('${' ' * 50000}x'), 'x')),
      lessThan(const Duration(seconds: 2)),
      reason: '50,000 spaces are read in linear time',
    );
    // The review's cases (Ruling 3A-46).
    expect(plainTextOf('<p>One.</p><p>Two.</p>'), 'One.\n\nTwo.');
    expect(plainTextOf('One.<P class="x">Two.'), 'One.\nTwo.');
    expect(
      plainTextOf('Para one.<br><br>\nPara two.'),
      'Para one.\n\nPara two.',
    );
    expect(plainTextOf('a <br> b'), 'a\nb');
    expect(plainTextOf('<pre>x</pre>'), 'x');
    // Mid-text, where a trim can't hide a newline: a tag whose name only
    // starts with p is no break.
    expect(plainTextOf('a<pre>b</pre>c<param name="x">d<PRE>e'), 'abcde');
    // Spaces, tabs and carriage returns beside a newline go, so a line ends
    // with \n alone; white space elsewhere stays as written.
    expect(plainTextOf('a\t \r\n\t b'), 'a\nb');
    expect(plainTextOf('x \n \n \n \n y'), 'x\n\ny');
    expect(
      plainTextOf('Two  spaces\tand a tab stay.'),
      'Two  spaces\tand a tab stay.',
    );
    // After the entities: newlines and spaces written as numbers are white
    // space like any other.
    expect(plainTextOf('One.&#10;&#32;&#10;&#10;Two.'), 'One.\n\nTwo.');
    // A no-break space beside a newline goes too, and a line that holds only
    // one is blank like any other (Ruling 3A-47). One elsewhere stays, as the
    // entities' case shows.
    expect(plainTextOf('a&nbsp;<br>&nbsp;b'), 'a\nb');
    expect(plainTextOf('a<br><br>&nbsp;<br><br>b'), 'a\n\nb');
    // That wide and no wider (the final fix wave, item 17): an ideographic
    // space beside a newline stays, as every other Unicode space does.
    expect(plainTextOf('a<br>\u3000b'), 'a\n\u3000b');
  });

  test('the named entities and &#N; and &#xH; are decoded once', () {
    expect(
      plainTextOf(
        '&amp; &lt; &gt; &quot; &#39; &#039; &apos; a&nbsp;b &ndash; &mdash; '
        '&hellip; &lsquo; &rsquo; &ldquo; &rdquo;',
      ),
      '& < > " \' \' \' a\u00A0b \u2013 \u2014 \u2026 \u2018 \u2019 \u201C '
      '\u201D',
    );
    expect(plainTextOf('&#65;&#x42;&#X43;&#x1F3AC;&#127916;'), 'ABC🎬🎬');
    // Once: what a decoding gives is not decoded again.
    expect(plainTextOf('&amp;lt;'), '&lt;');
    expect(plainTextOf('&amp;amp; &amp;#39; &amp;#x41;'), '&amp; &#39; &#x41;');
    expect(plainTextOf('&amp;mdash; &amp;nbsp;'), '&mdash; &nbsp;');
    // After the tags: an encoded tag is text, and stays.
    expect(
      plainTextOf('&lt;i&gt;no tag&lt;/i&gt; and &lt;br&gt;'),
      '<i>no tag</i> and <br>',
    );
    // What is no entity this decodes stays as it is written: a name it does
    // not decode, a name in another case, no semicolon, no digits, and a
    // number that is no character (none, a surrogate half, past U+10FFFF,
    // past any int).
    const kept =
        '&eacute; &AMP; &RSQUO; &amp &#; &#x; &#0; &#xD800; &#x110000; '
        '&#99999999999999999999; &#xFFFFFFFFFFFFFFFFFF;';
    expect(plainTextOf(kept), kept);
  });

  test('native text passes whole', () {
    for (final text in const [
      '進撃の巨人',
      'テスト作品1',
      'ಕನ್ನಡ ಚಲನಚಿತ್ರ',
      'Привет, мир',
      '🎬✨👩‍👩‍👧',
      'Q&A #1? 100% = yes & no',
    ]) {
      expect(plainTextOf(text), text);
    }
    expect(plainTextOf('<i>進撃の巨人</i><br>ಕನ್ನಡ 🎬'), '進撃の巨人\nಕನ್ನಡ 🎬');
    expect(plainTextOf('🎬<br/>👩‍👩‍👧'), '🎬\n👩‍👩‍👧');
    expect(plainTextOf('テスト&amp;作品 &#x30C6;&#12473;&#x30C8;'), 'テスト&作品 テスト');
  });
}
