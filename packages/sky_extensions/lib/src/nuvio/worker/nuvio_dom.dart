/// A Nuvio run's DOM (Rulings 2E-6, 2E-27, 2E-28, 2E-31 and 2E-32): v2's
/// `NuvioDom` (`lib/core/nuvio/data/nuvio_dom.dart`), the cheerio a scraper's
/// polyfill calls through the nine synchronous `nuvio_dom_*` channels. One
/// serves one slot, so one run.
///
/// It answers as v2's did: package:html parses each page, JS holds only ids
/// (`d<n>` for a page, `n<n>` for an element), selectors with a combinator or
/// `:contains` are walked step by step over whole sets, `:contains` reads as
/// Jsoup's, and results come back in document order. What changed:
/// - **The call cap** (Rulings 2E-27 and 2E-31). No call runs past
///   [kNuvioCallCap] of wall time. The parse (`nuvio_parse.dart`), the
///   selector matching (`nuvio_selectors.dart`) and every loop here read a
///   budget made when the call starts, and past it the call throws
///   [NuvioDomLimit].
/// - **The budgets** (Rulings 2E-6, 2E-28 and 2E-32). A run holds at most its
///   HTML budget of pages, which follows the device's RAM
///   ([nuvioHtmlBudget]): each page at most the smaller of
///   [kNuvioMaxPageLength] and the budget, at most [kNuvioMaxDocuments]
///   pages, and at most one element per [kNuvioHtmlPerElement] code units of
///   the budget, counted as the parse makes them. A page keeps at most
///   [kNuvioMaxMatchSets] match sets, holding at most
///   [kNuvioMatchSetEntriesPerElement] entries per element of the page in
///   all, least recently used first, where v2 kept every one.
/// - **Selectors** are at most [kNuvioMaxSelectorLength] long. csslib, which
///   reads them, is cubic in some runs of bad syntax: 4,000 unclosed `[`
///   took 15 s, and 100,000 never ended. Past the cap a selector is refused.
///   A `[` opened inside an attribute selector, or never closed, outside
///   quotes, escapes and comments, matches nothing before csslib reads it:
///   csslib refuses that syntax too.
/// - **Speed, with the same answers.** package:html's matching runs over an
///   index of each element's place, so sibling selectors read in constant
///   time. `nextAll`, `prevAll`, `siblings`, `parents` and `closest` of a
///   set, and the descendant step of a stepped selector, read in time linear
///   in the page, where v2's took the product of the set and the page.
///   `:contains` and `[attr*=…]` search in linear time. The answers are v2's,
///   fixed: change them only on purpose, since what a plugin sees must not
///   change. Nothing compares them with v2's any more.
/// - **The answer cap** (Ruling 2E-42). No answer a call builds holds more
///   code units than the run's HTML budget: each piece of a list, a text, an
///   html or a description is counted before it is built, the serialized
///   size included (`&nbsp;` is six, and a list is its JSON), and past the
///   budget the call throws [NuvioDomLimit] without building the rest.
///   `html` is serialized here, a piece at a time, as package:html writes it.
///   An attribute is one value of a page, and a page is at most the budget.
/// - **Every tick weighs its work** (Ruling 2E-43): a text searched, a node
///   passed, a value read, so no work between two reads of the clock grows
///   with the page unticked.
/// - **Unexpected errors are told** (Ruling 2E-34). An error a call meets
///   that is neither a bad selector's nor a cap goes to `onUnexpected`, by
///   its type alone, never its text: a deep page's `StackOverflowError`,
///   which `query`, `filter` and a relation's selector still answer with
///   nothing, as v2's did.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:html/dom.dart'
    show Comment, Document, DocumentType, Element, Node, Text;
import 'package:html/dom_parsing.dart'
    show htmlSerializeEscape, isVoidElement, writeTextNodeAsHtml;
import 'package:meta/meta.dart';

import '../nuvio_limits.dart';
import 'nuvio_call_budget.dart';
import 'nuvio_parse.dart';
import 'nuvio_selectors.dart';

/// The longest page a run may load (Ruling 2E-6), in UTF-16 code units, as
/// the worker's other channels count their inputs (Ruling 2D-55), on a device
/// whose HTML budget is larger: the page cap is the smaller of the two
/// (Ruling 2E-28).
const int kNuvioMaxPageLength = 10 * 1024 * 1024;

/// The most pages a run holds at once (Ruling 2E-6).
const int kNuvioMaxDocuments = 64;

/// The most match sets a page keeps (Ruling 2E-6).
const int kNuvioMaxMatchSets = 256;

/// The longest selector a run may ask about, in UTF-16 code units. Real
/// scrapers' selectors are a few dozen characters. At this length the worst
/// run of bad syntax measured that reaches csslib, `::a(`, reads in about a
/// tenth of a second; runs of `[`, which took a quarter of a second here and
/// grow with the cube of their length, are refused before csslib reads them.
const int kNuvioMaxSelectorLength = 1024;

/// The HTML budget's code units per element a run may hold (Ruling 2E-32):
/// 262,144 elements on a low device. A page of tiny elements costs its
/// elements more than its text.
const int kNuvioHtmlPerElement = 16;

/// The entries a page's match sets may hold in all, per element of the page
/// (Ruling 2E-32).
const int kNuvioMatchSetEntriesPerElement = 4;

