// Plan 4A (Task 4A-7a): the sources panel's Details: a line for everyone who
// was asked, whatever came of it, Retry for one that failed, and a report that
// holds nothing private.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfIcons, NfToastKind;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId;
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/presentation/sources_details.dart';
import 'package:skystream/l10n/generated/app_localizations_kn.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

const _phone = FormFactorPreset.phonePortrait;

/// The line of Details that says [text].
Finder _line(String text) => find.descendant(
  of: find.byType(SourcesDetailsPart),
  matching: find.text(text),
);

/// Whether the line that says [text] has [glyph] beside it.
bool _has(WidgetTester tester, String text, IconData glyph) => find
    .descendant(
      of: find.ancestor(of: _line(text), matching: find.byType(Row)).first,
      matching: find.byIcon(glyph),
    )
    .evaluate()
    .isNotEmpty;

/// Four add-ons, with an answer of each kind: links, none, a failure, and one
/// that is still waited for.
final _slow = stremioAddon('https://slow.test/manifest.json', 'Slow');

Future<PanelPage> _asked(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
}) async {
  final page = await openPanel(tester, preset: preset);
  await page.addons(
    {
      addonA: linked,
      cinema: StremioQueryOutcome.empty,
      addonB: StremioQueryOutcome.failed,
      _slow: pending,
    },
    [at(1080), at(720)],
    {addonB: ExtensionTimedOut(addonB.id, const Duration(seconds: 60))},
  );
  await page.settle();
  return page;
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('say from the start who has answered, with what, and who has '
      'not', (tester) async {
    final page = await _asked(tester);
    expect(find.byType(SourcesDetailsPart), findsNothing);
    await tester.tap(findStop('sources-details'));
    await tester.pumpAndSettle();
    expect(find.text('Add-on status · 4'), findsOneWidget);
    expect(find.text('Tried ids: tt900000001'), findsOneWidget);
    final said = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(SourcesDetailsPart),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .toList();
    expect(said, contains('Addon A · 2 sources'));
    expect(said, contains('Cinema · No sources for this title'));
    expect(said, contains('Slow · Waiting…'));
    expect(_has(tester, 'Addon A · 2 sources', NfIcons.check), isTrue);
    expect(_has(tester, 'Slow · Waiting…', NfIcons.clock), isTrue);
    // Only the one that failed can be asked again.
    expect(find.text('Retry'), findsOneWidget);
    final late = said.singleWhere((text) => text!.startsWith('Addon B · '))!;
    expect(_has(tester, late, NfIcons.alert), isTrue);
    // And they follow what comes.
    await page.addons(
      {
        addonA: linked,
        cinema: StremioQueryOutcome.empty,
        addonB: StremioQueryOutcome.failed,
        _slow: StremioQueryOutcome.empty,
      },
      [at(1080), at(720)],
    );
    await page.settle();
    expect(_line('Slow · No sources for this title'), findsOneWidget);
    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    expect(find.byType(SourcesDetailsPart), findsNothing);
  });

  testWidgets('with both systems on they name both', (tester) async {
    final page = await openPanel(tester, preset: _phone, nuvio: true);
    await page.addons({addonA: StremioQueryOutcome.empty});
    await page.scrapers({scraperOne: NuvioRunOutcome.running});
    await page.settle();
    await tester.tap(findStop('sources-details'));
    await tester.pumpAndSettle();
    expect(find.text('Add-ons and scrapers · 2'), findsOneWidget);
    expect(_line('Scraper One · Waiting…'), findsOneWidget);
  });

  testWidgets('Retry asks the one that failed, and nobody else', (
    tester,
  ) async {
    final page = await _asked(tester);
    await tester.tap(findStop('sources-details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await page.settle();
    expect(page.calls.stremioCalls, hasLength(2));
    expect(page.calls.stremioCalls.last.only, {addonB.id});
    expect(_line('Addon B · Waiting…'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets(
    'in large text Retry stands under its line, which has the width, also '
    'in Kannada',
    (tester) async {
      for (final (scale, isUnder) in [(1.0, false), (2.0, true)]) {
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        final page = await openPanel(
          tester,
          preset: FormFactorPreset.desktop,
          locale: const Locale('kn'),
          scale: scale,
        );
        await page.addons(
          {addonA: linked, addonB: StremioQueryOutcome.failed},
          [at(1080)],
          {addonB: ExtensionTimedOut(addonB.id, const Duration(seconds: 60))},
        );
        await page.settle();
        await tester.tap(findStop('sources-details'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final part = find.byType(SourcesDetailsPart);
        final said = tester.getRect(
          find.descendant(of: part, matching: find.textContaining('Addon B ·')),
        );
        final retry = tester.getRect(
          find.descendant(
            of: part,
            matching: find.widgetWithText(NfButton, AppLocalizationsKn().retry),
          ),
        );
        expect(retry.top >= said.bottom, isUnder, reason: '$scale');
        if (isUnder) {
          expect(said.width, greaterThan(tester.getSize(part).width / 2));
        }
      }
    },
  );

  testWidgets('open in sight, also from the middle of a long list', (
    tester,
  ) async {
    final page = await openPanel(tester, preset: _phone);
    await page.addons(
      {addonA: linked},
      [for (var i = 0; i < 30; i++) at(1080, name: '$i')],
    );
    await page.settle();
    await tester.drag(find.byType(SourceList), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(findStop('sources-details'));
    await tester.pumpAndSettle();
    expect(find.text('Add-on status · 1').hitTestable(), findsOneWidget);
  });

  testWidgets('Copy puts a report on the clipboard, without the address of a '
      'link, a header or a key', (tester) async {
    final copied = watchClipboard(tester);
    final page = await openPanel(tester, preset: _phone, nuvio: true);
    final keyed = stremioAddon(
      'https://k.test/made-up-k3y/manifest.json',
      'Add https://k.test/made-up-k3y/x?api_key=made-up-k3y',
    );
    await page.addons({keyed: linked}, [at(1080, by: keyed)]);
    await page.scrapers(
      {scraperOne: NuvioRunOutcome.links},
      [
        NuvioStream(
          url: 'https://n.test/made-up-k3y/1.mkv',
          title: 'Glass Harbor',
          quality: '720p',
          headers: const {'Cookie': 'session=made-up-k3y'},
          scraper: scraperOne,
          scraperName: 'Scraper One',
        ),
      ],
    );
    page.probe.running.single.answer(testWorks);
    await page.settle();
    await tester.tap(findStop('sources-details'));
    await tester.pumpAndSettle();
    // Nor on the screen, which others look at too.
    expect(find.textContaining('k3y'), findsNothing);
    expect(find.textContaining('Add https://k.test/…'), findsWidgets);
    await tester.tap(findStop('sources-details-copy'));
    await tester.pump();
    expect(page.toasts.current!.message, 'Diagnostics copied');
    expect(page.toasts.current!.kind, NfToastKind.success);
    final report = copied.single;
    expect(report, contains('Scraper One (Nuvio): 1 source'));
    // An address in a name is cut to its host, as in the app's own logs.
    expect(report, contains('Add https://k.test/… (Stremio): 1 source'));
    for (final secret in ['k3y', 'api_key', 'cdn.test', 'n.test', 'Cookie']) {
      expect(report, isNot(contains(secret)));
    }
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('TV: every line is a stop: Down reads to the last one and on to '
      'the links, and Up comes back', (tester) async {
    final page = await _asked(tester, preset: FormFactorPreset.tv);
    await keys(tester, 'U');
    // The chips, of which this list has one row, then the strip.
    await keys(tester, 'U');
    expectFocus('sources-details');
    await keys(tester, 'O');
    expectFocus('sources-details');
    final lines = [
      'sources-details-copy',
      for (final finder in page.controller.state.details.finders)
        sourcesLineStop(finder),
    ];
    expect(lines, hasLength(5));
    for (final stop in lines) {
      await keys(tester, 'D');
      expectFocus(stop);
      expect(findStop(stop).hitTestable(), findsOneWidget);
    }
    await keys(tester, 'D');
    expectFocus('sources-chip.1080p');
    for (final stop in lines.reversed) {
      await keys(tester, 'U');
      expectFocus(stop);
    }
    await keys(tester, 'U');
    expectFocus('sources-details');
  });

  testWidgets('TV: a long Details is read to its last line', (tester) async {
    final many = [
      for (var i = 0; i < 30; i++)
        stremioAddon('https://a$i.test/manifest.json', 'Addon $i'),
    ];
    final page = await openPanel(tester);
    await page.addons({
      for (final addon in many) addon: StremioQueryOutcome.empty,
    });
    await page.settle();
    expectFocus('sources-retry');
    await keys(tester, 'R');
    expectFocus('sources-why');
    // Why? goes to the first line, and a remote reads on from there.
    await keys(tester, 'O');
    final lines = page.controller.state.details.finders;
    expectFocus(sourcesLineStop(lines.first));
    for (final line in lines.skip(1)) {
      await keys(tester, 'D');
      expectFocus(sourcesLineStop(line));
      expect(findStop(sourcesLineStop(line)).hitTestable(), findsOneWidget);
    }
    await keys(tester, 'D');
    expect(findStop('sources-retry').hitTestable(), findsOneWidget);
  });

  testWidgets('TV: OK on one that failed asks it again, and the focus stays', (
    tester,
  ) async {
    final page = await _asked(tester, preset: FormFactorPreset.tv);
    await keys(tester, 'UUO');
    final failed = page.controller.state.details.finders.singleWhere(
      (line) => line.canRetry,
    );
    for (var i = 0; i < 8; i++) {
      await keys(tester, 'D');
      if (focusedStopId() == sourcesLineStop(failed)) {
        break;
      }
    }
    expectFocus(sourcesLineStop(failed));
    await keys(tester, 'O');
    expect(page.calls.stremioCalls.last.only, {addonB.id});
    expectFocus(sourcesLineStop(failed));
    // OK on any other line does nothing.
    await keys(tester, 'UO');
    expect(page.calls.stremioCalls, hasLength(2));
  });
}
