import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart' show Material, MaterialType;
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show CuePlacement, TextCue;

import '../../../settings/settings.dart' show PlayerSettings;
import '../../application/playback_notifier.dart';
import '../../domain/side_car_subtitles.dart';
import '../../domain/subtitle_style.dart';
import '../due_lines.dart';
import 'player_fade.dart';

/// The subtitles that the app draws over the film: those of a file that it reads
/// itself, else the lines that the engine leaves to it (`CuesChanged`). A second
/// subtitle, which only an engine has, stands at the top: nobody has to find out
/// which of the two a line is of, and neither moves the other.
///
/// They lie in the player and not in the picture, so no fit moves, stretches or
/// cuts them. Their size is a share of the player's shorter side, as an engine's
/// own is of the picture's height, so the system's text size has no part in it.
///
/// Nothing is built between two lines ([DueLines]).
///
/// An engine that draws the film's own lines is told where they stand, by the same
/// rule ([SubtitleRoom.place]).
class PlayerSubtitles extends StatefulWidget {
  const PlayerSubtitles({
    super.key,
    required this.device,
    required this.playback,
    required this.files,
    required this.settings,
    this.weak = false,
    this.topInset = 0,
    this.bottomInset = 0,
    this.between,
    this.covered = EdgeInsets.zero,
  });

  final DeviceClass device;
  final PlaybackNotifier playback;
  final SideCarSubtitles files;

  /// How they look.
  final PlayerSettings settings;

  /// See `PlayerBars.weak`.
  final bool weak;

  /// How much of the player its bars cover while they show: the lines make room
  /// for them.
  final double topInset;
  final double bottomInset;

  /// What the discs leave the lines, while they are up. The lines are as small
  /// then as they have to be to stand in there, all of them.
  final LinesRoom? between;

  /// What of the player the options panel covers, or the card of the next episode
  /// at its side. The lines stand in the room that is left, as large as without
  /// it: whoever changes how they look sees it. Only while the discs are up too
  /// may they have to be smaller there, since a narrow line has more rows
  /// ([between]).
  final EdgeInsets covered;

  @override
  State<PlayerSubtitles> createState() => _PlayerSubtitlesState();
}

class _PlayerSubtitlesState extends State<PlayerSubtitles> {
  late DueLines _due;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _place();
  }

  @override
  void didUpdateWidget(PlayerSubtitles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playback != widget.playback ||
        oldWidget.files != widget.files) {
      _ignore(oldWidget.playback);
      _listen();
    }
    _place();
  }

  @override
  void dispose() {
    _ignore(widget.playback);
    super.dispose();
  }

  void _listen() {
    final PlayerSubtitles(:playback, :files) = widget;
    _due = DueLines(playback, files)..addListener(_changed);
    playback
      ..addListener(_place)
      ..secondCues.addListener(_changed);
  }

  void _ignore(PlaybackNotifier playback) {
    playback
      ..removeListener(_place)
      ..secondCues.removeListener(_changed);
    _due.dispose();
  }

  void _changed() => setState(() {});

  void _place() {
    final PlayerSubtitles(:playback, :bottomInset, :between, :covered) = widget;
    if (!playback.capabilities.rendersTextSubtitles) return;
    playback.engineSubtitles.place((
      size: MediaQuery.sizeOf(context),
      textScaler: MediaQuery.textScalerOf(context),
      bars: bottomInset,
      between: between,
      // Below a panel that comes from there the engine's picture ends.
      covered: covered.copyWith(top: 0, bottom: 0),
    ));
  }

  @override
  Widget build(BuildContext context) =>
      _due.value.isEmpty && widget.playback.secondCues.value.isEmpty
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: ExcludeSemantics(
            // A new line paints nothing but itself.
            child: RepaintBoundary(
              child: Material(
                type: MaterialType.transparency,
                child: LayoutBuilder(
                  builder: (context, box) => Padding(
                    padding: widget.covered,
                    child: _lines(context, box.biggest),
                  ),
                ),
              ),
            ),
          ),
        );

  Widget _lines(BuildContext context, Size area) {
    final PlayerSubtitles(
      :settings,
      :topInset,
      :bottomInset,
      :between,
      :covered,
    ) = widget;
    // The setting lifts those that stand at the bottom. A line whose maker put
    // it elsewhere stays there.
    final (bottom: low, :size, :cue) = SubtitleRoom.app(settings, area).place(
      bars: bottomInset,
      between: between,
      left: covered.left,
      right: covered.right,
    );
    final edge = subtitleEdge(area);
    // The discs are in the middle, so they are as far from the upper edge.
    final overDiscs = between == null
        ? double.infinity
        : between.high - cue.height;
    final side = area.width * .05;

    List<Widget> at(CuePlacement place) => [
      for (final cue in _due.value)
        if (cue.placement == place) SubtitleLine(cue, settings, size: size),
    ];
    final top = [
      ...at(CuePlacement.top),
      for (final cue in widget.playback.secondCues.value)
        SubtitleLine(cue, settings, size: size),
    ];
    final middle = at(CuePlacement.middle);
    // The one that came first keeps its place, and the next one stands over it.
    final bottom = at(CuePlacement.bottom).reversed.toList();

    // As the bars come.
    final slide = PlayerFade.on(context, widget.device, weak: widget.weak)
        ? const Duration(milliseconds: 200)
        : Duration.zero;
    return Stack(
      children: [
        if (top.isNotEmpty)
          AnimatedPositioned(
            key: const ValueKey(CuePlacement.top),
            duration: slide,
            curve: Curves.easeOut,
            top: math.max(edge, math.min(topInset + edge / 2, overDiscs)),
            left: side,
            right: side,
            child: _Together(top),
          ),
        if (middle.isNotEmpty)
          Positioned.fill(
            key: const ValueKey(CuePlacement.middle),
            left: side,
            right: side,
            child: Center(child: _Together(middle)),
          ),
        if (bottom.isNotEmpty)
          AnimatedPositioned(
            key: const ValueKey(CuePlacement.bottom),
            duration: slide,
            curve: Curves.easeOut,
            bottom: low,
            left: side,
            right: side,
            child: _Together(bottom),
          ),
      ],
    );
  }
}