/// A page, a selector or a call past one of a run's caps. Its [message] says
/// which, and is what the scraper's `Error` says.
final class NuvioDomLimit implements Exception {
  const NuvioDomLimit(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Cheerio's backing for one run: v2's `NuvioDom`, under the caps.
///
/// Real Nuvio plugins are bundled with `cheerio-without-node-native`. Beyond
/// `load / $(sel) / find / attr / text` they routinely walk the tree
/// (`parent`, `closest`, `children`, `next`, `siblings`) and narrow selections
/// (`filter('a')`, `not('.x')`), so all of that is served here: package:html
/// does the work and JS only ever holds stable node ids, which keeps one
/// selector to one bridge call.
final class NuvioDom {
  /// A run's pages, under an HTML budget of [htmlBudget] code units, each
  /// call under [callCap] of wall time. [onUnexpected] hears the line for an
  /// unexpected error, `<channel> failed (<type>)`. Tests pass smaller caps.
  NuvioDom({
    int htmlBudget = kNuvioHtmlBudgetLow,
    this._callCap = kNuvioCallCap,
    this._onUnexpected,
    @visibleForTesting int? maxElements,
    @visibleForTesting this._maxDocuments = kNuvioMaxDocuments,
    @visibleForTesting this._maxMatchSets = kNuvioMaxMatchSets,
  }) : _htmlBudget = htmlBudget,
       _maxPageLength = min(htmlBudget, kNuvioMaxPageLength),
       _maxElements = maxElements ?? htmlBudget ~/ kNuvioHtmlPerElement;

  final int _htmlBudget;
  final int _maxPageLength;
  final int _maxElements;
  final int _maxDocuments;
  final int _maxMatchSets;
  Duration _callCap;
  final void Function(String line)? _onUnexpected;

  final Map<String, _Doc> _docs = {};
  int _seq = 0;

  /// The HTML the pages held now were parsed from, in UTF-16 code units, and
  /// the elements their parses made.
  int _heldHtml = 0;
  int _heldElements = 0;

  /// Each later call's cap of wall time.
  @visibleForTesting
  set callCap(Duration cap) => _callCap = cap;

  /// Parses [html] as a new page, and gives its id. It throws
  /// [NuvioDomLimit] before it parses anything when the page is longer than
  /// a page may be, or the run already holds as many pages, or as much HTML,
  /// as it may; and while it parses, once the run would hold more elements
  /// than it may, or past the call's cap. A refused page holds nothing.
  String load(String html) {
    if (html.length > _maxPageLength) {
      throw NuvioDomLimit(
        'cheerio.load refused: a page may be at most $_maxPageLength '
        'characters',
      );
    }
    if (_docs.length >= _maxDocuments) {
      throw NuvioDomLimit(
        'cheerio.load refused: a run may hold at most $_maxDocuments pages',
      );
    }
    if (_heldHtml + html.length > _htmlBudget) {
      throw NuvioDomLimit(
        'cheerio.load refused: a run may hold at most $_htmlBudget '
        'characters of pages',
      );
    }
    final call = _call('nuvio_dom_load');
    final page = parseNuvioPage(
      html,
      budget: call.budget,
      maxElements: _maxElements - _heldElements,
      tooMany: () => NuvioDomLimit(
        'cheerio.load refused: a run may hold at most $_maxElements elements',
      ),
    );
    final id = 'd${++_seq}';
    _docs[id] = _Doc(page, html.length, _maxMatchSets);
    _heldHtml += html.length;
    _heldElements += page.elementCount;
    return id;
  }

  /// Query within the document, or within [contextId] when provided.
  List<String> query(String docId, String? contextId, String selector) {
    _checkSelector(selector);
    final doc = _docs[docId];
    if (doc == null) return const [];

    final root = contextId == null || contextId.isEmpty
        ? null
        : doc.lookup(contextId);
    if (contextId != null && contextId.isNotEmpty && root == null) {
      return const [];
    }

    final call = _call('nuvio_dom_query');
    final List<NuvioElement> found;
    try {
      final stepped = _SteppedSelector.parse(selector);
      found = stepped != null
          ? _querySteps(call, doc, root, stepped)
          : call.matcher.selectAll(doc.page, root, call.selector(selector));
    } on NuvioDomLimit {
      rethrow;
    } on Object catch (error) {
      // Cheerio tolerates selectors package:html rejects.
      _unexpected(call, error);
      return const [];
    }
    final ids = call.list();
    for (final element in found) {
      call.budget.tick();
      ids.add(doc.register(element));
    }
    return ids.items;
  }

  /// A selector matched step by step, as cheerio and Jsoup match it:
  /// package:html matches each step's compound on its own, the text a
  /// `:contains(...)` names narrows it, and the combinators are walked over
  /// whole sets, so no step settles for the nearest element that fits it.
  ///
  /// Under a context, as in cheerio's `find`, the context itself may take the
  /// first step but only elements inside it are found. Results come back once
  /// each, in document order.
  ///
  /// Each alternative reads the page again for its first step, under the
  /// call's budget.
  List<NuvioElement> _querySteps(
    _Call call,
    _Doc doc,
    NuvioElement? root,
    _SteppedSelector selector,
  ) {
    final budget = call.budget;
    final found = Set<NuvioElement>.identity();
    for (final steps in selector.alternatives) {
      final first = steps.first;
      var current = <NuvioElement>[];
      if (root != null &&
          _matching(call, doc, first.css).contains(root) &&
          first.accepts(root, budget)) {
        current.add(root);
      }
      final css = call.selector(first.css);
      for (final element in call.matcher.selectAll(doc.page, root, css)) {
        budget.tick();
        if (first.accepts(element, budget)) current.add(element);
      }
      for (final step in steps.skip(1)) {
        current = _follow(call, doc, current, step);
      }
      for (final element in current) {
        budget.tick();
        found.add(element);
      }
    }
    final inside = <NuvioElement>[];
    for (final element in found) {
      budget.tick();
      if (root == null || _inside(element, root)) inside.add(element);
    }
    return inside..sort((a, b) {
      budget.tick();
      return a.order.compareTo(b.order);
    });
  }

  /// The elements [step] reaches from [current] through its combinator.
  List<NuvioElement> _follow(
    _Call call,
    _Doc doc,
    List<NuvioElement> current,
    _Step step,
  ) {
    final budget = call.budget;
    final matched = _matching(call, doc, step.css);
    bool fits(NuvioElement element) =>
        matched.contains(element) && step.accepts(element, budget);
    final from = Set<NuvioElement>.identity();
    for (final element in current) {
      budget.tick();
      from.add(element);
    }
    final next = <NuvioElement>[];
    final seen = Set<NuvioElement>.identity();
    void add(NuvioElement element) {
      if (seen.add(element)) next.add(element);
    }

    switch (step.combinator) {
      case '>':
        for (final element in current) {
          budget.tick();
          for (final child in element.nodes) {
            budget.tick();
            if (child is NuvioElement && fits(child)) add(child);
          }
        }
      case '+':
        for (final element in current) {
          budget.tick();
          final sibling = _nextOf(element);
          if (sibling != null && fits(sibling)) add(sibling);
        }
      case '~':
        for (final element in current) {
          budget.tick();
          var sibling = _nextOf(element);
          // A later sibling that is itself in the set walks the rest.
          while (sibling != null && !from.contains(sibling)) {
            budget.tick();
            if (fits(sibling)) add(sibling);
            sibling = _nextOf(sibling);
          }
          if (sibling != null && fits(sibling)) add(sibling);
        }
      default:
        // An element is inside one of the set when it is inside one of the
        // set's outermost subtrees, which never overlap: v2 walked up from
        // each element through all its ancestors.
        final outer = <NuvioElement>[];
        budget.tick(from.length);
        final byPlace = from.toList()
          ..sort((a, b) {
            budget.tick();
            return a.order.compareTo(b.order);
          });
        for (final element in byPlace) {
          budget.tick();
          if (outer.isEmpty || element.order > outer.last.last) {
            outer.add(element);
          }
        }
        for (final element in matched) {
          budget.tick();
          if (!step.accepts(element, budget)) continue;
          if (_insideOneOf(outer, element)) add(element);
        }
    }
    return next;
  }

  /// Whether [element] is inside [root].
  static bool _inside(NuvioElement element, NuvioElement root) =>
      element.order > root.order && element.order <= root.last;

  /// Whether [element] is inside one of [outer], subtrees that never overlap,
  /// in document order: the last that starts before it holds it, or none
  /// does.
  static bool _insideOneOf(List<NuvioElement> outer, NuvioElement element) {
    var low = 0;
    var high = outer.length - 1;
    var before = -1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      if (outer[middle].order < element.order) {
        before = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return before >= 0 && element.order <= outer[before].last;
  }

  /// [element]'s next element sibling, when it has a parent element: v2's.
  static NuvioElement? _nextOf(NuvioElement element) =>
      element.parent == null ? null : element.nextElement;

  /// package:html has no `Element.matches`, so "does this node match?" is
  /// answered by matching the selector once per document and testing
  /// identity. The page keeps the set, among its [kNuvioMaxMatchSets] most
  /// recently used, within its entries.
  Set<NuvioElement> _matching(_Call call, _Doc doc, String selector) {
    final cached = doc.matchSet(selector);
    if (cached != null) return cached;
    var matched = Set<NuvioElement>.identity();
    try {
      final stepped = _SteppedSelector.parse(selector);
      final found = stepped != null
          ? _querySteps(call, doc, null, stepped)
          : call.matcher.selectAll(doc.page, null, call.selector(selector));
      for (final element in found) {
        call.budget.tick();
        matched.add(element);
      }
    } on NuvioDomLimit {
      rethrow;
    } on Object catch (error) {
      _unexpected(call, error);
      matched = Set<NuvioElement>.identity();
    }
    doc.keepMatchSet(selector, matched);
    return matched;
  }

  /// `selection.filter('sel')` / `.not('sel')` / `.is('sel')`.
  List<String> filter(String docId, List<String> nodeIds, String selector) {
    _checkSelector(selector);
    final doc = _docs[docId];
    if (doc == null) return const [];
    final call = _call('nuvio_dom_filter');
    final matched = _matching(call, doc, selector);
    final out = call.list();
    for (final id in nodeIds) {
      call.budget.tick();
      final element = doc.lookup(id);
      if (element != null && matched.contains(element)) out.add(id);
    }
    return out.items;
  }

  /// Tree walking: `parent`, `parents`, `closest`, `children`, `next`,
  /// `nextAll`, `prev`, `prevAll`, `siblings`, plus `index`.
  ///
  /// The answers are v2's: each element of the set in turn, what it reaches
  /// once each, in the order reached, and filtered by [selector]. What an
  /// earlier element of the set reached is not walked again: a parent's
  /// siblings from where `nextAll` reached them all, and below where
  /// `prevAll` did; after a first pass of `siblings`, only the child it left
  /// out; the ancestors `parents` walked; each element's `closest`.
  List<String> relation(
    String docId,
    List<String> nodeIds,
    String kind,
    String? selector,
  ) {
    if (selector != null) _checkSelector(selector);
    final doc = _docs[docId];
    if (doc == null) return const [];

    final call = _call('nuvio_dom_relation');
    final budget = call.budget;
    final matchSet = (selector == null || selector.isEmpty)
        ? null
        : _matching(call, doc, selector);
    bool matches(NuvioElement element) =>
        matchSet == null || matchSet.contains(element);

    final out = call.list();
    final seen = Set<NuvioElement>.identity();
    void add(NuvioElement? element) {
      budget.tick();
      if (element == null || !matches(element)) return;
      final id = doc.register(element);
      if (seen.add(element)) out.add(id);
    }

    final reachedFrom = Map<NuvioElement, int>.identity();
    final reachedBelow = Map<NuvioElement, int>.identity();
    final leftOut = Map<NuvioElement, NuvioElement?>.identity();
    final walked = Set<NuvioElement>.identity();
    final closest = Map<NuvioElement, NuvioElement?>.identity();

    for (final id in nodeIds) {
      budget.tick();
      final element = doc.lookup(id);
      if (element == null) continue;
      final parent = element.parent as NuvioElement?;
      switch (kind) {
        case 'parent':
          add(parent);
        case 'parents':
          // Past an ancestor walked before, every one was.
          for (
            var up = parent;
            up != null && walked.add(up);
            up = up.parent as NuvioElement?
          ) {
            add(up);
          }
        case 'closest':
          final path = <NuvioElement>[];
          NuvioElement? found;
          for (
            NuvioElement? at = element;
            at != null;
            at = at.parent as NuvioElement?
          ) {
            budget.tick();
            if (closest.containsKey(at)) {
              found = closest[at];
              break;
            }
            if (matches(at)) {
              found = at;
              break;
            }
            path.add(at);
          }
          budget.tick(path.length);
          for (final at in path) {
            closest[at] = found;
          }
          add(found);
        case 'children':
          // Every node is read: a comment or a text is work too.
          for (final child in element.nodes) {
            budget.tick();
            if (child is NuvioElement) add(child);
          }
        case 'next':
          add(_nextOf(element));
        case 'prev':
          add(parent == null ? null : element.previousElement);
        case 'nextAll':
          if (parent == null) continue;
          // Every sibling from place `known` on was reached already.
          final known = reachedFrom[parent];
          for (
            var sibling = element.nextElement;
            sibling != null && (known == null || sibling.elementIndex < known);
            sibling = sibling.nextElement
          ) {
            add(sibling);
          }
          final start = element.elementIndex + 1;
          if (known == null || start < known) reachedFrom[parent] = start;
        case 'prevAll':
          if (parent == null) continue;
          // Every sibling below place `known` was reached already.
          final known = reachedBelow[parent];
          for (
            var sibling = element.previousElement;
            sibling != null && (known == null || sibling.elementIndex >= known);
            sibling = sibling.previousElement
          ) {
            add(sibling);
          }
          final end = element.elementIndex;
          if (known == null || end > known) reachedBelow[parent] = end;
        case 'siblings':
          if (parent == null) continue;
          if (!leftOut.containsKey(parent)) {
            leftOut[parent] = element;
            for (final child in parent.nodes) {
              budget.tick();
              if (child is NuvioElement && !identical(child, element)) {
                add(child);
              }
            }
          } else {
            // Only the child the first pass left out is left to reach.
            final missing = leftOut[parent];
            if (missing != null && !identical(missing, element)) {
              leftOut[parent] = null;
              add(missing);
            }
          }
        case 'index':
          out.add(parent == null ? '-1' : '${element.elementIndex}');
      }
    }
    return out.items;
  }

  String? attr(String docId, String nodeId, String name) =>
      _docs[docId]?.lookup(nodeId)?.attributes[name];

  /// cheerio concatenates the text of every node in the selection. Each
  /// node's text takes time in its page, so the clock is read before each,
  /// and each is counted against the answer before it is added: one node's
  /// text is at most its page, which is at most the budget.
  String textOf(String docId, List<String> nodeIds) {
    final doc = _docs[docId];
    if (doc == null) return '';
    final call = _call('nuvio_dom_text');
    if (nodeIds.isEmpty) {
      final text = doc.document.body?.text ?? doc.document.text ?? '';
      call.grow(text.length);
      return text;
    }
    final buffer = StringBuffer();
    for (final id in nodeIds) {
      call.budget.check();
      final text = doc.lookup(id)?.text ?? '';
      call.grow(text.length);
      buffer.write(text);
    }
    return buffer.toString();
  }

  /// Empty [nodeId] means "the whole document", matching `$.html()`: the
  /// document's `outerHtml`, or the element's `innerHtml`, as package:html
  /// serializes them, written here a piece at a time ([_serialize]).
  String html(String docId, String nodeId) {
    final doc = _docs[docId];
    if (doc == null) return '';
    final Node node;
    if (nodeId.isEmpty) {
      node = doc.document;
    } else {
      final element = doc.lookup(nodeId);
      if (element == null) return '';
      node = element;
    }
    return _serialize(_call('nuvio_dom_html'), node);
  }

  /// package:html's serialization of [node]'s children (`_addInnerHtml`),
  /// written a piece at a time, in its order and form, with a stack of its
  /// own: each piece is counted against the answer before it is built, and
  /// the clock ticks by its work. package:html built the whole answer in one
  /// call first: a page of 4 Mi no-break spaces serializes to 25 Mi, each
  /// one `&nbsp;`. Text is escaped by package:html's own escape, after its
  /// escaped length is counted; whether an element keeps its text raw is
  /// asked of package:html ([_keepsRawText]).
  static String _serialize(_Call call, Node node) {
    final budget = call.budget;
    final out = StringBuffer();
    final rawText = <(String?, String?), bool>{};
    void write(String piece) {
      call.grow(piece.length);
      out.write(piece);
    }

    // What is left to write, the next last: a node, or an end tag's text.
    final pending = <Object>[];
    void push(Node parent) {
      final children = parent.nodes;
      budget.tick(children.length);
      for (var i = children.length - 1; i >= 0; i--) {
        pending.add(children[i]);
      }
    }

    push(node);
    while (pending.isNotEmpty) {
      final next = pending.removeLast();
      budget.tick();
      switch (next) {
        case String():
          write(next);
        case Element():
          if (!_plainNamespaces.contains(next.namespaceUri)) {
            // package:html would write a prefix: no parsed page has one.
            throw StateError('an element of no namespace a parsed page has');
          }
          final name = '${next.localName}';
          budget.tick(name.length);
          write('<');
          write(name);
          next.attributes.forEach((key, value) {
            final attribute = '$key';
            budget.tick(attribute.length + value.length);
            write(' ');
            write(attribute);
            write('="');
            call.grow(_escapedLength(value, attributeMode: true));
            out.write(htmlSerializeEscape(value, attributeMode: true));
            write('"');
          });
          write('>');
          if (next.nodes.isNotEmpty &&
              (name == 'pre' || name == 'textarea' || name == 'listing')) {
            // These drop a first newline when parsed: one kept was doubled.
            final first = next.nodes.first;
            if (first is Text && first.data.startsWith('\n')) write('\n');
          }
          if (!isVoidElement(next.localName)) pending.add('</$name>');
          push(next);
        case Text():
          final data = next.data;
          budget.tick(data.length);
          final parent = next.parentNode;
          final raw =
              parent is Element &&
              rawText.putIfAbsent((
                parent.namespaceUri,
                parent.localName,
              ), () => _keepsRawText(parent));
          if (raw) {
            write(data);
          } else {
            call.grow(_escapedLength(data));
            out.write(htmlSerializeEscape(data));
          }
        case Comment():
          final data = '${next.data}';
          budget.tick(data.length);
          write('<!--');
          write(data);
          write('-->');
        case DocumentType():
          write(next.toString());
        default:
          // A parsed page holds no other node.
          throw StateError('a node of no parsed page');
      }
    }
    return out.toString();
  }

  /// The namespaces package:html writes no prefix for, and the only ones a
  /// parsed page's elements have: none, HTML, MathML and SVG.
  static const _plainNamespaces = {
    null,
    'http://www.w3.org/1999/xhtml',
    'http://www.w3.org/1998/Math/MathML',
    'http://www.w3.org/2000/svg',
  };

  /// Whether package:html writes a text in [parent] as it is, unescaped:
  /// asked of package:html, with a text of `&` in an element of the same
  /// namespace and name.
  static bool _keepsRawText(Element parent) {
    final probe = Document().createElementNS(
      parent.namespaceUri,
      parent.localName,
    );
    final text = Text('&');
    probe.append(text);
    final out = StringBuffer();
    writeTextNodeAsHtml(out, text);
    return out.length == 1;
  }

  /// The length of `htmlSerializeEscape(text, attributeMode:)`, counted
  /// without building it: `&` is five, a no-break space six, and `"` in an
  /// attribute, or `<` and `>` in a text, six and four.
  static int _escapedLength(String text, {bool attributeMode = false}) {
    var length = text.length;
    for (var i = 0; i < text.length; i++) {
      switch (text.codeUnitAt(i)) {
        case 0x26:
          length += 4;
        case 0xA0:
          length += 5;
        case 0x22:
          if (attributeMode) length += 5;
        case 0x3C || 0x3E:
          if (!attributeMode) length += 3;
      }
    }
    return length;
  }

  /// Tag names of [nodeIds], lower-case, as cheerio's nodes carry them.
  List<String> tagsOf(String docId, List<String> nodeIds) {
    final doc = _docs[docId];
    if (doc == null) return const [];
    final call = _call('nuvio_dom_tag');
    final out = call.list();
    for (final id in nodeIds) {
      call.budget.tick();
      out.add(doc.lookup(id)?.localName ?? '');
    }
    return out.items;
  }

  /// Everything the JS side needs about a batch of nodes in one call: cuts the
  /// bridge chatter that would otherwise dominate a big page. Each node's
  /// text takes time in its page, so the clock is read before each.
  ///
  /// The answer is the JSON list of the descriptions, as `jsonEncode` writes
  /// it. Each description's JSON length is counted against the answer before
  /// it is encoded.
  String describeBatch(String docId, List<String> nodeIds) {
    final doc = _docs[docId];
    if (doc == null) return '[]';
    final call = _call('nuvio_dom_describe');
    final out = StringBuffer('[');
    call.grow(2);
    var first = true;
    for (final id in nodeIds) {
      call.budget.check();
      final element = doc.lookup(id);
      if (element == null) continue;
      final tag = element.localName ?? '';
      final text = element.text;
      final attributes = element.attributes.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      // `{"id":…,"tag":…,"text":…,"attrs":{…}}`.
      var length =
          2 +
          3 +
          '"id":'.length +
          nuvioJsonLength(id) +
          '"tag":'.length +
          nuvioJsonLength(tag) +
          '"text":'.length +
          nuvioJsonLength(text) +
          '"attrs":'.length +
          2 +
          (attributes.isEmpty ? 0 : attributes.length - 1);
      attributes.forEach((key, value) {
        length += nuvioJsonLength(key) + 1 + nuvioJsonLength(value);
      });
      if (!first) length++;
      call.budget.tick(length);
      call.grow(length);
      if (!first) out.write(',');
      out.write(
        jsonEncode({'id': id, 'tag': tag, 'text': text, 'attrs': attributes}),
      );
      first = false;
    }
    out.write(']');
    return out.toString();
  }

  /// The pages the run holds, for tests that watch its 64 (the final
  /// review's M8: no channel frees a page, so a run's pages go with its
  /// slot).
  @visibleForTesting
  int get documentCount => _docs.length;

  /// The elements the run's pages hold, as their parses counted them.
  int get elementCount => _heldElements;

  /// The selectors page [docId] keeps match sets for, least recently used
  /// first.
  @visibleForTesting
  List<String> matchSetsOf(String docId) => [...?_docs[docId]?.matchSets];

  /// The entries page [docId]'s match sets hold in all.
  @visibleForTesting
  int matchSetEntriesOf(String docId) => _docs[docId]?.entries ?? 0;

  /// A call of [channel], its budget starting now, its answer capped at the
  /// run's HTML budget.
  _Call _call(String channel) => _Call(channel, _callCap, _htmlBudget);

  /// Tells [error], by its type, unless a bad selector's is all it is:
  /// package:html refuses one with a [FormatException] or an
  /// [UnimplementedError].
  void _unexpected(_Call call, Object error) {
    if (error is FormatException || error is UnimplementedError) return;
    _onUnexpected?.call('${call.channel} failed (${error.runtimeType})');
  }

  /// Refuses [selector] when it is longer than a selector may be.
  static void _checkSelector(String selector) {
    if (selector.length <= kNuvioMaxSelectorLength) return;
    throw const NuvioDomLimit(
      'a selector may be at most $kNuvioMaxSelectorLength characters',
    );
  }

  /// [css], to hand csslib, or a [FormatException] when it opens a `[` inside
  /// an attribute selector, or leaves one open: syntax csslib refuses too,
  /// after error recovery that takes time in the cube of such a run. A `[`
  /// inside quotes or escaped is no bracket, and nor is one inside a
  /// `/* comment */`, which csslib's tokenizer skips wherever it starts,
  /// inside quotes too.
  static String _css(String css) {
    var open = false;
    int? quote;
    for (var i = 0; i < css.length; i++) {
      final unit = css.codeUnitAt(i);
      if (unit == _backslash) {
        i++;
      } else if (unit == _slash &&
          i + 1 < css.length &&
          css.codeUnitAt(i + 1) == _star) {
        // To the comment's end, or, never closed, the selector's.
        final end = css.indexOf('*/', i + 2);
        if (end < 0) break;
        i = end + 1;
      } else if (quote != null) {
        if (unit == quote) quote = null;
      } else if (unit == _doubleQuote || unit == _singleQuote) {
        quote = unit;
      } else if (unit == _openBracket) {
        if (open) throw const FormatException('a bracket inside a bracket');
        open = true;
      } else if (unit == _closeBracket) {
        open = false;
      }
    }
    if (open) throw const FormatException('a bracket left open');
    return css;
  }

  static const _backslash = 0x5C;
  static const _doubleQuote = 0x22;
  static const _singleQuote = 0x27;
  static const _slash = 0x2F;
  static const _star = 0x2A;
  static const _openBracket = 0x5B;
  static const _closeBracket = 0x5D;
}

/// One call: its channel, its budget of wall time, its matcher, with the
/// selectors it has read, and its answer's size so far.
final class _Call {
  _Call(this.channel, Duration cap, this._maxAnswer)
    : budget = NuvioCallBudget(
        cap,
        () => NuvioDomLimit('a DOM call may take at most ${nuvioCapText(cap)}'),
      );

  final String channel;
  final NuvioCallBudget budget;
  late final matcher = NuvioSelectorMatcher(budget);
  final _selectors = <String, NuvioSelector>{};

  /// The most code units the answer may hold: the run's HTML budget
  /// (Ruling 2E-42).
  final int _maxAnswer;
  int _answer = 0;

  /// [css] read once a call, past the bracket check.
  NuvioSelector selector(String css) =>
      _selectors[css] ??= NuvioSelector.parse(NuvioDom._css(css));

  /// Counts [units] more of the answer, before they are built: past the
  /// answer cap, the call ends with its error.
  void grow(int units) {
    _answer += units;
    if (_answer > _maxAnswer) {
      throw NuvioDomLimit(
        'a DOM answer may hold at most $_maxAnswer characters',
      );
    }
  }

  /// A list answer, which the channel sends as its JSON: `["a","b"]`.
  _ListAnswer list() => _ListAnswer(this);
}

/// A call's answer of strings, counted as its JSON as each is added.
final class _ListAnswer {
  _ListAnswer(this._call) {
    _call.grow(2);
  }

  final _Call _call;
  final items = <String>[];

  void add(String item) {
    _call
      ..budget.tick(item.length)
      ..grow(nuvioJsonLength(item) + (items.isEmpty ? 0 : 1));
    items.add(item);
  }
}

/// The length of `jsonEncode(text)`, counted without building it, as
/// dart:convert writes it: the two quotes; `"` and `\\` two each; `\b`,
/// `\t`, `\n`, `\f` and `\r` two each, and any other control character
/// six (`\u00XX`); a lone surrogate six (`\uXXXX`); anything else one.
@visibleForTesting
int nuvioJsonLength(String text) {
  var length = 2;
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit < 0x20) {
      length += switch (unit) {
        0x08 || 0x09 || 0x0A || 0x0C || 0x0D => 2,
        _ => 6,
      };
    } else if (unit == 0x22 || unit == 0x5C) {
      length += 2;
    } else if (unit >= 0xD800 && unit <= 0xDFFF) {
      final paired = unit < 0xDC00
          ? i + 1 < text.length && (text.codeUnitAt(i + 1) & 0xFC00) == 0xDC00
          : i > 0 && (text.codeUnitAt(i - 1) & 0xFC00) == 0xD800;
      length += paired ? 1 : 6;
    } else {
      length++;
    }
  }
  return length;
}

/// One parsed page: its index, its elements' ids and its match sets.
final class _Doc {
  _Doc(this.page, this.length, this._maxMatchSets)
    : _maxEntries = kNuvioMatchSetEntriesPerElement * page.elements.length;

