import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart'
    show NfContext, NfSpinner, NfSpinnerSize;

import '../../../../l10n/generated/app_localizations.dart';
import '../../application/playback_notifier.dart';
import '../../application/player_notice.dart';
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../input/player_readout.dart';
import '../player_keys.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_seek_bar.dart';
import '../view_models/said_look.dart';
import '../wait_sign.dart';
import 'player_clock_view.dart' show figureRoom;
import 'player_look.dart';

/// Tells over the picture what a key or a gesture has just changed, whether the
/// controls are up or not: a disc for a seek by steps, a rail for the volume and
/// the brightness, a pill for all else. And for as long as the film waits for
/// something it says that in a pill, unless a change needs one.
///
/// It takes no touch and moves nothing, and while there is nothing to tell there
/// is nothing in the tree. A screen reader reads what it says.
class PlayerFeedback extends StatelessWidget {
  const PlayerFeedback({
    super.key,
    required this.device,
    required this.readout,
    required this.mode,
    required this.seekBar,
    required this.maxVolume,
    this.notice,
  });

  final DeviceClass device;
  final PlayerReadout readout;
  final ValueListenable<ChromeMode> mode;
  final ValueListenable<SeekBarModel> seekBar;

  /// The top of the volume, in percent.
  final int maxVolume;

