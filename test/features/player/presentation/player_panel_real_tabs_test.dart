// The options panel with the app's own tabs in it, all six: what holds for each
// of them, and for the way from one to another.
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfChip, NfInteractive, NfSizes, NfTabs;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, focusedStopId;
import 'package:skystream/common/sources/source_rows_view.dart'
    show SourceRowTile;
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../support/effect_layers.dart';
import '../support/panel_finders.dart';
import 'panel_tab_stage.dart';

const _tv = FormFactorPreset.tv;

/// Something to choose in every tab.
final _all = PanelData(
  sources: [
    for (final (i, quality) in const ['2160p', '1080p', '720p'].indexed)
      StreamResult(
        url: 'https://a.test/$i',
        source: 'Film $quality 2.${i}GB',
        providerName: 'PodCloud',
      ),
  ],
  currentSourceIndex: 0,
  qualityLadder: const [1080, 720],
  episodes: [
    for (final (season, episode) in const [(1, 1), (1, 2), (2, 1)])
      Episode(
        name: 'Whiteout',
        url: 'https://a.test/$season/$episode',
        season: season,
        episode: episode,
      ),
  ],
  files: const [
    TorrentFile(index: 3, name: 'E1.mkv', sizeBytes: 1200000000),
    TorrentFile(index: 7, name: 'E2.mkv', sizeBytes: 1100000000),
  ],
  currentFileIndex: 3,
);

PanelTabStage _stage() {
  final stage = PanelTabStage(_all)
    // Read first, so that it hears of the tracks.
    ..playback;
  return stage..engine.setTracks(_tracks('1'));
}

List<TrackInfo> _tracks(String on) => [
  for (final type in [TrackType.audio, TrackType.text])
    for (final id in ['1', '2'])
      TrackInfo(
        ref: TrackRef(type, id),
        label: 'Track of $id',
        selected: id == on,
      ),
];

/// The panel as it is drawn, over the film.
final Finder _panel = find.byKey(PlayerKeys.panel);