class _Together extends StatelessWidget {
  const _Together(this.lines);

  final List<Widget> lines;

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, children: lines);
}

/// One subtitle in the look that [settings] give it, with letters [size] high:
/// its text over its outline, in a box where there is to be one.
class SubtitleLine extends StatelessWidget {
  const SubtitleLine(this.cue, this.settings, {super.key, required this.size});

  final TextCue cue;
  final PlayerSettings settings;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = sideCarLookFrom(settings);
    final outline = subtitleOutlineWidth(settings.subtitleOutline);
    return Padding(
      padding: EdgeInsets.only(top: size * .15),
      child: DecoratedBox(
        decoration: BoxDecoration(color: look.backgroundColor),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: size * .3,
            vertical: size * .05,
          ),
          child: Stack(
            children: [
              // Text has no outline of its own, so a stroked copy lies under it.
              if (outline > 0)
                _text(
                  look,
                  under: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = outline
                    ..strokeJoin = StrokeJoin.round
                    ..color = look.outlineColor,
                ),
              _text(look),
            ],
          ),
        ),
      ),
    );
  }

  /// The letters, or their outline with [under].
  Widget _text(SideCarLook look, {Paint? under}) {
    final bold = settings.subtitleBold;
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: size,
          fontFamily: look.fontFamily,
          fontWeight: subtitleWeight(settings),
          height: 1.2,
          color: under == null ? look.color : null,
          foreground: under,
        ),
        children: [
          for (final span in cue.spans)
            TextSpan(
              text: span.text,
              style: TextStyle(
                // A colour of the file's own, as opaque as the person has them.
                color: switch (span.textArgb) {
                  final argb? when under == null => _withAlphaOf(
                    look.color,
                    Color(argb),
                  ),
                  _ => null,
                },
                decoration: span.underline && under == null
                    ? TextDecoration.underline
                    : null,
                fontStyle: span.italic ? FontStyle.italic : null,
                // Bolder than the line round it, also where that is bold.
                fontWeight: !span.bold
                    ? null
                    : bold
                    ? FontWeight.w900
                    : FontWeight.w700,
              ),
            ),
        ],
      ),
      textAlign: TextAlign.center,
      textDirection: Bidi.detectRtlDirectionality(cue.text)
          ? TextDirection.rtl
          : TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    );
  }

  static Color _withAlphaOf(Color look, Color own) =>
      own.withValues(alpha: own.a * look.a);
}
