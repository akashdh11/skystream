// The dot on Settings while an extension waits for the person (plan 6C-12,
// R13), or a debrid code that its service refuses (6G-R16), in each chrome of the
// real shell: there while something waits and gone after, called by its name,
// silent by itself, and the bars built again only when it comes or goes.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfBottomPill, NfTopPill, NfTvRail;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProvider;
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/extensions/extension_attention.dart';

import '../../support/builds.dart';
import '../../support/pump_router_app.dart';

/// A count the test sets.
final class _Waits extends ExtensionAttention {
  @override
  Map<ExtensionSystem, int> build() => const {};

  void put(int count) =>
      state = count == 0 ? const {} : {ExtensionSystem.skystream: count};
}

/// How debrid stands, as the test says.
final class _Debrid extends DebridStandingNotifier {
  @override
  DebridStanding build() => const DebridOff();

  void say(DebridStanding standing) => state = standing;
}

void main() {
  for (final (preset, bars) in [
    (FormFactorPreset.phonePortrait, NfBottomPill),
    (FormFactorPreset.phoneLandscape, NfTopPill),
    (FormFactorPreset.desktop, NfTopPill),
    (FormFactorPreset.tv, NfTvRail),
  ]) {
    testWidgets('it comes, stays and goes, and the bars are built for that '
        'alone: ${preset.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpRouterApp(
        tester,
        preset: preset,
        overrides: [
          extensionAttentionProvider.overrideWith(_Waits.new),
          debridStandingProvider.overrideWith(_Debrid.new),
        ],
      );
      final waits =
          app.container.read(extensionAttentionProvider.notifier) as _Waits;
      final dot = find.descendant(
        of: find.byType(bars),
        // The kit keeps its dot to itself.
        matching: find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == 'NfBadgeDot',
        ),
      );
      expect(find.byType(bars), findsOneWidget);
      expect(dot, findsNothing);
      expect(find.bySemanticsLabel('Settings'), findsOneWidget);

      waits.put(2);
      await tester.pumpAndSettle();
      expect(dot, findsOneWidget);
      expect(
        find.bySemanticsLabel('Settings, needs attention'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Settings'), findsNothing);

      final built = await builtBy(tester, () async => waits.put(3));
      expect(
        // Riverpod's own, by which it tells a frame of any change.
        built.where(
          (one) => !'${one.runtimeType}'.endsWith('UncontrolledProviderScope'),
        ),
        isEmpty,
      );
      expect(dot, findsOneWidget);

      waits.put(0);
      await tester.pumpAndSettle();
      expect(dot, findsNothing);
      expect(find.bySemanticsLabel('Settings'), findsOneWidget);

      final debrid =
          app.container.read(debridStandingProvider.notifier) as _Debrid
            ..say(const DebridRefused(DebridProvider.realDebrid));
      await tester.pumpAndSettle();
      expect(dot, findsOneWidget);
      debrid.say(const DebridConnected(DebridProvider.realDebrid));
      await tester.pumpAndSettle();
      expect(dot, findsNothing);
      semantics.dispose();
    });
  }
}
