/// Where the film and its subtitles are while the options panel is up. On a
/// phone that is held upright the panel comes from below, over the place where
/// the film stands.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfToastClearance;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_subtitles.dart'
    show SubtitleLine;

import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  for (final (held, window, moves) in const [
    ('upright', Size(390, 844), true),
    ('sideways', Size(844, 390), false),
  ]) {
    testWidgets('held $held the film '
        '${moves ? 'goes over the panel, and back' : 'stays where it is'}', (
      tester,
    ) async {
      final engine = FakePlayerEngine();
      await pumpPlayerOn(tester, engine, isTv: false);
      tester.view.physicalSize = window;
      await firstFrame(tester, engine);
      final film = find.byKey(PlayerKeys.video);
      final surface = tester.element(film);
      expect(tester.getRect(film), Offset.zero & window);

      await tester.tap(find.bySemanticsLabel('Options'));
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      expect(
        tester.getRect(film),
        Offset.zero &
            Size(window.width, moves ? window.height * .4 : window.height),
      );

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      expect(tester.getRect(film), Offset.zero & window);
      expect(tester.element(film), same(surface), reason: 'one engine view');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('held $held the subtitles stand in the room that the panel '
        'leaves', (tester) async {
      final engine = FakePlayerEngine();
      await pumpPlayerOn(tester, engine, isTv: false);
      tester.view.physicalSize = window;
      await firstFrame(tester, engine);
      engine.send(
        const CuesChanged([
          TextCue([CueSpan('Somebody is on the mountain tonight')]),
        ]),
      );
      await settle(tester);
      Rect line() => tester.getRect(find.byType(SubtitleLine));
      final before = line();
      expect(before.center.dx, moreOrLessEquals(window.width / 2));

      await tester.tap(find.bySemanticsLabel('Options'));
      await settle(tester);
      // The panel's own box, without what it keeps clear of messages.
      final panel = tester.getRect(
        find
            .descendant(
              of: find.byType(NfToastClearance).last,
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final room = moves
          ? Rect.fromLTRB(0, 0, window.width, panel.top)
          : Rect.fromLTRB(0, 0, panel.left, window.height);
      expect(before.overlaps(panel), isTrue, reason: 'it would be hidden');
      expect(line().center.dx, moreOrLessEquals(room.center.dx));
      expect(line().left, greaterThanOrEqualTo(room.left));
      expect(line().right, lessThanOrEqualTo(room.right));
      expect(line().bottom, lessThanOrEqualTo(room.bottom));

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(line().center.dx, moreOrLessEquals(window.width / 2));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
