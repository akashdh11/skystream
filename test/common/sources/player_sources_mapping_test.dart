// Plan 4A (Task 4A-3a; contract 1, "Today's PlayerSourcesTab, input by input"):
// the player's Sources tab, built from `SourceList` and `SourceFilterStrip`
// alone. It does what today's tab does: each test here says which of its tests
// it stands for, in `player_panel_test.dart` (P) and
// `player_anchored_list_test.dart` (A), which have gone with the old panel.
//
// Not here, because it is the player's own: that a pick closes the panel, the
// panel's tab strip and its close button, and its Files and Episodes tabs.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfChip;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, focusedStopId, press;
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/features/player/domain/source_facts.dart'
    show sourceFactsOf;
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import 'source_list_support.dart';

/// The nine inputs of today's tab.
@immutable
class _Inputs {
  const _Inputs({
    required this.sources,
    this.currentIndex = 0,
    this.anchorIndex,
    this.probes = const {},
    this.failed = const {},
    this.played = const {},
    this.qualityFilteredFallback = false,
    this.notes = const {},
  });

  final List<StreamResult> sources;
  final int currentIndex;
  final int? anchorIndex;
  final Map<int, ProbeOutcome> probes;
  final Set<int> failed;
  final Set<int> played;
  final bool qualityFilteredFallback;

  /// Not one of today's: what the player says of a source right now.
  final Map<int, String> notes;
}

/// The tab as the player can build it, by the contract's table.
class _Tab extends StatefulWidget {
  const _Tab(this.inputs, {required this.autofocus, required this.onPick});

  final _Inputs inputs;
  final bool autofocus;
  final ValueChanged<int> onPick;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  static const Map<String, int> _heights = {
    '4K': 2160,
    '2K': 1440,
    '1080p': 1080,
    '720p': 720,
    '480p': 480,
    '360p': 360,
  };

  SourceTier? _wanted;

  SourceRow _rowOf(int index, StreamResult stream) {
    final _Inputs(:currentIndex, :probes, :failed, :played, :notes) =
        widget.inputs;
    final facts = sourceFactsOf(stream);
    return SourceRow(
      id: index,
      title: facts.title,
      provider: sourceProvider(stream),
      height: _heights[facts.quality],
      bytes: facts.bytes,
      seeders: facts.seeders,
      reach: SourceReach.values.byName(
        sourceReachabilityOf(
          stream,
          probes[index],
          hasPlayed: played.contains(index),
        ).name,
      ),
      note: notes[index],
      playing: index == currentIndex,
      unplayable: failed.contains(index),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final _Inputs(
      :sources,
      :anchorIndex,
      :currentIndex,
      :qualityFilteredFallback,
    ) = widget.inputs;
    final rows = [
      for (final (index, stream) in sources.indexed) _rowOf(index, stream),
    ];
    if (rows.isEmpty) return Text(l10n.playerNoStreamsFound);
    final tiers = tiersOf(rows);
    // A tier that has gone is no filter, and is one again when it comes back.
    final filter = tiers.contains(_wanted) ? _wanted : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tiers.length > 1)
          SourceFilterStrip(
            id: 'quality',
            filters: [
              for (final tier in tiers)
                SourceFilter(
                  name: tier.label,
                  label: tier.label,
                  selected: tier == filter,
                ),
            ],
            onToggle: (chip) => setState(() {
              final tier = tiers.firstWhere((tier) => tier.label == chip.name);
              _wanted = tier == filter ? null : tier;
            }),
          ),
        Expanded(
          child: SourceList(
            // Another filter is another list, which opens anew.
            key: ValueKey(filter),
            id: 'sources',
            look: SourceLook.rows,
            sections: [
              SourceSection(id: 'all', rows: rowsOfTier(rows, filter)),
            ],
            leading: [
              if (qualityFilteredFallback && filter == null)
                Text(l10n.playerQualityFilterDropped),
            ],
            entry: anchorIndex ?? currentIndex,
            autofocus: widget.autofocus,
            onPick: (row) => widget.onPick(row.id),
          ),
        ),
      ],
    );
  }
}

/// A page with a stop over the tab, whose inputs a test changes as the player's
/// live data does.
class _Panel extends StatefulWidget {
  const _Panel(
    this.inputs, {
    super.key,
    this.autofocus = true,
    this.shown = true,
    this.height,
  });

