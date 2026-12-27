// Plan 4A (Task 4A-7a): what a press in the sources panel does: a pick closes
// it once with what the player gets, a link that opens another app leaves it
// as it is, and the chips, Refresh and the texts where no link is.
import 'dart:async' show Completer;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfToastKind;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SettingsPage;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/extensions/sources_calls.dart' show FindersOn;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';
import 'support/title_fakes.dart' show skyEntry, viewOf;

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;

/// A link that opens another app, at [address].
StremioStream _outside(String address) => StremioStream(
  addon: addonB.id,
  addonName: addonB.name,
  externalUrl: address,
  name: '1080p',
  title: 'Watch it there',
);

/// The numbers of the cards that are built, from the top.
List<int> _cards(WidgetTester tester) => [
  for (final card in tester.widgetList<SourceCard>(find.byType(SourceCard)))
    card.row.id,
];

/// A phone's panel with links of both add-ons, whose search has ended.
Future<PanelPage> _filled(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
  List<StremioStream> links = const [],
}) async {
  final page = await openPanel(tester, preset: preset);
  await page.addons({
    addonA: linked,
    addonB: linked,
  }, links.isEmpty ? [at(1080), at(720), at(480, by: addonB)] : links);
  await page.settle();
  return page;
}

void main() {
  setUpAll(loadAppTestFonts);

  group('a pick', () {
    testWidgets('closes the panel, once, with the picked link first and then '
        'every other that is shown', (tester) async {
      final page = await _filled(tester);
      final second = _cards(tester)[1];
      final first = tester.getCenter(
        findStop('sources.${_cards(tester).first}'),
      );
      final close = tester.getCenter(findStop('sources-close'));
      await tester.tap(findStop('sources.$second'));
      // In the same frame, when one more pop would take the page under it away.
      // Flutter's navigator keeps touches from what leaves; the panel's own
      // guard is for a press that comes another way, such as a key.
      await tester.tapAt(first);
      await tester.tapAt(close);
      await tester.pumpAndSettle();
      expect(find.byType(SourceList), findsNothing);
      expect(findStop('opener'), findsOneWidget);
      final pick = page.picks.single!;
      expect(pick.picked.facts.height, 720);
      expect(
        [for (final link in pick.links) link.facts.height],
        [720, 1080, 480],
      );
    });

    testWidgets('plays with the Play button of the best link', (tester) async {
      final page = await _filled(tester);
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      expect(page.picks.single!.picked.facts.height, 1080);
    });

    testWidgets('ends every call at once, while the panel slides out', (
      tester,
    ) async {
      final page = await openPanel(tester, preset: _phone);
      await page.addons({addonA: linked, addonB: pending}, [at(1080)]);
      await page.settle();
      await tester.tap(find.text('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(SourceList), findsOneWidget);
      expect(page.calls.scopes.every((scope) => scope.isCancelled), isTrue);
      expect(page.calls.stremioCalls.single.cancelled, isTrue);
      await tester.pumpAndSettle();
      expect(page.picks.single!.picked.facts.height, 1080);
    });

    testWidgets('in the same frame as Back is none', (tester) async {
      final page = await _filled(tester);
      final first = tester.getCenter(
        findStop('sources.${_cards(tester).first}'),
      );
      await tester.binding.handlePopRoute();
      await tester.tapAt(first);
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
      expect(findStop('opener'), findsOneWidget);
    });
  });

  group('closing', () {
    testWidgets('by the button', (tester) async {
      final page = await _filled(tester);
      await tester.tap(findStop('sources-close'));
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
    });

    testWidgets('by the end of the button, over the room the kit keeps '
        'clear', (tester) async {
      final page = await _filled(tester);
      final close = tester.getRect(findStop('sources-close'));
      expect(close.right, greaterThan(390 - 20));
      await tester.tapAt(close.centerRight - const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
    });

    testWidgets('by a click outside it', (tester) async {
      final page = await _filled(tester, preset: _desktop);
      await tester.tapAt(const Offset(200, 600), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
    });

    testWidgets('by a drag down on its header', (tester) async {
      final page = await _filled(tester);
      await tester.fling(
        find.text('Stremio Sources'),
        const Offset(0, 400),
        1500,
      );
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
    });
  });

  for (final preset in [_phone, _desktop]) {
    testWidgets('${preset.name}: a finger at the very edge scrolls the list, '
        'and a fling there does not close the panel', (tester) async {
      final page = await _filled(
        tester,
        preset: preset,
        links: [for (var i = 0; i < 20; i++) at(1080, name: '$i')],
      );
      final list = tester.getRect(find.byType(SourceList));
      double offset() =>
          tester.widget<SourceList>(find.byType(SourceList)).controller!.offset;
      for (final x in [list.left + 4, list.right - 4]) {
        final was = offset();
        await tester.dragFrom(
          Offset(x, list.bottom - 40),
          const Offset(0, -250),
        );
        await tester.pumpAndSettle();
        expect(offset(), greaterThan(was + 200), reason: '$x');
      }
      for (final x in [list.left + 4, list.right - 4]) {
        await tester.dragFrom(list.center, const Offset(0, -250));
        await tester.pumpAndSettle();
        await tester.flingFrom(
          Offset(x, list.top + 40),
          const Offset(0, 120),
          1500,
        );
        await tester.pumpAndSettle();
        expect(page.picks, isEmpty, reason: '$x');
        expect(find.byType(SourceList), findsOneWidget, reason: '$x');
      }
    });
  }

  group('a link for another app', () {
    testWidgets('opens it, once, and the panel stays', (tester) async {
      final page = await _filled(
        tester,
        links: [_outside('https://app.test/film')],
      );
      final gate = Completer<bool>();
      page.takes = () => gate.future;
      final link = findStop('sources.${_cards(tester).single}');
      await tester.tap(link);
      await tester.pump();
      await tester.tap(link);
      await tester.pump();
      gate.complete(true);
      await tester.pumpAndSettle();
      expect(page.outside, [Uri.parse('https://app.test/film')]);
      expect(page.toasts.current, isNull);
      expect(find.byType(SourceList), findsOneWidget);
      expect(page.picks, isEmpty);
    });

    for (final address in const [
      'intent://film#Intent;scheme=other;end',
      'file:///sdcard/film.mkv',
      'market://details?id=other',
    ]) {
      testWidgets('opens none by an address that is not of the web: $address', (
        tester,
      ) async {
        final page = await _filled(tester, links: [_outside(address)]);
        await tester.tap(findStop('sources.${_cards(tester).single}'));
        await tester.pump();
        expect(page.toasts.current!.kind, NfToastKind.error);
        expect(page.outside, isEmpty);
        await tester.pump(const Duration(seconds: 10));
      });
    }

    for (final (what, takes) in <(String, Future<bool> Function())>[
      ('is not there', () async => false),
      ('is refused', () async => throw StateError('no activity')),
    ]) {
      testWidgets('that $what: a toast says so', (tester) async {
        final page = await _filled(
          tester,
          links: [_outside('https://app.test/film')],
        );
        page.takes = takes;
        await tester.tap(findStop('sources.${_cards(tester).single}'));
        await tester.pump();
        final toast = page.toasts.current!;
        expect(toast.message, 'Could not open Addon B.');
        expect(toast.kind, NfToastKind.error);
        expect(find.byType(SourceList), findsOneWidget);
        await tester.pump(const Duration(seconds: 10));
      });
    }
  });

  testWidgets('a link without an address says so in a toast', (tester) async {
    final page = await _filled(
      tester,
      links: [
        StremioStream(
          addon: addonA.id,
          addonName: addonA.name,
          name: '1080p',
          title: 'Nothing here',
        ),
      ],
    );
    await tester.tap(findStop('sources.${_cards(tester).single}'));
    await tester.pump();
    expect(page.toasts.current!.message, 'This source has no usable link.');
    expect(page.outside, isEmpty);
    expect(page.picks, isEmpty);
    await tester.pump(const Duration(seconds: 10));
  });

  for (final (how, lift) in [
    ('is up', (TestGesture finger) => finger.up()),
    ('was taken from the app', (TestGesture finger) => finger.cancel()),
  ]) {
    testWidgets('nothing moves under a finger: what came shows once it $how', (
      tester,
    ) async {
      final page = await openPanel(tester, preset: _phone);
      await page.addons({addonA: linked, addonB: pending}, [at(720)]);
      await page.settle();
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Asking add-ons… 1/2')),
      );
      await page.addons(
        {addonA: linked, addonB: linked},
        [at(720), at(1080, by: addonB)],
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_cards(tester), hasLength(1));
      await lift(finger);
      await page.settle();
      expect(_cards(tester), hasLength(2));
    });
  }

  testWidgets('a finger that is lifted after the panel has gone changes '
      'nothing', (tester) async {
    await _filled(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.text('3 sources from 2 add-ons')),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SourceList), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('chips narrow the list, and what hides everything offers the '
      'way back', (tester) async {
    await _filled(tester, links: [at(480), stremioTorrent(addonB)]);
    expect(_cards(tester), hasLength(2));
    await tester.tap(findStop('sources-chip.direct'));
    await tester.pumpAndSettle();
    expect(_cards(tester), hasLength(1));
    await tester.tap(findStop('sources-chip.1080p'));
    await tester.pumpAndSettle();
    expect(_cards(tester), isEmpty);
    expect(find.text('No sources match the current filters.'), findsOneWidget);
    // The chips stay, for whoever wants another one.
    expect(findStop('sources-chip.torrent'), findsOneWidget);
    await tester.tap(findStop('sources-clear'));
    await tester.pumpAndSettle();
    expect(_cards(tester), hasLength(2));
  });

  testWidgets('those that failed stand under a line that opens and closes '
      'them', (tester) async {
    final page = await openPanel(tester, preset: _phone, nuvio: true);
    await page.addons({addonA: StremioQueryOutcome.empty});
    await page.scrapers(
      {scraperOne: NuvioRunOutcome.links},
      [
        nuvioStream(scraperOne, 'https://n.test/1.mkv'),
        nuvioStream(scraperOne, 'https://n.test/2.mkv', quality: '720p'),
      ],
    );
    page.probe['1.mkv'].answer(testRefused);
    page.probe['2.mkv'].answer(testWorks);
    await page.settle();
    expect(_cards(tester), hasLength(1));
    await tester.tap(findStop('sources.unavailable'));
    await tester.pumpAndSettle();
    expect(_cards(tester), hasLength(2));
    expect(find.textContaining('Blocked (403)'), findsOneWidget);
    await tester.tap(findStop('sources.unavailable'));
    await tester.pumpAndSettle();
    expect(_cards(tester), hasLength(1));
  });

  testWidgets('Refresh starts a new list, and asks everyone anew', (
    tester,
  ) async {
    final page = await _filled(tester);
    await tester.tap(findStop('sources-refresh'));
    await page.settle();
    expect(page.calls.stremioCalls, hasLength(2));
    expect(page.calls.stremioCalls.last.again, isTrue);
    expect(_cards(tester), isEmpty);
    expect(find.byType(SourceGhostCard), findsWidgets);
  });

  group('with nothing to show', () {
    testWidgets('Retry asks again, and Why? opens Details', (tester) async {
      final page = await openPanel(tester, preset: _phone);
      await page.addons({addonA: StremioQueryOutcome.empty});
      await page.settle();
      expect(
        find.text('No add-on returned sources for this title.'),
        findsOneWidget,
      );
      await tester.tap(findStop('sources-why'));
      await tester.pumpAndSettle();
      expect(find.text('Addon A · No sources for this title'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);
      await tester.drag(find.byType(SourceList), const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.tap(findStop('sources-retry'));
      await page.settle();
      expect(page.calls.stremioCalls, hasLength(2));
      expect(find.byType(SourceGhostCard), findsWidgets);
    });

    // Settings opens over the title, so the panel waits for the person below it
    // (line 2 of the 3.0.1 list): sources_panel_return_test.dart.
    testWidgets('and nobody on: Extensions, over the panel', (tester) async {
      final page = await openPanel(tester, preset: _phone);
      page.calls.stremioCalls.single.send(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      await page.calls.stremioCalls.single.close();
      await page.settle();
      expect(findStop('sources-extensions'), findsOneWidget);
      expect(findStop('sources-retry'), findsOneWidget);
      await tester.tap(findStop('sources-extensions'));
      await tester.pumpAndSettle();
      expect(page.navigator.pages, [SettingsPage.extensions]);
      expect(page.picks, isEmpty);
      expect(find.byType(SourceList), findsOneWidget);
    });

    testWidgets('and all of them switched off, with a provider on: not that '
        'the providers are off', (tester) async {
      final page = await openPanel(
        tester,
        preset: _phone,
        providers: viewOf([skyEntry('com.example.one')]),
      );
      page.calls
        ..addons = 0
        ..others = const {ExtensionSystem.stremio: FindersOn.off};
      page.calls.stremioCalls.single.send(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      await page.calls.stremioCalls.single.close();
      await page.settle();
      expect(find.text('Your providers are switched off'), findsNothing);
      expect(find.textContaining('No add-on or scraper'), findsOneWidget);
    });

    testWidgets('and all of them switched off: that, not to add one', (
      tester,
    ) async {
      final page = await openPanel(tester, preset: _phone);
      page.calls
        ..addons = 0
        ..others = const {
          ExtensionSystem.stremio: FindersOn.off,
          ExtensionSystem.nuvio: FindersOn.none,
        };
      page.calls.stremioCalls.single.send(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      await page.calls.stremioCalls.single.close();
      await page.settle();
      expect(find.text('Your providers are switched off'), findsOneWidget);
      expect(find.text('Switch one on under Extensions.'), findsOneWidget);
      expect(findStop('sources-extensions'), findsOneWidget);
    });

    testWidgets("and every scraper without its password: Nuvio's page, where "
        'it is entered', (tester) async {
      final page = await openPanel(tester, preset: _phone, nuvio: true);
      await page.addons({addonA: linked});
      await page.scrapers(
        {scraperOne: NuvioRunOutcome.failed},
        const [],
        {scraperOne: ExtensionPasswordUnread(scraperOne, missing: true)},
      );
      await page.settle();
      expect(findStop('sources-retry'), findsNothing);
      await tester.tap(findStop('sources-extensions'));
      await tester.pumpAndSettle();
      expect(page.navigator.pages, [SettingsPage.nuvio]);
      expect(page.picks, isEmpty);
    });
  });
}
