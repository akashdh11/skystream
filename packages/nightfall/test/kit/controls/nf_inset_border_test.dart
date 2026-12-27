import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/controls/nf_inset_border.dart';

void main() {
  test('a circle inset 8 dp is the disc of a 32 dp icon button in its 48 dp box, and grows with the box it is given', () {
    const shape = NfInsetBorder(CircleBorder(), horizontal: 8, vertical: 8);
    expect(
      shape.getOuterPath(const Rect.fromLTWH(0, 0, 48, 48)).getBounds(),
      const Rect.fromLTWH(8, 8, 32, 32),
    );
    // The ring and the ink hand the shape a box grown by what they need, and
    // the disc grows with it, concentric.
    expect(
      shape.getOuterPath(const Rect.fromLTWH(-5, -5, 58, 58)).getBounds(),
      const Rect.fromLTWH(3, 3, 42, 42),
    );
  });

  test('a stadium inset 4 dp above and below is the pill of a 40 dp button in its 48 dp box', () {
    const shape = NfInsetBorder(StadiumBorder(), vertical: 4);
    final path = shape.getOuterPath(const Rect.fromLTWH(0, 0, 120, 48));
    expect(path.getBounds(), const Rect.fromLTWH(0, 4, 120, 40));
    // The ends are round, and the margin of the box is outside.
    expect(path.contains(const Offset(20, 24)), isTrue);
    expect(path.contains(const Offset(60, 5)), isTrue);
    expect(path.contains(const Offset(60, 3)), isFalse);
    expect(path.contains(const Offset(1, 5)), isFalse);
    // Grown by 5 dp, the radius grows by 5 as well: 25 for a height of 50.
    final grown = shape.getOuterPath(const Rect.fromLTWH(-5, -5, 130, 58));
    expect(grown.getBounds(), const Rect.fromLTWH(-5, -1, 130, 50));
    expect(grown.contains(const Offset(20, 24)), isTrue);
    expect(grown.contains(const Offset(-4, -0.5)), isFalse);
  });

  test('it is a path to follow and nothing more: it takes no room, and the inner path is the outer one', () {
    const shape = NfInsetBorder(StadiumBorder(), vertical: 4);
    const box = Rect.fromLTWH(0, 0, 120, 48);
    expect(shape.dimensions, EdgeInsets.zero);
    expect(
      shape.getInnerPath(box).getBounds(),
      shape.getOuterPath(box).getBounds(),
    );
    // The same in both text directions.
    expect(
      shape.getOuterPath(box, textDirection: TextDirection.rtl).getBounds(),
      shape.getOuterPath(box, textDirection: TextDirection.ltr).getBounds(),
    );
  });

  test('two shapes are equal when their outline and their insets are', () {
    const a = NfInsetBorder(CircleBorder(), horizontal: 8, vertical: 8);
    expect(a, const NfInsetBorder(CircleBorder(), horizontal: 8, vertical: 8));
    expect(
      a.hashCode,
      const NfInsetBorder(CircleBorder(), horizontal: 8, vertical: 8).hashCode,
    );
    expect(
      a,
      isNot(const NfInsetBorder(CircleBorder(), horizontal: 8, vertical: 4)),
    );
    expect(
      a,
      isNot(const NfInsetBorder(CircleBorder(), horizontal: 4, vertical: 8)),
    );
    expect(
      a,
      isNot(const NfInsetBorder(StadiumBorder(), horizontal: 8, vertical: 8)),
    );
  });

  test('scaled, its insets scale with it', () {
    const shape = NfInsetBorder(CircleBorder(), horizontal: 8, vertical: 4);
    expect(
      shape.scale(2),
      const NfInsetBorder(CircleBorder(), horizontal: 16, vertical: 8),
    );
    expect(shape.scale(0), const NfInsetBorder(CircleBorder()));
  });

  test('insets that differ at the start and the end lie where the text direction puts them: the start is the left in left-to-right and the right in right-to-left (1C Ruling 94)', () {
    final shape = NfInsetBorder.directional(
      const StadiumBorder(),
      const EdgeInsetsDirectional.fromSTEB(6, 6, 1, 6),
    );
    const box = Rect.fromLTWH(0, 0, 61, 60);
    final ltr = shape.getOuterPath(box, textDirection: TextDirection.ltr);
    final rtl = shape.getOuterPath(box, textDirection: TextDirection.rtl);
    expect(ltr.getBounds(), const Rect.fromLTRB(6, 6, 60, 54));
    expect(rtl.getBounds(), const Rect.fromLTRB(1, 6, 55, 54));
    // The item rect is a stadium: the ends are round, and the margin is outside.
    expect(ltr.contains(const Offset(30, 30)), isTrue);
    expect(ltr.contains(const Offset(3, 30)), isFalse);
    expect(rtl.contains(const Offset(58, 30)), isFalse);
    expect(
      shape.getInnerPath(box, textDirection: TextDirection.rtl).getBounds(),
      rtl.getBounds(),
    );
    // Grown by what a focus ring needs, it grows evenly round the same item.
    expect(
      shape
          .getOuterPath(
            const Rect.fromLTRB(-5, -5, 66, 65),
            textDirection: TextDirection.ltr,
          )
          .getBounds(),
      const Rect.fromLTRB(1, 1, 65, 59),
    );
  });

  test('asked for its path with no text direction, insets that differ at the start and the end are a mistake, and equal ones need none', () {
    const box = Rect.fromLTWH(0, 0, 61, 60);
    expect(
      () => NfInsetBorder.directional(
        const StadiumBorder(),
        const EdgeInsetsDirectional.only(start: 6),
      ).getOuterPath(box),
      throwsAssertionError,
    );
    expect(
      NfInsetBorder.directional(
        const StadiumBorder(),
        const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 6),
      ).getOuterPath(box).getBounds(),
      const Rect.fromLTRB(6, 6, 55, 54),
    );
  });

  test('horizontal and vertical insets are directional insets that are the same at both ends', () {
    const a = NfInsetBorder(CircleBorder(), horizontal: 8, vertical: 4);
    final b = NfInsetBorder.directional(
      const CircleBorder(),
      const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 4),
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    // Each side counts: a shape that differs on one only is another.
    for (final other in const [
      EdgeInsetsDirectional.fromSTEB(7, 4, 8, 4),
      EdgeInsetsDirectional.fromSTEB(8, 5, 8, 4),
      EdgeInsetsDirectional.fromSTEB(8, 4, 7, 4),
      EdgeInsetsDirectional.fromSTEB(8, 4, 8, 5),
    ]) {
      expect(
        b,
        isNot(NfInsetBorder.directional(const CircleBorder(), other)),
        reason: '$other',
      );
    }
    // Scaled, directional insets scale with it, each end by itself.
    expect(
      NfInsetBorder.directional(
        const CircleBorder(),
        const EdgeInsetsDirectional.fromSTEB(6, 2, 1, 4),
      ).scale(2),
      NfInsetBorder.directional(
        const CircleBorder(),
        const EdgeInsetsDirectional.fromSTEB(12, 4, 2, 8),
      ),
    );
  });
}