  /// What the film waits for, such as its connection.
  final PlayerNotice? notice;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder(
      valueListenable: readout,
      builder: (context, said, _) => said == null && notice == null
          ? const SizedBox.shrink()
          : RepaintBoundary(
              child: PlayerLook(
                device: device,
                child: LayoutBuilder(
                  builder: (context, constraints) => ValueListenableBuilder(
                    valueListenable: mode,
                    builder: (context, mode, _) => Stack(
                      fit: StackFit.expand,
                      children: _of(
                        context,
                        said,
                        PlayerMetrics(
                          device: device,
                          window: constraints.biggest,
                          safeArea: MediaQuery.viewPaddingOf(context),
                          textScaler: MediaQuery.textScalerOf(context),
                          colors: context.nf.colors,
                        ),
                        mode: mode,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    ),
  );

  List<Widget> _of(
    BuildContext context,
    PlayerSaid? said,
    PlayerMetrics metrics, {
    required ChromeMode mode,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final looks = [
      if (said != null)
        ...SaidLook.of(
          said,
          l10n: l10n,
          seekBar: seekBar.value,
          maxVolume: maxVolume,
          bars: mode != ChromeMode.hidden,
        ),
    ];
    // The seek bar alone comes up without the title.
    final titleUp = mode == ChromeMode.full;
    return [
      if (notice case final notice? when !looks.any((look) => look is SaidPill))
        _Pill(
          key: PlayerKeys.statusNotice,
          metrics,
          SaidPill.notice(notice, l10n),
          titleUp: titleUp,
        ),
      for (final look in looks)
        switch (look) {
          SaidPill() => _Pill(metrics, look, titleUp: titleUp),
          SaidDisc() => _Burst(metrics, look),
          SaidRail() => _Rail(metrics, look),
        },
    ];
  }
}

/// That the film waits, where there is room for the picture alone: in the small
/// window that is the app itself. Such a wait can take minutes, and the picture
/// may be gone meanwhile: with nothing over it the window would be black, and
/// nobody could tell why.
///
/// It goes by [playback] and not by [notice] alone: the engine tries again by
/// itself first, and in that window nobody else watches it do so.
class PlayerWaitSign extends StatefulWidget {
  const PlayerWaitSign({
    super.key,
    required this.device,
    required this.playback,
    required this.pictured,
    required this.offline,
    this.notice,
  });

  final DeviceClass device;
  final PlaybackNotifier playback;

  /// Whether there is a picture. Until there is one, something is being opened.
  final bool pictured;

  /// Whether what is waited for is the device's network.
  final bool offline;
  final PlayerNotice? notice;

  @override
  State<PlayerWaitSign> createState() => _PlayerWaitSignState();
}

class _PlayerWaitSignState extends State<PlayerWaitSign> {
  late final _wait = WaitSign(widget.playback);

  @override
  void dispose() {
    _wait.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _wait,
    builder: (context, waits, _) {
      // All else that is said is over in a moment, or nothing somebody has to
      // know who looks at a picture of that size.
      final said = switch (widget.notice) {
        final ReconnectingNotice notice => notice,
        final WaitingForNetworkNotice notice => notice,
        final SignInNotice notice => notice,
        _ => null,
      };
      return said != null || waits || !widget.pictured
          ? _sign(
              context,
              widget.offline ? const WaitingForNetworkNotice() : said,
            )
          : const SizedBox.shrink();
    },
  );

  Widget _sign(BuildContext context, PlayerNotice? said) => IgnorePointer(
    key: PlayerKeys.statusNotice,
    child: PlayerLook(
      device: widget.device,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final metrics = PlayerMetrics(
            device: widget.device,
            window: constraints.biggest,
            colors: context.nf.colors,
          );
          final l10n = AppLocalizations.of(context)!;
          final look = said == null ? null : SaidPill.notice(said, l10n);
          return Center(
            child: _Spoken(
              look?.spoken ?? l10n.loading,
              child: RepaintBoundary(
                child: Container(
                  width: metrics.pill,
                  height: metrics.pill,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: metrics.sayFill,
                    shape: BoxShape.circle,
                  ),
                  child: look != null && said is! ReconnectingNotice
                      ? Icon(
                          look.glyph,
                          size: metrics.pillGlyph,
                          color: metrics.icon,
                        )
                      : NfSpinner(size: NfSpinnerSize.s, color: metrics.icon),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Reads [text] out as it changes, and nothing of what draws it.
class _Spoken extends StatelessWidget {
  const _Spoken(this.text, {required this.child});

  final String text;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: text,
    child: ExcludeSemantics(child: child),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.metrics, this.look, {super.key, required this.titleUp});

  final PlayerMetrics metrics;
  final SaidPill look;
  final bool titleUp;

  @override
  Widget build(BuildContext context) => Positioned(
    left: metrics.side,
    right: metrics.side,
    top: metrics.pillTop(titleUp: titleUp),
    child: Center(
      heightFactor: 1,
      child: _Spoken(
        look.spoken,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: metrics.sayFill,
            borderRadius: BorderRadius.circular(metrics.pill / 2),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: metrics.pill),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: metrics.pillInset,
                vertical: metrics.pillInset / 2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: metrics.pillInset / 2,
                children: [
                  Icon(
                    look.glyph,
                    size: metrics.pillGlyph,
                    color: metrics.icon,
                  ),
                  Flexible(
                    child: Text(
                      look.text,
                      style: metrics.said,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// On the side of the window the film goes to, in every language.
class _Burst extends StatelessWidget {
  const _Burst(this.metrics, this.look);

  final PlayerMetrics metrics;
  final SaidDisc look;

  @override
  Widget build(BuildContext context) {
    final middle = look.forward
        ? metrics.window.width - metrics.burstIn
        : metrics.burstIn;
    return Positioned.fromRect(
      rect: Rect.fromCenter(
        center: Offset(middle, metrics.window.height / 2),
        width: metrics.burst,
        height: metrics.burst,
      ),
      child: _Spoken(
        look.spoken,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: metrics.burstFill,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                look.forward
                    ? Icons.keyboard_double_arrow_right_outlined
                    : Icons.keyboard_double_arrow_left_outlined,
                size: metrics.burstGlyph,
                color: metrics.icon,
              ),
              // It is as large as it can be in its disc already.
              Text(
                look.text,
                style: metrics.burstText,
                textScaler: TextScaler.noScaling,
                maxLines: 1,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The volume at the left, the brightness at the right, whichever half the
/// finger is on: one learns where to look once.
class _Rail extends StatelessWidget {
  const _Rail(this.metrics, this.look);

  final PlayerMetrics metrics;
  final SaidRail look;

  @override
  Widget build(BuildContext context) => Positioned(
    left: look.left ? metrics.railSide : null,
    right: look.left ? null : metrics.railSide,
    top: 0,
    bottom: 0,
    child: Center(
      widthFactor: 1,
      child: _Spoken(
        look.spoken,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: metrics.sayFill,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: metrics.railInsets,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: metrics.railGap,
              children: [
                // Its digits are equally wide. The room for the most of them
                // keeps the rail from jumping on the way.
                SizedBox(
                  width: figureRoom('100%', metrics.figures, metrics),
                  child: Text(
                    look.text,
                    style: metrics.figures,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                  ),
                ),
                CustomPaint(
                  size: metrics.railLine,
                  painter: _RailLine(metrics, look.level, look.boostFrom),
                ),
                Icon(look.glyph, size: metrics.railGlyph, color: metrics.icon),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _RailLine extends CustomPainter {
  const _RailLine(this.metrics, this.level, this.boostFrom);

  final PlayerMetrics metrics;
  final double level;
  final double boostFrom;

  @override
  void paint(Canvas canvas, Size size) {
    void fill(double from, double to, Color color) => canvas.drawRect(
      Rect.fromLTRB(
        0,
        size.height * (1 - to),
        size.width,
        size.height * (1 - from),
      ),
      Paint()..color = color,
    );
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.width / 2),
      ),
    );
    fill(0, 1, metrics.track);
    if (level <= boostFrom) return fill(0, level, metrics.icon);
    fill(0, boostFrom, metrics.icon);
    fill(boostFrom, level, metrics.boost);
  }

  @override
  bool shouldRepaint(_RailLine old) =>
      old.metrics != metrics ||
      old.level != level ||
      old.boostFrom != boostFrom;
}