void main() {
  setUpAll(loadAppTestFonts);

  // What a test says is not there means something only while this holds.
  testWidgets('The finders of the player\'s tests read the rows of every tab, '
      'and which is on', (tester) async {
    for (final (tab, first, on) in const [
      (
        PlayerPanelTab.sources,
        ['Film 2160p', 'Film 1080p', 'Film 720p'],
        ['Film 2160p'],
      ),
      (PlayerPanelTab.quality, ['Auto', '1080p', '720p'], ['Auto']),
      (
        PlayerPanelTab.audio,
        ['Track of 1', 'Track of 2', 'Audio delay'],
        ['Track of 1'],
      ),
      (
        PlayerPanelTab.subtitles,
        ['Off', 'Track of 1', 'Track of 2', 'Load subtitle file'],
        ['Track of 1'],
      ),
      (PlayerPanelTab.episodes, ['1. Whiteout', '2. Whiteout'], <String>[]),
      (PlayerPanelTab.files, ['E1.mkv', 'E2.mkv'], ['E1.mkv']),
    ]) {
      await _stage().pump(tester, _tv, tab: tab);
      expect(panelRows(tester).take(first.length), first, reason: tab.name);
      expect(panelRowsOn(tester), on, reason: tab.name);
      for (final name in on) {
        expect(focusedPanelRow(), name, reason: tab.name);
      }
      expect(panelRow('Nothing'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(panelRows(tester), isEmpty);
    }
  });

  testWidgets('The four tabs of a series all stand in it on a phone held '
      'sideways', (tester) async {
    addTearDown(tester.view.reset);
    // As wide as many an Android phone, with a camera at one side.
    const camera = FakeViewPadding(left: 40 * 3);
    tester.view
      ..padding = camera
      ..viewPadding = camera;
    final PanelData(:sources, :episodes) = _all;
    final series = PanelData(
      sources: sources,
      currentSourceIndex: 0,
      episodes: episodes,
    );
    await PanelTabStage(series).pump(
      tester,
      FormFactorPreset.phoneLandscape,
      tab: PlayerPanelTab.sources,
    );
    tester.view.physicalSize = const Size(914, 411) * 3;
    await tester.pumpAndSettle();
    final strip = find.byType(NfTabs);
    final box = tester.getRect(strip);
    final words = tester.widget<NfTabs>(strip).tabs.map((tab) => tab.label);
    expect(words, ['Sources', 'Audio', 'Subtitles', 'Episodes']);
    for (final word in words) {
      final place = tester.getRect(
        find.descendant(of: strip, matching: find.text(word)),
      );
      expect(place.left, greaterThanOrEqualTo(box.left + 5), reason: word);
      expect(place.right, lessThanOrEqualTo(box.right - 5), reason: word);
    }
    // Closer to each other, and the first one still in line with the rows.
    expect(
      tester
          .getRect(find.descendant(of: strip, matching: find.text('Sources')))
          .left,
      moreOrLessEquals(
        tester.getRect(find.text('Film 2160p')).left,
        epsilon: .5,
      ),
    );
  });

  for (final tab in PlayerPanelTab.values) {
    group('${tab.name}:', () {
      testWidgets('what there is to press is large enough for a finger, and '
          'has a name', (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletLandscape,
        ]) {
          await _stage().pump(tester, preset, tab: tab);
          expect(
            find.descendant(of: _panel, matching: find.byType(NfInteractive)),
            // The six tabs, the × and two rows.
            findsAtLeastNWidgets(9),
          );
          await expectLater(
            tester,
            meetsGuideline(androidTapTargetGuideline),
            reason: preset.name,
          );
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
        handle.dispose();
      });

      testWidgets(
        "on a TV every word and sign is as far from the set's edge as "
        'in the app’s other panels',
        (tester) async {
          await _stage().pump(tester, _tv, tab: tab);
          final edge = _tv.logicalSize.width;
          final padding = NfSizes.forDevice(DeviceClass.tv).tvPanelPadding;
          expect(tester.getRect(_panel).right, edge);
          final rows = panelRowsThat();
          expect(rows, findsAtLeastNWidgets(2));
          for (final drawn in [
            find.descendant(of: rows, matching: find.byType(RichText)),
            // What scrolls out of the strip is cut there.
            find.byType(NfTabs),
          ]) {
            for (final one in drawn.evaluate()) {
              final box = one.renderObject! as RenderBox;
              final end = box.localToGlobal(box.size.topRight(Offset.zero));
              expect(end.dx, lessThanOrEqualTo(edge - padding.end));
            }
          }
        },
      );

      testWidgets('it has no large layer that fades or filters over the film', (
        tester,
      ) async {
        await _stage().pump(tester, _tv, tab: tab, settle: false);
        for (var i = 0; i < 5; i++) {
          for (final layer in effectLayers(tester, routeAround(_panel))) {
            expect(
              layer.width * layer.height,
              lessThan(.4 * 960 * 540),
              reason: '$layer after ${i * 60} ms',
            );
          }
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(_panel, findsOneWidget);
      });

      testWidgets('with text at twice its size every word can be read', (
        tester,
      ) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.desktop,
          _tv,
        ]) {
          await _stage().pump(tester, preset, tab: tab, text: 2);
          final texts = tester.renderObjectList<RenderParagraph>(
            find.descendant(of: _panel, matching: find.byType(RichText)),
          );
          expect(texts, isNotEmpty);
          for (final text in texts) {
            final words = '"${text.text.toPlainText()}", ${preset.name}';
            expect(text.didExceedMaxLines, isFalse, reason: '$words is cut');
            expect(
              text.getMinIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(text.size.width + .5),
              reason: '$words breaks in the middle of a word',
            );
          }
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('the film going on draws nothing in it', (tester) async {
        final stage = _stage();
        await stage.pump(tester, _tv, tab: tab);
        await stage.engine.open(
          RemoteSource(
            uri: Uri.parse('https://a.test/film'),
            mediaType: MediaType.progressive,
          ),
          budget: BufferBudget.test,
        );
        stage.engine
          ..becomeReady(duration: const Duration(hours: 2))
          ..setTracks(_tracks('1'));
        await tester.pumpAndSettle();
        var told = 0;
        stage.playback.addListener(() => told++);
        for (var second = 1; second <= 3; second++) {
          final now = stage.engine.current;
          stage.engine.emit(
            now.copyWith(
              clock: now.clock.copyWith(anchor: Duration(seconds: second)),
              buffered: Duration(seconds: second + 20),
            ),
          );
          await tester.idle();
          expect(tester.binding.hasScheduledFrame, isFalse);
        }
        expect(told, greaterThan(0), reason: 'the player has heard of it');

        stage.data.value = PanelData(sources: _all.sources.sublist(1));
        expect(tester.binding.hasScheduledFrame, isTrue);
      });
    });
  }

  for (final locale in ['en', 'hi', 'kn']) {
    testWidgets('No tab of six is cut short on a TV, $locale', (tester) async {
      await _stage().pump(
        tester,
        _tv,
        tab: PlayerPanelTab.files,
        locale: Locale(locale),
      );
      final names = find.descendant(
        of: find.byKey(PlayerKeys.panel),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is NfInteractive &&
              (widget.stopId?.startsWith('player.panel.tabs.') ?? false),
        ),
      );
      expect(names, findsNWidgets(6));
      for (final name in tester.renderObjectList<RenderParagraph>(
        find.descendant(of: names, matching: find.byType(RichText)),
      )) {
        expect(name.didExceedMaxLines, isFalse, reason: '${name.text}');
      }
    });
  }

  // The largest text on the narrowest panel, a phone's on its side.
  testWidgets('In every language the open tab stands whole, and a piece of the '
      'ones beside it', (tester) async {
    final row = find.descendant(
      of: find.byKey(PlayerKeys.panel),
      matching: find.byType(NfTabs),
    );
    for (final locale in AppLocalizations.supportedLocales) {
      // The framework has no texts in it, and a test's app asks for them.
      if (locale == const Locale('ar', 'apc')) continue;
      await _stage().pump(
        tester,
        FormFactorPreset.phoneLandscape,
        tab: PlayerPanelTab.sources,
        locale: locale,
        text: 2,
      );
      final tabs = tester.widget<NfTabs>(row).tabs;
      expect(tabs, hasLength(6));
      Rect wordOf(int i) => tester.getRect(
        find.descendant(of: row, matching: find.text(tabs[i].label)),
      );
      // The widest one but for the first and the last, which have one neighbour.
      final widest = [
        1,
        2,
        3,
        4,
      ].reduce((a, b) => wordOf(b).width > wordOf(a).width ? b : a);
      tester.widget<NfTabs>(row).onSelected(tabs[widest].id);
      await tester.pumpAndSettle();
      final box = tester.getRect(row);
      final word = wordOf(widest);
      final reason = '$locale: ${tabs[widest].label}, $word in $box';
      expect(word.left, greaterThan(box.left), reason: reason);
      expect(word.right, lessThan(box.right), reason: reason);
      for (final beside in [wordOf(widest - 1), wordOf(widest + 1)]) {
        expect(
          beside.intersect(box).width,
          greaterThan(math.min(20, beside.width - 1)),
          reason: '$reason, beside it $beside',
        );
      }
    }
  });

  testWidgets('The links go and come back under it: a row has the focus all '
      'along', (tester) async {
    final stage = _stage();
    stage.data.value = PanelData(sources: _all.sources, currentSourceIndex: 1);
    await stage.pump(tester, _tv, tab: PlayerPanelTab.sources);
    expect(focusedStopId(), 'player.panel.sources.1');

    stage.data.value = PanelData.empty;
    await tester.pumpAndSettle();
    expect(find.byType(SourceRowTile), findsNothing);
    expect(find.byType(NfChip), findsNothing);
    expect(focusedStopId(), 'player.panel.audio.track.Track of 1');

    stage.data.value = PanelData(
      sources: [
        for (final name in ['A 1080p', 'B 720p'])
          StreamResult(url: 'https://b.test/$name', source: name),
      ],
      currentSourceIndex: 0,
    );
    await tester.pumpAndSettle();
    expect(find.byType(SourceRowTile), findsNWidgets(2));
    expect(focusedStopId(), 'player.panel.sources.0');
    expect(_panel, findsOneWidget);
  });
}
