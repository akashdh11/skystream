// A Nuvio page's parse, index and selector matching (Rulings 2E-27, 2E-31
// and 2E-32): package:html's tree, built by a metered tree builder, each
// element's place read from an index, and package:html's matcher driven over
// it. Each is held here to package:html's own answers; the DOM tests hold
// NuvioDom's to v2's, written down.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:sky_extensions/src/nuvio/worker/nuvio_call_budget.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_dom.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_parse.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_selectors.dart';
import 'package:sky_test/thread_time.dart';

/// [html] parsed under a budget no test reaches.
NuvioPage parse(String html, {int maxElements = 1 << 30}) => parseNuvioPage(
  html,
  budget: NuvioCallBudget(const Duration(minutes: 1), () => Exception('cap')),
  maxElements: maxElements,
  tooMany: () => Exception('too many'),
);

/// Pages whose parse takes package:html's harder paths: foster parenting,
/// the adoption agency, formatting reconstruction, implied end tags, foreign
/// content, frameset, select, template and a doctype.
final _tricky = [
  '<!DOCTYPE html><html><head><title>t</title></head><body><p>x</p></body>'
      '</html>',
  '<table><b>bold<tr><td>cell</td>after</tr>text</table>tail',
  '<table><tr><td>a<table><div>in</div></table></td></tr></table>',
  '<b>1<p>2</b>3</p>4',
  '<a href="x">1<div>2<a href="y">3</a>4</div>5</a>',
  '<b><i><u><s>deep</b>after</s></u></i>',
  '<p><b class="k">x</p>y<p>z',
  '<b><div>${'<!---->' * 20}</b>tail',
  '<ul><li>1<li>2<li>3</ul><dl><dt>a<dd>b<dt>c</dl>',
  '<select><option>a<option>b<optgroup><option>c</select>',
  '<svg viewBox="0 0 1 1"><circle r="1"/><foreignObject><p>x</p>'
      '</foreignObject></svg><math><mi>x</mi></math>',
  '<frameset><frame src="a"></frameset>',
  '<template><p>t</p></template><p>after</p>',
  '<pre>\n\nx</pre><textarea>\ny</textarea><script>a<b</script>',
  '<p>a<!-- c --><br>b<img src=x>&amp;&lt;&nbsp;</p>',
  '<div><p>one<p>two<div>three</p></div>',
  '<em><strong><code><b><i>1</code>2</strong>3</em>4',
  '<table><caption>c<td>x</caption></table>',
  '</p><p></b></i>x',
  '<svg><a xlink:href="#x" xml:lang="en"><text>t&amp;</text></a></svg>'
      '<math definitionURL="u"><mi>x</mi></math><plaintext><b>&',
  '<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN" "x"><title>&amp;\u00A0'
      '</title><textarea>\n\na<</textarea><noscript>&</noscript><xmp>&</xmp>',
  '',
];

/// Every element under [node], in document order, recursively: package:html's
/// own walk.
List<Element> walk(Node node) => [
  for (final child in node.nodes)
    if (child is Element) ...[child, ...walk(child)],
];

