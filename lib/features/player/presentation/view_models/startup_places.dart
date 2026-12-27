import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart' show EdgeInsets, Offset, Rect, Size;
import 'package:nightfall/nightfall.dart' show tvPx;

import 'player_metrics.dart';
import 'player_panel_metrics.dart';

/// Where the view before the first picture has its parts, in dp: the list of the
/// links where the options panel has it once the film plays, and the title with
/// what goes on in the middle of what that leaves.
///
/// In a window too narrow for the two beside each other the list comes from
/// below, as the panel does, and the title stands above it.
@immutable
final class StartupPlaces {
  const StartupPlaces._({
    required this.words,
    required this.middle,
    required this.list,
    required this.picture,
    required this.insets,
    required this.panel,
    required this.fromBelow,
    required this.logo,
  });

  factory StartupPlaces.of(
    PlayerMetrics metrics, {
    required bool rtl,
    required bool listed,
  }) {
    final PlayerMetrics(:device, :window, :safeArea, :button) = metrics;
    final tv = device == DeviceClass.tv;
    final panel = PanelMetrics(
      device: device,
      window: window,
      safeArea: safeArea,
      rtl: rtl,
    );
    // Lying down, a small phone too has more room beside the list than above it.
    final lies = window.width > window.height && window.width >= 480;
    final fromBelow = panel.fromBelow && !lies;
    final end = rtl ? safeArea.left : safeArea.right;
    final Size size;
    final EdgeInsets insets;
    if (panel.fromBelow && lies) {
      size = Size(window.width / 2, window.height);
      insets = EdgeInsets.only(
        left: rtl ? end : 0,
        right: rtl ? 0 : end,
        top: safeArea.top,
      );
    } else {
      size = fromBelow
          ? panel.size
          // The title keeps nearly half of a narrow window.
          : Size(math.min(panel.size.width, window.width * .55), window.height);
      insets = panel.insets;
    }
    final list = !listed
        ? null
        : fromBelow
        ? Rect.fromLTRB(
            0,
            window.height - size.height,
            window.width,
            window.height,
          )
        : Rect.fromLTWH(
            rtl ? 0 : window.width - size.width,
            0,
            size.width,
            size.height,
          );

    final own = (window.width / 20).clamp(20.0, tv ? 48.0 : 40.0);
    final edge = metrics.startupEdge;
    final beside = fromBelow ? null : list;
    final free = Rect.fromLTRB(
      math.max(own, rtl && beside != null ? beside.right + own : safeArea.left),
      tv
          ? math.max(edge, safeArea.top)
          // Under Back, which stands in the corner.
          : metrics.titleBand.top + metrics.backInset + button + 8,
      math.min(
        window.width - own,
        !rtl && beside != null
            ? beside.left - own
            : window.width - safeArea.right,
      ),
      fromBelow && list != null
          ? list.top - 16
          : window.height - math.max(edge, safeArea.bottom + 8),
    );
    return StartupPlaces._(
      words: Rect.fromLTRB(
        free.left,
        free.top,
        math.max(free.left, free.right),
        math.max(free.top, free.bottom),
      ),
      middle: fromBelow && list != null ? null : window.height / 2,
      list: list,
      picture: fromBelow
          ? Rect.fromLTWH(
              0,
              0,
              window.width,
              window.height - size.height + panel.corner.y,
            )
          : Offset.zero & window,
      insets: insets,
      panel: panel,
      fromBelow: fromBelow,
      logo: switch (device) {
        DeviceClass.phone => fromBelow ? 160.0 : 172.0,
        DeviceClass.tablet => 230.0,
        DeviceClass.desktop => 270.0,
        DeviceClass.tv => tvPx(380),
      },
    );
  }

  /// What the title, what goes on and the buttons have, one under the other.
  final Rect words;

  /// How far down their middle is, as far as they have room, or null for the
  /// middle of [words].
  final double? middle;

  /// The list with what the window's edge takes of it, or null for none.
  final Rect? list;

  /// Where the title's picture lies: above a list from below, as far as behind its
  /// round corners, and else in the whole window. It has that place without a list
  /// too, so that it stays where it is as one goes.
  final Rect picture;

  /// What is kept clear inside its edges.
  final EdgeInsets insets;

  /// The panel whose form the list has.
  final PanelMetrics panel;

  /// Whether the list comes from below, and not from the end side.
  final bool fromBelow;

  /// How high the title's logo is at the most, and how wide.
  final double logo;
  double get logoWidth => logo * 2.6;

  /// What a list from below keeps where the words need its room: its heading, two
  /// rows and half of the third.
  double get leastList => switch (list) {
    final list? => [list.height, list.bottom / 2, 168.0].reduce(math.min),
    null => 0,
  };

  @override
  bool operator ==(Object other) =>
      other is StartupPlaces &&
      other.words == words &&
      other.middle == middle &&
      other.list == list &&
      other.picture == picture &&
      other.insets == insets &&
      other.panel == panel &&
      other.fromBelow == fromBelow &&
      other.logo == logo;

  @override
  int get hashCode =>
      Object.hash(words, middle, list, picture, insets, panel, fromBelow, logo);
}
