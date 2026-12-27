// Plan 4A (Task 4A-2b, 4A-R2): a link as a row of the sources panel: its name and
// its quiet line, its buttons, its inks and how high it is. What the line says is
// source_labels_test's, and how it reads and fits for everybody
// source_card_access_test's.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusStop,
        NfBadge,
        NfButton,
        NfColors,
        NfIconButton,
        NfIcons,
        NfRing,
        NfRingTone,
        NfStates;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press, tabTo;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/contrast.dart' show contrastOf;
import 'source_list_support.dart';

final _l10n = AppLocalizationsEn();

/// How bold the [fact] of a quiet line is.
FontWeight? _weightOf(WidgetTester tester, String fact) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    if (text.textSpan case TextSpan(:final children?))
      for (final span in children.cast<TextSpan>())
        if (span.text == fact) span.style?.fontWeight,
].single;

/// The colours that lie under the words of the link [id], but for its buttons; it
/// has no rim.
Set<Color> _groundsOf(WidgetTester tester, int id) {
  final grounds = <Color>{};
  for (final box in tester.widgetList<DecoratedBox>(
    find.descendant(of: cardOf(id), matching: find.byType(DecoratedBox)),
  )) {
    if (box.decoration case ShapeDecoration(
      :final color,
      shape: RoundedRectangleBorder(:final side),
    )) {
      expect(side, BorderSide.none);
      if (color != null) grounds.add(color);
    }
  }
  return grounds;
}

Color? _colorOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color;