void main() {
  group('the metered parse', () {
    test("builds package:html's tree", () {
      for (final html in _tricky) {
        expect(
          parse(html).document.outerHtml,
          html_parser.parse(html).outerHtml,
          reason: html,
        );
      }
    });

    test('counts every element it makes once, copies included', () {
      // html, head, body, b, and the adoption agency's copy of b.
      final page = parse('<b><div>x</b>y');
      expect(page.elementCount, 6);
      expect(page.elements, hasLength(6));
      expect(
        () => parse('<b><div>x</b>y', maxElements: 5),
        throwsA(isA<Exception>()),
      );
      expect(parse('<b><div>x</b>y', maxElements: 6).elementCount, 6);
    });

    test("ends past the cap, within a second, with the cap's error", () {
      final watch = Stopwatch()..start();
      expect(
        () => parseNuvioPage(
          '<div>' * 100000,
          budget: NuvioCallBudget(
            const Duration(milliseconds: 100),
            () => const FormatException('capped'),
          ),
          maxElements: 1 << 30,
          tooMany: () => Exception('too many'),
        ),
        throwsA(isA<FormatException>()),
      );
      // Unmetered, this parse took 209 s.
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 1100)));
    });

    // package:html's reparentChildren searched the children from the first
    // for each child it moved: the adoption agency took 3.7 s over 80,000
    // comments, and 21.8 s over 80,000 `x<i></i>`. Here 4 times the children
    // take under 8 times as long, linear about 4 (Ruling 2E-33): the reading
    // at n is four runs back to back, so the two readings last about as
    // long, and each is the best of three. Each n makes a reading about a
    // third of a second idle: at a tenth of a second, the test files running
    // beside it under load skewed one reading of a pair past the bound.
    test("the adoption agency moves the furthest block's children in time "
        'linear in their number', () {
      for (final (unit, n) in [
        ('<!---->', 200000),
        ('<br>', 100000),
        ('x<i></i>', 40000),
      ]) {
        final atN = '<b><div>${unit * n}</b>';
        final atFourN = '<b><div>${unit * (4 * n)}</b>';
        final small = bestOfThree(() {
          for (var i = 0; i < 4; i++) {
            parse(atN);
          }
        });
        final large = bestOfThree(() => parse(atFourN));
        expect(
          large,
          lessThan(2 * small),
          reason: '$unit: n ${small ~/ 4} us a run, 4n $large us',
        );
      }
      final page = parse('<b><div>${'x<i></i>' * 1000}</b>');
      expect(
        page.document.outerHtml,
        html_parser.parse('<b><div>${'x<i></i>' * 1000}</b>').outerHtml,
      );
    });
  });

  // NuvioDom serializes a piece at a time, to count its answer as it builds
  // it (Ruling 2E-42): every page's outerHtml and every element's innerHtml
  // are package:html's.
  group("NuvioDom's html", () {
    test("is package:html's serialization, over tricky and random pages", () {
      var compared = 0;
      for (final html in [
        ..._tricky,
        for (var seed = 0; seed < 300; seed++) _Round(seed).page(),
      ]) {
        final dom = NuvioDom(htmlBudget: 1 << 22);
        final doc = dom.load(html);
        final theirs = html_parser.parse(html);
        expect(dom.html(doc, ''), theirs.outerHtml, reason: html);
        final ids = dom.query(doc, null, '*');
        final elements = theirs.querySelectorAll('*');
        expect(ids, hasLength(elements.length), reason: html);
        for (var i = 0; i < ids.length; i++) {
          expect(
            dom.html(doc, ids[i]),
            elements[i].innerHtml,
            reason: '$html, element $i',
          );
          compared++;
        }
      }
      expect(compared, greaterThan(10000));
    });
  });

  // package:html's tokenizer builds some names a character at a time, and the
  // parse reads them through ours (Ruling 2E-49): it must give the trees
  // package:html's parse gives, over every delimiter, NUL and end of input.
  group('the metered tokenizer', () {
    /// [html] parsed both ways: outerHtml equal, and the trees' dumps.
    void same(String html) {
      final page = parse(html).document;
      final theirs = html_parser.parse(html);
      final reason = html.length > 200 ? html.substring(0, 200) : html;
      expect(page.outerHtml, theirs.outerHtml, reason: reason);
      expect(_dump(page), _dump(theirs), reason: reason);
    }

    test('gives package:html trees for names, with NUL, case, non-ASCII and '
        'the end of input', () {
      for (final html in [
        '<a/b>',
        '<a/>',
        '<a b>',
        '<a>',
        '<A>x</A>',
        '<DiV Class="X">x</dIV>',
        '</a b>',
        '</a/b>',
        '</a>x',
        '</A',
        '</',
        '<',
        '<a',
        '<ab',
        '<a\u0000b>x</a\u0000b>',
        '<a\u0000>',
        '<\u0000>',
        '<a\u0000\u0000\u0000b\u0000>',
        '<${'a\u0000' * 40}>x</${'a\u0000' * 40}>',
        '<été>x</été>',
        '<İßΣ>x</İßΣ>',
        '<a\u{1F600}b>x</a\u{1F600}b>',
        '<\u{10400}\u{10428}>x',
        '<a b>x</a b>',
        '<${'ab' * 5000}>x</${'ab' * 5000}>',
        '<${'a' * 5000}',
        '<${'a' * 5000}/',
        '</${'a' * 5000}',
        '<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN" "http://x/y.dtd">',
        "<!DOCTYPE html PUBLIC '-//W3C//DTD' 'x'>",
        '<!DOCTYPE html SYSTEM "about:legacy-compat">',
        "<!DOCTYPE html SYSTEM 'about:legacy-compat'>",
        '<!DOCTYPE HTML>',
        '<!DOCTYPE>',
        '<!DOCTYPE ',
        '<!DOCTYPE h',
        '<!DOCTYPE h\u0000i>',
        '<!DOCTYPE \u0000>',
        '<!DOCTYPE ÉTÉ>',
        '<!DOCTYPE ${'N' * 3000}>',
        '<!DOCTYPE ${'N\u0000' * 300}>',
        '<!DOCTYPE html PUBLIC "a\u0000b">',
        '<!DOCTYPE html PUBLIC "a>b">',
        '<!DOCTYPE html PUBLIC "ab',
        "<!DOCTYPE html PUBLIC 'a\u0000b' 'c\u0000d'>",
        "<!DOCTYPE html PUBLIC 'ab>",
        '<!DOCTYPE html PUBLIC "${'a' * 3000}" "${'b' * 3000}">',
        '<!DOCTYPE html PUBLIC "${'a\u0000' * 300}" "${'b\u0000' * 300}">',
        '<!DOCTYPE html SYSTEM "a\u0000b">',
        '<!DOCTYPE html SYSTEM "a>b">',
        '<!DOCTYPE html SYSTEM "ab',
        "<!DOCTYPE html SYSTEM 'a\u0000b'>",
        "<!DOCTYPE html SYSTEM '${'s' * 3000}'>",
        "<!DOCTYPE html SYSTEM '${'s\u0000' * 300}'>",
        // End tags inside RCDATA, raw text and script.
        '<title>x</title>',
        '<title>x</TITLE>',
        '<title>x</titl>y</title>',
        '<title>x</titlex>y</title>',
        '<title>x</title x>y',
        '<title>x</title/>y',
        '<title>x</title',
        '<title>x</',
        '<title>x</${'a' * 5000}>y</title>',
        '<title>x</${'a' * 5000}',
        '<title>x</${'a' * 5000}/y</title>',
        '<title>x</${'ti' * 2500}tle>y</title>',
        '<style>a</${'s' * 5000}>b</style>',
        '<style>a</style\n>b',
        '<textarea>a</${'t' * 5000}>b</textarea>',
        '<xmp>a</${'x' * 5000}>b</xmp>',
        '<script>a</${'s' * 5000}>b</script>',
        '<script>a</script >b',
        '<script><!--a</${'s' * 5000}>b</script>',
        '<script><!--a</script>b',
        '<script><!--<script>a</${'s' * 5000}>--></script>b',
        '<script><!-- <script>a</script> --></script>b',
        '<script><!-- </${'s' * 5000}',
        '<noscript>a</${'n' * 500}>b</noscript>',
        '<iframe>a</${'i' * 500}>b</iframe>',
      ]) {
        same(html);
      }
    });

    test('reads every code unit as a delimiter as package:html does: names, '
        'end tags, doctypes and raw-text end tags', () {
      for (var unit = 0; unit < 0x10000; unit++) {
        if (unit >= 0xD800 && unit <= 0xDFFF) continue;
        final c = String.fromCharCode(unit);
        same('<a${c}b>x</a${c}b>y');
        same('<!DOCTYPE a${c}b>');
        same('<title>x</title${c}y>z</title>');
      }
      for (final c in ['\u{1F600}', '\u{10400}']) {
        same('<a${c}b>x</a${c}b>');
        same('<!DOCTYPE a${c}b>');
        same('<title>x</title$c>y');
      }
    });

    test('reads each of the five whitespace characters as a delimiter in '
        'names, ids and end tags, and nothing else', () {
      for (final c in [' ', '\t', '\n', '\r', '\f', '\u000b', ' ']) {
        for (final html in [
          '<a${c}b="1">x</a$c>y',
          '<!DOCTYPE${c}html${c}PUBLIC$c"p"$c"s"$c>',
          '<script>a</script$c>b',
          '<style>a</style${c}b="1">c',
          '<textarea>a</textarea$c>b',
        ]) {
          same(html);
        }
      }
      expect(
        parse('<a\u000bb>').elements.map((e) => e.localName),
        contains('a\u000bb'),
      );
      expect(
        parse('<a\fb>').elements.map((e) => e.localName),
        isNot(contains('a\fb')),
      );
    });

    // Seeded soup: tags, end tags and doctypes with names holding NUL, case,
    // non-ASCII letters and every delimiter, and raw-text sections.
    test('over seeded pages, gives package:html trees (the fuzz)', () {
      var compared = 0;
      var withNul = 0;
      for (var seed = 0; seed < 6000; seed++) {
        final html = _Soup(seed).page();
        if (html.contains('\u0000')) withNul++;
        same(html);
        compared++;
      }
      expect(compared, 6000);
      expect(withNul, greaterThan(1000));
    });

    // A comment before the first element costs the tree builder one tick,
    // and no more than one: 700 of them are 700 ticks without a tick per
    // token, and 1,400 with it, against a read every 1,024.
    test('ticks once per token: 700 comments end a parse at a cap of '
        'nothing, and 400 do not', () {
      bool ends(int comments) {
        try {
          parseNuvioPage(
            '<!---->' * comments,
            budget: NuvioCallBudget(
              Duration.zero,
              () => const FormatException(),
            ),
            maxElements: 1 << 30,
            tooMany: () => Exception('too many'),
          );
        } on FormatException {
          return true;
        }
        return false;
      }

      expect(ends(400), isFalse);
      expect(ends(700), isTrue);
    });

    test('a page of names ends within the cap and a second, past a small '
        'cap, wherever the long name is', () {
      const cap = Duration(milliseconds: 100);
      for (final html in [
        '<${'a' * 400000}>',
        '</${'a' * 400000}>',
        '<!DOCTYPE ${'a' * 400000}>',
        '<!DOCTYPE html PUBLIC "${'a' * 400000}">',
        '<title></${'a' * 400000}>',
        '<script></${'a' * 400000}>',
      ]) {
        final watch = Stopwatch()..start();
        try {
          parseNuvioPage(
            html,
            budget: NuvioCallBudget(cap, () => const FormatException()),
            maxElements: 1 << 30,
            tooMany: () => Exception('too many'),
          );
        } on FormatException {
          // Capped.
        }
        expect(
          watch.elapsed,
          lessThan(cap + const Duration(seconds: 1)),
          reason: html.substring(0, 20),
        );
      }
    });
  });

  // Ruling 2E-59: a CDATA section is read in runs, ticking, with
  // package:html's text: NULs as U+FFFD, the section's end at a `>` after
  // two or more `]`, and the end of the input inside a section.
  group('a CDATA section', () {
    /// [html] parsed both ways: outerHtml equal, and the trees' dumps, which
    /// show an empty or a split text node that outerHtml writes as nothing.
    void same(String html) {
      final page = parse(html).document;
      final theirs = html_parser.parse(html);
      final reason = html.length > 200 ? html.substring(0, 200) : html;
      expect(page.outerHtml, theirs.outerHtml, reason: reason);
      expect(_dump(page), _dump(theirs), reason: reason);
    }

    test("gives package:html's text for every short mix of `a`, `]`, `>` and "
        'NUL, closed and at the end of the input', () {
      const units = ['a', ']', '>', '\u0000'];
      var compared = 0;
      void every(String prefix, int left) {
        same('<svg><![CDATA[$prefix');
        same('<svg><![CDATA[$prefix]]>x</svg>');
        compared += 2;
        if (left == 0) return;
        for (final unit in units) {
          every('$prefix$unit', left - 1);
        }
      }

      every('', 6);
      expect(compared, 10922);
    });

    test('over seeded pages in SVG and MathML, gives package:html trees (the '
        'fuzz)', () {
      var compared = 0;
      var withNul = 0;
      var unclosed = 0;
      for (var seed = 0; seed < 5000; seed++) {
        final html = _Cdata(seed).page();
        if (html.contains('\u0000')) withNul++;
        if (html.lastIndexOf('<![CDATA[') > html.lastIndexOf(']]>')) {
          unclosed++;
        }
        same(html);
        compared++;
      }
      expect(compared, 5000);
      expect(withNul, greaterThan(1000));
      expect(unclosed, greaterThan(500));
    });

    test(
      "gives package:html's text for a long section of every kind of run",
      () {
        final random = Random(2059);
        const pieces = [
          'x', ' ', '\n', '\r\n', '\u0000', ']', ']]', ']]]', '>', ']>', //
          '中文', '😀', '&amp;', '<b>', '-->',
        ];
        final content = [
          for (var i = 0; i < 200000; i++)
            pieces[random.nextInt(pieces.length)],
        ].join();
        same('<math><mi><![CDATA[$content]]></mi></math>');
        same('<svg><![CDATA[$content');
      },
    );

    // Without a tick of its own, the section reads to its end: one token,
    // whatever its length, is one tick of the tokenizer's.
    test('reads the budget: a 4 Mi section ends at a cap of nothing, as soon '
        'as it is read', () {
      for (final content in [
        'x' * (4 << 20),
        '\u0000' * (4 << 20),
        ']' * (4 << 20),
        'a]' * (2 << 20),
        '中' * (4 << 20),
      ]) {
        final watch = Stopwatch()..start();
        expect(
          () => parseNuvioPage(
            '<svg><![CDATA[$content]]></svg>',
            budget: NuvioCallBudget(
              Duration.zero,
              () => const FormatException(),
            ),
            maxElements: 1 << 30,
            tooMany: () => Exception('too many'),
          ),
          throwsA(isA<FormatException>()),
          reason: content.substring(0, 2),
        );
        expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      }
    });
  });

  group('the index', () {
    test("holds package:html's places for every element", () {
      for (final html in [..._tricky, _Round(7).page(), _Round(8).page()]) {
        final page = parse(html);
        final elements = walk(page.document);
        expect(page.elements, orderedEquals(elements), reason: html);
        for (final element in page.elements) {
          final parent = element.parentNode!;
          final siblings = parent.nodes.whereType<Element>().toList();
          expect(element.order, elements.indexOf(element));
          expect(element.last, element.order + walk(element).length);
          expect(element.elementIndex, siblings.indexOf(element));
          expect(element.nodeIndex, parent.nodes.indexOf(element));
          expect(element.previousElement, element.previousElementSibling);
          expect(element.nextElement, element.nextElementSibling);
        }
      }
    });
  });

  group('the matcher', () {
    // Selectors whose combinators reach package:html's own walk: a stepped
    // selector never does in NuvioDom, but a comment between two compounds
    // is a descendant combinator to csslib alone, and a leading one stays.
    test("answers as package:html's querySelectorAll, over random pages and "
        'selectors with every combinator', () {
      var compared = 0;
      for (var seed = 0; seed < 300; seed++) {
        final round = _Round(seed);
        final html = round.page();
        final page = parse(html);
        final theirs = html_parser.parse(html);
        final order = {
          for (final (i, element) in walk(theirs).indexed) element: i,
        };
        for (var i = 0; i < 20; i++) {
          final selector = round.selector();
          final mine = _answer(() {
            final matcher = NuvioSelectorMatcher(
              NuvioCallBudget(const Duration(minutes: 1), () => Exception()),
            );
            return [
              for (final element in matcher.selectAll(
                page,
                null,
                NuvioSelector.parse(selector),
              ))
                element.order,
            ];
          });
          final expected = _answer(
            () => [
              for (final element in theirs.querySelectorAll(selector))
                order[element]!,
            ],
          );
          expect(mine, expected, reason: 'seed $seed: $selector\n$html');
          compared++;
        }
      }
      expect(compared, 6000);
    });

    test('under a context, matches its descendants only, as package:html '
        'does, combinators reaching past it', () {
      const html =
          '<div id="a"><p><b>1</b></p><section><b>2</b>'
          '<p><b>3</b></p></section></div>';
      final page = parse(html);
      final theirs = html_parser.parse(html);
      final section = page.elements.firstWhere(
        (element) => element.localName == 'section',
      );
      for (final selector in ['b', 'p b', 'div b', 'section > b', 'b + p']) {
        final matcher = NuvioSelectorMatcher(
          NuvioCallBudget(const Duration(minutes: 1), () => Exception()),
        );
        final mine = matcher.selectAll(
          page,
          section,
          NuvioSelector.parse(selector),
        );
        final expected = theirs
            .querySelector('section')!
            .querySelectorAll(selector);
        expect(
          [for (final element in mine) element.text],
          [for (final element in expected) element.text],
          reason: selector,
        );
      }
    });

    test('[attr*=…] finds what String.contains finds, over a two-letter '
        'alphabet', () {
      final random = Random(2027);
      String word(int most) => [
        for (var i = random.nextInt(most + 1); i > 0; i--)
          random.nextBool() ? 'a' : 'b',
      ].join();
      for (var round = 0; round < 2000; round++) {
        final value = word(14);
        final needle = word(6);
        final page = parse('<p x="$value"></p>');
        final matcher = NuvioSelectorMatcher(
          NuvioCallBudget(const Duration(minutes: 1), () => Exception()),
        );
        expect(
          matcher.selectAll(page, null, NuvioSelector.parse('[x*="$needle"]')),
          hasLength(value.contains(needle) ? 1 : 0),
          reason: '"$needle" in "$value"',
        );
      }
    });

    test("a selector csslib refuses throws a FormatException where "
        "package:html's did, and one it reads is read", () {
      for (final selector in [
        '',
        '[',
        'a[',
        '::',
        'a,',
        ',a',
        ':contains(x)',
        '/*[*/a',
        'a > ',
        '> a',
        'a ~',
        '[[a]]',
        'li:nth-child(2n+1)',
        '::::',
        '&',
      ]) {
        // package:html reads the selector, then matches it: an
        // UnimplementedError comes from the match, after the read.
        String outcome(void Function() read) {
          try {
            read();
            return 'read';
          } on FormatException {
            return 'refused';
          } on UnimplementedError {
            return 'read';
          }
        }

        expect(
          outcome(() => NuvioSelector.parse(selector)),
          outcome(() => html_parser.parse('').querySelectorAll(selector)),
          reason: selector,
        );
      }
    });
  });
}

