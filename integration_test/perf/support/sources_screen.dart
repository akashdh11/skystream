/// The sources list on its own over a picture, set up as the app sets up a TV,
/// for the perf suites: what a person sees who opens the sources of a title,
/// or changes the source while a film plays (plan 4A).
library;

import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/common/sources/source_row.dart';

import 'kit_rail_screen.dart' show kitPerfApp, perfCacheManager;

/// The id every focus stop of the screen's list starts with: link `i` is
/// `perf-sources.<i>`.
const perfSourcesId = 'perf-sources';

/// [count] made-up links, best first, as the sources panel gives them to its
/// list: the first the top pick, the others ready to play. No add-on, scraper
/// or release of these names exists.
///
/// Link `i` reads the same however many there are, so links that arrive after
/// it change nothing in its row.
List<SourceSection> perfSourceSections(int count) => [
  if (count > 0)
    SourceSection(
      id: 'top',
      heading: 'Top pick',
      tone: SourceSectionTone.topPick,
      rows: [_link(0)],
    ),
  if (count > 1)
    SourceSection(
      id: 'ready',
      heading: 'Ready to play (${count - 1})',
      rows: [
        for (var i = 1; i < _all; i++)
          if (_isAmong(count, i)) _link(i),
      ],
    ),
];

/// The 60 links as the player gives them to its Sources tab, in one section
/// without a heading, the first one playing: [checked] of them with what their
/// check found, the others with theirs under way.
List<SourceSection> perfSourceRows({required int checked}) => [
  SourceSection(
    id: 'all',
    rows: [
      for (var i = 0; i < _all; i++)
        _link(
          i,
          playing: i == 0,
          reach: !_isAmong(checked, i)
              ? SourceReach.checking
              : i % 5 == 4
              ? SourceReach.unreachable
              : SourceReach.reachable,
        ),
    ],
  ),
];

/// How many links there are once all have landed.
const _all = 60;

/// Whether link [i] is among the first [count] to land: they come in another
/// order than they stand in, the first one first, so that each ten lands among
/// those that are there, on the screen as below it.
bool _isAmong(int count, int i) => i * 7 % _all < count;

/// Link [i]: a fifth each of 4K, 1080p (two fifths), 720p and unknown, every
/// third a torrent, and a long release name, which is what costs a row its
/// layout.
SourceRow _link(int i, {SourceReach? reach, bool playing = false}) => SourceRow(
  id: i,
  title: 'Made-up scraper ${i % 7}, server ${i + 1}',
  provider: 'Scraper ${i % 7}',
  detail:
      'Some.Film.2019.PART.$i.2160p.WEB-DL.DDP5.1.H.265-GROUP$i '
      'with a second line of words, as add-ons write them',
  height: const [2160, 1080, 1080, 720, null][i % 5],
  bytes: 700000000 + i * 137000000,
  seeders: i % 3 == 0 ? 10 + i * 3 : null,
  language: i.isEven ? 'English' : null,
  tags: {if (i % 5 == 0) SourceTag.hdr, if (i % 3 == 0) SourceTag.torrent},
  reach: reach ?? (i % 4 == 0 ? SourceReach.reachable : SourceReach.notChecked),
  playing: playing,
);

/// A TV screen of one [SourceList] at the end of the screen, over a [_Picture]
/// that fills the screen, with nothing else of the app. The cards are as wide as
/// the sources panel is on a TV, the rows as wide as the player's tab.
class SourcesPerfScreen extends StatelessWidget {
  const SourcesPerfScreen({
    super.key,
    required this.sections,
    required this.playing,
    this.look = SourceLook.cards,
  });

  /// The links that have arrived: [perfSourceSections] for the cards, and
  /// [perfSourceRows] for the rows.
  final ValueListenable<List<SourceSection>> sections;

  /// Whether the picture moves, 24 times a second. A suite starts it once the
  /// screen is idle, since a moving picture never is.
  final ValueListenable<bool> playing;

  /// How the list draws its links.
  final SourceLook look;

  @override
  Widget build(BuildContext context) => kitPerfApp(
    cacheManager: perfCacheManager,
    localizationsDelegates: appLocalizationsDelegates,
    home: Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: _Picture(playing: playing)),
          PositionedDirectional(
            top: 0,
            bottom: 0,
            end: 0,
            width: look == SourceLook.cards ? 360 : 460,
            child: Builder(
              builder: (context) => ColoredBox(
                color: context.nf.colors.sheet,
                child: ValueListenableBuilder(
                  valueListenable: sections,
                  builder: (context, sections, _) => SourceList(
                    id: perfSourcesId,
                    look: look,
                    waiting: look == SourceLook.cards && sections.isEmpty,
                    entry: look == SourceLook.cards ? null : 0,
                    autofocus: true,
                    sections: sections,
                    onPick: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A stand-in for a film: twelve bars in the screen's colours, each a little
/// further on in every picture, in a layer of its own. It takes no layout, as
/// a video's texture takes none, but the whole screen is drawn again for each
/// of its pictures, 24 a second while [playing].
class _Picture extends StatefulWidget {
  const _Picture({required this.playing});

  final ValueListenable<bool> playing;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  final ValueNotifier<int> _shown = ValueNotifier(0);
  Timer? _next;

  @override
  void initState() {
    super.initState();
    widget.playing.addListener(_onPlaying);
    _onPlaying();
  }

  void _onPlaying() {
    _next?.cancel();
    _next = widget.playing.value
        ? Timer.periodic(
            const Duration(microseconds: 41667),
            (_) => _shown.value++,
          )
        : null;
  }

  @override
  void dispose() {
    widget.playing.removeListener(_onPlaying);
    _next?.cancel();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(painter: _PicturePainter(_shown)));
}

class _PicturePainter extends CustomPainter {
  _PicturePainter(this.shown) : super(repaint: shown);

  final ValueListenable<int> shown;

  static const _bars = 12;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / _bars;
    final paint = Paint();
    for (var bar = 0; bar < _bars; bar++) {
      final step = (bar + shown.value) % _bars;
      paint.color = HSVColor.fromAHSV(
        1,
        step * 360 / _bars,
        0.5,
        0.35,
      ).toColor();
      canvas.drawRect(
        Rect.fromLTWH(bar * width, 0, width + 1, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PicturePainter oldDelegate) => oldDelegate.shown != shown;
}
