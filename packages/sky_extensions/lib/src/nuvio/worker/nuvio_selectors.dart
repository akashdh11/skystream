/// package:html's selector matching, under a call's budget and over a page's
/// index (Ruling 2E-31).
///
/// The answers are package:html 0.15.7's (`querySelectorAll`, `matches`),
/// step for step: a selector is read right to left, and a descendant or `~`
/// step settles on the nearest element that fits it. What changed:
/// - **The walk is driven here**, element by element in document order over
///   the page's list of them, with no recursion, where package:html recursed
///   once per level. It ticks the call's budget per element, per selector of
///   a group, per simple selector and per combinator step. A class or an
///   attribute ticks by the length of the value it reads, `:empty` by the
///   children, `:blank` by the children and every character of its text
///   children, which it reads, and `:lang`, which walks the ancestors, reads
///   the clock (Ruling 2E-43).
/// - **Siblings come from the page's index**: the `+` and `~` combinators,
///   `:first-child`, `:last-child`, `:only-child` and `:nth-child(n)` (the
///   kin 0.15.7 knows), where package:html searches the parent's children at
///   every step (80,000 `<li>` and `li:first-child` took 3.9 s).
/// - **`[attr*=…]`** searches in linear time, as `:contains` does.
/// - **Everything else** (tags, classes, ids, the other attribute operators,
///   `:not`, `:lang`, `:root`, `:empty`, …) is package:html's own code, each
///   simple selector tested alone through its visitors, and polled.
library;

import 'package:csslib/parser.dart' show Message, TokenKind, parseSelectorGroup;
import 'package:csslib/visitor.dart'
    show
        AttributeSelector,
        ClassSelector,
        LiteralTerm,
        PseudoClassFunctionSelector,
        PseudoClassSelector,
        Selector,
        SelectorGroup,
        SimpleSelectorSequence;
import 'package:html/dom.dart' show Text;
// ignore: implementation_imports, package:html's selector visitors, whose answers the port keeps; pinned at html 0.15.7, and the DOM tests hold them.
import 'package:html/src/query_selector.dart' show SelectorEvaluator;

import 'nuvio_call_budget.dart';
import 'nuvio_parse.dart';

/// A selector read as package:html reads it, ready to match: each selector
/// of its group as its simple selectors, right to left.
final class NuvioSelector {
  NuvioSelector._(this._selectors);

  /// [css] read once, as package:html reads it: csslib's `parseSelectorGroup`.
  /// It throws a [FormatException] where package:html did.
  factory NuvioSelector.parse(String css) {
    final errors = <Message>[];
    final group = parseSelectorGroup(css, errors: errors);
    if (group == null || errors.isNotEmpty) {
      // package:html's error, without the selector's text.
      throw const FormatException('not a valid selector');
    }
    return NuvioSelector._([
      for (final selector in group.selectors)
        (
          selector,
          [
            for (final sequence in selector.simpleSelectorSequences.reversed)
              _Part(sequence),
          ],
        ),
    ]);
  }

  /// Each selector of the group, with its parts, right to left.
  final List<(Selector, List<_Part>)> _selectors;
}

/// One simple selector of a selector, with the combinator csslib put before
/// it, and itself as a group of its own, which package:html's visitors test
/// alone.
final class _Part {
  _Part(SimpleSelectorSequence sequence)
    : combinator = sequence.combinator,
      alone = SelectorGroup([
        Selector([
          SimpleSelectorSequence(sequence.simpleSelector, sequence.span),
        ], sequence.span),
      ], sequence.span);

  final int combinator;
  final SelectorGroup alone;
}

/// package:html's matcher, over a page's index and under a call's budget.
///
/// package:html's visitors keep the element under test in a field of their
/// own. [_simple] sets it through `matches`, with a group of one simple
/// selector, and keeps it here too, for the visitors this class answers.
final class NuvioSelectorMatcher extends SelectorEvaluator {
  NuvioSelectorMatcher(this._budget);

  final NuvioCallBudget _budget;

  /// The element package:html's visitors are testing.
  NuvioElement? _current;

  /// Each `[attr*=…]`'s search, made once a call.
  final _searches = Map<AttributeSelector, NuvioTextSearch>.identity();

  /// Every element of [page] that [selector] matches, in document order:
  /// package:html's `querySelectorAll` from [root], its descendants, or from
  /// the document when it is null.
  List<NuvioElement> selectAll(
    NuvioPage page,
    NuvioElement? root,
    NuvioSelector selector,
  ) {
    final elements = page.elements;
    final last = root == null ? elements.length - 1 : root.last;
    return [
      for (var i = root == null ? 0 : root.order + 1; i <= last; i++)
        if (matchesSelector(elements[i], selector)) elements[i],
    ];
  }

  /// Whether [element] matches [selector]: package:html's `matches`, its
  /// group's selectors tried in order.
  bool matchesSelector(NuvioElement element, NuvioSelector selector) {
    for (final (node, parts) in selector._selectors) {
      _budget.tick();
      if (_matches(element, node, parts)) return true;
    }
    return false;
  }