/// [root]'s tree, a line a node, indented by depth: each node's type, an
/// element's namespace, name and attributes, a doctype's name and ids, and
/// a text's or comment's data, quoted with its every code unit. So an empty
/// text node shows, and so does a text split in two, which outerHtml writes
/// as nothing and as one.
String _dump(Node root) {
  final out = StringBuffer();
  void write(Node node, int depth) {
    out.write('  ' * depth);
    switch (node) {
      case Element():
        final attributes = {
          for (final MapEntry(:key, :value) in node.attributes.entries)
            '$key': value,
        };
        out.write(
          'element ${node.namespaceUri} ${node.localName} '
          '${jsonEncode(attributes)}',
        );
      case Text():
        out.write('text ${jsonEncode(node.data)}');
      case Comment():
        out.write('comment ${jsonEncode(node.data)}');
      case DocumentType():
        out.write('doctype ${node.name} ${node.publicId} ${node.systemId}');
      default:
        out.write(node.runtimeType);
    }
    out.writeln();
    for (final child in node.nodes) {
      write(child, depth + 1);
    }
  }

  write(root, 0);
  return out.toString();
}

/// The least of three warm runs of [read], in microseconds.
int bestOfThree(void Function() read) {
  read();
  var best = 1 << 62;
  for (var i = 0; i < 3; i++) {
    best = min(best, threadTime(read).inMicroseconds);
  }
  return best;
}

