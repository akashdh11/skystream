import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph, RenderProxyBox;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfContext,
        NfIcons,
        NfSkeleton,
        NfSpinner,
        NfSpinnerSize,
        NfTintedGround,
        tvPx;

import '../../../../common/widgets/quiet_row.dart' show QuietRowLook;
import '../../../../common/widgets/scaled_line_height.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_panel_metrics.dart';
import '../view_models/startup_model.dart';
import 'startup_rows.dart' show StartupRows;

/// The spinner while something goes on, else that nothing does: all that is seen
/// where there is no room for the [StartupModel.line], so that this stands for it.
class StartupSign extends StatelessWidget {
  const StartupSign({super.key, required this.model});

  final StartupModel model;

  @override
  Widget build(BuildContext context) {
    final size = context.nf.sizes.spinnerM;
    final ink = context.nf.colors.text1;
    return Semantics(
      container: true,
      liveRegion: !model.counts,
      label: model.line,
      child: ExcludeSemantics(
        child: switch (model.phase) {
          // White as well: no red can be told from a bright picture under the shade.
          StartupPhase.failed => Icon(NfIcons.alert, size: size, color: ink),
          StartupPhase.choosing => Icon(
            NfIcons.library,
            size: size,
            color: ink,
          ),
          _ => NfSpinner(color: ink),
        },
      ),
    );
  }
}

/// What goes on, or why nothing does, in the middle under the title: which source is
/// tried, with a ring before it, and under that what else there is to say of it, as
/// how far a torrent is, and what became of the source before.
class StartupWords extends StatelessWidget {
  const StartupWords({super.key, required this.metrics, required this.model});

  final PlayerMetrics metrics;
  final StartupModel model;

  bool get _tv => metrics.device == DeviceClass.tv;

  /// Whether this asks somebody for something, or says why nothing plays: it is
  /// said whole then, and stands out. Any other line can hold the name of a source,
  /// however long that is.
  bool get _matters => switch (model.phase) {
    StartupPhase.failed ||
    StartupPhase.needsYou ||
    StartupPhase.choosing => true,
    StartupPhase.waiting || StartupPhase.trying => false,
  };

  TextStyle _firstIn(BuildContext context) => _matters
      ? context.nf.typography.body.copyWith(
          color: metrics.icon,
          fontSize: _tv ? tvPx(30) : null,
          fontWeight: FontWeight.w600,
        )
      : metrics.said.copyWith(
          color: metrics.smallOverPicture.color,
          fontSize: switch (metrics.device) {
            DeviceClass.phone => 14,
            DeviceClass.tablet || DeviceClass.desktop => 15,
            DeviceClass.tv => tvPx(30),
          },
          fontWeight: FontWeight.w500,
        );

  /// How high its first line is.
  double lineIn(BuildContext context) =>
      scaledLineHeight(metrics.textScaler, _firstIn(context));

  @override
  Widget build(BuildContext context) {
    final type = context.nf.typography;
    final some = linesAt(metrics.textScaler, type, most: 2);
    final first = model.tried ?? model.line;
    Widget said(
      String text,
      TextStyle style, {
      required int? lines,
      required bool runs,
    }) => Semantics(
      container: true,
      liveRegion: !runs,
      child: _EvenLines(
        child: Text(
          text,
          style: style,
          textAlign: TextAlign.center,
          // The sign stands beside the words, and not beside the room they were
          // given.
          textWidthBasis: TextWidthBasis.longestLine,
          maxLines: lines,
          overflow: lines == null ? null : TextOverflow.ellipsis,
        ),
      ),
    );
    final style = _firstIn(context);
    final sign = switch (model.phase) {
      StartupPhase.failed => Icon(
        NfIcons.alert,
        size: context.nf.sizes.spinnerS,
        color: metrics.icon,
      ),
      // Nothing goes on by itself while a person is choosing.
      StartupPhase.waiting || StartupPhase.trying when !model.held => NfSpinner(
        size: NfSpinnerSize.xs,
        color: metrics.icon,
      ),
      _ => null,
    };
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: scaledWidth(metrics.textScaler, _tv ? 440 : 480, style),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 9,
            children: [
              ?sign,
              Flexible(
                child: said(
                  first,
                  style,
                  lines: _matters ? null : some,
                  runs: model.tried == null && model.counts,
                ),
              ),
            ],
          ),
          if (model.line != first)
            said(
              model.line,
              metrics.smallOverPicture,
              lines: some,
              runs: model.counts,
            ),
          if (model.before case final before?)
            said(before, metrics.smallOverPicture, lines: some, runs: false),
        ],
      ),
    );
  }
}