  final NuvioPage page;

  /// The length of the HTML it was parsed from.
  final int length;

  final int _maxMatchSets;
  final int _maxEntries;

  Document get document => page.document;

  /// The match sets by selector, least recently used first, and the entries
  /// they hold in all.
  final Map<String, Set<NuvioElement>> _matchSets = {};
  int _entries = 0;

  /// Each element's id, by its place in the page: `n<number>`, or 0 before it
  /// has one. Made at the first id.
  Int32List? _numbers;

  /// The elements with ids, the one numbered `n` at `n - 1`.
  final List<NuvioElement> _numbered = [];

  /// The selectors this page keeps match sets for, least recently used first.
  Iterable<String> get matchSets => _matchSets.keys;

  int get entries => _entries;

  /// [selector]'s match set, now the most recently used, or null when the
  /// page keeps none.
  Set<NuvioElement>? matchSet(String selector) {
    final set = _matchSets.remove(selector);
    if (set != null) _matchSets[selector] = set;
    return set;
  }

  /// Keeps [set] as [selector]'s, the most recently used, and drops the least
  /// recently used sets past the page's limits: the count, and the entries.
  /// A set holds at most the page's elements, under the entries' bound, so
  /// it always fits alone.
  void keepMatchSet(String selector, Set<NuvioElement> set) {
    final old = _matchSets.remove(selector);
    if (old != null) _entries -= old.length;
    _matchSets[selector] = set;
    _entries += set.length;
    while (_matchSets.length > _maxMatchSets || _entries > _maxEntries) {
      _entries -= _matchSets.remove(_matchSets.keys.first)!.length;
    }
  }