/// [read]'s answer, or the type of what it threw.
Object _answer(List<int> Function() read) {
  try {
    return read();
  } on Object catch (error) {
    return error.runtimeType.toString();
  }
}

/// A page and selectors of one seed, sibling-heavy, with every combinator.
final class _Round {
  _Round(int seed) : _random = Random(seed);

  final Random _random;

  T pick<T>(List<T> items) => items[_random.nextInt(items.length)];
  bool chance(int inN) => _random.nextInt(inN) == 0;

  String attributes() {
    final out = StringBuffer();
    if (chance(3)) out.write(' class="${pick(['c1', 'c2', 'c1 c2'])}"');
    if (chance(4)) out.write(' data-x="${pick(['x', 'x y', 'x-y', 'ab'])}"');
    if (chance(6)) out.write(' lang="${pick(['en', 'fr', 'en-US'])}"');
    if (chance(5)) out.write(' href="/${_random.nextInt(9)}"');
    return out.toString();
  }

  String node(int depth) {
    final roll = _random.nextInt(12);
    if (depth > 4 || roll < 2) return pick(['', ' ', 'a', 'ab', 'Série']);
    if (roll == 2) return '<!--c-->';
    if (roll == 3) return pick(['<hr>', '<br>', '<img src="/i">']);
    final tag = pick(['div', 'span', 'a', 'p', 'b', 'q', 'em', 'section']);
    final children = StringBuffer();
    if (chance(3)) {
      final item = pick(['li', 'p', 'span', 'q']);
      children.write('<ul${attributes()}>');
      for (var i = _random.nextInt(20); i >= 0; i--) {
        if (chance(4)) children.write(pick([' ', '<!--c-->', 'x']));
        children.write('<$item${attributes()}>${node(depth + 2)}</$item>');
      }
      children.write('</ul>');
    } else {
      for (var i = _random.nextInt(5); i > 0; i--) {
        children.write(node(depth + 1));
      }
    }
    return '<$tag${attributes()}>$children</$tag>';
  }

