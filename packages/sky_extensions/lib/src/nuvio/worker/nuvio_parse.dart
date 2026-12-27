/// A page of a Nuvio run, parsed under the call's budget and indexed
/// (Rulings 2E-27, 2E-31 and 2E-32).
///
/// package:html parses it with a tokenizer and a tree builder of ours:
/// - **Its tokenizer reads the budget.** package:html builds a tag name, a
///   doctype name and a doctype's identifiers one character at a time, by
///   string concatenation, and checks an end tag's name against the whole
///   name so far at every character: quadratic in the name's length (an
///   800,000-character tag name took 60 s). It reads a CDATA section a
///   character at a time into a list, in one step, with a parse error per
///   NUL (on the low budget, a 4 Mi section of NULs peaked at 320 MiB over
///   the page itself, a plain page of as many characters at 66). The
///   tokenizer here reads such a name or section in runs, and ticks by their
///   length and once per token.
/// - **Its walks read the budget.** The stack of open elements and the list
///   of active formatting elements tick at every entry read, so every walk
///   package:html makes over them ends at the call's cap: the scope checks,
///   whose cost grows with the page's depth (100,000 nested `<div>` took
///   209 s), the formatting elements' reconstruction, the adoption agency.
///   Foster parenting, which searches the foster parent's children, ticks by
///   their count.
/// - **It counts the elements made**, each once, when it first enters the
///   stack of open elements, and stops past the run's element budget.
/// - **Its elements are [NuvioElement]s**, which carry their place in the
///   page, and whose children move to a new parent in one pass:
///   package:html's `reparentChildren` searched them from the start for each
///   child, so the adoption agency was quadratic in the furthest block's
///   children (80,000 took 3.7 s).
/// - **It keeps no parse error.** Nothing reads them, and a hostile page
///   makes one per tag.
///
/// Once the page is parsed, one pass in document order numbers its elements
/// and sets each one's place among its siblings: the index NuvioDom's
/// selectors and relations read.
library;

import 'dart:collection';

import 'package:html/dom.dart' show Document, Element, Node;
import 'package:html/parser.dart' show HtmlParser;
// ignore: implementation_imports, tokens no public library of html 0.15.7 exports: the end tag name states test the open tag (open is TagToken) and read its name, and a CDATA section's text is queued as package:html's own CharactersToken; pinned at html 0.15.7, and the parse tests' fuzz holds the trees to html_parser.parse's.
import 'package:html/src/token.dart' show CharactersToken, TagToken;
// ignore: implementation_imports, the tokenizer HtmlParser takes as its input, metered here; pinned at html 0.15.7, and the parse tests' fuzz holds its trees to html_parser.parse's.
import 'package:html/src/tokenizer.dart' show HtmlTokenizer;
// ignore: implementation_imports, the tree builder HtmlParser takes as its tree, metered here; pinned at html 0.15.7, and the DOM tests hold its answers.
import 'package:html/src/treebuilder.dart'
    show ActiveFormattingElements, TreeBuilder;

import 'nuvio_call_budget.dart';

/// [html] parsed as package:html's `parse(html)` parses it, under [budget],
/// and indexed. It throws [tooMany]'s error once the parse has made more than
/// [maxElements] elements, and [budget]'s past the call's cap.
NuvioPage parseNuvioPage(
  String html, {
  required NuvioCallBudget budget,
  required int maxElements,
  required Exception Function() tooMany,
}) {
  final tree = _MeteredTree(budget, maxElements, tooMany);
  final document = _QuietParser(
    _MeteredTokenizer(html, budget),
    tree: tree,
    budget: budget,
  ).parse();
  return NuvioPage._(document, _index(document, budget), tree.elements);
}

/// A parsed page: its document, and its elements in document order.
final class NuvioPage {
  NuvioPage._(this.document, this.elements, this.elementCount);

  final Document document;

  /// Every element of [document], in document order: the one at place `i` has
  /// [NuvioElement.order] `i`.
  final List<NuvioElement> elements;

  /// The elements the parse made, which a run's element budget counts. It is
  /// at least as many as [elements]: an element the parse moved out of the
  /// page still counted.
  final int elementCount;
}

