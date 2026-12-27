// Plan 7C, Task 1 (7C-R1): what a screen reader says by itself, in the kit: the
// words that `NfLive.say` announces on every system, and the live mark, which has
// to be on the very node that has the words, the only place where it is heard.
// That a desktop hears the marks too is the app's `spoken_marks_test.dart`.
//
// And that on Windows and Linux one message waits for the other (line 1): of two
// that come close together Narrator reads only the second and Orca the first.
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show Unicode, defaultTargetPlatform;
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart' show withSemantics;
import '../support/toast_harness.dart';

const TargetPlatformVariant _desktops = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
  TargetPlatform.linux,
});

/// Where a screen reader reads one of two messages that come close together.
const TargetPlatformVariant _oneOfTwo = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});

/// How long a message of so many words is taken to be read.
Duration _reads(int words) => Duration(milliseconds: 500 + 400 * words);

const Duration _soon = Duration(milliseconds: 50);

/// What was announced since the last call.
List<String> _said(WidgetTester tester) => [
  for (final one in tester.takeAnnouncements()) one.message,
];

void main() {
  group('NfLive.say', () {
    late BuildContext context;
    Future<void> page(
      WidgetTester tester, {
      TextDirection direction = TextDirection.ltr,
    }) => pumpKit(
      tester,
      Builder(
        builder: (inside) {
          context = inside;
          return const SizedBox.expand();
        },
      ),
      direction: direction,
    );

    testWidgets(
      'speaks on every system, each time it is called, with no frame to wait for',
      (tester) async {
        await page(tester);
        for (var i = 0; i < 2; i++) {
          NfLive.say(context, 'Deleted');
          await tester.idle();
          expect(_said(tester), ['Deleted']);
        }
      },
      variant: TargetPlatformVariant.all(
        excluding: const {TargetPlatform.fuchsia},
      ),
    );

    testWidgets(
      'is told to the window it is in, in its direction, without marks of direction',
      (tester) async {
        final told = <Object?>[];
        tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<Object?>(
              SystemChannels.accessibility,
              (message) async {
                told.add(message);
                return null;
              },
            );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger
              .setMockDecodedMessageHandler<Object?>(
                SystemChannels.accessibility,
                null,
              ),
        );
        await page(tester, direction: TextDirection.rtl);
        NfLive.say(
          context,
          '${Unicode.FSI}18.4 GB${Unicode.PDI} '
          '${Unicode.LRI}left${Unicode.PDI}',
        );
        await tester.idle();
        expect(told, [
          {
            'type': 'announce',
            'data': {
              'viewId': tester.view.viewId,
              'message': '18.4 GB left',
              'textDirection': TextDirection.rtl.index,
            },
          },
        ]);

        NfLive.say(context, '${Unicode.FSI}${Unicode.PDI}');
        await tester.idle();
        expect(told, hasLength(1), reason: 'there is nothing to say');
      },
      variant: TargetPlatformVariant.all(
        excluding: const {TargetPlatform.fuchsia},
      ),
    );

    testWidgets(
      'two at once are one message on a desktop, which has room for one',
      (tester) async {
        await page(tester);
        NfLive.say(context, 'Deleted');
        NfLive.say(context, '2 could not go');
        NfLive.say(context, 'Deleted');
        await tester.idle();
        expect(_said(tester), ['Deleted\n2 could not go']);
      },
      variant: _desktops,
    );
  });

  group('in a window whose messages take turns', () {
    late BuildContext context;

    /// What ends the turns, as the app goes.
    late VoidCallback end;
    Future<void> page(WidgetTester tester) async {
      await pumpKit(
        tester,
        Builder(
          builder: (inside) {
            context = inside;
            return const SizedBox.expand();
          },
        ),
      );
      end = NfLive.takeTurnsIn(View.of(context));
      addTearDown(end);
    }

    /// Says [words] in a turn of their own.
    Future<void> say(
      WidgetTester tester,
      String words, {
      bool Function()? holds,
      bool atOnce = false,
    }) async {
      NfLive.say(context, words, holds: holds, atOnce: atOnce);
      await tester.idle();
    }

    testWidgets(
      'what comes while a message is read waits for its end on Windows and '
      'Linux, and is said as one, each of the words once',
      (tester) async {
        await page(tester);
        await say(tester, 'Checking');
        expect(_said(tester), ['Checking']);
        await tester.pump(_soon);
        const later = ['3 updates', 'Copied', '3 updates'];
        for (final words in later) {
          await say(tester, words);
        }
        final waits = _oneOfTwo.values.contains(defaultTargetPlatform);
        expect(_said(tester), waits ? isEmpty : later);
        await tester.pump(_reads(1) - _soon * 2);
        expect(_said(tester), isEmpty);
        await tester.pump(_soon);
        expect(_said(tester), waits ? ['3 updates\nCopied'] : isEmpty);

        // That is a message too, and all its words count.
        await tester.pump(_reads(3) - _soon);
        await say(tester, 'Deleted');
        expect(_said(tester), waits ? isEmpty : ['Deleted']);
        await tester.pump(_soon);
        expect(_said(tester), waits ? ['Deleted'] : isEmpty);
        await tester.pump(_reads(1) * 2);
        expect(_said(tester), isEmpty, reason: 'once');
      },
      variant: TargetPlatformVariant.all(
        excluding: const {TargetPlatform.fuchsia},
      ),
    );

    testWidgets(
      'one that has been read keeps nobody waiting, and leaves no timer behind',
      (tester) async {
        await page(tester);
        await say(tester, 'Deleted');
        await tester.pump(_reads(1));
        await say(tester, 'Copied');
        expect(_said(tester), ['Deleted', 'Copied']);
        // Nothing waits, so the test may end here.
      },
      variant: _desktops,
    );

    testWidgets('what is said in one frame is one message, as without turns', (
      tester,
    ) async {
      await page(tester);
      NfLive.say(context, 'Sorted by size');
      NfLive.say(context, 'Copied');
      await tester.idle();
      expect(_said(tester), ['Sorted by size\nCopied']);
    }, variant: _desktops);

    testWidgets('a sentence is not cut off, nor one in Japanese', (
      tester,
    ) async {
      await page(tester);
      for (final (sentence, words) in [
        ('Could not save it: the disk is full, free some space', 11),
        ('保存できませんでした', 4),
      ]) {
        await say(tester, sentence);
        await say(tester, 'Copied');
        await tester.pump(_reads(words) - const Duration(milliseconds: 1));
        expect(_said(tester), [sentence]);
        await tester.pump(const Duration(milliseconds: 1));
        expect(_said(tester), ['Copied']);
        await tester.pump(_reads(1));
      }
    }, variant: _oneOfTwo);

    testWidgets('nothing waits longer than ten seconds', (tester) async {
      await page(tester);
      await say(tester, 'word ' * 60);
      _said(tester);
      await say(tester, 'Copied');
      await tester.pump(const Duration(milliseconds: 9999));
      expect(_said(tester), isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(_said(tester), ['Copied']);
    }, variant: _oneOfTwo);

    testWidgets('what no longer holds as it is due is not said', (
      tester,
    ) async {
      await page(tester);
      await say(tester, 'Dune');
      _said(tester);
      var checks = true;
      await say(tester, 'Checking', holds: () => checks);
      await say(tester, 'Copied');
      await tester.pump(_soon);
      checks = false;
      await say(tester, '3 updates', holds: () => !checks);
      await tester.pump(_reads(1));
      expect(_said(tester), ['Copied\n3 updates']);

      await say(tester, 'Checking', holds: () => checks);
      await tester.pump(_reads(3));
      expect(_said(tester), isEmpty);
      // So nothing is read now, and nobody waits.
      await say(tester, 'Deleted');
      expect(_said(tester), ['Deleted']);
    }, variant: _oneOfTwo);

    testWidgets('a key ends what is read: what comes after it is said at once, '
        'with what has waited', (tester) async {
      await page(tester);
      await say(tester, 'Could not save it');
      await say(tester, 'Sorted by size');
      await tester.pump(_soon);
      expect(_said(tester), ['Could not save it']);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(_said(tester), isEmpty);
      await say(tester, 'Dune');
      expect(_said(tester), ['Sorted by size\nDune']);
      await say(tester, 'Loading');
      await tester.pump(_reads(4) - _soon);
      expect(_said(tester), isEmpty, reason: 'that one is read now');
      await tester.pump(_soon);
      expect(_said(tester), ['Loading']);
    }, variant: _oneOfTwo);

    testWidgets('who paces its words itself is not kept waiting, and others '
        'wait for it', (tester) async {
      await page(tester);
      await say(tester, 'Kept for later');
      await tester.pump(_soon);
      await say(tester, 'Back', atOnce: true);
      expect(_said(tester), ['Kept for later', 'Back']);
      await tester.pump(_soon);
      await say(tester, 'Copied');
      expect(_said(tester), isEmpty);
      await tester.pump(_reads(1) - _soon);
      expect(_said(tester), ['Copied']);
    }, variant: _oneOfTwo);

    testWidgets('a clock that is set back keeps nobody waiting', (
      tester,
    ) async {
      await page(tester);
      await say(tester, 'Deleted');
      final back = clock.ago(hours: 1);
      await withClock(Clock.fixed(back), () => say(tester, 'Copied'));
      expect(_said(tester), ['Deleted', 'Copied']);
    }, variant: _oneOfTwo);

    // The two belong together, in this order: the second begins well
    // within the time that the last message of the first takes to be read.
    for (final (name, isEnded) in [
      ('what waits goes with its window, and is never said', true),
      ('and the next window is told at once', false),
    ]) {
      testWidgets(name, (tester) async {
        await page(tester);
        await say(tester, 'Could not save it');
        expect(_said(tester), ['Could not save it']);
        if (!isEnded) return;
        await say(tester, 'Copied');
        end();
        await tester.pump(_reads(4) * 2);
        expect(_said(tester), isEmpty);
        // The window is still there, and nobody has it take turns.
        await say(tester, 'Deleted');
        await say(tester, 'Copied');
        expect(_said(tester), ['Deleted', 'Copied']);
      }, variant: _oneOfTwo);
    }

    testWidgets('one app after another in the same window: the first takes '
        'nothing of the second along', (tester) async {
      await page(tester);
      final endFirst = end;
      end = NfLive.takeTurnsIn(View.of(context));
      addTearDown(end);
      endFirst();
      await say(tester, 'Deleted');
      await say(tester, 'Copied');
      expect(_said(tester), ['Deleted']);
      await tester.pump(_reads(1));
      expect(_said(tester), ['Copied']);
    }, variant: _oneOfTwo);
  });

  testWidgets(
    "a toast's mark is on the node with its words, until it leaves",
    (tester) => withSemantics(tester, () async {
      await mountApp(tester);
      toasts.show(const NfToast('Cache cleared', title: 'Storage'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final toast = find.bySemanticsLabel('Storage, Cache cleared');
      expect(
        tester.getSemantics(toast),
        isSemantics(label: 'Storage, Cache cleared', isLiveRegion: true),
      );
      toasts.dismissCurrent();
      await tester.pump();
      expect(
        tester.getSemantics(toast),
        isSemantics(label: 'Storage, Cache cleared', isLiveRegion: false),
      );
      await tester.pumpAndSettle();
      expect(_said(tester), isEmpty);
    }),
  );

  testWidgets(
    "a field's error has the mark on its words, and a swipe passes it by",
    (tester) => withSemantics(tester, () async {
      final typed = TextEditingController();
      addTearDown(typed.dispose);
      Future<void> field({String? error}) => pumpKit(
        tester,
        NfTextField(
          controller: typed,
          label: 'Address',
          helper: 'Starts with https',
          error: error,
        ),
      );
      await field();
      expect(
        tester.getSemantics(find.text('Starts with https')),
        isSemantics(isLiveRegion: false),
      );
      await field(error: 'Not a URL');
      final node = tester.getSemantics(find.text('Not a URL'));
      expect(node, isSemantics(label: 'Not a URL', isLiveRegion: true));
      expect(
        node.getSemanticsData().flagsCollection.isAccessibilityFocusBlocked,
        isTrue,
      );
      expect(_said(tester), isEmpty);
    }),
  );
}