  String page() =>
      [for (var i = _random.nextInt(4); i >= 0; i--) node(0)]
          .join(pick(['', ' ', '\n']));

  String compound() {
    final parts = <String>[
      pick(['div', 'span', 'a', 'p', 'li', 'ul', 'b', 'q', '*', 'html']),
    ];
    for (var i = _random.nextInt(3); i > 0; i--) {
      parts.add(
        pick([
          '.c1',
          '.c2',
          '[data-x]',
          '[data-x="x"]',
          '[data-x~="y"]',
          '[data-x|="x"]',
          '[data-x^="a"]',
          r'[data-x$="b"]',
          '[data-x*="b"]',
          '[data-x*=""]',
          '[href]',
          ':first-child',
          ':last-child',
          ':only-child',
          ':nth-child(0)',
          ':nth-child(1)',
          ':nth-child(2)',
          ':nth-child(3)',
          ':nth-child(even)',
          ':empty',
          ':root',
          ':link',
          ':lang(en)',
          ':not(.c1)',
          ':not(:first-child)',
          ':hover',
        ]),
      );
    }
    return parts.join();
  }

  String selector() {
    final alternatives = <String>[];
    for (var a = _random.nextInt(2); a >= 0; a--) {
      final steps = <String>[
        if (chance(8)) pick(['> ', '+ ', '~ ']),
        compound(),
      ];
      for (var i = _random.nextInt(4); i > 0; i--) {
        steps
          ..add(pick([' ', ' > ', '>', ' + ', '+', '~', ' ~ ', '/**/']))
          ..add(compound());
      }
      alternatives.add(steps.join());
    }
    return alternatives.join(pick([', ', ',']));
  }
}