/// An element of a Nuvio page: package:html's, with its place in the page.
///
/// The index sets the place once the parse is done, and the page never
/// changes after: no channel edits it.
final class NuvioElement extends Element {
  NuvioElement._(super.localName, this._namespaceUri) : super.tag();

  final String? _namespaceUri;

  @override
  String? get namespaceUri => _namespaceUri;

  /// Whether the parse has counted it.
  bool _counted = false;

  /// Its place in document order among the page's elements.
  int order = -1;

  /// The [order] of the last element inside it: its own when it holds none.
  /// The elements inside it are those whose order is above its own and at
  /// most this.
  int last = -1;

  /// Its place among its parent node's element children.
  int elementIndex = -1;

  /// Its place among all its parent node's children, text and comments
  /// included, as package:html's `:nth-child` counts.
  int nodeIndex = -1;

  /// Its parent node's element children just before and just after it: its
  /// `previousElementSibling` and `nextElementSibling`, read in constant
  /// time, where package:html searches the parent's children.
  NuvioElement? previousElement;
  NuvioElement? nextElement;

  /// package:html's move of every child to [newParent], with its answer, in
  /// one pass: package:html's removes each child from here with a search
  /// from the first.
  @override
  void reparentChildren(Node newParent) {
    final children = nodes.toList(growable: false);
    nodes.clear();
    newParent.nodes.addAll(children);
  }

  /// package:html's copy, as an element of the page.
  @override
  NuvioElement clone(bool deep) {
    final copy = NuvioElement._(localName, namespaceUri)
      ..attributes = LinkedHashMap.from(attributes);
    if (deep) {
      for (final child in nodes) {
        copy.append(child.clone(true));
      }
    }
    return copy;
  }
}

/// package:html's tokenizer, with its quadratic states made linear and
/// metered. It is built with the options `html_parser.parse` gives its own,
/// so nothing else about the parse changes, and every delimiter, NUL and end
/// of input stays package:html's: a state reads the run of name characters
/// before the next delimiter in one go, and hands the delimiter back to
/// package:html's own state.
///
/// Its audit of package:html 0.15.7's `tokenizer.dart`:
/// - **Quadratic, made linear here:** the tag name state (end tags too), the
///   doctype name state, the four doctype identifier states (public and
///   system, double and single quoted), and the four end tag name states
///   (RCDATA, RAWTEXT, script data, script data escaped), where a private
///   check rebuilds and lower-cases the name so far at every character.
/// - **Linear but per character, read in runs here:** the CDATA section
///   state, which reads the whole section a character at a time into a
///   list, in one step, and queues a parse error token per NUL (Ruling
///   2E-59).
/// - **Linear already:** attribute names and values (string buffers, and
///   runs for the letters of a name), the comment, bogus comment and data
///   states (one `charsUntil` run per token), and entities (a trie walk of
///   at most the longest entity's length, and a numeric entity's digits in
///   one list).
final class _MeteredTokenizer extends HtmlTokenizer {
  _MeteredTokenizer(super.doc, this._budget)
    : super(
        parseMeta: true,
        lowercaseElementName: true,
        lowercaseAttrName: true,
        generateSpans: false,
      );

  final NuvioCallBudget _budget;

  /// The characters of the name package:html's check is on, since the end
  /// tag's `</` and first letter.
  int _endNameLength = 0;

  /// package:html's `isWhitespace` characters: tab, line feed, form feed,
  /// carriage return and space. A test holds the set to `isWhitespaceCC`.
  static const _space = [0x09, 0x0A, 0x0C, 0x0D, 0x20];
  static const _nul = 0;

  static final _tagNameStops = {
    ..._space,
    0x2F, // /
    0x3E, // >
    _nul,
  };
  static final _doctypeNameStops = {..._space, 0x3E, _nul};
  static final _doubleQuotedStops = {0x22, 0x3E, _nul};
  static final _singleQuotedStops = {0x27, 0x3E, _nul};
  static const _bracket = 0x5D;
  static const _greaterThan = 0x3E;
  static final _cdataStops = {_bracket, _nul};
  static final _brackets = {_bracket};
  static final _nuls = {_nul};

