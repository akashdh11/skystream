import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

class _Fixed implements TvTextEntry {
  const _Fixed(this.value);

  final String value;

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async => value;
}

void main() {
  testWidgets(
    'a scope hands its entry to descendants; without one there is none',
    (tester) async {
      TvTextEntry? inside, outside;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              TvTextEntryScope(
                entry: const _Fixed('abc'),
                child: Builder(
                  builder: (c) {
                    inside = TvTextEntry.maybeOf(c);
                    return const SizedBox();
                  },
                ),
              ),
              Builder(
                builder: (c) {
                  outside = TvTextEntry.maybeOf(c);
                  return const SizedBox();
                },
              ),
            ],
          ),
        ),
      );
      expect([inside, outside], [isA<_Fixed>(), isNull]);
    },
  );

  // The tests below pin what the brief states in prose and the one above
  // leaves open: that the scope is an InheritedWidget with a constant
  // constructor.

  testWidgets('the nearest scope wins', (tester) async {
    const outer = _Fixed('outer');
    const inner = _Fixed('inner');
    TvTextEntry? beside, within;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: TvTextEntryScope(
          entry: outer,
          child: Column(
            children: [
              Builder(
                builder: (c) {
                  beside = TvTextEntry.maybeOf(c);
                  return const SizedBox();
                },
              ),
              TvTextEntryScope(
                entry: inner,
                child: Builder(
                  builder: (c) {
                    within = TvTextEntry.maybeOf(c);
                    return const SizedBox();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(beside, same(outer));
    expect(within, same(inner));
  });

  testWidgets('a widget that asked rebuilds for a new entry, and not for the '
      'same one again', (tester) async {
    const first = _Fixed('first');
    const second = _Fixed('second');
    final seen = <TvTextEntry?>[];
    // One widget, handed to every pump: only a change the scope reports can
    // rebuild it.
    final asker = Builder(
      builder: (c) {
        seen.add(TvTextEntry.maybeOf(c));
        return const SizedBox();
      },
    );
    Widget pumped(TvTextEntry entry) => Directionality(
      textDirection: TextDirection.ltr,
      child: TvTextEntryScope(entry: entry, child: asker),
    );

    await tester.pumpWidget(pumped(first));
    expect(seen, [same(first)]);
    await tester.pumpWidget(pumped(first));
    expect(seen, [same(first)], reason: 'the same entry is not a change');
    await tester.pumpWidget(pumped(second));
    expect(seen, [same(first), same(second)]);
  });

  testWidgets('a scope is a constant that takes a key', (tester) async {
    const scope = TvTextEntryScope(
      key: ValueKey('scope'),
      entry: _Fixed('abc'),
      child: SizedBox(),
    );
    expect(scope, isA<InheritedWidget>());
    await tester.pumpWidget(
      const Directionality(textDirection: TextDirection.ltr, child: scope),
    );
    expect(find.byKey(const ValueKey('scope')), findsOneWidget);
  });
}
