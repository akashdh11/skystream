import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfIcons,
        NfToast,
        NfToastClearances,
        NfToastKind,
        NfToastPlacement,
        NfTokens,
        tvPx;
import 'package:sky_player_mpv/osd.dart';

import '../../application/player_ui_controller.dart' show ChromeMode;
import '../view_models/player_panel_metrics.dart' show PanelMetrics;
import 'osd_look.dart';

/// More lines than a toast ever needs.
const _all = 100;

/// How much of the window's height one takes at most, as the kit's.
const _share = 0.6;

/// What the player says in passing, as the kit's toast draws it: at the bottom,
/// above what is up of the controls ([mode]). Beside the options panel, or over
/// it where it comes from below, it has the room that it leaves ([panelUp]). It
/// keeps clear of what is asked in the [corner], the chip that skips or the card
/// of the next episode. No part of it takes the pointer.
OsdScene toastScene(
  OsdLook look,
  NfToast toast, {
  required ChromeMode mode,
  required bool panelUp,
  Rect? corner,
}) {
  assert(toast.title == null && toast.action == null, 'Nobody gives one here.');
  final metrics = look.metrics;
  final device = metrics.device;
  final NfTokens(:colors, :sizes, :spacing, :typography, :radii) =
      NfTokens.forDevice(device);
  final style =
      (device == DeviceClass.tv ? typography.titleM : typography.label)
          .copyWith(color: colors.text1, fontWeight: FontWeight.w500);
  final padding = sizes.toastPadding;
  final beside = padding.start + sizes.toastDisc + sizes.toastGap + padding.end;
  final panel = panelUp
      ? PanelMetrics(
          device: device,
          window: look.screen,
          safeArea: metrics.safeArea,
          rtl: look.mirrored,
        )
      : null;
  final taken = panel == null || panel.fromBelow
      ? 0.0
      : math.max(0.0, panel.size.width - look.beside);
  final area = Size(metrics.window.width - taken, metrics.window.height);
  // The kit's card never comes nearer to the sides.
  final aside = device == DeviceClass.tv ? tvPx(96) : spacing.s24;
  final room = math.min(sizes.toastMaxWidth, area.width - 2 * aside) - beside;
  // Large text has as many lines as it needs, as far as there is room.
  final grows =
      device != DeviceClass.tv && typography.isLarge(metrics.textScaler);
  final (:width, lines: needed) = look.fit(
    toast.message,
    style,
    room: room,
    maxLines: grows ? _all : 2,
  );
  final line = look.lineHeight(style);
  double high(int lines) =>
      padding.vertical + math.max(sizes.toastDisc, lines * line);
  final bars = mode == ChromeMode.hidden
      ? 0.0
      : metrics.toastBottom(
          discsUp: mode == ChromeMode.full,
          toast: high(needed),
        );
  final clearances = NfToastClearances(
    bottom: math.max(
      corner == null
          ? bars
          : metrics.toastOver(
              corner,
              bars: bars,
              // As large as it may get.
              toast: Size(
                math.min(sizes.toastMaxWidth, area.width - 2 * aside),
                high(needed),
              ),
              discsUp: false,
            ),
      panel != null && panel.fromBelow ? panel.size.height : 0,
    ),
  );
  final most = !grows
      ? 2
      : math.max(
          2,
          math.min(
                area.height * _share,
                NfToastPlacement.roomIn(
                      device: device,
                      area: area,
                      padding: metrics.safeArea,
                      viewInsets: EdgeInsets.zero,
                      clearances: clearances,
                    ) -
                    padding.vertical,
              ) ~/
              line,
        );
  final lines = math.min(needed, most);
  // One that goes on in a second line has all the room there is.
  final textWidth = lines > 1 ? room : width;
  final textHeight = lines * line;
  final alone = NfToastPlacement.resolve(
    device: device,
    area: area,
    padding: metrics.safeArea,
    viewInsets: EdgeInsets.zero,
    clearances: clearances,
    toast: Size(math.max(sizes.toastMinWidth, beside + textWidth), high(lines)),
    direction: look.direction,
  );
  // In a mirrored script the panel is on the left. One that is wider than the room
  // beside it lies over the panel's edge, and not over the window's.
  final place = look.mirrored
      ? alone.translate(math.min(taken, metrics.window.width - alone.right), 0)
      : alone;
  final (glyph, under, ink) = switch (toast.kind) {
    NfToastKind.info => (NfIcons.info, colors.surface4, colors.text1),
    NfToastKind.success => (NfIcons.check, colors.successTint, colors.success),
    NfToastKind.error => (NfIcons.alert, colors.dangerTonal, colors.dangerText),
  };
  double x(double from) =>
      look.mirrored ? place.right - from : place.left + from;
  final disc = Offset(x(padding.start + sizes.toastDisc / 2), place.center.dy);
  return OsdScene([
    look.box(
      place,
      fill: colors.surface3,
      radius: radii.toast,
      outline: colors.hairline,
    ),
    look.disc(disc, sizes.toastDisc, under),
    look.icon(
      toast.icon ?? glyph,
      center: disc,
      size: sizes.toastIcon,
      color: ink,
    ),
    look.text(
      toast.message,
      style,
      at: Offset(
        x(padding.start + sizes.toastDisc + sizes.toastGap),
        place.center.dy - textHeight / 2,
      ),
      align: look.mirrored ? OsdAlign.right : OsdAlign.left,
      width: textWidth,
      maxLines: lines,
    ),
  ]);
}