  /// One tick per token.
  @override
  bool moveNext() {
    _budget.tick();
    return super.moveNext();
  }

  /// The characters up to the next one of [stops], and the U+FFFD that each
  /// NUL among them becomes, as package:html's states would build them: one
  /// at a time, with each NUL's parse error, which the parser here drops
  /// after a tick. Null when the next character is a stop other than NUL.
  /// Ticks by what it reads.
  String? _run(Set<int> stops) {
    StringBuffer? out;
    while (true) {
      final run = stream.charsUntil(stops);
      if (run.isNotEmpty) {
        _budget.tick(run.length);
        (out ??= StringBuffer()).write(run);
      }
      if (stream.peekCodeUnit() != _nul) return out?.toString();
      stream.char();
      _budget.tick();
      (out ??= StringBuffer()).write('\uFFFD');
    }
  }

  @override
  bool tagNameState() {
    final run = _run(_tagNameStops);
    if (run == null) return super.tagNameState();
    currentTagToken.name = '${currentTagToken.name}$run';
    return true;
  }

  @override
  bool doctypeNameState() {
    final run = _run(_doctypeNameStops);
    if (run == null) return super.doctypeNameState();
    currentDoctypeToken.name = '${currentDoctypeToken.name}$run';
    return true;
  }

  @override
  bool doctypePublicIdentifierDoubleQuotedState() {
    final run = _run(_doubleQuotedStops);
    if (run == null) return super.doctypePublicIdentifierDoubleQuotedState();
    currentDoctypeToken.publicId = '${currentDoctypeToken.publicId}$run';
    return true;
  }

  @override
  bool doctypePublicIdentifierSingleQuotedState() {
    final run = _run(_singleQuotedStops);
    if (run == null) return super.doctypePublicIdentifierSingleQuotedState();
    currentDoctypeToken.publicId = '${currentDoctypeToken.publicId}$run';
    return true;
  }

  @override
  bool doctypeSystemIdentifierDoubleQuotedState() {
    final run = _run(_doubleQuotedStops);
    if (run == null) return super.doctypeSystemIdentifierDoubleQuotedState();
    currentDoctypeToken.systemId = '${currentDoctypeToken.systemId}$run';
    return true;
  }

  @override
  bool doctypeSystemIdentifierSingleQuotedState() {
    final run = _run(_singleQuotedStops);
    if (run == null) return super.doctypeSystemIdentifierSingleQuotedState();
    currentDoctypeToken.systemId = '${currentDoctypeToken.systemId}$run';
    return true;
  }

  /// package:html's CDATA section, read a run at a time (Ruling 2E-59).
  /// package:html reads the section a character at a time into a list, in
  /// one step, and queues a parse error token for each NUL. Here each run up
  /// to the next `]` or NUL is read at once and ticks by its length, a run of
  /// NULs becomes as many U+FFFD as package:html's does, and the section ends
  /// where package:html's ends it: at a `>` after two or more `]`, the `]`s
  /// before the last two kept as text, or at the end of the input. The text
  /// is one `CharactersToken`, as package:html's, or none when it is empty;
  /// with no spans, package:html's private `_addToken` only queues a token,
  /// as this does. The NULs' parse errors are not queued: the parser here
  /// drops every parse error, after a tick, so the tree is the same, and the
  /// NULs tick here instead.
  @override
  bool cdataSectionState() {
    assert(!generateSpans);
    final text = StringBuffer();
    while (true) {
      final run = stream.charsUntil(_cdataStops);
      _budget.tick(1 + run.length);
      text.write(run);
      final next = stream.peekCodeUnit();
      if (next == null) break;
      if (next == _nul) {
        final nuls = stream.charsUntil(_nuls, true).length;
        _budget.tick(nuls);
        text.write('\uFFFD' * nuls);
        continue;
      }
      final brackets = stream.charsUntil(_brackets, true);
      _budget.tick(brackets.length);
      if (brackets.length >= 2 && stream.peekCodeUnit() == _greaterThan) {
        stream.char();
        text.write(brackets.substring(2));
        break;
      }
      text.write(brackets);
    }
    if (text.isNotEmpty) tokenQueue.add(CharactersToken(text.toString()));
    state = dataState;
    return true;
  }