/// Pages of one seed with CDATA sections in SVG and MathML, their text
/// holding NUL, `]`, `]]`, `]]>`, `>`, CJK and surrogate pairs, some closed,
/// some cut by the end of the input, some inside integration points.
final class _Cdata {
  _Cdata(int seed) : _random = Random(seed);

  final Random _random;

  T pick<T>(List<T> items) => items[_random.nextInt(items.length)];
  bool chance(int inN) => _random.nextInt(inN) == 0;

  static const _pieces = [
    'a', 'xyz', ' ', '\n', '\r\n', '\u0000', '\u0000\u0000', ']', ']]', //
    ']]]', '>', ']>', '] ]>', '中文', '😀', '&amp;', '<', '<b>',
    '<![CDATA[', '-->', 'é',
  ];

  String content() =>
      [for (var i = _random.nextInt(12); i > 0; i--) pick(_pieces)].join();

  String section() {
    final out = StringBuffer('<![CDATA[')..write(content());
    if (!chance(6)) out.write(pick([']]>', ']]]>', ']]>]]>', ']] >', ']>']));
    return out.toString();
  }

  String foreign() {
    final svg = chance(2);
    final root = svg ? 'svg' : 'math';
    final children = svg
        ? const ['g', 'foreignObject', 'desc', 'title', 'text']
        : const ['mi', 'mo', 'mtext', 'annotation-xml'];
    final inner = StringBuffer();
    for (var i = _random.nextInt(4); i >= 0; i--) {
      switch (_random.nextInt(5)) {
        case 0:
          final child = pick(children);
          inner.write('<$child>${section()}${chance(2) ? '</$child>' : ''}');
        case 1:
          inner.write(pick(['x', ' ', '<p>y</p>', '<b>', '</b>']));
        default:
          inner.write(section());
      }
    }
    return '<$root>$inner${chance(3) ? '' : '</$root>'}';
  }