  /// [element]'s id, given now if it has none: `n1`, `n2`, … in the order
  /// asked, as v2 gave them.
  String register(NuvioElement element) {
    final numbers = _numbers ??= Int32List(page.elements.length);
    var number = numbers[element.order];
    if (number == 0) {
      _numbered.add(element);
      number = numbers[element.order] = _numbered.length;
    }
    return 'n$number';
  }

  /// The element [id] names, or null when no element has it. An id is `n`
  /// and at most ten digits: a longer text, which a scraper may send, names
  /// nothing, and is never read.
  NuvioElement? lookup(String id) {
    if (id.length < 2 || id.length > 11 || id.codeUnitAt(0) != 0x6E) {
      return null;
    }
    final number = int.tryParse(id.substring(1));
    if (number == null || number < 1 || number > _numbered.length) {
      return null;
    }
    // Only the text an id was given as names it: not `n01` or `n+1`.
    return id == 'n$number' ? _numbered[number - 1] : null;
  }
}

/// A selector package:html cannot be left to match on its own.
///
/// package:html matches right to left and settles each descendant or `~` step
/// on the nearest element that fits it, never trying one further out: HDPod4u's
/// `.page-body > div a` missed every link whose nearest div was not the one
/// under `.page-body`. So any selector with a combinator is split into its
/// compound steps, which package:html does match correctly.
///
/// So is one with jQuery's `:contains(text)`, which cheerio accepts, and so
/// does the Nuvio app's Jsoup that the scrapers are tested against, while
/// package:html rejects the whole selector. It is read as Jsoup reads it:
/// case-insensitive, whitespace collapsed, over the element's own text and its
/// descendants'. The argument may be in double or single quotes or bare -
/// `script:contains(?go=)` is.
final class _SteppedSelector {
  _SteppedSelector(this.alternatives);