  // The four end tag name states each ask a private check whether the name
  // so far is the open tag's, which rebuilds the name so far at every
  // character. The name so far is letters, so it can be the open tag's only
  // while it is no longer than that tag's name once lower-cased (at most
  // three times its length); past that, the state runs with no open tag,
  // which makes the check false at once, and does what package:html's does
  // when the check is false: write the letter, or give the name up as text.

  @override
  bool rcdataEndTagOpenState() {
    _endNameLength = 1;
    return super.rcdataEndTagOpenState();
  }

  @override
  bool rawtextEndTagOpenState() {
    _endNameLength = 1;
    return super.rawtextEndTagOpenState();
  }

  @override
  bool scriptDataEndTagOpenState() {
    _endNameLength = 1;
    return super.scriptDataEndTagOpenState();
  }

  @override
  bool scriptDataEscapedEndTagOpenState() {
    _endNameLength = 1;
    return super.scriptDataEscapedEndTagOpenState();
  }

  @override
  bool rcdataEndTagNameState() => _endTagName(super.rcdataEndTagNameState);

  @override
  bool rawtextEndTagNameState() => _endTagName(super.rawtextEndTagNameState);

  @override
  bool scriptDataEndTagNameState() =>
      _endTagName(super.scriptDataEndTagNameState);

  @override
  bool scriptDataEscapedEndTagNameState() =>
      _endTagName(super.scriptDataEscapedEndTagNameState);

  bool _endTagName(bool Function() state) {
    _budget.tick();
    final open = currentToken;
    final tooLong =
        open is TagToken && _endNameLength > 3 * (open.name?.length ?? 0);
    _endNameLength++;
    if (!tooLong) return state();
    currentToken = null;
    try {
      return state();
    } finally {
      currentToken = open;
    }
  }
}

/// package:html's parser, keeping no parse error.
final class _QuietParser extends HtmlParser {
  _QuietParser(
    HtmlTokenizer super.input, {
    required super.tree,
    required this._budget,
  });

  final NuvioCallBudget _budget;

  /// Each error is a token's: it ticks, and is dropped.
  @override
  void parseError(span, String errorcode, [datavars]) => _budget.tick();
}

/// package:html's tree builder, whose lists read the budget, whose elements
/// are [NuvioElement]s, and which counts them.
final class _MeteredTree extends TreeBuilder {
  _MeteredTree(this._budget, this._maxElements, this._tooMany) : super(true);

  final NuvioCallBudget _budget;
  final int _maxElements;
  final Exception Function() _tooMany;

  /// The elements the parse has made: a new element, a copy the adoption
  /// agency makes, a reconstructed formatting element.
  int elements = 0;

  late final _stack = _MeteredStack(this);
  late final _formatting = _MeteredFormatting(_budget);

  @override
  List<Element> get openElements => _stack;

  @override
  ActiveFormattingElements get activeFormattingElements => _formatting;

  @override
  void reset() {
    elements = 0;
    super.reset();
  }

  /// package:html's element, made a [NuvioElement].
  @override
  Element createElement(token) {
    final namespace = token.namespace ?? defaultNamespace;
    return NuvioElement._(token.name, namespace == '' ? null : namespace)
      ..attributes = token.data
      ..sourceSpan = token.span;
  }

  @override
  Element insertElementNormal(token) {
    final element = createElement(token);
    openElements.last.nodes.add(element);
    openElements.add(element);
    return element;
  }

  /// The insertion that follows searches the foster parent's children: as
  /// much work as they are many.
  @override
  List<Node?> getTableMisnestedNodePosition() {
    final position = super.getTableMisnestedNodePosition();
    _budget.tick(position.first?.nodes.length ?? 0);
    return position;
  }

  /// Counts [element] when it first enters the stack: its copy of its
  /// attributes is work too.
  void _count(Element element) {
    if (element is NuvioElement) {
      if (element._counted) return;
      element._counted = true;
    }
    _budget.tick(1 + element.attributes.length);
    if (++elements > _maxElements) throw _tooMany();
  }
}

