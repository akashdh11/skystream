import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show InputModality;

import '../../../../l10n/generated/app_localizations.dart';
import '../film_prompts.dart';
import '../seek_bar_controller.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_seek_bar.dart';
import 'near_miss.dart';

/// The seek bar, on every device. It is as large as [PlayerMetrics.seekTarget]
/// and belongs there. The time over the thumb and the film's picture reach out
/// above it, so nothing round it may clip.
///
/// A tick of the engine paints it anew and builds nothing: [controller] goes to
/// the render object. It has a layer of its own, so a tick paints nothing else.
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.controller,
    required this.metrics,
    required this.onStep,
    this.focusNode,
    this.timed = false,
    this.prompts,
    this.offered,
  });

  final SeekBarController controller;
  final PlayerMetrics metrics;

  /// Asks for a step of the film, forward or back, by an arrow key while the bar
  /// has the focus, by a notch of the wheel over it or by a screen reader. Only
  /// where there is a step left to take.
  final ValueChanged<Duration> onStep;

  final FocusNode? focusNode;

  /// Shows the time over the thumb without a finger, a mouse or the focus: while
  /// a remote seeks with the bar alone.
  final bool timed;

  /// What is asked above it.
  final FilmPrompts? prompts;

  /// See [UnderAsked.offered].
  final ValueListenable<Rect?>? offered;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  /// Where a mouse is over the bar, in its own dp, or null.
  final _pointer = ValueNotifier<double?>(null);
  final _image = ValueNotifier<ui.Image?>(null);
  SeekPicture? _picture;
  late bool _seekable = widget.controller.value.seekable;
  bool _focused = false;

  /// Whether a finger or the mouse drags the bar itself. A swipe on the picture
  /// moves it, too, and is none of its business.
  bool _drags = false;

  PlayerMetrics get _metrics => widget.metrics;
  SeekBarController get _bar => widget.controller;

  @override
  void initState() {
    super.initState();
    _bar.addListener(_changed);
  }

  @override
  void didUpdateWidget(SeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.controller;
    if (old == _bar) return;
    old.removeListener(_changed);
    _bar.addListener(_changed);
    _seekable = _bar.value.seekable;
    unawaited(_show(_bar.value.scrub.picture));
    _cancelLater(old);
  }

  @override
  void dispose() {
    _bar.removeListener(_changed);
    _cancelLater(_bar);
    _pointer.dispose();
    _picture = null;
    _image.value?.dispose();
    _image.dispose();
    super.dispose();
  }

  /// The bar goes, or another film comes, with a finger still on it: no end of
  /// the drag will be told. The clock listens too, and can't be built again
  /// while this is.
  void _cancelLater(SeekBarController bar) {
    if (!_drags) return;
    _drags = false;
    SchedulerBinding.instance.addPostFrameCallback((_) => bar.scrubCancel());
  }

  void _changed() {
    final bar = _bar.value;
    if (bar.scrub.picture != _picture) unawaited(_show(bar.scrub.picture));
    if (bar.seekable == _seekable) return;
    _seekable = bar.seekable;
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      return setState(() {});
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _show(SeekPicture? picture) async {
    _picture = picture;
    ui.Image? image;
    if (picture != null) {
      try {
        final codec = await ui.instantiateImageCodec(picture.bytes);
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      } on Exception {
        // Not a picture after all. The time stands alone.
      }
    }
    // Another came meanwhile, or the bar has gone.
    if (!mounted || picture != _picture) return image?.dispose();
    final old = _image.value;
    _image.value = image;
    old?.dispose();
  }

  double _place(double x) =>
      SeekBarShapes.placeAt(x + _metrics.seekTarget.left, _metrics);

  /// See [FilmPrompts.answerSettles].
  bool get _settles => widget.prompts?.answerSettles ?? false;

  void _step({required bool forward}) {
    final step = _bar.value.step;
    final by = forward ? step : -step;
    if (_bar.value.stepped(by) != null) widget.onStep(by);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final forward = event.logicalKey == LogicalKeyboardKey.arrowRight;
    if (event is KeyUpEvent ||
        !(forward || event.logicalKey == LogicalKeyboardKey.arrowLeft)) {
      return KeyEventResult.ignored;
    }
    // With one of these an arrow is another shortcut.
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    // At the end too: an arrow there must not take the focus elsewhere.
    _step(forward: forward);
    return KeyEventResult.handled;
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // The first to ask gets it, so the wheel changes no volume here.
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final delta = (event as PointerScrollEvent).scrollDelta;
      final sideways = delta.dx.abs() > delta.dy.abs();
      if (sideways ? delta.dx == 0 : delta.dy == 0) return;
      _step(forward: sideways ? delta.dx > 0 : delta.dy < 0);
    });
  }

  @override
  Widget build(BuildContext context) => UnderAsked(
    place: _metrics.seekTarget,
    line: _metrics.seekTrack.center.dy,
    offered: widget.offered,
    corner: widget.prompts?.cornerAt,
    child: Focus(
      focusNode: widget.focusNode,
      debugLabel: 'player seek bar',
      canRequestFocus: _seekable,
      skipTraversal: !_seekable,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onKeyEvent: _seekable ? _onKey : null,
      child: MouseRegion(
        cursor: _seekable ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (event) => _pointer.value = event.localPosition.dx,
        onHover: (event) {
          // A finger that comes down hovers too, but it neither enters nor
          // leaves: the line would stay where it was.
          if (_pointer.value != null) _pointer.value = event.localPosition.dx;
        },
        onExit: (_) => _pointer.value = null,
        child: Listener(
          onPointerSignal: _seekable ? _onSignal : null,
          // A drag that the system takes away ends like one that is let go, but
          // for this, which comes first.
          onPointerCancel: (_) {
            if (_drags) _bar.scrubCancel();
            _drags = false;
          },
          child: _seekable ? _touchable(context) : _drawing(context),
        ),
      ),
    ),
  );

  Widget _touchable(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    // The slider says what can be done with it.
    excludeFromSemantics: true,
    onTapUp: (details) {
      if (!_settles) _bar.seekTo(_place(details.localPosition.dx));
    },
    onHorizontalDragStart: (details) {
      if (_settles) return;
      _drags = true;
      _bar.scrubStart(
        _place(details.localPosition.dx),
        pictureWidth:
            (_metrics.picture.width * MediaQuery.devicePixelRatioOf(context))
                .round(),
      );
    },
    onHorizontalDragUpdate: (details) {
      final x = details.localPosition.dx;
      // Where the mouse will be found when its button is let go.
      if (_pointer.value != null) _pointer.value = x;
      _bar.scrubTo(_place(x));
    },
    onHorizontalDragEnd: (_) {
      _drags = false;
      _bar.scrubEnd();
    },
    child: _drawing(context),
  );

  Widget _drawing(BuildContext context) => _SeekBarBox(
    controller: _bar,
    metrics: _metrics,
    l10n: AppLocalizations.of(context)!,
    direction: Directionality.of(context),
    pointer: _pointer,
    image: _image,
    focused: _focused && InputModality.focusVisibleOf(context),
    timed: widget.timed,
    onIncrease: () => _step(forward: true),
    onDecrease: () => _step(forward: false),
  );
}