  /// `a, b` is two alternatives; each is its steps, joined by combinators.
  final List<List<_Step>> alternatives;

  static const String _marker = ':contains(';

  /// Null for a selector package:html matches correctly as it is: compounds
  /// alone, without `:contains`.
  static _SteppedSelector? parse(String selector) {
    final alternatives = <List<_Step>>[];
    for (final part in _split(selector)) {
      final steps = _steps(part);
      if (steps.isEmpty) return null;
      alternatives.add(steps);
    }
    final stepped =
        selector.contains(_marker) ||
        alternatives.any((steps) => steps.length > 1);
    return stepped ? _SteppedSelector(alternatives) : null;
  }

  /// [selector]'s comma-separated alternatives, ignoring commas in quotes,
  /// brackets and parentheses.
  static List<String> _split(String selector) {
    final parts = <String>[];
    final buffer = StringBuffer();
    var depth = 0;
    String? quote;
    for (var i = 0; i < selector.length; i++) {
      final c = selector[i];
      if (quote != null) {
        buffer.write(c);
        if (c == quote) quote = null;
        continue;
      }
      if (c == '"' || c == "'") {
        quote = c;
      } else if (c == '(' || c == '[') {
        depth++;
      } else if (c == ')' || c == ']') {
        depth--;
      } else if (c == ',' && depth == 0) {
        parts.add(buffer.toString().trim());
        buffer.clear();
        continue;
      }
      buffer.write(c);
    }
    parts.add(buffer.toString().trim());
    return [
      for (final part in parts)
        if (part.isNotEmpty) part,
    ];
  }