/// A text whose lines are about as long as each other: no word stands alone on the
/// last one. It has no more lines than it would have had, and one that is cut keeps
/// all of its room.
class _EvenLines extends SingleChildRenderObjectWidget {
  const _EvenLines({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEvenLines();
}

class _RenderEvenLines extends RenderProxyBox {
  @override
  void performLayout() {
    final text = child! as RenderParagraph;
    void lay(double width) => text.layout(
      constraints.copyWith(minWidth: 0, maxWidth: width),
      parentUsesSize: true,
    );
    lay(constraints.maxWidth);
    final high = text.size.height;
    final least = text.getMinIntrinsicWidth(double.infinity);
    // One line, or cut at its end.
    if (text.size.width > least &&
        !text.didExceedMaxLines &&
        text.getMaxIntrinsicWidth(double.infinity) > text.size.width + 1) {
      var (narrow, wide) = (least, text.size.width);
      while (wide - narrow > 4) {
        final width = (narrow + wide) / 2;
        lay(width);
        if (text.size.height > high || text.didExceedMaxLines) {
          narrow = width;
        } else {
          wide = width;
        }
      }
      lay(wide);
    }
    size = constraints.constrain(text.size);
  }
}

/// What the list is of, and how many there are.
class StartupHead extends StatelessWidget {
  const StartupHead({
    super.key,
    required this.metrics,
    required this.panel,
    required this.model,
  });

  final PlayerMetrics metrics;
  final PanelMetrics panel;
  final StartupModel model;

  static bool _isTv(PlayerMetrics metrics) => metrics.device == DeviceClass.tv;

  static TextStyle _style(PlayerMetrics metrics) => metrics.name.copyWith(
    fontSize: _isTv(metrics) ? tvPx(32) : 16,
    fontWeight: FontWeight.w600,
  );

  static EdgeInsets _around(PlayerMetrics metrics, PanelMetrics panel) =>
      EdgeInsets.fromLTRB(panel.side, _isTv(metrics) ? 2 : 20, panel.side, 8);

  /// How high it is, with the room round it.
  static double heightOf(PlayerMetrics metrics, PanelMetrics panel) =>
      _around(metrics, panel).vertical +
      scaledLineHeight(metrics.textScaler, _style(metrics));

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    headingLevel: 2,
    child: Padding(
      padding: _around(metrics, panel),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: metrics.cardInset,
        children: [
          Expanded(
            child: Text(
              model.heading,
              style: _style(metrics),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (model.count case final count?)
            Text(
              count,
              style: metrics.small.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    ),
  );
}

/// Where the links will stand, before there are any: so nothing moves as they
/// come. A screen reader hears of it what the words say.
class StartupNoRows extends StatelessWidget {
  const StartupNoRows({super.key, required this.look, required this.padding});

  final QuietRowLook look;
  final EdgeInsets padding;

  /// How wide the bars of a row are, as parts of it. No more rows than these.
  static const _wide = [(.62, .4), (.5, .46), (.7, .36), (.56, .42)];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final around = padding + look.padding.resolve(Directionality.of(context));
      final wide = math.max(0.0, room.maxWidth - around.horizontal);
      final high = StartupRows.leastOf(look, MediaQuery.textScalerOf(context));
      final many = (room.maxHeight - padding.top) ~/ (high + look.gap);
      return NfTintedGround(
        child: Padding(
          padding: EdgeInsets.only(
            left: around.left,
            right: around.right,
            top: padding.top,
          ),
          child: Column(
            spacing: look.gap,
            children: [
              for (final (name, line) in _wide.take(math.max(0, many)))
                SizedBox(
                  height: high,
                  width: wide,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      NfSkeleton.text(width: wide * name),
                      NfSkeleton.text(width: wide * line, caption: true),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