  String page() {
    final out = StringBuffer();
    for (var i = _random.nextInt(3); i >= 0; i--) {
      out
        ..write(pick(['', 'x', '<p>', '<div>']))
        ..write(foreign());
      // Outside foreign content, a bogus comment.
      if (chance(5)) out.write('<![CDATA[x]]>');
    }
    // The end of the input inside a section.
    if (chance(4)) out.write('<svg><![CDATA[${content()}');
    return out.toString();
  }
}

/// Pages of one seed built from names, delimiters and raw-text sections.
final class _Soup {
  _Soup(int seed) : _random = Random(seed);

  final Random _random;

  T pick<T>(List<T> items) => items[_random.nextInt(items.length)];
  bool chance(int inN) => _random.nextInt(inN) == 0;

  static const _letters = ['a', 'b', 'Z', 'x', 'T', 'i', 'é', 'İ', 'Σ', '😀'];
  static const _delimiters = [' ', '\t', '\n', '\r', '\f', '/', '>', '\u000b'];

  String name([int most = 12]) => [
    for (var i = 1 + _random.nextInt(most); i > 0; i--)
      chance(8) ? '\u0000' : pick(_letters),
  ].join();

  String delimiter() => pick(_delimiters);

  String quoted() {
    final quote = pick(['"', "'"]);
    return '$quote${chance(3) ? '' : name()}${chance(8) ? delimiter() : ''}'
        '${chance(10) ? '' : quote}';
  }