  /// One alternative's compound selectors and the combinators between them.
  static List<_Step> _steps(String selector) {
    final steps = <_Step>[];
    final buffer = StringBuffer();
    var depth = 0;
    String? quote;
    var combinator = '';
    var pending = '';

    void flush() {
      if (buffer.isEmpty) return;
      steps.add(_Step.of(combinator, buffer.toString()));
      buffer.clear();
      combinator = '';
    }

    for (var i = 0; i < selector.length; i++) {
      final c = selector[i];
      if (quote != null) {
        buffer.write(c);
        if (c == quote) quote = null;
        continue;
      }
      if (depth == 0 && (c == '>' || c == '+' || c == '~')) {
        flush();
        pending = c;
        continue;
      }
      if (depth == 0 && c.trim().isEmpty) {
        if (buffer.isNotEmpty) {
          flush();
          if (pending.isEmpty) pending = ' ';
        }
        continue;
      }
      if (buffer.isEmpty && steps.isNotEmpty) {
        combinator = pending.isEmpty ? ' ' : pending;
      }
      pending = '';
      if (c == '"' || c == "'") {
        quote = c;
      } else if (c == '(' || c == '[') {
        depth++;
      } else if (c == ')' || c == ']') {
        depth--;
      }
      buffer.write(c);
    }
    flush();
    return steps;
  }
}

final class _Step {
  _Step(this.combinator, this.css, this.texts)
    : _searches = [for (final text in texts) NuvioTextSearch(text)];