/// The stack of open elements. It ticks at each entry read, so each walk
/// over it ticks once per element it passes, and reads the clock where the
/// adoption agency moves an element (Ruling 2E-43):
/// - at `[]=`, where the element replaced is the one whose children the
///   agency searches next for the element it moves: it ticks by them;
/// - at [insert], where the agency's copy enters holding the children it
///   has just moved: it ticks by those.
///
/// So between two reads, the agency does at most one such search and one
/// move, package:html's own steps, each at most the page's nodes.
final class _MeteredStack extends ListBase<Element> {
  _MeteredStack(this._tree);

  final _MeteredTree _tree;
  final _elements = <Element>[];

  @override
  int get length => _elements.length;

  @override
  set length(int length) => _elements.length = length;

  @override
  Element operator [](int index) {
    _tree._budget.tick();
    return _elements[index];
  }

  @override
  void operator []=(int index, Element element) {
    _tree._budget
      ..tick(_elements[index].nodes.length)
      ..check();
    _tree._count(element);
    _elements[index] = element;
  }

  @override
  void add(Element element) {
    _tree._count(element);
    _elements.add(element);
  }

  @override
  Element removeLast() => _elements.removeLast();

  @override
  void insert(int index, Element element) {
    _tree._budget
      ..tick(element.nodes.length)
      ..check();
    _tree._count(element);
    _elements.insert(index, element);
  }

  @override
  bool remove(Object? element) {
    _tree._budget.tick(_elements.length);
    return _elements.remove(element);
  }

  @override
  void clear() => _elements.clear();
}

/// The list of active formatting elements. It ticks at each entry read, by
/// its length for a walk it makes itself, and reads the clock where the
/// adoption agency or the reconstruction puts an element in; at [insert],
/// the agency's copy, holding the children just moved, ticks by them.
final class _MeteredFormatting extends ActiveFormattingElements {
  _MeteredFormatting(this._budget);

  final NuvioCallBudget _budget;

  @override
  Element? operator [](int index) {
    _budget.tick();
    return super[index];
  }

  @override
  void operator []=(int index, Element? element) {
    _budget.check();
    super[index] = element;
  }

  @override
  Iterator<Element?> get iterator {
    _budget.tick(length);
    return super.iterator;
  }

  @override
  bool remove(Object? element) {
    _budget.tick(length);
    return super.remove(element);
  }

  @override
  void insert(int index, Element? element) {
    _budget
      ..tick(element?.nodes.length ?? 0)
      ..check();
    super.insert(index, element);
  }
}

/// [document]'s elements in document order, each given its place: one pass,
/// with a stack of its own, so a deep page takes no deep recursion.
List<NuvioElement> _index(Document document, NuvioCallBudget budget) {
  final elements = <NuvioElement>[];
  final pending = <Node>[document];
  while (pending.isNotEmpty) {
    final node = pending.removeLast();
    if (node is NuvioElement) {
      node
        ..order = elements.length
        ..last = elements.length;
      elements.add(node);
    } else if (node is Element) {
      // Every element of the page is the tree builder's.
      throw StateError('an element package:html made on its own');
    }
    final children = node.nodes;
    budget.tick(1 + children.length);
    NuvioElement? previous;
    var elementIndex = 0;
    for (var i = 0; i < children.length; i++) {
      final child = children[i];
      if (child is! NuvioElement) continue;
      child
        ..nodeIndex = i
        ..elementIndex = elementIndex++
        ..previousElement = previous;
      previous?.nextElement = child;
      previous = child;
    }
    for (var i = children.length - 1; i >= 0; i--) {
      final child = children[i];
      if (child is Element) pending.add(child);
    }
  }
  // Each element comes after its parent, so walking back gives each its last
  // before its parent reads it.
  for (var i = elements.length - 1; i > 0; i--) {
    budget.tick();
    final element = elements[i];
    final parent = element.parentNode;
    if (parent is NuvioElement && element.last > parent.last) {
      parent.last = element.last;
    }
  }
  return elements;
}