  String doctype() {
    final out = StringBuffer('<!DOCTYPE');
    if (!chance(6)) out.write(delimiter());
    out.write(chance(3) ? 'html' : name());
    if (chance(2)) {
      out
        ..write(delimiter())
        ..write(pick(['PUBLIC', 'public', 'SYSTEM', 'x']));
      if (chance(4)) {
        out
          ..write(delimiter())
          ..write(quoted());
      }
      if (chance(4)) {
        out
          ..write(delimiter())
          ..write(quoted());
      }
    }
    if (!chance(8)) out.write(pick(['>', ' >', '/>']));
    return out.toString();
  }

  String tag() {
    final out = StringBuffer('<');
    if (chance(3)) out.write('/');
    out.write(name());
    if (chance(2)) {
      out
        ..write(delimiter())
        ..write(name(4))
        ..write(pick(['', '=1', '="v"', "='v'", '=v']));
    }
    if (!chance(10)) out.write(pick(['>', '/>', ' >']));
    return out.toString();
  }

  String rawText() {
    final element = pick([
      'title',
      'textarea',
      'style',
      'script',
      'xmp',
      'iframe',
      'noembed',
      'noscript',
      'TITLE',
    ]);
    final out = StringBuffer('<$element>${pick(['', 'x', '<!--', '<'])}');
    for (var i = _random.nextInt(4); i > 0; i--) {
      out.write('</');
      final end = chance(2)
          ? element
          : chance(3)
          ? element.substring(0, 1 + _random.nextInt(element.length))
          : name(10);
      out.write(chance(3) ? end.toUpperCase() : end);
      out.write(pick(['', '>', ' >', '/>', ' x="1">', ' ', 'z>']));
      out.write(pick(['', 'a', '<script>', '<!--', '-->']));
    }
    if (!chance(6)) out.write('</$element>');
    return out.toString();
  }

  String piece() {
    final roll = _random.nextInt(10);
    if (roll < 3) return tag();
    if (roll < 5) return doctype();
    if (roll < 7) return rawText();
    return pick(['text', '&amp;', '&#0;', '<!--c-->', '\u0000', ' ', '<p>']);
  }

  String page() =>
      [for (var i = 1 + _random.nextInt(5); i > 0; i--) piece()]
          .join(pick(['', ' ', '\n']));
}
