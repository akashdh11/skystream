import 'package:flutter/rendering.dart'
    show RenderBox, RenderObject, RenderParagraph, RenderProxyBox;
import 'package:flutter/widgets.dart'
    show BuildContext, InlineSpan, SingleChildRenderObjectWidget, Widget;

/// Round a text that may end in dots: as high as the text, which shows the feet
/// of its letters all the same.
///
/// A text that is cut is clipped to its own box. A letter may reach out of that:
/// a g and a y in a line of 1.1, a comma under a letter (Latvian ķ, Romanian ș),
/// the marks of Kannada and Telugu in any line. So such a text has a box half as
/// high again where it is cut, which no height counts. Plain Latin letters stay
/// inside a line of 1.2, and cost nothing here.
class NfLettersFeet extends SingleChildRenderObjectWidget {
  /// Round [child], a text.
  const NfLettersFeet({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLettersFeet();
}

class _RenderLettersFeet extends RenderProxyBox {
  @override
  void performLayout() {
    // Never a box of one size alone: Flutter would then lay out a text that
    // changes by itself, and this would keep the height of the old one.
    final free = constraints.copyWith(maxHeight: double.infinity);
    child!.layout(free, parentUsesSize: true);
    size = constraints.constrain(child!.size);
    if (!_needsRoom(child)) return;
    child!.layout(
      free.copyWith(minHeight: size.height * 1.5),
      parentUsesSize: true,
    );
  }

  /// Whether the text in [box] ends in dots, and may reach out of its last line.
  static bool _needsRoom(RenderBox? box) => switch (box) {
    RenderParagraph() => box.didExceedMaxLines && _reachesOut(box.text),
    RenderProxyBox(:final child) => _needsRoom(child),
    _ => false,
  };

  /// Whether [text] has other letters than plain Latin ones, or lines that are
  /// too low for those.
  static bool _reachesOut(InlineSpan text) {
    if (text.style?.height case final height? when height < 1.2) return true;
    return text
        .toPlainText(includeSemanticsLabels: false)
        .runes
        // But for dashes and quotation marks.
        .any((rune) => rune > 0xFF && (rune < 0x2000 || rune > 0x206F));
  }
}