void main() {
  setUpAll(loadAppTestFonts);
  const colors = NfColors();

  group('a link is a name and one quiet line under it,', () {
    testWidgets(
      'its quality in bold at the head of that, with no mark in a frame',
      (tester) async {
        await pumpPage(
          tester,
          ListPage(sections: panel([fullLink()]), width: 900),
          preset: FormFactorPreset.desktop,
        );
        expect(factsOf(tester, 1), [
          '4K',
          'HDR',
          'Torrent',
          'Cached',
          '8 GB',
          'Stremio',
          'Opens app',
          '210 seeders',
          'Hindi',
          'The.Saltmarsh.S01E01.2160p.WEB-DL.DV.HDR.x265-GROUP [RD+]',
        ]);
        expect(factInksOf(tester, 1), containsPair('4K', colors.text1));
        expect(factInksOf(tester, 1), containsPair('HDR', colors.text2));
        expect(_weightOf(tester, '4K'), FontWeight.w600);
        expect(find.byType(NfBadge), findsNothing);
      },
    );

    testWidgets('and a long name has two', (tester) async {
      const long =
          'The Saltmarsh Lights Season One Complete Remastered Edition With '
          'Every Commentary Track and All of the Extras in Two Languages';
      await pumpPage(
        tester,
        ListPage(
          sections: panel([link(1), link(2), link(3, title: long)]),
          width: 340,
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      final one = tester.getSize(cardOf(2)).height;
      final two = tester.getSize(cardOf(3)).height;
      expect(two - one, tester.getSize(find.text('Link 2')).height);
      expect(
        tester.getSize(find.text(long)).height,
        2 * tester.getSize(find.text('Link 2')).height,
      );
    });

    testWidgets(
      'and says why it cannot be used, in the colour of what is wrong',
      (tester) async {
        final page = await pumpPage(
          tester,
          const ListPage(),
          preset: FormFactorPreset.phonePortrait,
        );
        for (final (row, word) in [
          (
            link(1, reach: SourceReach.unreachable, reason: 'Blocked (403)'),
            'Blocked (403)',
          ),
          (link(1, reach: SourceReach.notVideo), _l10n.playerSourceNotVideo),
          (
            const SourceRow(
              id: 1,
              title: 'Link 1',
              height: 1080,
              unplayable: true,
            ),
            _l10n.playerSourceUnplayable,
          ),
        ]) {
          await change(tester, page, () => page.sections = panel([row]));
          expect(factsOf(tester, 1).first, word);
          expect(factInksOf(tester, 1)[word], colors.dangerText);
        }
      },
    );

    testWidgets('and nothing moves while its server is checked', (
      tester,
    ) async {
      final page = await pumpPage(
        tester,
        ListPage(sections: panel([link(1), link(2)])),
        preset: FormFactorPreset.phonePortrait,
      );
      final height = tester.getSize(cardOf(2));
      for (final (reach, dot) in [
        (SourceReach.checking, null),
        (SourceReach.reachable, colors.success),
      ]) {
        await change(
          tester,
          page,
          () => page.sections = panel([link(1), link(2, reach: reach)]),
        );
        expect(dotOf(tester, 2), dot);
        expect(tester.getSize(cardOf(2)), height);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'at rest');
      }
    });
  });

  testWidgets('no row has a rim or lies on a ground but the best link, which '
      'lies on a lighter one', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      await pumpPage(
        tester,
        ListPage(
          sections: links([1, 2], down: [3], open: true),
          autofocus: false,
        ),
        preset: preset,
      );
      expect(
        [
          for (final id in [1, 2, 3]) _groundsOf(tester, id),
        ],
        [
          {colors.surface3},
          isEmpty,
          isEmpty,
        ],
        reason: preset.name,
      );
    }
  });

  group('the best link', () {
    testWidgets('has its buttons on it, but on a TV none', (tester) async {
      final sections = panel([
        link(1, download: SourceDownload.offered),
        link(2, download: SourceDownload.offered),
      ]);
      await pumpPage(
        tester,
        ListPage(sections: sections),
        preset: FormFactorPreset.tabletPortrait,
      );
      expect(find.byType(NfButton), findsNWidgets(2));
      expect(find.byType(NfIconButton), findsOneWidget);
      final play = tester.getRect(find.widgetWithText(NfButton, 'Play'));
      final save = tester.getRect(
        find.widgetWithText(NfButton, _l10n.downloadNow),
      );
      expect(play.right, lessThan(save.left));

      await pumpPage(tester, ListPage(sections: sections));
      expect(find.byType(NfButton), findsNothing);
      expect(find.byType(NfIconButton), findsNWidgets(2));
      expect(tester.getSize(cardOf(1)), tester.getSize(cardOf(2)));
    });

    testWidgets('saves with the round button of the others where large text '
        'leaves the words no room, whatever it says later', (tester) async {
      for (final (preset, scale, isRound) in [
        (FormFactorPreset.tabletLandscape, 1.0, false),
        (FormFactorPreset.tabletLandscape, 2.0, true),
        (FormFactorPreset.desktop, 1.0, false),
        (FormFactorPreset.desktop, 2.0, true),
      ]) {
        for (final download in const [
          SourceDownload.offered,
          SourceDownload.checking,
          SourceDownload.begun(DownloadShown(DownloadLook.done)),
        ]) {
          final why = '${preset.name} at $scale, $download';
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          await pumpPage(
            tester,
            ListPage(
              sections: panel([
                link(1, download: download),
                link(2, download: download),
              ]),
              // What a side panel of 400 leaves a card.
              width: 344,
            ),
            preset: preset,
            scale: scale,
          );
          expect(
            find.byType(NfButton),
            findsNWidgets(isRound ? 1 : 2),
            reason: why,
          );
          final discs = [
            for (final disc in find.byType(NfIconButton).evaluate())
              tester.getRect(find.byWidget(disc.widget)),
          ];
          expect(discs, hasLength(isRound ? 2 : 1), reason: why);
          if (!isRound) continue;
          // They lie over each other at the cards' end, and Play is whole.
          expect(discs.first.right, moreOrLessEquals(discs.last.right));
          final play = find.widgetWithText(NfButton, 'Play');
          expect(
            tester.getRect(play).right,
            lessThanOrEqualTo(discs.first.left),
            reason: why,
          );
        }
      }
    });

    testWidgets(
      'says Download, with an arrow down, where picking it saves it',
      (tester) async {
        await pumpPage(
          tester,
          ListPage(sections: panel([link(1)]), downloads: false, saves: true),
          preset: FormFactorPreset.phonePortrait,
        );
        final button = tester.widget<NfButton>(find.byType(NfButton));
        expect((button.label, button.icon), ('Download', NfIcons.download));
      },
    );

    testWidgets('says Open where picking it opens another app', (tester) async {
      await pumpPage(
        tester,
        ListPage(sections: panel([link(1, opensApp: true)])),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(find.widgetWithText(NfButton, 'Open'), findsOneWidget);
      expect(find.text('Play'), findsNothing);
    });

    testWidgets('has no button to save it in a list that saves nothing', (
      tester,
    ) async {
      await pumpPage(
        tester,
        ListPage(
          sections: panel([
            link(1, download: SourceDownload.offered),
            link(2, download: SourceDownload.offered),
          ]),
          downloads: false,
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(find.byType(NfButton), findsOneWidget);
      expect(find.byType(NfIconButton), findsNothing);
    });
  });

  testWidgets('the button of a link that is saved shows how that goes, and is '
      'heard so', (tester) async {
    final handle = tester.ensureSemantics();
    const states = [
      (
        SourceDownload.checking,
        'Checking…',
        'Checking…',
        NfRing(progress: null),
      ),
      (
        SourceDownload.begun(DownloadShown(DownloadLook.running, percent: 40)),
        '40%',
        'Downloading, 40 percent',
        NfRing(progress: .4, text: '40%'),
      ),
      (
        SourceDownload.begun(DownloadShown(DownloadLook.done)),
        'Downloaded',
        'Downloaded',
        NfRing(tone: NfRingTone.success),
      ),
    ];
    for (final (download, word, spoken, ring) in states) {
      await pumpPage(
        tester,
        ListPage(
          sections: panel([
            link(1, download: download),
            link(2, download: download),
          ]),
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      final wide = tester.widget<NfButton>(find.byType(NfButton).last);
      expect((wide.label, wide.ring), (word, ring));
      expect(wide.onPressed, isNotNull);
      final small = tester.widget<NfIconButton>(find.byType(NfIconButton));
      expect(small.ring, ring);
      expect(find.bySemanticsLabel(spoken), findsNWidgets(2));
    }
    handle.dispose();
  });

  testWidgets('on a TV nothing turns while a link is looked into', (
    tester,
  ) async {
    await pumpPage(
      tester,
      ListPage(
        sections: panel([
          link(1, download: SourceDownload.checking),
          link(2, download: SourceDownload.offered),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    final button = tester.widget<NfIconButton>(find.byType(NfIconButton).first);
    expect(button.ring, const NfRing(progress: .25));
  });

  testWidgets('a link that is down is set back by its inks alone, and says why '
      'in the colour of what is wrong', (tester) async {
    await pumpPage(
      tester,
      ListPage(sections: links([1], down: [2], open: true)),
      preset: FormFactorPreset.phonePortrait,
    );
    expect(_colorOf(tester, 'Link 1'), colors.text1);
    expect(_colorOf(tester, 'Link 2'), colors.text2);
    expect(factInksOf(tester, 2), {
      'Blocked (403)': colors.dangerText,
      '1080p': colors.text3,
      'Release 2': colors.text3,
    });
    expect(
      find.descendant(of: cardOf(2), matching: find.byType(Opacity)),
      findsNothing,
    );
  });

  // Plan 7C, F8: under the hover, focus or press layer text-3 falls under 4.5:1.
  testWidgets('a link that is down stays readable under the pointer and the '
      'focus', (tester) async {
    const states = NfStates();
    Color ink() => factInksOf(tester, 2)['Release 2']!;
    double on(double layer) => contrastOf(
      ink(),
      Color.alphaBlend(colors.text1.withValues(alpha: layer), colors.sheet),
    );
    await pumpPage(
      tester,
      ListPage(sections: links([1], down: [2], open: true)),
      preset: FormFactorPreset.desktop,
    );
    expect(ink(), colors.text3);
    expect(on(0), greaterThanOrEqualTo(4.5));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Link 2')));
    await tester.pump();
    expect(on(states.hover), greaterThanOrEqualTo(4.5));
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(ink(), colors.text3);

    final stop = tester
        .widget<FocusStop>(
          find
              .ancestor(
                of: find.text('Link 2'),
                matching: find.byType(FocusStop),
              )
              .first,
        )
        .id;
    await tabTo(tester, stop);
    expect(focusedStopId(), stop);
    expect(on(states.focus), greaterThanOrEqualTo(4.5));
  });

  testWidgets("a TV's focus writes the whole card for its white fill", (
    tester,
  ) async {
    await pumpPage(
      tester,
      ListPage(
        sections: panel([
          fullLink(reach: SourceReach.checking),
          fullLink(
            id: 2,
            reason: 'Blocked (403)',
            download: SourceDownload.offered,
          ),
        ]),
      ),
    );
    Set<Color?> inks(int id) => {
      ...factInksOf(tester, id).values,
      for (final text in tester.widgetList<Text>(
        find.descendant(of: cardOf(id), matching: find.byType(Text)),
      ))
        if (text.data != null) text.style!.color,
    };
    expectLit(tester, 1);
    expect(inks(1), {colors.onWhite1, colors.onWhite2});
    expect(inks(2), {colors.text2, colors.text3, colors.dangerText});

    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectLit(tester, 2);
    expect(inks(2), {colors.onWhite2, colors.dangerOnWhite});
    expect(inks(1), {colors.text1, colors.text2});
  });

  for (final (preset, best, other) in const [
    // The best link's has its buttons under its words.
    (FormFactorPreset.phonePortrait, 96.0, 56.0),
    (FormFactorPreset.tabletPortrait, 96.0, 56.0),
    (FormFactorPreset.desktop, 96.0, 56.0),
    (FormFactorPreset.tv, 53.0, 53.0),
  ]) {
    testWidgets('a row is as high as in the panel over a film on $preset', (
      tester,
    ) async {
      await pumpPage(
        tester,
        ListPage(sections: panel([link(1), link(2)])),
        preset: preset,
      );
      expect(tester.getSize(cardOf(1)).height, best);
      expect(tester.getSize(cardOf(2)).height, other);
    });
  }
}
