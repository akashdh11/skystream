@Tags(['nf-golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/goldens.dart';

/// The smallest golden there is: it shows that the goldens are compared where
/// they should be, on ARM Linux, and skip elsewhere.
///
/// A flat 4x4 square is the same on every machine, so it did not matter where
/// its master was drawn. Every other one is drawn on ARM Linux
/// (`tool/goldens.sh`).
void main() {
  testWidgets('golden: the gate compares on ARM Linux', (tester) async {
    await tester.pumpWidget(
      const Center(
        child: RepaintBoundary(
          child: SizedBox(
            width: 4,
            height: 4,
            child: ColoredBox(color: Color(0xFF141414)),
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/golden_gate.png'),
    );
  }, skip: skipGoldens);
}