  /// Takes the `:contains(...)` pseudo-classes out of one compound selector.
  factory _Step.of(String combinator, String compound) {
    final texts = <String>[];
    final css = StringBuffer();
    var i = 0;
    while (i < compound.length) {
      final at = compound.indexOf(_SteppedSelector._marker, i);
      if (at < 0) {
        css.write(compound.substring(i));
        break;
      }
      css.write(compound.substring(i, at));
      var j = at + _SteppedSelector._marker.length;
      final argument = StringBuffer();
      String? quote;
      var depth = 0;
      while (j < compound.length) {
        final c = compound[j];
        if (quote != null) {
          if (c == quote) {
            quote = null;
          } else {
            argument.write(c);
          }
        } else if (c == '"' || c == "'") {
          quote = c;
        } else if (c == '(') {
          depth++;
          argument.write(c);
        } else if (c == ')') {
          if (depth == 0) break;
          depth--;
          argument.write(c);
        } else {
          argument.write(c);
        }
        j++;
      }
      texts.add(_normalise(argument.toString()));
      i = j + 1;
    }
    final rest = css.toString().trim();
    return _Step(combinator, rest.isEmpty ? '*' : rest, texts);
  }

  /// `''` for the first step, then ` `, `>`, `+` or `~`.
  final String combinator;

