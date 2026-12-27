// Plan 4A (Task 4A-9b; 4A-R8): with debrid set up, a torrent picked in the
// sources panel goes through it while the panel is open. The strip says each
// step, with Cancel in the place of Details, and nothing under it moves. On a TV
// Cancel has the focus meanwhile (4E-R15): a person sees what goes on, and it is
// what can be pressed. Cancel, Back and Esc give the list back, on the card that
// was picked; whatever else closes the panel ends it too.
//
// Debrid is a stand-in that the test answers. sources_debrid_test.dart has what
// is asked, and what plays.
import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfProgressBar, NfTextField;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/presentation/sources_panel_header.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;
const _tv = FormFactorPreset.tv;

final _cancel = findStop(sourcesCancelStop);
final _checking = find.text('Checking debrid…');

/// The stop of the card that shows the torrent, and of the link's.
String _stopOf(WidgetTester tester, {required bool torrent}) {
  for (final card in tester.widgetList<SourceCard>(find.byType(SourceCard))) {
    if ((card.row.height == 2160) == torrent) return 'sources.${card.row.id}';
  }
  throw StateError('no such card');
}

/// A panel with a torrent and a link, whose search has ended, and debrid on.
Future<PanelPage> _filled(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
  Locale? locale,
  double scale = 1,
}) async {
  final page = await openPanel(
    tester,
    preset: preset,
    locale: locale,
    scale: scale,
    debrid: debridOn,
  );
  await page.addons(
    {addonA: linked, addonB: linked},
    [stremioTorrent(addonA), at(720, by: addonB)],
  );
  await page.settle();
  return page;
}

/// Picks the torrent, by a finger, or by OK on a TV.
Future<void> _pickTorrent(WidgetTester tester, PanelPage page) async {
  await _pressTorrent(tester, page);
  expect(_checking, findsOneWidget);
  expect(page.debrid.asked, hasLength(1));
}