class _SeekBarBox extends LeafRenderObjectWidget {
  const _SeekBarBox({
    required this.controller,
    required this.metrics,
    required this.l10n,
    required this.direction,
    required this.pointer,
    required this.image,
    required this.focused,
    required this.timed,
    required this.onIncrease,
    required this.onDecrease,
  });

  final SeekBarController controller;
  final PlayerMetrics metrics;
  final AppLocalizations l10n;

  /// For a screen reader only.
  final TextDirection direction;
  final ValueListenable<double?> pointer;
  final ValueListenable<ui.Image?> image;
  final bool focused;
  final bool timed;
  final VoidCallback onIncrease;
  final VoidCallback onDecrease;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSeekBar(this);

  @override
  void updateRenderObject(BuildContext context, _RenderSeekBar renderObject) =>
      renderObject.look = this;
}

class _RenderSeekBar extends RenderBox {
  _RenderSeekBar(this._look);

  _SeekBarBox _look;
  set look(_SeekBarBox look) {
    final old = _look;
    if (attached) _unlisten();
    _look = look;
    if (attached) _listen();
    if (old.metrics != look.metrics) markNeedsLayout();
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  final _time = TextPainter(textDirection: TextDirection.ltr);

  /// What a screen reader was told last.
  String? _spoken;

  SeekBarModel get _bar => _look.controller.value;

  void _listen() {
    _look.controller.addListener(_changed);
    _look.pointer.addListener(markNeedsPaint);
    _look.image.addListener(markNeedsPaint);
  }

  void _unlisten() {
    _look.controller.removeListener(_changed);
    _look.pointer.removeListener(markNeedsPaint);
    _look.image.removeListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listen();
  }

  @override
  void detach() {
    _unlisten();
    super.detach();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  void _changed() {
    markNeedsPaint();
    // Nobody listens on most devices, and then no text is made.
    if (owner?.semanticsOwner == null) return;
    if (_speak() != _spoken) markNeedsSemanticsUpdate();
  }

  String? _speak() {
    final bar = _bar;
    final place = bar.place;
    return place == null ? null : bar.spokenAt(place, _look.l10n);
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    final spoken = _spoken = _speak();
    // Without a thumb it is a line and tells nothing.
    if (spoken == null) return;
    final bar = _bar;
    config
      ..textDirection = _look.direction
      ..label = _look.l10n.playerSeekBar
      ..isSlider = true
      ..value = spoken;
    if (bar.stepped(bar.step) case final on?) {
      config
        ..increasedValue = bar.spokenAt(on, _look.l10n)
        ..onIncrease = _look.onIncrease;
    }
    if (bar.stepped(-bar.step) case final back?) {
      config
        ..decreasedValue = bar.spokenAt(back, _look.l10n)
        ..onDecrease = _look.onDecrease;
    }
  }

  @override
  bool get isRepaintBoundary => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(_look.metrics.seekTarget.size);

  @override
  void performLayout() => size = computeDryLayout(constraints);

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final metrics = _look.metrics;
    final target = metrics.seekTarget;
    final bar = _bar;
    final pointer = _look.pointer.value;
    final shapes = SeekBarShapes(
      bar,
      metrics,
      pointer: pointer == null ? null : pointer + target.left,
      focused: _look.focused,
      timed: _look.timed,
    );
    final canvas = context.canvas;
    canvas.save();
    // The shapes are in the window's own dp.
    canvas.translate(offset.dx - target.left, offset.dy - target.top);
    _paintLine(canvas, shapes);
    if (shapes.thumb case final thumb?) {
      _paintThumb(canvas, thumb, ringed: shapes.ringed);
    }
    if (shapes.told case final told?) _paintTime(canvas, shapes, bar, told);
    canvas.restore();
  }

  void _paintLine(Canvas canvas, SeekBarShapes shapes) {
    final metrics = _look.metrics;
    for (final run in shapes.runs) {
      final line = RRect.fromRectAndRadius(
        run.line,
        Radius.circular(run.line.height / 2),
      );
      canvas.drawRRect(
        line,
        Paint()..color = run.skip ? metrics.segment : metrics.track,
      );
      if (run.loaded.isEmpty && run.played == null) continue;
      canvas
        ..save()
        ..clipRRect(line);
      for (final loaded in run.loaded) {
        canvas.drawRect(loaded, Paint()..color = metrics.buffered);
      }
      if (run.played case final played?) {
        canvas.drawRect(
          played,
          Paint()..color = run.skip ? metrics.segmentPlayed : metrics.played,
        );
      }
      canvas.restore();
    }
    if (shapes.line case final line?) {
      canvas.drawRect(line, Paint()..color = shapes.lineColor);
    }
  }

  void _paintThumb(Canvas canvas, Rect thumb, {required bool ringed}) {
    final metrics = _look.metrics;
    final radius = Radius.circular(thumb.width / 2);
    if (ringed) {
      final gap = metrics.ringGap, ring = metrics.ringWidth;
      final fill = Paint()..color = metrics.icon;
      canvas
        ..drawCircle(thumb.center, thumb.width / 2 + gap + ring, fill)
        ..drawCircle(
          thumb.center,
          thumb.width / 2 + gap,
          Paint()..color = metrics.gap,
        );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(thumb, radius),
      Paint()..color = metrics.icon,
    );
  }

  void _paintTime(
    Canvas canvas,
    SeekBarShapes shapes,
    SeekBarModel bar,
    double told,
  ) {
    final metrics = _look.metrics;
    _time
      ..text = TextSpan(
        text: bar.labelAt(told, _look.l10n),
        style: metrics.figures,
      )
      ..textScaler = metrics.textScaler
      ..layout();
    final bubble = RRect.fromRectAndRadius(
      shapes.bubble(_time.width),
      Radius.circular(metrics.bubbleRadius),
    );
    Paint edge(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(bubble, Paint()..color = metrics.plate);
    _time.paint(
      canvas,
      bubble.center - Offset(_time.width / 2, _time.height / 2),
    );

    final image = _look.image.value;
    if (image == null || !bar.scrub.on) return;
    final picture = RRect.fromRectAndRadius(
      shapes.picture,
      Radius.circular(metrics.pictureRadius),
    );
    canvas
      ..save()
      ..clipRRect(picture)
      ..drawRect(picture.outerRect, Paint()..color = metrics.gap);
    paintImage(
      canvas: canvas,
      rect: picture.outerRect,
      image: image,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
    if (bar.scrub.pictureIsOld) {
      canvas.drawRect(picture.outerRect, Paint()..color = metrics.oldPicture);
    }
    canvas
      ..restore()
      ..drawRRect(picture.deflate(0.5), edge(metrics.edge));
  }
}