  /// What package:html matches: never empty.
  final String css;

  /// Texts the element must contain, normalised.
  final List<String> texts;

  /// A linear search for each of [texts].
  final List<NuvioTextSearch> _searches;

  /// Whether [element]'s text holds each of [texts]. Its text takes time in
  /// its page, so the clock is read first; each search reads the whole text,
  /// so each ticks by its length, the first also weighing the text's
  /// normalising.
  bool accepts(NuvioElement element, NuvioCallBudget budget) {
    if (texts.isEmpty) return true;
    budget.check();
    final text = nuvioNormaliseText(element.text, budget);
    for (final search in _searches) {
      budget.tick(1 + text.length);
      if (!search.isIn(text)) return false;
    }
    return true;
  }

  static String _normalise(String value) => _normaliseWhole(value);
}

final _spaces = RegExp(r'\s+');
final _space = RegExp(r'\s');
final _spaceRun = RegExp(r'\s*');

/// The text size one chunk of [nuvioNormaliseText] takes: 64 Ki code units.
const _normaliseChunk = 1 << 16;

String _normaliseWhole(String value) =>
    value.replaceAll(_spaces, ' ').trim().toLowerCase();

/// [value] with each run of whitespace made one space, trimmed and
/// lower-cased: `:contains`'s normalising, in chunks of [chunk] code units
/// (a test passes smaller ones), ticking by each chunk's length, so a text of
/// 10 Mi ends at the call's cap. A chunk's end moves on, so that it never
/// splits a run of whitespace (each run becomes one space whole) or a
/// surrogate pair (it is lower-cased whole); a character's lower case never
/// reads its neighbours in the Dart VM, so no other edge changes an answer.
/// The answer is [_normaliseWhole]'s.
@visibleForTesting
String nuvioNormaliseText(
  String value,
  NuvioCallBudget budget, {
  int chunk = _normaliseChunk,
}) {
  if (value.length <= chunk) return _normaliseWhole(value);
  final out = StringBuffer();
  var start = 0;
  while (start < value.length) {
    var end = min(start + chunk, value.length);
    if (end < value.length) {
      final before = value.codeUnitAt(end - 1);
      final after = value.codeUnitAt(end);
      if (_space.matchAsPrefix(value, end - 1) != null &&
          _space.matchAsPrefix(value, end) != null) {
        end = _spaceRun.matchAsPrefix(value, end)!.end;
      } else if (before >= 0xD800 &&
          before <= 0xDBFF &&
          after >= 0xDC00 &&
          after <= 0xDFFF) {
        end++;
      }
    }
    budget.tick(end - start);
    out.write(
      value.substring(start, end).replaceAll(_spaces, ' ').toLowerCase(),
    );
    start = end;
  }
  return out.toString().trim();
}
