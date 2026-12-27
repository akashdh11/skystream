// Plan 4A (Task 4A-2b, 4A-R2): the list for everybody: what a screen reader
// hears, room for a finger, and every text at twice its size and right to left.
import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFonts, NfIcons;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop;
import 'package:skystream/common/widgets/quiet_row.dart' show QuietRowFace;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'source_list_support.dart';

final _l10n = AppLocalizationsEn();

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('all there is to press is wide and high enough for a finger, and '
      'has a name', (tester) async {
    for (final open in const [false, true]) {
      await pumpPage(
        tester,
        ListPage(
          sections: panel(
            [
              fullLink(id: 1, download: SourceDownload.offered),
              fullLink(id: 2, download: SourceDownload.offered),
            ],
            down: [fullLink(id: 3, download: SourceDownload.offered)],
            open: open,
          ),
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
  });

  group('a screen reader', () {
    SemanticsData data(WidgetTester tester, Pattern label) =>
        tester.semantics.find(find.bySemanticsLabel(label)).getSemanticsData();

    testWidgets('hears a card as one button and one sentence, and its Play not '
        'at all', (tester) async {
      await pumpPage(
        tester,
        ListPage(sections: panel([fullLink(), link(2, reason: 'Down')])),
        preset: FormFactorPreset.phonePortrait,
      );
      const sentence =
          'Lumentrio, 4K, Stremio, HDR, Torrent, Cached, Opens app, 8 GB, '
          '210 seeders, Hindi, '
          'The.Saltmarsh.S01E01.2160p.WEB-DL.DV.HDR.x265-GROUP [RD+]';
      final card = data(tester, RegExp('^Lumentrio'));
      expect(card.label, sentence);
      expect(card.flagsCollection.isButton, isTrue);
      expect(card.hasAction(SemanticsAction.tap), isTrue);
      expect(data(tester, RegExp('^Link 2')).label, contains('Down'));
      expect(find.bySemanticsLabel('Open'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('STREMIO')), findsNothing);
    });

    testWidgets('finds the button to save a link beside it, and hears of one '
        'that is off what it is, that it is off, and why', (tester) async {
      /// Every button that has to do with a download, slot by slot: its name,
      /// whether it is on, and its hint, which a reader puts in its own order.
      /// The value and the tooltip have nothing to add.
      List<(String, Tristate, String, String)> heard() => [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          if (node.getSemanticsData() case final data
              when RegExp('Download|live').hasMatch(
                '${data.label} ${data.hint} ${data.value} ${data.tooltip}',
              ))
            (
              data.label,
              data.flagsCollection.isEnabled,
              data.hint,
              '${data.value}${data.tooltip}'
                  '${data.flagsCollection.isButton ? '' : 'no button'}',
            ),
      ];
      const why = 'A live stream';
      const off = SourceDownload.off(why);
      const on = SourceDownload.offered;
      Future<void> show(SourceDownload best, SourceDownload next) => pumpPage(
        tester,
        ListPage(
          sections: panel([link(1, download: best), link(2, download: next)]),
        ),
        preset: FormFactorPreset.phonePortrait,
      );

      // The best link's has its name on it, the others' are a disc.
      await show(off, on);
      expect(heard(), [
        (_l10n.downloadNow, Tristate.isFalse, why, ''),
        ('Download', Tristate.isTrue, '', ''),
      ]);
      await show(on, off);
      expect(heard(), [
        (_l10n.downloadNow, Tristate.isTrue, '', ''),
        (_l10n.downloadNow, Tristate.isFalse, why, ''),
      ]);
    });

    testWidgets('hears headings as such, as they are written, and whether a '
        'section is open', (tester) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: links([1, 2], down: [3])),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(data(tester, 'Top pick').flagsCollection.isHeader, isTrue);
      expect(
        data(tester, 'Ready to play (1)').flagsCollection.isHeader,
        isTrue,
      );
      final closed = data(tester, '1 unavailable');
      expect(closed.flagsCollection.isButton, isTrue);
      expect(closed.flagsCollection.isExpanded, Tristate.isFalse);
      await change(
        tester,
        page,
        () => page.sections = links([1, 2], down: [3], open: true),
      );
      expect(
        data(tester, '1 unavailable').flagsCollection.isExpanded,
        Tristate.isTrue,
      );
    });

    testWidgets('hears once that links are on their way', (tester) async {
      await pumpPage(
        tester,
        const ListPage(waiting: true),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      expect(data(tester, 'Loading…').flagsCollection.isLiveRegion, isTrue);

      await pumpPage(tester, const ListPage(waiting: true));
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      expectFocus('links.waiting');
    });
  });

  group("words with letters that the app's font lacks", () {
    // Another font draws them, and where that sits higher or deeper in its line
    // a line with both is higher than a line of either. A device's font for
    // Kannada does. A test has no such font, but Material's glyphs sit higher.
    // The kit's styles name the font they fall back on, so these glyphs take its
    // name.
    final other = NfFonts.fallback.first;
    setUpAll(
      () => (FontLoader(
        other,
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load(),
    );
    final mixed = 'Link ${String.fromCharCode(NfIcons.play.codePoint)}';
    final long = List.filled(40, mixed).join(' ');
    SourceRow row(int id, {required String title}) =>
        link(id, title: title, detail: '2 $long', reason: mixed);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('make no line higher than the list counts it on '
          '$preset', (tester) async {
        for (final scale in const [1.0, 2.0]) {
          await pumpPage(
            tester,
            ListPage(
              sections: [
                SourceSection(
                  id: 'top',
                  heading: mixed,
                  tone: SourceSectionTone.topPick,
                  rows: [row(1, title: mixed)],
                ),
                SourceSection(
                  id: 'ready',
                  heading: mixed,
                  rows: [row(2, title: long)],
                ),
              ],
              height: 3000,
            ),
            preset: preset,
            scale: scale,
            fallback: other,
          );
          // A heading has the line it is counted with.
          final headings = tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byType(SourceHeadingText),
              matching: find.textContaining(
                RegExp('LINK|Link'),
                findRichText: true,
              ),
            ),
          );
          expect(headings, hasLength(2));
          for (final heading in headings) {
            expect(
              heading.getMaxIntrinsicHeight(heading.size.width),
              scaledLineHeight(heading.textScaler, heading.text.style!),
              reason: 'at $scale',
            );
          }
          // And a row is as high as what is in it: the list counts them before it
          // builds one.
          final face = tester.renderObject<RenderBox>(
            find.descendant(of: cardOf(2), matching: find.byType(QuietRowFace)),
          );
          expect(
            face.getMinIntrinsicHeight(face.size.width),
            moreOrLessEquals(tester.getSize(cardOf(2)).height, epsilon: 0.01),
            reason: 'at $scale',
          );
        }
      });
    }
  });

  group('fits, with every text at 200 % and right to left,', () {
    final rows = [
      fullLink(
        id: 1,
        reach: SourceReach.checking,
        download: SourceDownload.offered,
      ),
      fullLink(
        id: 2,
        reason: 'Blocked by the server (403)',
        download: SourceDownload.offered,
      ),
      fullLink(id: 3, download: SourceDownload.offered),
      link(4, height: null, download: SourceDownload.offered),
    ];
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final locale in const [Locale('en'), Locale('ar'), Locale('kn')]) {
        for (final scale in const [1.0, 2.0]) {
          testWidgets('$preset, $locale, $scale', (tester) async {
            final page = await pumpPage(
              tester,
              ListPage(
                sections: panel(rows, down: [link(9, reason: 'Down')]),
                height: 3000,
              ),
              preset: preset,
              locale: locale,
              scale: scale,
            );
            // An overflow fails the test by itself. The texts end over the
            // card's end too, and the line under a text is not cut.
            for (final row in rows) {
              if (cardOf(row.id).evaluate().isEmpty) {
                // A TV shows fewer cards when they are twice as high.
                scrollOf(tester).jumpTo(scrollOf(tester).maxScrollExtent);
                await tester.pump();
              }
              final card = tester.getRect(cardOf(row.id));
              for (final text
                  in find
                      .descendant(
                        of: cardOf(row.id),
                        matching: find.byType(Text),
                      )
                      .evaluate()) {
                final box = tester.getRect(
                  find.byElementPredicate((at) => identical(at, text)),
                );
                expect(card.contains(box.topLeft), isTrue, reason: '$row');
                expect(card.contains(box.bottomRight), isTrue, reason: '$row');
              }
            }
            // The button to save a link is at the end, clear of the texts.
            final save = tester.getRect(findStop('links.4.download'));
            final title = tester.getRect(
              find.descendant(
                of: cardOf(4),
                matching: find.textContaining('Link 4'),
              ),
            );
            final card = tester.getRect(cardOf(4));
            if (locale.languageCode == 'ar') {
              expect(save.center.dx, lessThan(card.center.dx));
              expect(title.left, greaterThan(save.center.dx));
            } else {
              expect(save.center.dx, greaterThan(card.center.dx));
              expect(title.right, lessThan(save.center.dx));
            }
            await change(tester, page, () {
              page.sections = const [];
              page.waiting = true;
            });
            expect(find.byType(SourceGhostCard), findsNWidgets(3));
          });
        }
      }
    }
  });
}