  final _Inputs inputs;
  final bool autofocus;
  final bool shown;
  final double? height;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  late _Inputs inputs = widget.inputs;
  late bool shown = widget.shown;
  final List<int> picked = [];

  void show(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const TestStop('header', size: Size(100, 30)),
      if (shown)
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 460,
              height: widget.height,
              child: _Tab(
                inputs,
                autofocus: widget.autofocus,
                onPick: picked.add,
              ),
            ),
          ),
        ),
    ],
  );
}

StreamResult _stream(String name, String source, [String provider = '']) =>
    StreamResult(
      url: 'https://$name.test/film',
      source: source,
      providerName: provider,
    );

/// Today's three: a torrent add-on's, a server's, and one that says nothing.
final List<StreamResult> _three = [
  _stream('a', '1080p · 2.1 GB · 👤 45', 'Lumentrio'),
  _stream('b', 'Vidbay 720p', 'Vidbay'),
  _stream('c', 'Server 3', 'Upbrook'),
];

/// Two tiers over three sources.
final List<StreamResult> _tiered = [
  _stream('a', 'Alpha 1080p', 'Lumentrio'),
  _stream('b', 'Bravo 720p', 'Vidbay'),
  _stream('c', 'Charlie 1080p', 'Upbrook'),
];

List<StreamResult> _many(int count) => [
  for (var i = 0; i < count; i++) _stream('$i', 'Server $i', 'Provider $i'),
];

