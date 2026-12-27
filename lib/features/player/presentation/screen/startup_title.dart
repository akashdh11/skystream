import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, NfArtwork, NfArtworkScope, NfContext, NfOwnWay, tvPx;
import 'package:sky_core/sky_core.dart' show LaunchLogo;

import '../../../../common/l10n/own_direction.dart';
import '../../../../common/widgets/label_width.dart' show shownStyleOf;
import '../../../../common/widgets/scaled_line_height.dart';
import '../view_models/player_metrics.dart';
import '../view_models/startup_places.dart';
import 'player_page_name.dart';

/// What opens: the title's logo as its page has shown it, else its name in large
/// type, and the episode under it. It takes no more than the room it is given. Where
/// that is little it lets go of the episode first, then of the logo, and last of the
/// name.
///
/// Nothing waits for the logo and no network is asked for it: it is on this device
/// already. Where its file is gone all the same, the name has its place.
class StartupTitle extends StatefulWidget {
  const StartupTitle({
    super.key,
    required this.metrics,
    required this.places,
    required this.title,
    this.rest,
    this.logo,
  });

  final PlayerMetrics metrics;
  final StartupPlaces places;
  final String title;

  /// "S1 E3 · Whiteout".
  final String? rest;
  final LaunchLogo? logo;

  /// How long the logo's place stays empty at the most.
  static const patience = Duration(milliseconds: 800);

  @override
  State<StartupTitle> createState() => _StartupTitleState();
}

class _StartupTitleState extends State<StartupTitle> {
  Timer? _patience;

  /// Whether the name stands in for the logo. It stays then: the two never change
  /// places before somebody's eyes.
  bool _named = false;

  @override
  void initState() {
    super.initState();
    if (widget.logo != null) {
      _patience = Timer(StartupTitle.patience, _nameIt);
    }
  }

  @override
  void didUpdateWidget(StartupTitle old) {
    super.didUpdateWidget(old);
    // Another episode of the same title has the same logo.
    if (widget.title != old.title) _named = true;
  }

  @override
  void dispose() {
    _patience?.cancel();
    super.dispose();
  }

  void _nameIt() {
    if (mounted && !_named) setState(() => _named = true);
  }

  PlayerMetrics get _metrics => widget.metrics;
  bool get _tv => _metrics.device == DeviceClass.tv;

  /// The room under the logo and under the name, before what goes on.
  double get _underLogo => _tv ? 14 : 12;
  double get _underName => _tv ? 22 : 26;

  TextStyle _restStyle(BuildContext context) =>
      context.nf.typography.body.copyWith(
        color: _metrics.smallOverPicture.color,
        fontSize: _tv ? tvPx(30) : 15,
        fontWeight: FontWeight.w500,
      );

  /// The logo's letters say what they say at any text size, and a name as large as
  /// this one needs no more than a little of it.
  TextScaler get _nameScaler => _metrics.textScaler.clamp(maxScaleFactor: 1.3);

  TextStyle _nameStyle(BuildContext context, double size) =>
      context.nf.typography.display.copyWith(
        color: _metrics.icon,
        fontSize: size,
        height: 1.15,
        letterSpacing: -.018 * size,
      );

  /// The largest size at which the name stands on two lines without a word that is
  /// cut, or the smallest. It is cut where [room] is too low for its lines.
  ({double size, double height, int lines, bool cut})? _nameIn(
    BuildContext context,
    String name,
    Size room,
  ) {
    final sizes = [
      if (_metrics.device case DeviceClass.tablet || DeviceClass.desktop) 56.0,
      44.0,
      36.0,
      28.0,
      22.0,
    ];
    ({double size, double height, int lines, bool cut})? last;
    for (final size in sizes) {
      final painter = TextPainter(
        text: TextSpan(
          text: name,
          style: shownStyleOf(context, _nameStyle(context, size)),
        ),
        textDirection: NfOwnWay.directionOf(context, name, isName: true),
        textScaler: _nameScaler,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: room.width);
      final fits =
          !painter.didExceedMaxLines &&
          painter.minIntrinsicWidth <= room.width &&
          painter.height <= room.height;
      last = (
        size: size,
        height: painter.height,
        lines: math.max(1, painter.computeLineMetrics().length),
        cut: painter.height > room.height,
      );
      painter.dispose();
      if (fits) return last;
    }
    final line = scaledLineHeight(_nameScaler, _nameStyle(context, sizes.last));
    if (room.height < line) return null;
    return last!.cut
        ? (size: last.size, height: line, lines: 1, cut: true)
        : last;
  }

