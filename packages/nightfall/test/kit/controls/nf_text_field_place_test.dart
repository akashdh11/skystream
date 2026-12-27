import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

/// A page keeps what it is scrolled to under its `PageStorageKey`. A field in it
/// scrolls its own text, and has no key: it takes the page's place for its own as
/// it comes, unless it keeps none, and writes over it.
void main() {
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets('a page with a field in it stands where it stood each time it comes back: '
        '${preset.name}', (tester) async {
      final shown = ValueNotifier(true);
      final text = TextEditingController();
      addTearDown(shown.dispose);
      addTearDown(text.dispose);
      await pumpKit(
        tester,
        PageStorage(
          bucket: PageStorageBucket(),
          child: ValueListenableBuilder(
            valueListenable: shown,
            builder: (context, isShown, _) => !isShown
                ? const SizedBox.expand()
                : CustomScrollView(
                    key: const PageStorageKey<String>('page'),
                    slivers: [
                      PinnedHeaderSliver(
                        child: NfTextField(controller: text, stopId: 'field'),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 4000)),
                    ],
                  ),
          ),
        ),
        preset: preset,
      );
      ScrollPosition page() => tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .firstWhere((one) => one.position.axis == Axis.vertical)
          .position;
      page().jumpTo(300);
      await tester.pump();
      for (final time in ['first', 'second']) {
        shown.value = false;
        await tester.pumpAndSettle();
        expect(find.byType(NfTextField), findsNothing);
        shown.value = true;
        await tester.pumpAndSettle();
        expect(page().pixels, 300, reason: time);
      }
    });
  }
}