Future<void> _pressTorrent(WidgetTester tester, PanelPage page) async {
  final stop = _stopOf(tester, torrent: true);
  if (page.isTv) {
    expectFocus(stop);
    await press(tester, 'O');
  } else {
    // With the details open it can be out of view.
    await Scrollable.ensureVisible(
      tester.element(findStop(stop)),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(findStop(stop));
  }
  await tester.pumpAndSettle();
}

/// Debrid's next word, and the frame that shows it.
Future<void> _step(
  WidgetTester tester,
  PanelPage page,
  DebridStep step, [
  int? percent,
]) async {
  page.debrid.step(step, percent);
  await tester.pump();
}

/// Nothing is asked any more, the list is there, and a late answer plays
/// nothing.
Future<void> _expectListBack(WidgetTester tester, PanelPage page) async {
  expect(_checking, findsNothing);
  expect(_cancel, findsNothing);
  expect(findStop('sources-details'), findsOneWidget);
  expect(page.debrid.asks.last.scope.isCancelled, isTrue);
  page.debrid.answer(debridLink);
  await tester.pumpAndSettle();
  expect(find.byType(SourceList), findsOneWidget);
  expect(page.picks, isEmpty);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('says each step, with how much is fetched, and closes with the '
      'direct link once', (tester) async {
    final page = await _filled(tester);
    final strip = tester.getRect(find.byType(SourcesStrip));
    final cards = tester.getRect(find.byType(SourceCard).first);
    await _pickTorrent(tester, page);
    final bar = find.byType(NfProgressBar);
    double? share() => tester.widget<NfProgressBar>(bar).value;
    expect(share(), isNull);
    for (final (step, percent, text) in [
      (DebridStep.sending, null, 'Sending magnet to Real-Debrid…'),
      (DebridStep.reading, null, 'Reading torrent contents…'),
      (DebridStep.fetching, null, 'Real-Debrid: preparing…'),
      (DebridStep.fetching, 42, 'Real-Debrid: downloading 42%'),
      (DebridStep.unlocking, null, 'Unlocking direct link…'),
    ]) {
      await _step(tester, page, step, percent);
      expect(find.text(text), findsOneWidget);
      expect(share(), percent == null ? null : .42, reason: text);
      expect(tester.getRect(find.byType(SourcesStrip)), strip, reason: text);
      expect(
        tester.getRect(find.byType(SourceCard).first),
        cards,
        reason: text,
      );
      expect(page.picks, isEmpty);
    }
    page.debrid.answer(debridLink);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    // It goes as it was: neither the counter nor Details comes back.
    expect(find.text('Unlocking direct link…'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(SourceList), findsNothing);
    final pick = page.picks.single!;
    expect(pick.direct?.url, debridLink.url);
    expect(pick.picked.isTorrent, isTrue);
    expect(pick.links, hasLength(2));
  });

  testWidgets('a torrent that debrid has nothing for plays as it is', (
    tester,
  ) async {
    final page = await _filled(tester);
    await _pickTorrent(tester, page);
    page.debrid.answer(null);
    await tester.pumpAndSettle();
    expect(page.picks.single!.direct, isNull);
    expect(page.picks.single!.picked.isTorrent, isTrue);
  });

  group('the list comes back', () {
    testWidgets('by Cancel', (tester) async {
      final page = await _filled(tester);
      await _pickTorrent(tester, page);
      await tester.tap(_cancel);
      await tester.pumpAndSettle();
      await _expectListBack(tester, page);
      // The next pick plays.
      await tester.tap(findStop(_stopOf(tester, torrent: false)));
      await tester.pumpAndSettle();
      expect(page.picks.single!.picked.facts.height, 720);
    });

    testWidgets("by the phone's Back; the next one closes the panel", (
      tester,
    ) async {
      final page = await _filled(tester);
      await _pickTorrent(tester, page);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _expectListBack(tester, page);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
      expect(findStop('opener'), findsOneWidget);
    });

    testWidgets("by a TV's Back, with the focus on the card that was picked", (
      tester,
    ) async {
      final page = await _filled(tester, preset: _tv);
      final stop = _stopOf(tester, torrent: true);
      await _pickTorrent(tester, page);
      expectFocus(sourcesCancelStop);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await _expectListBack(tester, page);
      expectFocus(stop);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
    });

    testWidgets(
      "by a TV's OK on Cancel, once a second quick OK can't be meant: "
      'the focus goes to the card that was picked',
      (tester) async {
        final page = await _filled(tester, preset: _tv);
        final stop = _stopOf(tester, torrent: true);
        await _pickTorrent(tester, page);
        expectFocus(sourcesCancelStop);
        await tester.pump(const Duration(milliseconds: 500));
        await press(tester, 'O');
        await tester.pumpAndSettle();
        await _expectListBack(tester, page);
        expectFocus(stop);
      },
    );

    testWidgets("by a TV's Cancel, from a card far down: the list is where it "
        'was', (tester) async {
      final page = await openPanel(tester, preset: _tv, debrid: debridOn);
      await page.addons(
        {addonA: linked, addonB: linked},
        [
          for (var i = 0; i < 30; i++) at(1080, name: 'link $i'),
          stremioTorrent(addonB, height: 480),
        ],
      );
      await page.settle();
      String? picked;
      for (var down = 0; down < 40 && picked == null; down++) {
        final id = int.tryParse(focusedStopId()!.split('.').last);
        final pick = id == null ? null : page.controller.pick(id);
        if (pick?.picked.isTorrent ?? false) {
          picked = focusedStopId();
          expect(down, greaterThan(12), reason: 'it is far down');
        } else {
          await press(tester, 'D');
          await tester.pumpAndSettle();
        }
      }
      final stood = tester.getRect(findStop(picked!));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_checking, findsOneWidget);
      expectFocus(sourcesCancelStop);
      // Down leads into the list, and Up to Cancel again.
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNot(sourcesCancelStop));
      for (var up = 0; up < 60 && focusedStopId() != sourcesCancelStop; up++) {
        await press(tester, 'U');
        await tester.pumpAndSettle();
      }
      expectFocus(sourcesCancelStop);
      await tester.pump(const Duration(milliseconds: 500));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await _expectListBack(tester, page);
      expectFocus(picked);
      expect(tester.getRect(findStop(picked)), stood);
    });

    testWidgets('by Esc, which leaves what is typed in the search', (
      tester,
    ) async {
      final page = await _filled(tester, preset: _desktop);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '2160');
      await tester.pumpAndSettle();
      await _pickTorrent(tester, page);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await _expectListBack(tester, page);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '2160',
      );
    });

    testWidgets('when another player has come up over it, as debrid answers', (
      tester,
    ) async {
      final page = await _filled(tester);
      await _pickTorrent(tester, page);
      final navigator = Navigator.of(tester.element(find.byType(SourceList)));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      page.debrid.answer(debridLink);
      await tester.pumpAndSettle();
      expect(page.picks, isEmpty);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.byType(SourceList), findsOneWidget);
      expect(_checking, findsNothing);
      expect(page.picks, isEmpty);
    });
  });

  group('the panel goes, and debrid with it,', () {
    for (final (how, preset, act)
        in <
          (String, FormFactorPreset, Future<void> Function(WidgetTester tester))
        >[
          (
            'by Close',
            _phone,
            (tester) => tester.tap(findStop('sources-close')),
          ),
          (
            'by a tap outside it',
            _desktop,
            (tester) => tester.tapAt(
              const Offset(200, 600),
              kind: PointerDeviceKind.mouse,
            ),
          ),
          (
            'by a drag down on its header',
            _phone,
            (tester) => tester.fling(
              find.text('Stremio Sources'),
              const Offset(0, 400),
              1500,
            ),
          ),
        ]) {
      testWidgets(how, (tester) async {
        final page = await _filled(tester, preset: preset);
        await _pickTorrent(tester, page);
        await act(tester);
        await tester.pumpAndSettle();
        expect(find.byType(SourceList), findsNothing);
        expect(page.debrid.asks.single.scope.isCancelled, isTrue);
        page.debrid.answer(debridLink);
        await tester.pumpAndSettle();
        expect(page.picks, [null]);
        expect(findStop('opener'), findsOneWidget);
      });
    }
  });

  testWidgets('a phone on its side with the keyboard up: a pick puts the '
      'keyboard away, and says what debrid does', (tester) async {
    final page = await _filled(tester, preset: FormFactorPreset.phoneLandscape);
    // Looked for, so that it is the one card there.
    await tester.tap(findStop('sources-search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(NfTextField), '2160p');
    await tester.pumpAndSettle();
    // The kit's side sheet leaves the keyboard's room to the panel.
    tester.view.viewInsets = FakeViewPadding(
      bottom: 219 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    // A press within half a second is for what stood there before the search
    // (`SourcePresses`), and this one is for what it found.
    await tester.pump(const Duration(milliseconds: 600));
    final card = tester.getRect(findStop(_stopOf(tester, torrent: true)));
    expect(card.top + 8, lessThan(390 - 219), reason: 'over the keyboard');
    await tester.tapAt(Offset(card.center.dx, card.top + 8));
    await tester.pumpAndSettle();
    expect(page.debrid.asked, hasLength(1));
    expect(tester.testTextInput.isVisible, isFalse);
    expect(_checking, findsOneWidget);
    expect(_cancel, findsOneWidget);
  });

  testWidgets('a link picked meanwhile takes its place, and plays at once', (
    tester,
  ) async {
    final page = await _filled(tester);
    await _pickTorrent(tester, page);
    await tester.tap(findStop(_stopOf(tester, torrent: false)));
    await tester.pumpAndSettle();
    expect(page.debrid.asks.single.scope.isCancelled, isTrue);
    final pick = page.picks.single!;
    expect(pick.picked.facts.height, 720);
    expect(pick.direct, isNull);
  });

  testWidgets('the same torrent pressed again and again is asked for once, and '
      'plays once', (tester) async {
    final page = await _filled(tester);
    await _pickTorrent(tester, page);
    final torrent = findStop(_stopOf(tester, torrent: true));
    for (var i = 0; i < 2; i++) {
      await tester.tap(torrent);
      await tester.pumpAndSettle();
    }
    expect(page.debrid.asked, hasLength(1));
    page.debrid.answer(debridLink);
    await tester.tap(torrent);
    await tester.pumpAndSettle();
    expect(page.debrid.asked, hasLength(1));
    expect(page.picks.single!.direct?.url, debridLink.url);
  });

  testWidgets("a TV's quick OKs on a torrent ask for it once, and none of them "
      'presses Cancel, where the focus is by then', (tester) async {
    final page = await _filled(tester, preset: _tv);
    await tester.pump(const Duration(milliseconds: 600));
    await press(tester, 'O');
    await tester.pump();
    await tester.pump();
    expectFocus(sourcesCancelStop);
    await press(tester, 'OO');
    await tester.pumpAndSettle();
    expect(page.debrid.asks.single.scope.isCancelled, isFalse);
    page.debrid.answer(debridLink);
    await tester.pumpAndSettle();
    expect(page.debrid.asked, hasLength(1));
    expect(page.picks.single!.direct?.url, debridLink.url);
  });

  testWidgets('a share more builds the strip alone, and nothing asks for a '
      'frame meanwhile', (tester) async {
    final page = await _filled(tester);
    await _pickTorrent(tester, page);
    await _step(tester, page, DebridStep.fetching, 41);
    expect(tester.binding.hasScheduledFrame, isFalse);
    final built = <Widget>[];
    debugOnRebuildDirtyWidget = (element, _) => built.add(element.widget);
    try {
      await _step(tester, page, DebridStep.fetching, 42);
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    final strip = find.byType(SourcesStrip).evaluate().single.widget;
    expect(built, isNot(contains(strip)));
    expect(
      built.where((widget) => widget is SourceList || widget is SourceCard),
      isEmpty,
    );
    // The words and the bar, and what they are made of.
    expect(built.length, lessThanOrEqualTo(12));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a screen reader hears each step in the place where it heard the '
      'result, and no share', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final page = await _filled(tester);
      final before = tester.getSemantics(find.text('2 sources from 2 add-ons'));
      expect(before, isSemantics(isLiveRegion: true));
      final id = before.id;
      await _pickTorrent(tester, page);
      SemanticsNode said(String text) => tester.getSemantics(find.text(text));
      final checking = said('Checking debrid…');
      expect(checking.id, id, reason: 'Android says the words a place gets');
      expect(
        checking,
        isSemantics(label: 'Checking debrid…', isLiveRegion: true),
      );
      await _step(tester, page, DebridStep.fetching, 42);
      expect(
        said('Real-Debrid: downloading 42%'),
        isSemantics(label: 'Real-Debrid: preparing…', isLiveRegion: true),
      );
      expect(tester.getSemantics(_cancel).label, 'Cancel');
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('Copy report names neither the torrent nor the key', (
    tester,
  ) async {
    final page = await _filled(tester);
    await tester.tap(findStop('sources-details'));
    await tester.pumpAndSettle();
    final copied = watchClipboard(tester);
    await _pickTorrent(tester, page);
    await _step(tester, page, DebridStep.fetching, 42);
    await tester.tap(findStop('sources-details-copy'));
    await tester.pump();
    final report = copied.single;
    for (final secret in [
      'magnet:',
      stremioTorrent(addonA).infoHash!,
      debridOn.apiKey,
    ]) {
      expect(report, isNot(contains(secret)));
    }
    await tester.pump(const Duration(seconds: 10));
  });

  for (final (preset, locale, scale) in const [
    (_phone, Locale('en'), 2.0),
    (_phone, Locale('kn'), 1.0),
    (_phone, Locale('hi'), 2.0),
    (_phone, Locale('ar'), 1.0),
    (_tv, Locale('en'), 2.0),
    (_tv, Locale('kn'), 1.0),
    (_desktop, Locale('ur'), 2.0),
    (FormFactorPreset.phoneLandscape, Locale('en'), 1.0),
    (FormFactorPreset.phoneLandscape, Locale('de'), 1.0),
    (FormFactorPreset.phoneLandscape, Locale('en'), 2.0),
    (FormFactorPreset.phoneLandscape, Locale('de'), 2.0),
  ]) {
    testWidgets(
      'no step is cut or moves the list, and Cancel stands beside it: '
      '${preset.name}, $locale, text x$scale',
      (tester) async {
        final page = await _filled(
          tester,
          preset: preset,
          locale: locale,
          scale: scale,
        );
        final strip = tester.getSize(find.byType(SourcesStrip));
        await _pressTorrent(tester, page);
        final shown = tester.getRect(find.byType(SourcesStrip));
        for (final (step, percent) in [
          (null, null),
          (DebridStep.sending, null),
          (DebridStep.reading, null),
          (DebridStep.fetching, null),
          (DebridStep.fetching, 100),
          (DebridStep.unlocking, null),
        ]) {
          if (step != null) await _step(tester, page, step, percent);
          expect(tester.takeException(), isNull, reason: '$step');
          expect(tester.getSize(find.byType(SourcesStrip)), strip);
          for (final words in tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byType(SourcesStrip),
              matching: find.byType(RichText),
            ),
          )) {
            expect(
              words.didExceedMaxLines,
              isFalse,
              reason: words.text.toPlainText(),
            );
          }
          final cancel = tester.getRect(_cancel);
          expect(
            cancel.left,
            greaterThanOrEqualTo(shown.left),
            reason: '$step',
          );
          expect(cancel.right, lessThanOrEqualTo(shown.right), reason: '$step');
        }
      },
    );
  }
}
