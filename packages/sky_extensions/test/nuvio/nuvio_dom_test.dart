// A Nuvio run's DOM (Rulings 2E-6, 2E-27, 2E-28, 2E-31 and 2E-32): v2's
// `NuvioDom` (package:html, stepped selectors, Jsoup-like `:contains`), which
// the worker answers the nine `nuvio_dom_*` channels with, one per slot.
//
// The cheerio-bridge and DOM-traversal cases are v2's
// (`test/core/nuvio/nuvio_test.dart`), and the selector cases are v2's
// runtime parity cases (`test/core/nuvio/nuvio_runtime_parity_test.dart`),
// their values kept. The caps, the budgets, the match memo, the call cap, the
// sibling index and the timing cases are new. Nothing compares the answers
// with v2's any more.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:sky_core/sky_core.dart' show RamClass;
import 'package:sky_extensions/src/nuvio/nuvio_limits.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_call_budget.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_dom.dart';
import 'package:sky_test/thread_time.dart';

/// Times one warm run of [read], which feeds 100,000 characters of its worst
/// input to one pattern or scan: under 200 ms (2G's C1). The first, untimed
/// run compiles the path; a super-linear one fails either way. Only for work
/// whose idle time is under a tenth of that (Ruling 2E-33).
void fast(void Function() read) {
  read();
  expect(threadTime(read).inMilliseconds, lessThan(200));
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

/// The work [at] builds for size 4n takes under 8 times what it builds for
/// size n takes, the best of three readings each: linear work grows about 4
/// times, quadratic 16 (Ruling 2E-33). A reading at n is four runs back to
/// back, a quarter of it taken, so the two readings last about as long: a
/// loaded machine gives a thread busy for longer less of a core, and with
/// one run each 20 busy loops on 10 cores took linear work to 9.5. Each
/// reading also stays under [backstop], at least 10 times its idle time.
void growsLinearly(
  void Function() Function(int n) at,
  int n, {
  required Duration backstop,
}) {
  final atN = at(n);
  final small = bestOfThree(() {
    for (var i = 0; i < 4; i++) {
      atN();
    }
  });
  final large = bestOfThree(at(4 * n));
  expect(
    large,
    lessThan(2 * small),
    reason: 'n: ${small ~/ 4} us a run, 4n: $large us',
  );
  expect(large, lessThan(backstop.inMicroseconds));
}

/// Runs [call], which must end within [cap] and [slack] (a second): with its
/// answer, or with the cap's error. Gives the error, or null.
NuvioDomLimit? endsInTime(
  Duration cap,
  void Function() call, {
  Duration slack = const Duration(seconds: 1),
}) {
  final watch = Stopwatch()..start();
  NuvioDomLimit? capped;
  try {
    call();
  } on NuvioDomLimit catch (limit) {
    capped = limit;
  }
  watch.stop();
  expect(watch.elapsed, lessThan(cap + slack));
  return capped;
}

/// The cap for the calls a test needs answered, its pages' loads and the
/// queries that find what it then calls: far above any of their idle times,
/// so a loaded machine never fires it.
const _answerCap = Duration(seconds: 30);

/// The cap's error for [cap].
Matcher cappedAt(String text) => isA<NuvioDomLimit>().having(
  (limit) => limit.message,
  'message',
  'a DOM call may take at most $text',
);

/// Throws a [NuvioDomLimit] whose message has [text].
Matcher limitSaying(String text) => throwsA(
  isA<NuvioDomLimit>().having(
    (limit) => limit.message,
    'message',
    contains(text),
  ),
);

void main() {
  group('cheerio bridge', () {
    const html =
        '<html><body>'
        '<div class="card" data-id="1"><a href="/one">First</a></div>'
        '<div class="card" data-id="2"><a href="/two">Second</a></div>'
        '</body></html>';

    test('load + query + attr + text mirror cheerio behaviour', () {
      final dom = NuvioDom();
      final doc = dom.load(html);

      final cards = dom.query(doc, null, '.card');
      expect(cards, hasLength(2));
      expect(dom.attr(doc, cards.first, 'data-id'), '1');

      final links = dom.query(doc, cards.last, 'a');
      expect(links, hasLength(1));
      expect(dom.attr(doc, links.first, 'href'), '/two');
      expect(dom.textOf(doc, [links.first]).trim(), 'Second');
      expect(dom.documentCount, 1);
    });

    test('a bad selector yields nothing instead of throwing', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      expect(dom.query(doc, null, '::::'), isEmpty);
    });

    test('batch describe returns text and attributes in one call', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final cards = dom.query(doc, null, '.card');
      final described = dom.describeBatch(doc, cards);
      expect(described, contains('"data-id":"1"'));
      expect(described, contains('First'));
    });
  });

  group('dom traversal', () {
    const html = '''
      <div class="list">
        <a class="item" href="/one">One</a>
        <a class="item skip" href="/two">Two</a>
        <span>tail</span>
      </div>
    ''';

    test('filter narrows a selection by selector', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final links = dom.query(doc, null, 'a');
      expect(links, hasLength(2));
      expect(dom.filter(doc, links, '.skip'), hasLength(1));
    });

    test('relations walk the tree like cheerio', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final first = dom.query(doc, null, 'a.item').first;
      expect(dom.relation(doc, [first], 'parent', null), hasLength(1));
      expect(dom.relation(doc, [first], 'next', null), hasLength(1));
      expect(dom.relation(doc, [first], 'siblings', null), hasLength(2));
      expect(dom.relation(doc, [first], 'closest', '.list'), hasLength(1));
      expect(dom.relation(doc, [first], 'index', null), ['0']);
    });

    test('text concatenates the whole selection', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final links = dom.query(doc, null, 'a');
      expect(dom.textOf(doc, links), 'OneTwo');
    });

    test('html("") returns the document', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      expect(dom.html(doc, ''), contains('class="list"'));
    });
  });

  group('selectors cheerio and Nuvio accept', () {
    const html = '''
      <div class="card"><span class="fmt">Movie</span><a href="/m">m</a></div>
      <div class="card"><span class="fmt">Series</span><a href="/s">s</a></div>
      <p><a href="/hub">PodCloud [QSL]</a><a href="/drive">PodDrive</a></p>
      <script>var go = "x?go=abc";</script>
    ''';

    test(':contains keeps the elements whose text has it', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final found = dom.query(doc, null, '.fmt:contains("Series")');
      expect(found, hasLength(1));
      expect(dom.textOf(doc, found), 'Series');
    });

    test('in single quotes, bare, and in any case, as Nuvio reads it', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      expect(dom.query(doc, null, "a:contains('PodDrive')"), hasLength(1));
      expect(dom.query(doc, null, 'script:contains(?go=)'), hasLength(1));
      expect(dom.query(doc, null, 'a:contains("podcloud")'), hasLength(1));
    });

    test('walks the combinators around it', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final links = dom.query(doc, null, '.card:contains("Series") a');
      expect(links, hasLength(1));
      expect(dom.attr(doc, links.single, 'href'), '/s');
      expect(dom.query(doc, null, 'p > a:contains("Pod")'), hasLength(2));
      expect(dom.query(doc, null, 'a:contains("QSL") + a'), hasLength(1));
    });

    test('within a context, and in document order across a list', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final cards = dom.query(doc, null, '.card');
      expect(
        dom.query(doc, cards.last, '.fmt:contains("Series")'),
        hasLength(1),
      );
      expect(dom.query(doc, cards.first, '.fmt:contains("Series")'), isEmpty);
      final both = dom.query(doc, null, 'a:contains("Drive"), a:contains("m")');
      expect(
        [for (final id in both) dom.attr(doc, id, 'href')],
        ['/m', '/drive'],
      );
    });

    const nested = '''
      <main class="pb"><div class="h"><div class="hc"><div>
        <h4><a href="/1">1</a></h4>
      </div></div></div></main>
      <section>
        <div class="x"><span class="x"><a href="/2">2</a></span></div>
        <h2 class="t"></h2><h3 class="t"></h3><p>p</p>
      </section>
    ''';

    test('a step tries every ancestor and sibling, not the nearest', () {
      final dom = NuvioDom();
      final doc = dom.load(nested);
      expect(dom.query(doc, null, '.pb > div a'), hasLength(1));
      expect(dom.query(doc, null, 'div.x a'), hasLength(1));
      expect(dom.query(doc, null, 'h2.t ~ p'), hasLength(1));
      final links = dom.query(doc, null, 'a');
      expect(dom.filter(doc, links, '.pb > div a'), hasLength(1));
      expect(dom.filter(doc, links, 'div.x a'), hasLength(1));
    });

    test('find keeps a selector inside its context', () {
      final dom = NuvioDom();
      final doc = dom.load(nested);
      String? only(String selector) =>
          dom.query(doc, null, selector).singleOrNull;
      expect(dom.query(doc, only('span'), 'div a'), isEmpty);
      expect(dom.query(doc, only('section > div'), 'div a'), hasLength(1));
      expect(dom.query(doc, only('.hc'), '.pb > div a'), isEmpty);
      expect(dom.query(doc, only('main'), 'main > div a'), hasLength(1));
      final found = dom.query(doc, only('section'), '.x a');
      expect([for (final id in found) dom.attr(doc, id, 'href')], ['/2']);
    });

    test('and narrows a selection through filter', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      final links = dom.query(doc, null, 'a');
      final kept = dom.filter(doc, links, 'a:contains("Drive")');
      expect([for (final id in kept) dom.attr(doc, id, 'href')], ['/drive']);
    });
  });

  // html() serializes one child of its node at a time, reading the clock
  // between them; the answer is package:html's serialization whole.
  group('html', () {
    test("is package:html's: the page's outerHtml, and each element's "
        'innerHtml', () {
      for (final page in [
        '<!-- top --><!DOCTYPE html><html><head><title>t</title></head>'
            '<body><p>x</p></body></html><!-- after -->',
        '<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN" '
            '"http://www.w3.org/TR/html4/strict.dtd"><p title="a&quot;b">x</p>',
        '<p>a<!-- c --><br>b<img src=x>&amp;&lt;&nbsp;</p>'
            '<script>a<b</script><style>p > a {}</style>',
        '<pre>\n\nx</pre><textarea>\ny</textarea><listing>\nz</listing>'
            '<svg viewBox="0 0 1 1"><circle r="1"/></svg><math><mi>x</mi></math>',
        '<table><b>bold<tr><td>cell</td></tr></table><b><div>x</b>y',
      ]) {
        final dom = NuvioDom();
        final doc = dom.load(page);
        final theirs = html_parser.parse(page);
        expect(dom.html(doc, ''), theirs.outerHtml, reason: page);
        final ids = dom.query(doc, null, '*');
        final elements = theirs.querySelectorAll('*');
        expect(ids, hasLength(elements.length), reason: page);
        for (var i = 0; i < ids.length; i++) {
          expect(
            dom.html(doc, ids[i]),
            elements[i].innerHtml,
            reason: '$page, element $i',
          );
        }
      }
    });
  });

  group('caps (Rulings 2E-6, 2E-28 and 2E-32)', () {
    test("the caps are the rulings'", () {
      expect(kNuvioMaxPageLength, 10 * 1024 * 1024);
      expect(kNuvioMaxDocuments, 64);
      expect(kNuvioMaxMatchSets, 256);
      expect(kNuvioCallCap, const Duration(seconds: 3));
      expect(nuvioHtmlBudget(RamClass.low), 4 * 1024 * 1024);
      expect(nuvioHtmlBudget(RamClass.mid), 8 * 1024 * 1024);
      expect(nuvioHtmlBudget(RamClass.high), 16 * 1024 * 1024);
      expect(kNuvioHtmlBudgetLow, nuvioHtmlBudget(RamClass.low));
      expect(kNuvioHtmlPerElement, 16);
      expect(kNuvioMatchSetEntriesPerElement, 4);
    });

    test('a page over 10 MiB is refused before it is parsed; one of 10 MiB '
        'is held, on a high device', () {
      final dom = NuvioDom(htmlBudget: nuvioHtmlBudget(RamClass.high));
      expect(
        () => dom.load('x' * (kNuvioMaxPageLength + 1)),
        limitSaying('a page may be at most $kNuvioMaxPageLength characters'),
      );
      expect(dom.documentCount, 0);
      final page = '<p>${'x' * (kNuvioMaxPageLength - 3)}';
      expect(page.length, kNuvioMaxPageLength);
      final doc = dom.load(page);
      expect(dom.query(doc, null, 'p'), hasLength(1));
      expect(dom.documentCount, 1);
    });

    test('the page cap is the smaller of 10 MiB and the run\'s budget: 4 MiB '
        'on a low device', () {
      final dom = NuvioDom();
      final low = nuvioHtmlBudget(RamClass.low);
      expect(
        () => dom.load('x' * (low + 1)),
        limitSaying('a page may be at most $low characters'),
      );
      final doc = dom.load('<p>${'x' * (low - 3)}');
      expect(dom.query(doc, null, 'p'), hasLength(1));
    });

    test('a run holds at most 64 pages: the 65th is refused, holding '
        'nothing, and the 64 serve on', () {
      final dom = NuvioDom();
      final docs = [for (var i = 0; i < 64; i++) dom.load('<p>$i</p>')];
      expect(dom.documentCount, 64);
      expect(
        () => dom.load('<p>65</p>'),
        limitSaying('a run may hold at most 64 pages'),
      );
      expect(dom.documentCount, 64);
      expect(dom.textOf(docs.last, const []), '63');
    });

    test('a run holds at most so much HTML: a page that would pass it is '
        'refused, and one that reaches it is held', () {
      final dom = NuvioDom(htmlBudget: 100, maxElements: 1000);
      dom.load('a' * 40);
      dom.load('b' * 40);
      expect(
        () => dom.load('c' * 21),
        limitSaying('a run may hold at most 100 characters of pages'),
      );
      expect(dom.documentCount, 2);
      dom.load('d' * 20);
      expect(dom.documentCount, 3);
      expect(() => dom.load('e'), throwsA(isA<NuvioDomLimit>()));
      expect(dom.documentCount, 3);
      // A fresh run, a fresh DOM: its budget is whole.
      final next = NuvioDom(htmlBudget: 100, maxElements: 1000);
      next.load('g' * 100);
      expect(next.documentCount, 1);
    });

    test('a run holds its budget of HTML: on a low device two pages of 2 MiB '
        'fill its 4 MiB, and one more character is refused', () {
      final dom = NuvioDom();
      final low = nuvioHtmlBudget(RamClass.low);
      String page(int length) => '<p>${'x' * (length - 3)}';
      dom.load(page(low ~/ 2));
      dom.load(page(low ~/ 2));
      expect(
        () => dom.load('y'),
        limitSaying('a run may hold at most $low characters of pages'),
      );
      expect(dom.documentCount, 2);
    });

    test('a run holds at most its budget / 16 elements: 262,144 on a low '
        'device, counted at the parse', () {
      final dom = NuvioDom();
      final most = nuvioHtmlBudget(RamClass.low) ~/ kNuvioHtmlPerElement;
      expect(most, 262144);
      // html, head and body, and the rest as <a>s: exactly the budget.
      dom.load('<a></a>' * (most - 3));
      expect(dom.elementCount, most);
      expect(
        () => dom.load('<p>p</p>'),
        limitSaying('a run may hold at most $most elements'),
      );
      expect(dom.documentCount, 1);
      expect(dom.elementCount, most);
    });

    test('a page past the element budget is refused while it parses, and '
        'holds nothing', () {
      final dom = NuvioDom(maxElements: 10);
      expect(
        () => dom.load('<p></p>' * 8),
        limitSaying('a run may hold at most 10 elements'),
      );
      expect(dom.elementCount, 0);
      expect(dom.documentCount, 0);
      // html, head, body and 7 <p>s.
      dom.load('<p></p>' * 7);
      expect(dom.elementCount, 10);
      expect(
        () => dom.load('<b></b>'),
        limitSaying('a run may hold at most 10 elements'),
      );
      expect(dom.elementCount, 10);
      expect(dom.documentCount, 1);
    });
  });

  group('the match memo (Rulings 2E-6 and 2E-32)', () {
    const html = '<div><a class="x">1</a><a>2</a><b>3</b></div>';

    test('a page keeps at most 256 match sets', () {
      final dom = NuvioDom();
      // A thousand elements, so the sets of one element each fit the entry
      // bound long before the count does.
      final doc = dom.load('<div><a class="x">1</a>${'<b></b>' * 1000}</div>');
      final links = dom.query(doc, null, 'a');
      for (var i = 0; i < 300; i++) {
        dom.filter(doc, links, 'a:not(.c$i)');
      }
      expect(dom.matchSetsOf(doc), hasLength(kNuvioMaxMatchSets));
      expect(dom.matchSetsOf(doc).first, 'a:not(.c44)');
      expect(dom.matchSetsOf(doc).last, 'a:not(.c299)');
    });

    test('the least recently used set goes first, and a set that went is '
        'matched again with the same answer', () {
      final dom = NuvioDom(maxMatchSets: 3);
      final doc = dom.load(html);
      final all = dom.query(doc, null, 'a, b');
      expect(dom.filter(doc, all, 'a'), hasLength(2));
      expect(dom.filter(doc, all, 'b'), hasLength(1));
      expect(dom.filter(doc, all, '.x'), hasLength(1));
      expect(dom.matchSetsOf(doc), ['a', 'b', '.x']);
      // A use makes a set the most recent.
      expect(dom.filter(doc, all, 'a'), hasLength(2));
      expect(dom.matchSetsOf(doc), ['b', '.x', 'a']);
      // A new one pushes out the least recent.
      expect(dom.filter(doc, all, '*'), hasLength(3));
      expect(dom.matchSetsOf(doc), ['.x', 'a', '*']);
      // The set that went answers as before.
      expect(dom.filter(doc, all, 'b'), hasLength(1));
      expect(dom.matchSetsOf(doc), ['a', '*', 'b']);
      // A relation's selector uses the same sets.
      expect(dom.relation(doc, all, 'parent', 'div'), hasLength(1));
      expect(dom.matchSetsOf(doc), ['*', 'b', 'div']);
      // So does each step of a stepped selector: `b` is used again, and the
      // whole selector is kept too.
      expect(dom.filter(doc, all, 'div > b'), hasLength(1));
      expect(dom.matchSetsOf(doc), ['div', 'b', 'div > b']);
    });

    test("a page's sets hold at most 4 entries per element in all: past it "
        'the least recently used sets go', () {
      final dom = NuvioDom();
      // html, head, body, div and 96 <q>s: 100 elements, so 400 entries.
      final doc = dom.load('<div>${'<q></q>' * 96}</div>');
      final div = dom.query(doc, null, 'div');
      for (var i = 0; i < 10; i++) {
        // Each set holds every element but the div's own parents' kin: the
        // 96 <q>s and the div.
        dom.filter(doc, div, 'div, q:not(.c$i)');
        expect(
          dom.matchSetEntriesOf(doc),
          lessThanOrEqualTo(4 * 100),
          reason: 'after ${i + 1} sets',
        );
      }
      expect(dom.matchSetsOf(doc), hasLength(4));
      expect(dom.matchSetsOf(doc).last, 'div, q:not(.c9)');
      expect(dom.matchSetEntriesOf(doc), 4 * 97);
    });

    // The review's I2: 256 sets of every element of a page grew the app's
    // memory by gigabytes.
    test('256 distinct filters on a large page hold at most 4 entries per '
        'element', () {
      final dom = NuvioDom();
      final doc = dom.load('<div>${'<q></q>' * 4997}</div>');
      expect(dom.elementCount, 5001);
      final div = dom.query(doc, null, 'div');
      for (var i = 0; i < 256; i++) {
        expect(dom.filter(doc, div, 'q:not(.c$i)'), isEmpty);
      }
      expect(dom.matchSetEntriesOf(doc), lessThanOrEqualTo(4 * 5001));
      expect(dom.matchSetsOf(doc), hasLength(4));
    });
  });

  group('selectors are capped', () {
    test('a selector over 1,024 characters is refused, through query, filter '
        'and relation; one of 1,024 is matched', () {
      final dom = NuvioDom();
      final doc = dom.load('<div><a class="x">1</a></div>');
      final links = dom.query(doc, null, 'a');
      final at = '${' ' * (kNuvioMaxSelectorLength - 1)}a';
      expect(at.length, kNuvioMaxSelectorLength);
      expect(dom.query(doc, null, at), links);
      expect(dom.filter(doc, links, at), links);
      expect(dom.relation(doc, links, 'closest', at), links);
      final over = ' $at';
      final refused = limitSaying(
        'a selector may be at most $kNuvioMaxSelectorLength characters',
      );
      expect(() => dom.query(doc, null, over), refused);
      expect(() => dom.filter(doc, links, over), refused);
      expect(() => dom.relation(doc, links, 'closest', over), refused);
    });

    // package:html's selector parser (csslib) is cubic in some runs of bad
    // syntax: 1,000 unclosed `[` took 261 ms, 2,000 took 1.9 s, 4,000 took
    // 15 s, and 100,000 never ended; `[a`, `[*|` and `::a(` are as bad. The
    // cap keeps every selector it reads short, and a `[` opened inside an
    // attribute selector, or never closed, is refused before csslib reads it.
    /// The time [selector] takes through query and through filter, the
    /// longer of the two, on a small page.
    int slowestRead(String selector) {
      final dom = NuvioDom();
      final doc = dom.load('<div><a class="x">1</a></div>');
      final links = dom.query(doc, null, 'a');
      var slowest = 0;
      for (final read in <void Function()>[
        () => dom.query(doc, null, selector),
        () => dom.filter(doc, links, selector),
      ]) {
        slowest = max(slowest, threadTime(read).inMilliseconds);
      }
      return slowest;
    }

    String atTheCap(String unit) =>
        unit * (kNuvioMaxSelectorLength ~/ unit.length);

    test('a run of brackets at the cap is refused before csslib reads it', () {
      // csslib takes about 270 ms over 1,024 `[`.
      for (final unit in ['[', '[a', '[*|', '"[', '[a="x"][']) {
        expect(slowestRead(atTheCap(unit)), lessThan(50), reason: unit);
      }
    });

    // csslib's own cost for a run at the cap is fixed (`::a(` about 120 ms),
    // so what grows with the page is the match: linear, with a backstop of
    // over 10 times the slowest run's idle time (Ruling 2E-33). One query
    // and filter take from 50 us to 3 ms idle, too short a reading for 20
    // busy loops on 10 cores, where a pause of the thread skewed a pair past
    // the bound: each run repeats them, so that a reading at n, four runs,
    // lasts about a sixth of a second idle, or a third for the two whose
    // match grows with the page, `:contains(` and `a `, nearer the bound.
    test('the worst other runs at the cap read in a fixed time, and their '
        'match grows with the page no faster than linear', () {
      for (final (unit, times) in [
        ('::a(', 230),
        (':not(', 350),
        ('(', 800),
        ('"', 750),
        (':contains(', 100),
        ('a ', 320),
      ]) {
        final selector = atTheCap(unit);
        growsLinearly(
          (n) {
            final dom = NuvioDom();
            final doc = dom.load('<div>${'<q></q>' * n}</div>');
            final div = dom.query(doc, null, 'div');
            return () {
              for (var i = 0; i < times; i++) {
                dom.query(doc, null, selector);
                dom.filter(doc, div, selector);
              }
            };
          },
          2000,
          backstop: const Duration(seconds: 3),
        );
      }
    });

    test('a bracket opened inside an attribute selector, or never closed, '
        'matches nothing, as csslib refuses it; one in quotes, escaped or in '
        ':contains is read as before', () {
      final dom = NuvioDom();
      final doc = dom.load(
        '<p data-x="[" title="a]b">[[x</p><a href="/y">y</a>',
      );
      final p = dom.query(doc, null, 'p');
      expect(p, hasLength(1));
      for (final bad in ['[[data-x]', '[data-x', 'p[title', 'p[[a]]']) {
        expect(dom.query(doc, null, bad), isEmpty, reason: bad);
        expect(dom.filter(doc, p, bad), isEmpty, reason: bad);
      }
      expect(dom.query(doc, null, '[data-x="["]'), p);
      expect(dom.query(doc, null, "[title='a]b']"), p);
      expect(dom.query(doc, null, 'p:contains([[x)'), p);
      expect(dom.query(doc, null, 'p:contains("[[x") ~ a'), hasLength(1));
      expect(dom.filter(doc, p, '[data-x]'), p);
    });

    // The review's mutant A: an escaped bracket is no bracket, as v2 read it.
    test(r'an escaped bracket is no bracket: .a\[b matches, as in v2', () {
      final dom = NuvioDom();
      final doc = dom.load('<p class="a[b">p</p><p class="a">q</p>');
      expect(dom.query(doc, null, r'.a\[b'), hasLength(1));
      expect(dom.query(doc, null, r'p.a\[b'), hasLength(1));
    });

    // The review's Minor 2: csslib skips a comment, so a bracket in one is
    // no bracket, and a quote in one opens no string.
    test('a bracket inside a /* comment */ is no bracket: /*[*/a matches, as '
        'in v2', () {
      final dom = NuvioDom();
      final doc = dom.load('<a href="/x">x</a><b>y</b>');
      expect(dom.query(doc, null, '/*[*/a'), hasLength(1));
      expect(dom.query(doc, null, 'a/*]*/'), hasLength(1));
      expect(dom.query(doc, null, '/*"*/a'), hasLength(1));
      expect(dom.query(doc, null, '/*[*/['), isEmpty);
      expect(dom.query(doc, null, '/* [ unclosed'), isEmpty);
      // csslib's tokenizer reads a comment inside quotes too: here to the
      // end, so the bracket is left open, as v2 found.
      expect(dom.query(doc, null, '["/*"], a'), isEmpty);
    });
  });

  group('siblings, read from an index', () {
    // Text and comments between the elements: only elements are siblings.
    const html =
        '<ul id="u"> <li id="a">a</li> x <li id="b">b</li>'
        '<!-- c --><li id="c">c</li> <li id="d">d</li></ul><p id="p">p</p>';

    String idsOf(NuvioDom dom, String doc, List<String> nodes) =>
        [for (final node in nodes) dom.attr(doc, node, 'id')].join(',');

    test('next, prev, nextAll, prevAll, siblings and index answer as v2 '
        'did', () {
      final dom = NuvioDom();
      final doc = dom.load(html);
      String one(String id) => dom.query(doc, null, '#$id').single;
      String walk(String id, String kind, [String? selector]) =>
          idsOf(dom, doc, dom.relation(doc, [one(id)], kind, selector));
      expect(walk('a', 'next'), 'b');
      expect(walk('d', 'next'), '');
      expect(walk('a', 'prev'), '');
      expect(walk('c', 'prev'), 'b');
      expect(walk('b', 'nextAll'), 'c,d');
      expect(walk('c', 'prevAll'), 'b,a');
      expect(walk('b', 'siblings'), 'a,c,d');
      expect(walk('b', 'nextAll', '#d'), 'd');
      expect(dom.relation(doc, [one('c')], 'index', null), ['2']);
      // The page's root has no parent element: no sibling, index -1.
      final root = dom.query(doc, null, 'html').single;
      expect(dom.relation(doc, [root], 'next', null), isEmpty);
      expect(dom.relation(doc, [root], 'index', null), ['-1']);
      // Several at once: once each, in the order they are reached.
      final lis = dom.query(doc, null, 'li');
      expect(idsOf(dom, doc, dom.relation(doc, lis, 'next', null)), 'b,c,d');
      expect(
        idsOf(
          dom,
          doc,
          dom.relation(doc, [one('c'), one('a')], 'nextAll', null),
        ),
        'd,b,c',
      );
      // And the combinators that walk siblings.
      expect(idsOf(dom, doc, dom.query(doc, null, '#a ~ li')), 'b,c,d');
      expect(idsOf(dom, doc, dom.query(doc, null, '#b + li')), 'c');
      expect(idsOf(dom, doc, dom.query(doc, null, 'li + li + li')), 'c,d');
    });

    test("nextAll, prevAll and siblings of a whole set give v2's answers: "
        'once each, in the order v2 reached them, and filtered', () {
      final dom = NuvioDom();
      final doc = dom.load(
        '<ul><li id="a">a</li><li id="b" class="k">b</li><li id="c">c</li>'
        '<li id="d" class="k">d</li><li id="e">e</li></ul>'
        '<ol><li id="f">f</li><li id="g">g</li></ol>',
      );
      List<String> these(String ids) => [
        for (final id in ids.split(',')) dom.query(doc, null, '#$id').single,
      ];
      String walk(String ids, String kind, [String? selector]) =>
          idsOf(dom, doc, dom.relation(doc, these(ids), kind, selector));
      expect(walk('d,b', 'nextAll'), 'e,c,d');
      expect(walk('b,d', 'nextAll'), 'c,d,e');
      expect(walk('d,b,a', 'nextAll'), 'e,c,d,b');
      expect(walk('b,d', 'prevAll'), 'a,c,b');
      expect(walk('d,b', 'prevAll'), 'c,b,a');
      expect(walk('e,a', 'prevAll'), 'd,c,b,a');
      expect(walk('b,d', 'siblings'), 'a,c,d,e,b');
      expect(walk('b,b', 'siblings'), 'a,c,d,e');
      expect(walk('b,f,d,g', 'siblings'), 'a,c,d,e,g,b,f');
      expect(walk('a,c', 'nextAll', '.k'), 'b,d');
      expect(walk('e,c', 'prevAll', '.k'), 'd,b');
      expect(walk('b,d', 'siblings', '.k'), 'd,b');
      expect(walk('a,f', 'nextAll'), 'b,c,d,e,g');
    });

    // With the index these read in linear time, and the real cap holds.
    test("on 30,000 siblings, li:nth-child(2), li ~ li and siblings answer "
        'within the real cap', () {
      final dom = NuvioDom();
      final doc = dom.load('<ul>${'<li>x</li>' * 30000}</ul>');
      expect(dom.query(doc, null, 'li:nth-child(2)'), hasLength(1));
      expect(dom.query(doc, null, 'li ~ li'), hasLength(29999));
      expect(dom.query(doc, null, 'li:first-child'), hasLength(1));
      expect(dom.query(doc, null, 'li:last-child'), hasLength(1));
      final all = dom.query(doc, null, 'li');
      expect(dom.relation(doc, all, 'siblings', null), hasLength(30000));
      expect(dom.relation(doc, all, 'nextAll', null), hasLength(29999));
      expect(dom.relation(doc, all, 'prevAll', null), hasLength(29999));
    });

    // package:html searched the parent's children for each element: at
    // 80,000 siblings li:first-child took 3.9 s, and a filter with
    // li:last-child 7.8 s.
    test('on 80,000 siblings, the sibling pseudo-classes answer within the '
        'real cap, through query and filter', () {
      final dom = NuvioDom();
      final doc = dom.load('<ul>${'<li>x</li>' * 80000}</ul>');
      expect(dom.query(doc, null, 'li:first-child'), hasLength(1));
      expect(dom.query(doc, null, 'li:last-child'), hasLength(1));
      expect(dom.query(doc, null, 'li:only-child'), isEmpty);
      expect(dom.query(doc, null, 'li:nth-child(2)'), hasLength(1));
      final ul = dom.query(doc, null, 'ul');
      expect(dom.filter(doc, ul, 'ul:first-child, li:last-child'), ul);
    });

    // v2 found an element's place by searching its parent's children at
    // every step: nextAll over 30,000 siblings took 48 s.
    test('nextAll over 30,000 siblings is read in time', () {
      final dom = NuvioDom();
      final doc = dom.load('<p>${'<a></a>' * 30000}</p>');
      final first = dom.query(doc, null, 'a').first;
      late List<String> next;
      fast(() => next = dom.relation(doc, [first], 'nextAll', null));
      expect(next, hasLength(29999));
    });
  });

  group('timing: worst inputs, read in time', () {
    test(":contains's whitespace collapse", () {
      final dom = NuvioDom();
      final doc = dom.load('<p>${' \t\n\r\f' * 20000}x</p>');
      fast(() {
        expect(dom.query(doc, null, 'p:contains(x)'), hasLength(1));
      });
    });

    test(":contains's search: a near miss at every place", () {
      final dom = NuvioDom();
      final doc = dom.load('<p>${'a' * 100000}</p>');
      final links = dom.query(doc, null, 'p');
      final needle = '${'a' * 1000}b';
      fast(() {
        expect(dom.query(doc, null, 'p:contains($needle)'), isEmpty);
        expect(dom.filter(doc, links, 'p:contains(a$needle)'), isEmpty);
      });
    });

    test('a selector of 100,000 characters is refused at once', () {
      final dom = NuvioDom();
      final doc = dom.load('<p>p</p>');
      final p = dom.query(doc, null, 'p');
      for (final unit in ['[', 'a ', ':contains(', '"']) {
        final selector = unit * (100000 ~/ unit.length);
        fast(() {
          expect(
            () => dom.query(doc, null, selector),
            throwsA(isA<NuvioDomLimit>()),
          );
          expect(
            () => dom.filter(doc, p, selector),
            throwsA(isA<NuvioDomLimit>()),
          );
          expect(
            () => dom.relation(doc, p, 'closest', selector),
            throwsA(isA<NuvioDomLimit>()),
          );
        });
      }
    });

    // String.contains takes time in the product of the two lengths: over
    // 2 MiB of text a 1,000-character near miss took most of a second. Both
    // grow 4 times here: a linear search's time grows about 4 times, and
    // String.contains's about 16 (Ruling 2E-33).
    test(':contains searches in time linear in the text and the needle', () {
      growsLinearly(
        (n) {
          // A text of up to 8 Mi, on the high device's budget: about a third
          // of a second a reading, idle. At a tenth, the test files beside it
          // under load skewed a reading past the bound. The needle stays
          // under the selector cap.
          final dom = NuvioDom(htmlBudget: kNuvioHtmlBudgetHigh);
          final doc = dom.load('<p>${'a' * (n * 8192)}</p>');
          final selector = 'p:contains(${'a' * n}b)';
          return () => expect(dom.query(doc, null, selector), isEmpty);
        },
        240,
        backstop: const Duration(seconds: 4),
      );
    });

    // The review's mutant B: a search that follows one fallback, not the
    // chain, finds `aaa` in `aabaa`.
    test(':contains finds what String.contains finds, over a two-letter '
        'alphabet', () {
      final random = Random(2026);
      String word(int most) => [
        for (var i = random.nextInt(most + 1); i > 0; i--)
          random.nextBool() ? 'a' : 'b',
      ].join();
      for (var round = 0; round < 3000; round++) {
        final text = word(14);
        final needle = word(6);
        final dom = NuvioDom();
        final doc = dom.load('<p>$text</p>');
        expect(
          dom.query(doc, null, 'p:contains($needle)'),
          hasLength(text.contains(needle) ? 1 : 0),
          reason: '"$needle" in "$text"',
        );
      }
    });

    // The review's mutant C: an empty needle is in every text, as in v2.
    test(':contains() and :contains("") match every element, as in v2', () {
      final dom = NuvioDom();
      final doc = dom.load('<p>x</p><p></p>');
      expect(dom.query(doc, null, 'p:contains()'), hasLength(2));
      expect(dom.query(doc, null, 'p:contains("")'), hasLength(2));
    });

    test('a page of 100,000 characters read by stepped selectors', () {
      final dom = NuvioDom();
      final doc = dom.load('<div>${'<a>x</a> ' * 12500}</div>');
      final links = dom.query(doc, null, 'a');
      fast(() {
        expect(dom.query(doc, null, 'div > a ~ a'), hasLength(12499));
        expect(dom.filter(doc, links, 'div a:contains(x)'), hasLength(12500));
      });
    });
  });

  // Rulings 2E-27 and 2E-31: no DOM call runs past its cap of wall time. The
  // review's pathological inputs, each inside every other cap, end within a
  // small injected cap and a second: with their answer where the index made
  // them linear, or with the cap's error. The same store answers the next
  // call.
  group('the call cap (Rulings 2E-27 and 2E-31)', () {
    const cap = Duration(milliseconds: 150);

    /// A store whose pages load, and whose calls run, under [_answerCap]:
    /// what a test needs answered, load can't cap. A call that tests the cap
    /// runs under the small one ([capped]).
    (NuvioDom, String) loaded(
      String html, {
      int htmlBudget = kNuvioHtmlBudgetLow,
    }) {
      final dom = NuvioDom(htmlBudget: htmlBudget, callCap: _answerCap);
      return (dom, dom.load(html));
    }

    /// [call] on [dom] under the small cap: its error, or null.
    NuvioDomLimit? capped(NuvioDom dom, void Function() call) {
      dom.callCap = cap;
      try {
        return endsInTime(cap, call);
      } finally {
        dom.callCap = _answerCap;
      }
    }

    /// The store answers a plain call after a capped one.
    void answersNext(NuvioDom dom) {
      dom.callCap = _answerCap;
      final doc = dom.load('<p>next</p>');
      expect(dom.textOf(doc, dom.query(doc, null, 'p')), 'next');
    }

    test('100,000 nested <div> at cheerio.load', () {
      final dom = NuvioDom(callCap: cap);
      expect(
        endsInTime(cap, () => dom.load('<div>' * 100000)),
        cappedAt('150 ms'),
      );
      expect(dom.documentCount, 0);
      expect(dom.elementCount, 0);
      answersNext(dom);
    });

    test(
      '80,000 siblings with li:first-child, li:nth-child(2) and li ~ li',
      () {
        final (dom, doc) = loaded('<ul>${'<li>x</li>' * 80000}</ul>');
        for (final (selector, found) in [
          ('li:first-child', 1),
          ('li:nth-child(2)', 1),
          ('li ~ li', 79999),
        ]) {
          late List<String> out;
          final error = capped(dom, () => out = dom.query(doc, null, selector));
          if (error == null) {
            expect(out, hasLength(found), reason: selector);
          } else {
            expect(error, cappedAt('150 ms'));
          }
        }
        answersNext(dom);
      },
    );

    // Answered, and in a time far under the real cap: milliseconds idle.
    test('nextAll and siblings of 10,000 siblings', () {
      final (dom, doc) = loaded('<ul>${'<li>x</li>' * 10000}</ul>');
      final all = dom.query(doc, null, 'li');
      for (final (kind, found) in [('nextAll', 9999), ('siblings', 10000)]) {
        late List<String> out;
        final error = endsInTime(
          kNuvioCallCap,
          () => out = dom.relation(doc, all, kind, null),
        );
        expect(error, isNull, reason: kind);
        expect(out, hasLength(found), reason: kind);
      }
      answersNext(dom);
    });

    test('4,000 nested <span> holding 50,000 leaves: parents, closest(html), '
        "body q, q:lang(en), and the spans' text", () {
      final (dom, doc) = loaded(
        '${'<span>' * 4000}${'<q></q>' * 50000}${'</span>' * 4000}',
      );
      final leaves = dom.query(doc, null, 'q');
      expect(leaves, hasLength(50000));
      final calls = <String, void Function()>{
        'parents': () => dom.relation(doc, leaves, 'parents', null),
        'closest': () => dom.relation(doc, leaves, 'closest', 'html'),
        'body q': () => dom.query(doc, null, 'body q'),
        'q:lang(en)': () => dom.query(doc, null, 'q:lang(en)'),
        'filter html q': () => dom.filter(doc, leaves, 'html q'),
      };
      for (final MapEntry(:key, :value) in calls.entries) {
        final error = capped(dom, value);
        if (error != null) expect(error, cappedAt('150 ms'), reason: key);
      }
      // Each span's text reads the 50,000 leaves under it: 200 million
      // nodes in all, which only the cap ends.
      final spans = dom.query(doc, null, 'span');
      final texts = <String, void Function()>{
        'text': () => dom.textOf(doc, spans),
        'describe': () => dom.describeBatch(doc, spans),
        'span:contains(x)': () => dom.query(doc, null, 'span:contains(x)'),
      };
      for (final MapEntry(:key, :value) in texts.entries) {
        expect(capped(dom, value), cappedAt('150 ms'), reason: key);
      }
      answersNext(dom);
    });

    test('512 plain and 256 stepped alternatives over a large page, through '
        'query and filter; a match set the cap cut short is not kept', () {
      final (dom, doc) = loaded('<div>${'<q></q>' * 100000}</div>');
      final div = dom.query(doc, null, 'div');
      final plain = List.filled(512, 'x').join(',');
      final stepped = List.filled(256, 'q x').join(',').substring(0, 1023);
      for (final selector in [plain, stepped]) {
        expect(selector.length, lessThanOrEqualTo(kNuvioMaxSelectorLength));
        expect(
          capped(dom, () => dom.query(doc, null, selector)),
          cappedAt('150 ms'),
        );
        expect(
          capped(dom, () => dom.filter(doc, div, selector)),
          cappedAt('150 ms'),
        );
        expect(dom.matchSetsOf(doc), isNot(contains(selector)));
      }
      answersNext(dom);
    });

    test('[x*=<1,001 characters>] over an 8 MiB attribute', () {
      final (dom, doc) = loaded(
        '<p x="${'a' * (8 * 1024 * 1024)}">p</p>',
        htmlBudget: kNuvioHtmlBudgetHigh,
      );
      late List<String> out;
      final error = capped(
        dom,
        () => out = dom.query(doc, null, '[x*="${'a' * 1000}b"]'),
      );
      if (error == null) {
        expect(out, isEmpty);
      } else {
        expect(error, cappedAt('150 ms'));
      }
      expect(dom.query(doc, null, '[x*="aaa"]'), hasLength(1));
      answersNext(dom);
    });

    test('describe, text and html of a nested set', () {
      final (dom, doc) = loaded('${'<span>' * 4000}x${'</span>' * 4000}');
      final all = dom.query(doc, null, 'span');
      for (final call in <void Function()>[
        () => dom.describeBatch(doc, all),
        () => dom.textOf(doc, all),
        () => dom.html(doc, all.first),
        () => dom.html(doc, ''),
      ]) {
        final error = capped(dom, call);
        if (error != null) expect(error, cappedAt('150 ms'));
      }
      answersNext(dom);
    });

    // A relation walks what each element of the set reaches, once per
    // element named: here 500 million children.
    test('children of one element named 10,000 times', () {
      final (dom, doc) = loaded('<div>${'<q></q>' * 50000}</div>');
      final div = dom.query(doc, null, 'div').single;
      expect(
        capped(
          dom,
          () => dom.relation(doc, List.filled(10000, div), 'children', null),
        ),
        cappedAt('150 ms'),
      );
      answersNext(dom);
    });

    test('the cap is per call: many quick calls each get the whole cap', () {
      final (dom, doc) = loaded('<ul>${'<li>x</li>' * 2000}</ul>');
      dom.callCap = cap;
      final watch = Stopwatch()..start();
      var answeredPastOneCap = 0;
      while (answeredPastOneCap < 3 && watch.elapsed < _answerCap) {
        final call = Stopwatch()..start();
        try {
          expect(dom.query(doc, null, 'li:nth-child(2)'), hasLength(1));
          if (watch.elapsed > cap) answeredPastOneCap++;
        } on NuvioDomLimit {
          // A busy machine can hold one call back past the cap. A cap shared
          // by the calls would end one that took less.
          expect(call.elapsed, greaterThan(cap));
        }
      }
      expect(answeredPastOneCap, 3);
    });
  });

  // Ruling 2E-43: every tick weighs the work read since the last, so no
  // work between two reads of the clock grows with the page unticked. The
  // re-review's three dodges, at the real cap on a high device, where each
  // ran for seconds past it; then with a small cap, where one element's work
  // alone outlasts it many times.
  group('every tick weighs its work (Ruling 2E-43)', () {
    test('170 :blank over a page of one text end at the real cap', () {
      final dom = NuvioDom(
        htmlBudget: kNuvioHtmlBudgetHigh,
        callCap: _answerCap,
      );
      final doc = dom.load('<p>${' ' * (kNuvioMaxPageLength - 16)}</p>');
      dom.callCap = kNuvioCallCap;
      final selector = 'p${':blank' * 170}';
      expect(selector.length, lessThanOrEqualTo(kNuvioMaxSelectorLength));
      expect(
        endsInTime(kNuvioCallCap, () => dom.query(doc, null, selector)),
        cappedAt('3 s'),
      );
    });

    test('78 :contains(ab) over one long <p>, under 20 <div>, end at the real '
        'cap', () {
      final dom = NuvioDom(
        htmlBudget: kNuvioHtmlBudgetHigh,
        callCap: _answerCap,
      );
      const depth = 20;
      const n = kNuvioMaxPageLength - 16 - depth * 11;
      final doc = dom.load(
        '${'<div>' * depth}<p>${'a' * (n - 1)}b</p>${'</div>' * depth}',
      );
      dom.callCap = kNuvioCallCap;
      final selector = '*${':contains(ab)' * 78}';
      expect(selector.length, lessThanOrEqualTo(kNuvioMaxSelectorLength));
      expect(
        endsInTime(kNuvioCallCap, () => dom.query(doc, null, selector)),
        cappedAt('3 s'),
      );
    });

    test('children of a div of 1.5 million comments and one element, named '
        '4,096 times, end at the real cap', () {
      final dom = NuvioDom(
        htmlBudget: kNuvioHtmlBudgetHigh,
        callCap: _answerCap,
      );
      const comments = (kNuvioMaxPageLength - 64) ~/ 7;
      final doc = dom.load('<div>${'<!---->' * comments}<b></b></div>');
      final div = dom.query(doc, null, 'div').single;
      dom.callCap = kNuvioCallCap;
      expect(
        endsInTime(
          kNuvioCallCap,
          () => dom.relation(doc, List.filled(4096, div), 'children', null),
        ),
        cappedAt('3 s'),
      );
    });

    // package:html's tokenizer built these names a character at a time:
    // 400,000 characters took 12 s, 800,000 took 60 s (Ruling 2E-49).
    group('a long name, at the real cap', () {
      for (final (label, page) in <(String, String Function(int))>[
        ('a start tag name', (n) => '<${'a' * n}>'),
        ('an end tag name', (n) => '<b></${'a' * n}>'),
        ('a doctype name', (n) => '<!DOCTYPE ${'a' * n}>'),
        ('a doctype public id', (n) => '<!DOCTYPE html PUBLIC "${'a' * n}">'),
        ("a doctype system id's", (n) => "<!DOCTYPE html SYSTEM '${'a' * n}'>"),
        ('an end tag name in a title', (n) => '<title></${'a' * n}>'),
        ('an end tag name in a style', (n) => '<style></${'a' * n}>'),
        ('an end tag name in a script', (n) => '<script></${'a' * n}>'),
        (
          'an end tag name in an escaped script',
          (n) => '<script><!--</${'a' * n}>',
        ),
        ('a tag name of NULs and letters', (n) => '<${'a\u0000' * (n ~/ 2)}>'),
      ]) {
        for (final n in [400000, 800000]) {
          // Linear now, the page loads in milliseconds: it is answered, not
          // capped, so a name read a character at a time (which the cap
          // would end) fails here as well as one past the cap.
          test('$label of $n characters is answered, in time', () {
            final dom = NuvioDom(htmlBudget: kNuvioHtmlBudgetHigh);
            expect(endsInTime(kNuvioCallCap, () => dom.load(page(n))), isNull);
          });
        }
      }
    });

    // `:contains`'s normalising ran in one piece: up to 1.1 s on 10 Mi.
    group(":contains's text normalising, in chunks", () {
      String whole(String text) =>
          text.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

      String chunked(String text, int chunk) => nuvioNormaliseText(
        text,
        NuvioCallBudget(const Duration(minutes: 1), () => Exception('cap')),
        chunk: chunk,
      );

      test('gives the unchunked answer across a chunk edge: a whitespace '
          'run, a surrogate pair, a capital and a sigma at it', () {
        for (final text in [
          'ab    cd',
          'ab \n\t cd',
          'ab   cd',
          '  ab  ',
          'ab   ',
          '   ',
          'AB\u{1F600}CD',
          'ab\u{10400}\u{10400}cd',
          '\u{10400}\u{10400}\u{10400}',
          'AΣ ΑΣΑ Σ',
          'İßΣ\u{1F600} \u{10400}',
          'x   y\u{10400}z\n\n\nQ',
          'a\u000bb c﻿d\u0085e᠎f',
        ]) {
          for (var chunk = 1; chunk <= text.length + 1; chunk++) {
            expect(
              chunked(text, chunk),
              whole(text),
              reason: '${text.runes.toList()} in chunks of $chunk',
            );
          }
        }
      });

      test(
        'gives the unchunked answer over seeded texts, edges everywhere',
        () {
          final random = Random(2049);
          const alphabet = [
            'a',
            'B',
            ' ',
            ' ',
            '\n',
            ' ',
            ' ',
            'Σ',
            'İ',
            'ß',
            '\u{1F600}',
            '\u{10400}',
            '\u000b',
            '\u0085',
          ];
          for (var round = 0; round < 4000; round++) {
            final text = [
              for (var i = random.nextInt(40); i > 0; i--)
                alphabet[random.nextInt(alphabet.length)],
            ].join();
            final chunk = 1 + random.nextInt(9);
            expect(
              chunked(text, chunk),
              whole(text),
              reason: '${text.runes.toList()} in chunks of $chunk',
            );
          }
        },
      );

      test('gives the unchunked answer at the real chunk size, with the '
          'edges inside a run and a pair', () {
        const edge = 1 << 16;
        for (final text in [
          '${'a' * (edge - 1)}  b',
          '${'a' * (edge - 2)}   b',
          '${'a' * (edge - 1)}\u{10400}b',
          '${'a' * (edge - 1)}\u{1F600}B',
          '${'A' * edge}${' ' * (3 * edge)}${'Z' * edge}',
          '${' ' * (edge + 1)}x${' ' * (edge + 1)}',
        ]) {
          expect(chunked(text, edge), whole(text));
        }
      });

      test('polls the budget between chunks: 10 MiB ends at a small cap', () {
        final dom = NuvioDom(
          htmlBudget: kNuvioHtmlBudgetHigh,
          callCap: _answerCap,
        );
        final doc = dom.load(
          '<p>${'a ' * ((kNuvioMaxPageLength - 16) ~/ 2)}</p>',
        );
        const cap = Duration(milliseconds: 20);
        dom.callCap = cap;
        expect(
          endsInTime(cap, () => dom.query(doc, null, 'p:contains(zz)')),
          cappedAt('20 ms'),
        );
        final budget = NuvioCallBudget(
          Duration.zero,
          () => const FormatException('cap'),
        );
        expect(
          () => nuvioNormaliseText('a b ' * (1 << 20), budget),
          throwsFormatException,
        );
      });
    });

    group('one element, past a small cap', () {
      const cap = Duration(milliseconds: 150);

      // One clock read per element let this run for 3.6 s idle; two seconds
      // of slack still catches that, and holds under 20 busy loops, where a
      // run took 1.4 s past a one-second bound.
      test(':contains: each search reads the whole text, 78 of them over '
          '10 MiB', () {
        final dom = NuvioDom(
          htmlBudget: kNuvioHtmlBudgetHigh,
          callCap: _answerCap,
        );
        final doc = dom.load('<p>${'a' * (kNuvioMaxPageLength - 16)}b</p>');
        dom.callCap = cap;
        expect(
          endsInTime(
            cap,
            () => dom.query(doc, null, 'p${':contains(ab)' * 78}'),
            slack: const Duration(seconds: 2),
          ),
          cappedAt('150 ms'),
        );
      });

      test(':blank: each reads every character of its text children', () {
        final dom = NuvioDom(
          htmlBudget: kNuvioHtmlBudgetHigh,
          callCap: _answerCap,
        );
        final doc = dom.load('<p>${' ' * (kNuvioMaxPageLength - 16)}</p>');
        dom.callCap = cap;
        expect(
          endsInTime(cap, () => dom.query(doc, null, 'p${':blank' * 170}')),
          cappedAt('150 ms'),
        );
      });

      test('children: each node is read, comments and text too', () {
        final dom = NuvioDom(
          htmlBudget: kNuvioHtmlBudgetHigh,
          callCap: _answerCap,
        );
        const comments = (kNuvioMaxPageLength - 64) ~/ 7;
        final doc = dom.load('<div>${'<!---->' * comments}<b></b></div>');
        final div = dom.query(doc, null, 'div').single;
        dom.callCap = cap;
        expect(
          endsInTime(
            cap,
            () => dom.relation(doc, List.filled(64, div), 'children', null),
          ),
          cappedAt('150 ms'),
        );
      });
    });

    test('an id longer than any given names nothing', () {
      final dom = NuvioDom();
      final doc = dom.load('<p id="x">p</p>');
      final p = dom.query(doc, null, 'p').single;
      expect(p, 'n1');
      for (final id in ['n1${'0' * 10}', 'n${'0' * 100000}1', 'n01', 'n+1']) {
        expect(dom.attr(doc, id, 'id'), isNull, reason: id.length.toString());
        expect(dom.filter(doc, [id], 'p'), isEmpty);
      }
      expect(dom.attr(doc, p, 'id'), 'x');
    });
  });

  // Ruling 2E-42: no answer a DOM call builds is longer than the run's HTML
  // budget, counted as it is built, the serialized size included: past it the
  // call ends with the cap's error, before it has built the rest.
  group('the answer cap (Ruling 2E-42)', () {
    final low = nuvioHtmlBudget(RamClass.low);

    Matcher answerCapped(int most) => throwsA(
      isA<NuvioDomLimit>().having(
        (limit) => limit.message,
        'message',
        'a DOM answer may hold at most $most characters',
      ),
    );

    /// Runs [call], which must throw the low budget's answer cap within a
    /// second: a whole answer of hundreds of megabytes would take longer.
    void capsQuickly(void Function() call) {
      final used = threadTime(() => expect(call, answerCapped(low)));
      expect(used, lessThan(const Duration(seconds: 1)));
    }

    // A parsed page turns a lone surrogate into U+FFFD, so describe never
    // meets one; the count is held to dart:convert's here, every escape
    // included.
    test("a JSON answer's length is counted as jsonEncode writes it", () {
      final random = Random(2043);
      const units = [
        0x00, 0x01, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x1F, 0x20, 0x22, //
        0x5C, 0x41, 0x7F, 0xA0, 0x2028, 0xD800, 0xDBFF, 0xDC00, 0xDFFF,
      ];
      for (var round = 0; round < 5000; round++) {
        final text = String.fromCharCodes([
          for (var i = random.nextInt(12); i > 0; i--)
            units[random.nextInt(units.length)],
        ]);
        expect(
          nuvioJsonLength(text),
          jsonEncode(text).length,
          reason: jsonEncode(text.codeUnits),
        );
      }
    });

    test('text of a nested set: 4,000 <span> over 50,000 characters', () {
      final dom = NuvioDom();
      final doc = dom.load(
        '${'<span>' * 4000}${'x' * 50000}${'</span>' * 4000}',
      );
      final spans = dom.query(doc, null, 'span');
      // The whole answer would be 200 million characters.
      capsQuickly(() => dom.textOf(doc, spans));
    });

    test("html('') of a page of no-break spaces, each serialized as six", () {
      final dom = NuvioDom();
      final doc = dom.load('<p>${' ' * (low - 64)}</p>');
      // package:html's answer is 25 million characters.
      capsQuickly(() => dom.html(doc, ''));
      // The same page's text is the page: it fits.
      expect(dom.textOf(doc, const []), hasLength(low - 64));
    });

    test('describe of a large set past the low budget', () {
      final dom = NuvioDom();
      final doc = dom.load('<a></a>' * 262000);
      final links = dom.query(doc, null, 'a');
      expect(links, hasLength(262000));
      capsQuickly(() => dom.describeBatch(doc, links));
    });

    test('filter, relation and tags of a long list of ids', () {
      final dom = NuvioDom();
      final doc = dom.load('<p>p</p>');
      final p = dom.query(doc, null, 'p').single;
      final many = List.filled(1100000, p);
      capsQuickly(() => dom.filter(doc, many, 'p'));
      capsQuickly(() => dom.relation(doc, many, 'index', null));
      capsQuickly(() => dom.tagsOf(doc, many));
    });

    // The cap counts the answer exactly: at its length the answer is given,
    // one character less and it is refused. Each page here is far shorter
    // than its answer, which escapes and repeats it.
    test('the cap counts each answer exactly, escapes and all', () {
      final page =
          '<div title="a&quot;b&amp;\u00A0<>">'
          '<p>&amp;\u00A0"&lt;&gt;\\ \t\n\u0001\uD83D\uDE00 \uD800x\uDC00 x'
          '${'\u00A0' * 40}</p><p>q</p><!-- c --><script>a<b&c</script></div>';
      // Every element, 40 times over: a long list from a short page.
      List<String> all(NuvioDom dom, String doc) => [
        for (var i = 0; i < 40; i++) ...dom.query(doc, null, '*'),
      ];
      final answers = <String, Object Function(NuvioDom dom, String doc)>{
        'html of the page': (dom, doc) => dom.html(doc, ''),
        'html of the div': (dom, doc) =>
            dom.html(doc, dom.query(doc, null, 'div').single),
        'text of the set': (dom, doc) =>
            dom.textOf(doc, dom.query(doc, null, '*')),
        'describe of the set': (dom, doc) =>
            dom.describeBatch(doc, dom.query(doc, null, '*')),
        'filter': (dom, doc) => dom.filter(doc, all(dom, doc), '*'),
        'relation': (dom, doc) =>
            dom.relation(doc, all(dom, doc), 'index', null),
        'tags': (dom, doc) => dom.tagsOf(doc, all(dom, doc)),
      };
      for (final MapEntry(:key, value: read) in answers.entries) {
        // The answer, with room to spare. A list's answer is its JSON.
        final free = NuvioDom(htmlBudget: 1 << 20);
        final answer = read(free, free.load(page));
        final size = answer is String
            ? answer.length
            : jsonEncode(answer).length;
        expect(size, greaterThan(page.length), reason: key);
        final fits = NuvioDom(htmlBudget: size, maxElements: 1000);
        expect(read(fits, fits.load(page)), answer, reason: key);
        final over = NuvioDom(htmlBudget: size - 1, maxElements: 1000);
        final doc = over.load(page);
        expect(() => read(over, doc), answerCapped(size - 1), reason: key);
      }
    });
  });

  // Ruling 2E-34's M5: an error a DOM call meets that is neither a bad
  // selector nor a cap is told, by its type alone, and query answers v2's [].
  group('unexpected errors', () {
    test("a deep page's StackOverflowError in a query is told by type, and "
        'the query answers []', () {
      final told = <String>[];
      final dom = NuvioDom(onUnexpected: told.add, callCap: _answerCap);
      // <object>s nest without the parse growing quadratic; their text is
      // read recursively, past the stack (40,000 overflowed or not, by how
      // far the JIT had got).
      final doc = dom.load('<object>' * 200000);
      expect(dom.query(doc, null, 'object:contains(x)'), isEmpty);
      expect(told, ['nuvio_dom_query failed (StackOverflowError)']);
      expect(
        dom.filter(doc, dom.query(doc, null, 'object'), 'object:contains(x)'),
        isEmpty,
      );
      expect(told.last, 'nuvio_dom_filter failed (StackOverflowError)');
      // A bad selector is no surprise: nothing is told.
      told.clear();
      expect(dom.query(doc, null, '::::'), isEmpty);
      expect(dom.query(doc, null, 'p:nth-child(2n+1)'), isEmpty);
      expect(told, isEmpty);
    });
  });
}