  /// How large the logo is in [room], or null where that is less than [least] high.
  Size? _logoIn(LaunchLogo logo, Size room, {required double least}) {
    final high = [
      widget.places.logo,
      // In a low window what goes on is as much worth.
      _metrics.window.height * .45,
      room.height,
    ].reduce(math.min);
    final wide = math.min(widget.places.logoWidth, room.width);
    final size = logo.shape * high <= wide
        ? Size(logo.shape * high, high)
        : Size(wide, wide / logo.shape);
    // A wide one can be read all the same.
    return size.height < math.min(least, wide / logo.shape) ? null : size;
  }

  @override
  Widget build(BuildContext context) => PlayerPageName(
    [widget.title, ?widget.rest].join(' · '),
    child: IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) =>
            _shown(context, constraints.biggest) ??
            // The page has its name for a screen reader also without room for one.
            SizedBox(width: constraints.maxWidth, height: 1),
      ),
    ),
  );

  Widget? _shown(BuildContext context, Size room) {
    if (widget.logo case final logo? when !_named) {
      Widget? inRoom(Size room, {required double least}) =>
          switch (_logoIn(logo, room, least: least)) {
            final size? => SizedBox.fromSize(
              size: size,
              child: _picture(context, logo, size),
            ),
            null => null,
          };
      final shown = _marked(
        context,
        room,
        over: _underLogo,
        under: _underLogo,
        withRest: (room) => inRoom(room, least: 56),
        alone: (room) => inRoom(room, least: 36),
      );
      if (shown != null) return shown;
    }
    final name = inOwnDirection(context, widget.title);
    Widget? inRoom(Size room, {required bool whole}) {
      final found = _nameIn(context, name, room);
      if (found == null || whole && found.cut) return null;
      return SizedBox(
        height: found.height,
        child: Text(
          name,
          style: _nameStyle(context, found.size),
          textAlign: TextAlign.center,
          textDirection: NfOwnWay.ofName(context, name).textDirection,
          textScaler: _nameScaler,
          maxLines: found.lines,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    // Less room under it is better than half of the name.
    return _marked(
          context,
          room,
          over: 8,
          under: _underName,
          withRest: (room) => inRoom(room, whole: true),
          alone: (room) =>
              widget.rest == null ? inRoom(room, whole: true) : null,
        ) ??
        _marked(
          context,
          room,
          over: 8,
          under: _underLogo,
          withRest: (room) => inRoom(room, whole: true),
          alone: (room) => inRoom(room, whole: false),
        );
  }

  /// The logo or the name with the episode under it, or [alone] where that is too
  /// much. [over] and [under] are the room over and under the episode.
  Widget? _marked(
    BuildContext context,
    Size room, {
    required double over,
    required double under,
    required Widget? Function(Size room) withRest,
    required Widget? Function(Size room) alone,
  }) {
    Size less(double high) =>
        Size(room.width, math.max(0, room.height - under - high));
    final style = _restStyle(context);
    Widget? mark;
    Widget? rest;
    if (widget.rest case final said?) {
      mark = withRest(
        less(over + scaledLineHeight(_metrics.textScaler, style)),
      );
      rest = Padding(
        padding: EdgeInsets.only(top: over),
        child: Text(
          inOwnDirection(context, said),
          style: style,
          strutStyle: lineStrut(style),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    final whole = mark != null;
    mark ??= alone(less(0));
    if (mark == null) return null;
    return Padding(
      padding: EdgeInsets.only(bottom: under),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [mark, if (whole) ?rest],
      ),
    );
  }

  Widget _picture(BuildContext context, LaunchLogo logo, Size size) {
    final resolver = NfArtworkScope.of(context).resolver;
    final pixels = MediaQuery.devicePixelRatioOf(context);
    String at(double width) => resolver.resolve(
      logo.url,
      kind: ArtworkKind.logo,
      physicalWidth: math.max(1, (width * pixels).round()),
    );
    return NfArtwork.expand(
      url: logo.url,
      kind: ArtworkKind.logo,
      fit: BoxFit.contain,
      headers: logo.headers,
      // A site that has it in several sizes is asked for none but the page's.
      decodeFor: at(size.width) == at(logo.width)
          ? null
          : Size(logo.width, logo.width / logo.shape),
      onFailed: _nameIt,
      onShape: (_) => _patience?.cancel(),
    );
  }
}