  /// package:html's `visitSelector`, step for step, with the index's
  /// siblings.
  bool _matches(NuvioElement element, Selector node, List<_Part> parts) {
    NuvioElement? at = element;
    var result = true;
    int? combinator;
    for (final part in parts) {
      if (combinator == null) {
        result = _simple(part, at!);
      } else {
        if (combinator == TokenKind.COMBINATOR_DESCENDANT) {
          do {
            _budget.tick();
            at = at!.parent as NuvioElement?;
          } while (at != null && !_simple(part, at));
          if (at == null) result = false;
        } else if (combinator == TokenKind.COMBINATOR_TILDE) {
          do {
            _budget.tick();
            at = at!.previousElement;
          } while (at != null && !_simple(part, at));
          if (at == null) result = false;
        }
        combinator = null;
      }
      if (!result) break;
      switch (part.combinator) {
        case TokenKind.COMBINATOR_PLUS:
          at = at!.previousElement;
        case TokenKind.COMBINATOR_GREATER:
          at = at!.parent as NuvioElement?;
        case TokenKind.COMBINATOR_DESCENDANT:
        case TokenKind.COMBINATOR_TILDE:
          combinator = part.combinator;
        case TokenKind.COMBINATOR_NONE:
          break;
        default:
          throw FormatException("'$node' is not a valid selector");
      }
      if (at == null) {
        result = false;
        break;
      }
    }
    return result;
  }

  /// Whether [element] matches [part]'s simple selector alone, through
  /// package:html's visitors.
  bool _simple(_Part part, NuvioElement element) {
    _budget.tick();
    _current = element;
    return matches(element, part.alone);
  }

  /// The sibling pseudo-classes from the index; `:empty`, which reads each
  /// child, ticks by the children, and `:blank`, which reads each character
  /// of each text child too, by those as well; the rest package:html's.
  @override
  bool visitPseudoClassSelector(PseudoClassSelector node) {
    final element = _current!;
    switch (node.name) {
      case 'first-child':
        return element.previousElement == null;
      case 'last-child':
        return element.nextElement == null;
      case 'only-child':
        return element.previousElement == null && element.nextElement == null;
      case 'empty':
        _budget.tick(element.nodes.length);
      case 'blank':
        var work = element.nodes.length;
        for (final child in element.nodes) {
          if (child is Text) work += child.data.length;
        }
        _budget.tick(work);
    }
    return super.visitPseudoClassSelector(node);
  }

  /// `:nth-child(n)` from the index, as package:html answers it: the
  /// element's place among all its parent node's children, counting from 0;
  /// `:lang`, which walks the ancestors, reads the clock; the rest
  /// package:html's.
  @override
  bool visitPseudoClassFunctionSelector(PseudoClassFunctionSelector node) {
    switch (node.name) {
      case 'nth-child':
        final expressions = node.expression.expressions;
        if (expressions.length == 1 && expressions[0] is LiteralTerm) {
          final value = (expressions[0] as LiteralTerm).value;
          if (value is! num) return false;
          final element = _current!;
          return element.parentNode != null &&
              value > 0 &&
              element.nodeIndex == value;
        }
      case 'lang':
        _budget.check();
    }
    return super.visitPseudoClassFunctionSelector(node);
  }

  /// A class is read from the attribute, split: work as long as it is.
  @override
  bool visitClassSelector(ClassSelector node) {
    _budget.tick(_current!.attributes['class']?.length ?? 0);
    return super.visitClassSelector(node);
  }

  /// `[attr*=…]` through a linear search, with package:html's answer; every
  /// operator ticks by the value's length, which it reads.
  @override
  bool visitAttributeSelector(AttributeSelector node) {
    final value = _current!.attributes[node.name.toLowerCase()];
    _budget.tick(value?.length ?? 0);
    if (node.operatorKind != TokenKind.SUBSTRING_MATCH) {
      return super.visitAttributeSelector(node);
    }
    if (value == null) return false;
    return _searches
        .putIfAbsent(node, () => NuvioTextSearch('${node.value}'))
        .isIn(value);
  }
}

/// A search for [needle] in a text, in time linear in the two (Knuth, Morris
/// and Pratt): whether `text.contains(needle)`, which takes time in the
/// product of their lengths on a near miss at every place.
final class NuvioTextSearch {
  NuvioTextSearch(this.needle) : _fallback = _fallbackOf(needle);

  final String needle;

  /// For each length of a partial match, the length of the longest proper
  /// prefix of [needle] that is also a suffix of that match.
  final List<int> _fallback;

  static List<int> _fallbackOf(String needle) {
    final fallback = List<int>.filled(needle.length, 0);
    var matched = 0;
    for (var i = 1; i < needle.length; i++) {
      final unit = needle.codeUnitAt(i);
      while (matched > 0 && unit != needle.codeUnitAt(matched)) {
        matched = fallback[matched - 1];
      }
      if (unit == needle.codeUnitAt(matched)) matched++;
      fallback[i] = matched;
    }
    return fallback;
  }

  /// Whether [text] holds [needle], code unit for code unit.
  bool isIn(String text) {
    if (needle.isEmpty) return true;
    var matched = 0;
    for (var i = 0; i < text.length; i++) {
      final unit = text.codeUnitAt(i);
      while (matched > 0 && unit != needle.codeUnitAt(matched)) {
        matched = _fallback[matched - 1];
      }
      if (unit == needle.codeUnitAt(matched)) matched++;
      if (matched == needle.length) return true;
    }
    return false;
  }
}