void main() {
  setUpAll(loadAppTestFonts);

  Future<_PanelState> pump(
    WidgetTester tester,
    _Inputs inputs, {
    FormFactorPreset preset = FormFactorPreset.tv,
    bool autofocus = true,
    bool shown = true,
    double? height,
  }) async {
    final key = GlobalKey<_PanelState>();
    await pumpAppScreen(
      tester,
      _Panel(
        inputs,
        key: key,
        autofocus: autofocus,
        shown: shown,
        height: height,
      ),
      preset: preset,
    );
    await tester.pumpAndSettle();
    return key.currentState!;
  }

  /// What the row of the source at [index] says that the check found: "●" for its
  /// dot, else the word it has. Null where it says nothing.
  String? foundOf(WidgetTester tester, int index) =>
      dotOf(tester, index) != null
      ? '●'
      : factsOf(tester, index)
            .where(
              const {
                'Checking…',
                'Not a video',
                "Can't seek",
                'Unknown',
                'Not checked',
              }.contains,
            )
            .firstOrNull;

  List<int> rows(WidgetTester tester) => [
    for (final tile in tester.widgetList<SourceRowTile>(
      find.byType(SourceRowTile),
    ))
      tile.row.id,
  ];

  List<String> chips(WidgetTester tester) => [
    for (final chip in tester.widgetList<NfChip>(find.byType(NfChip)))
      chip.label,
  ];

  /// Whether the row at [index] shows whole in the list.
  bool shows(WidgetTester tester, int index) {
    final row = tester.getRect(tileOf(index));
    final view = viewOf(tester);
    return row.top >= view.top - 0.01 && row.bottom <= view.bottom + 0.01;
  }

  group('sources', () {
    testWidgets('shows quality, size and seeders, and marks what is playing '
        '(P: the same)', (tester) async {
      await pump(tester, _Inputs(sources: _three));
      expect(factsOf(tester, 0), [
        '1080p',
        '2.1 GB',
        'Lumentrio',
        '45 seeders',
      ]);
      expect([for (var i = 0; i < 3; i++) isTicked(i)], [true, false, false]);
    });

    testWidgets('shows what the check found, nothing where nobody asked or no '
        'answer came, and what playing it proved (P: shows what the health probe '
        'found)', (tester) async {
      final page = await pump(
        tester,
        _Inputs(
          sources: _three,
          currentIndex: -1,
          probes: const {
            0: ProbeOutcome.healthy,
            1: ProbeOutcome.unhealthy,
            2: ProbeOutcome.trying,
          },
        ),
      );
      List<String?> found() => [
        for (var index = 0; index < 3; index++) foundOf(tester, index),
      ];
      expect(found(), ['●', null, 'Checking…']);
      page.show(
        () => page.inputs = _Inputs(
          sources: _three,
          currentIndex: -1,
          probes: const {1: ProbeOutcome.notVideo, 2: ProbeOutcome.unseekable},
        ),
      );
      await tester.pump();
      expect(found(), [null, 'Not a video', "Can't seek"]);
      // A source that has shown its picture was reached, whatever the check
      // said; that it can't seek stays true.
      page.show(
        () => page.inputs = _Inputs(
          sources: _three,
          currentIndex: -1,
          probes: const {1: ProbeOutcome.unhealthy, 2: ProbeOutcome.unseekable},
          played: const {0, 1, 2},
        ),
      );
      await tester.pump();
      expect(found(), ['●', '●', "Can't seek"]);
    });

    testWidgets(
      'a source with no provider gets no line for one (P: the same)',
      (tester) async {
        await pump(
          tester,
          _Inputs(
            sources: [_stream('a', 'PodCloud [1080p]')],
            currentIndex: -1,
          ),
        );
        expect(find.textContaining('PodCloud'), findsOneWidget);
        expect(factsOf(tester, 0), ['1080p']);
      },
    );

    testWidgets('a source that would not play says why, where the player says '
        'so, and not that it is reachable', (tester) async {
      await pump(
        tester,
        _Inputs(
          sources: _three,
          probes: const {1: ProbeOutcome.healthy},
          failed: const {1},
          notes: const {1: 'Blocked (403)'},
        ),
      );
      expect(factsOf(tester, 1), ['Blocked (403)', '720p']);
      expect(foundOf(tester, 1), isNull);
    });

    testWidgets(
      'a pick tells the index (P: a pick closes the panel and reports '
      'the index it chose), by a tap and by OK',
      (tester) async {
        final page = await pump(tester, _Inputs(sources: _three));
        await press(tester, 'DO');
        await tester.tap(find.text('Server 3'));
        expect(page.picked, [1, 2]);
      },
    );

    testWidgets('with no source at all it says so', (tester) async {
      await pump(tester, const _Inputs(sources: []));
      expect(find.text('No sources found.'), findsOneWidget);
    });
  });

  group('the quality filter', () {
    testWidgets(
      'has a chip for each tier there is, the highest first, none for '
      'a source that says nothing, and none at all where there is no choice '
      '(P: one pill per tier present; a source of unknown quality gets no '
      'pill; one tier is not a choice)',
      (tester) async {
        await pump(tester, _Inputs(sources: _tiered.reversed.toList()));
        expect(chips(tester), ['1080p', '720p']);
        await pump(tester, _Inputs(sources: _three));
        expect(chips(tester), ['1080p', '720p']);
        expect(find.text('Server 3'), findsOneWidget);
        await pump(tester, _Inputs(sources: _many(3)));
        expect(chips(tester), isEmpty);
      },
    );

    testWidgets(
      'narrows the list, and the same press takes it off; a row keeps '
      'its index, and the mark is on the same source (P: a pill narrows the '
      'list; a filtered row still reports its own index; the tick follows '
      'the filter)',
      (tester) async {
        final page = await pump(
          tester,
          _Inputs(sources: _tiered, currentIndex: 2),
          preset: FormFactorPreset.phonePortrait,
        );
        Finder chip(String tier) => find.widgetWithText(NfChip, tier);
        expect(rows(tester), [0, 1, 2]);
        await tester.tap(chip('1080p'));
        await tester.pumpAndSettle();
        expect(rows(tester), [0, 2]);
        expect(isTicked(0), isFalse);
        expect(isTicked(2), isTrue);
        await tester.tap(chip('1080p'));
        await tester.pumpAndSettle();
        expect(rows(tester), [0, 1, 2]);
        await tester.tap(chip('720p'));
        await tester.pumpAndSettle();
        expect(rows(tester), [1]);
        await tester.tap(tileOf(1));
        expect(page.picked, [1]);
      },
    );

    testWidgets(
      'a line over the rows says why a source below the preference is '
      'there, and goes once a person filters (P: says why a source below the '
      'preference is in the list; the fallback banner goes)',
      (tester) async {
        await pump(
          tester,
          _Inputs(sources: _tiered, qualityFilteredFallback: true),
          preset: FormFactorPreset.phonePortrait,
        );
        final line = find.text(
          'Nothing matched your quality preference, so every source is listed.',
        );
        expect(line, findsOneWidget);
        expect(
          tester.getRect(line).bottom,
          lessThanOrEqualTo(tester.getRect(tileOf(0)).top),
        );
        await tester.tap(find.widgetWithText(NfChip, '720p'));
        await tester.pumpAndSettle();
        expect(line, findsNothing);
      },
    );
  });

  group('on a remote', () {
    testWidgets('Up from the first row goes to the chips, not past them, and '
        'Down comes back (P: UP from the list lands on the strip)', (
      tester,
    ) async {
      for (final fallback in [false, true]) {
        await pump(
          tester,
          _Inputs(sources: _tiered, qualityFilteredFallback: fallback),
        );
        expectFocus('sources.0');
        await press(tester, 'U');
        await tester.pumpAndSettle();
        expect(focusedStopId(), startsWith('quality.'));
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('sources.0');
        await press(tester, 'UU');
        await tester.pumpAndSettle();
        expectFocus('header');
      }
    });

    testWidgets(
      'Down goes to the source that plays, wherever that is: from the '
      'tabs over it, which leave the focus alone, and from a chip that was '
      'just pressed',
      (tester) async {
        for (final preset in const [
          FormFactorPreset.tv,
          FormFactorPreset.desktop,
        ]) {
          await pump(
            tester,
            _Inputs(
              sources: [
                for (var i = 0; i < 40; i++)
                  _stream('$i', 'Server $i ${i.isEven ? '1080p' : '720p'}'),
              ],
              currentIndex: 30,
            ),
            preset: preset,
            autofocus: false,
          );
          final top = tester.getRect(tileOf(30)).top;
          for (var i = 0; i < 9 && focusedStopId() != 'quality.1080p'; i++) {
            await press(tester, 'D');
          }
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expectFocus('sources.30');
          expect(tester.getRect(tileOf(30)).top, top);

          for (var i = 0; i < 40 && focusedStopId() != 'quality.1080p'; i++) {
            await press(tester, 'U');
          }
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expectFocus('quality.1080p');
          final list = tester.getRect(find.byType(SourceList));
          final tile = tester.getRect(tileOf(30));
          expect(list.contains(tile.topLeft), isTrue);
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expectFocus('sources.30');
          expect(tester.getRect(tileOf(30)), tile);
        }
      },
    );

    testWidgets('every chip can be reached (P: every pill is reachable)', (
      tester,
    ) async {
      const tiers = ['4K', '2K', '1080p', '720p', '480p', '360p'];
      await pump(
        tester,
        _Inputs(
          sources: [for (final tier in tiers) _stream(tier, 'Src $tier')],
        ),
      );
      expect(chips(tester), tiers);
      final seen = <String?>{};
      await press(tester, 'U');
      for (final key in [...List.filled(6, 'L'), ...List.filled(6, 'R')]) {
        await press(tester, key);
        seen.add(focusedStopId());
      }
      expect(seen, {for (final tier in tiers) 'quality.$tier'});
    });

    testWidgets('a chip keeps the focus when it narrows the list and when it '
        'is taken off (P: the pill keeps focus)', (tester) async {
      await pump(tester, _Inputs(sources: _tiered));
      await press(tester, 'U');
      final chip = focusedStopId()!;
      expect(chip, startsWith('quality.'));
      for (var i = 0; i < 2; i++) {
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expectFocus(chip);
        expect(rows(tester).length, i == 0 ? lessThan(3) : 3);
      }
    });

    testWidgets(
      'a filter lets go of the list when its tier goes, and the focus '
      'is on a row (P: a filter whose tier stops existing)',
      (tester) async {
        final page = await pump(tester, _Inputs(sources: _tiered));
        await press(tester, 'U');
        while (focusedStopId() != 'quality.720p') {
          await press(tester, 'R');
        }
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(rows(tester), [1]);
        page.show(
          () => page.inputs = _Inputs(sources: [_tiered[0], _tiered[2]]),
        );
        await tester.pumpAndSettle();
        expect(rows(tester), [0, 1]);
        expect(find.text('Alpha 1080p'), findsOneWidget);
        expect(find.text('Charlie 1080p'), findsOneWidget);
        expect(focusedStopId(), startsWith('sources.'));
      },
    );
  });

  group('where it opens', () {
    testWidgets('on the source that plays, or on the one the player names, '
        'which is not marked for it (A: anchorIndex defaults to currentIndex '
        'and, when given, wins the anchor but not the tick)', (tester) async {
      await pump(tester, _Inputs(sources: _many(4), currentIndex: 2));
      expectFocus('sources.2');
      expect(isTicked(2), isTrue);
      await pump(
        tester,
        _Inputs(sources: _many(4), currentIndex: 3, anchorIndex: 1),
      );
      expectFocus('sources.1');
      expect(isTicked(1), isFalse);
      expect(isTicked(3), isTrue);
    });

    testWidgets('on the first row where neither is there (A: an out-of-range '
        'anchor falls back to the first row)', (tester) async {
      await pump(
        tester,
        _Inputs(sources: _many(4), currentIndex: -1, anchorIndex: 9),
      );
      expectFocus('sources.0');
      expect(rows(tester).where(isTicked), isEmpty);
    });

    testWidgets('in the middle of a long list, by a remote and by touch, with '
        'and without the line over the rows (A: opens centred on the anchor; '
        'the fallback banner shifts the anchor by one row)', (tester) async {
      for (final preset in [
        FormFactorPreset.tv,
        FormFactorPreset.phonePortrait,
      ]) {
        for (final fallback in [false, true]) {
          final tv = preset == FormFactorPreset.tv;
          await pump(
            tester,
            _Inputs(
              sources: _many(40),
              currentIndex: 30,
              qualityFilteredFallback: fallback,
            ),
            preset: preset,
            autofocus: tv,
          );
          expect(
            tester.getCenter(tileOf(30)).dy,
            // The row counts with the gap under it.
            moreOrLessEquals(viewOf(tester).center.dy, epsilon: 3),
          );
          expect(focusedStopId(), tv ? 'sources.30' : isNull);
        }
      }
    });

    testWidgets('at its end near the end, and at the top for the first row and '
        'in a list that fits (A: an anchor near the end; anchor zero; a list '
        'that fits)', (tester) async {
      await pump(tester, _Inputs(sources: _many(40), currentIndex: 39));
      var scroll = scrollOf(tester);
      expect(scroll.pixels, moreOrLessEquals(scroll.maxScrollExtent));
      expect(shows(tester, 39), isTrue);
      for (final (count, index) in [(40, 0), (3, 2)]) {
        await pump(tester, _Inputs(sources: _many(count), currentIndex: index));
        scroll = scrollOf(tester);
        expect(scroll.pixels, 0);
        expectFocus('sources.$index');
      }
    });
  });

  group('once it is open', () {
    testWidgets(
      'another source that plays moves neither the list nor the focus '
      '(A: a later anchorIndex neither scrolls nor moves focus)',
      (tester) async {
        final page = await pump(
          tester,
          _Inputs(sources: _many(40), currentIndex: 30),
        );
        final at = tester.getRect(tileOf(30));
        page.show(
          () => page.inputs = _Inputs(
            sources: _many(40),
            currentIndex: 31,
            anchorIndex: 31,
          ),
        );
        await tester.pumpAndSettle();
        expectFocus('sources.30');
        expect(tester.getRect(tileOf(30)).top, moreOrLessEquals(at.top));
        expect(isTicked(31), isTrue);
        expect(isTicked(30), isFalse);
      },
    );

    testWidgets('a list that shrinks under the row with the focus keeps it, on '
        'a row that shows (A: the list shrinking under the focused row)', (
      tester,
    ) async {
      final page = await pump(
        tester,
        _Inputs(sources: _many(40), currentIndex: 30),
      );
      page.show(
        () => page.inputs = _Inputs(sources: _many(20), currentIndex: 30),
      );
      await tester.pump();
      expectFocus('sources.19');
      expect(shows(tester, 19), isTrue);
    });

    testWidgets('a list that shrinks by touch makes no focus (A: the list '
        'shrinking does not create focus on a touch screen)', (tester) async {
      final page = await pump(
        tester,
        _Inputs(sources: _many(40), currentIndex: 30),
        preset: FormFactorPreset.phonePortrait,
        autofocus: false,
      );
      final before = FocusManager.instance.primaryFocus;
      page.show(
        () => page.inputs = _Inputs(sources: _many(20), currentIndex: 30),
      );
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(before));
      expect(rows(tester), contains(19));
    });

    testWidgets('focus that is parked on the page goes to its row as it opens, '
        'and focus somewhere else stays (A: under the app\'s router)', (
      tester,
    ) async {
      for (final parked in [true, false]) {
        final page = await pump(
          tester,
          _Inputs(sources: _many(40), currentIndex: 30),
          shown: false,
        );
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('header');
        if (parked) {
          FocusManager.instance.primaryFocus!.unfocus(
            disposition: UnfocusDisposition.scope,
          );
          await tester.pump();
          expect(focusedStopId(), isNull);
        }
        page.show(() => page.shown = true);
        await tester.pumpAndSettle();
        expectFocus(parked ? 'sources.30' : 'header');
      }
    });
  });
}
