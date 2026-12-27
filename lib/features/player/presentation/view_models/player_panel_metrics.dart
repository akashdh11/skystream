import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart' show EdgeInsets, Radius, Size;
import 'package:nightfall/nightfall.dart' show NfLinedTabs, NfSizes, tvPx;

import 'player_metrics.dart' show DeviceClass;

export 'player_metrics.dart' show DeviceClass;

/// Where the options panel stands in a window, and how large it is. All lengths
/// are dp; those of a TV hold for a screen 960 dp wide.
///
/// It stands at the end side, square and as high as the window, and is as wide as
/// the app's other panels there. On an upright phone, and in any window so narrow
/// that it would hide the film there, it comes from below, with round corners.
@immutable
final class PanelMetrics {
  const PanelMetrics({
    required this.device,
    required this.window,
    this.safeArea = EdgeInsets.zero,
    this.keyboard = 0,
    this.rtl = false,
  });

  final DeviceClass device;
  final Size window;

  /// What a notch, rounded corners and the system's bars take of the window.
  final EdgeInsets safeArea;

  /// How much of it the keyboard on the screen covers.
  final double keyboard;

  /// Whether the end side is the left one.
  final bool rtl;

  bool get _tv => device == DeviceClass.tv;
  NfSizes get _sizes => NfSizes.forDevice(device);

  bool get fromBelow => !_tv && window.width < 600;

  /// Room of its own beside what it holds, where the window ends. A TV's panel is
  /// so wide that its words are far enough from the edge by themselves, as in
  /// `NfTvPanelSurface`.
  double get _endRoom => _tv
      ? 0
      : rtl
      ? safeArea.left
      : safeArea.right;

  /// Its size, with what the window's edge takes of it.
  Size get size {
    if (fromBelow) {
      // Always as high: with another tab the strip mustn't go away from under
      // the finger.
      final free = window.height - keyboard - safeArea.top;
      return Size(
        window.width,
        math.max(0, math.min(window.height * .6, free)),
      );
    }
    final own = switch (device) {
      DeviceClass.phone => 340.0,
      // Those of the kit's own panels at the side.
      DeviceClass.tablet || DeviceClass.desktop => _sizes.sideSheetWidth,
      DeviceClass.tv => _sizes.tvPanelWidth,
    };
    return Size(
      math.min(own + _endRoom, window.width - 48),
      math.max(0, window.height),
    );
  }

  /// How far its lower edge is from the window's.
  double get bottom => fromBelow ? keyboard : 0;

  /// What is kept clear inside its edges, below by the list alone ([below]).
  EdgeInsets get insets => fromBelow
      ? EdgeInsets.only(left: safeArea.left, right: safeArea.right)
      : EdgeInsets.only(
          left: rtl ? _endRoom : 0,
          right: rtl ? 0 : _endRoom,
          top: _tv ? math.max(_above, safeArea.top) : safeArea.top,
          bottom: keyboard,
        );

  /// The room a TV keeps above and below.
  static const double _above = 24;

  /// The room round the rows. They scroll through what the system's bar, or a
  /// TV's edge, covers below.
  EdgeInsets get rows =>
      EdgeInsets.fromLTRB(_rowSide, _overRows, _rowSide, _overRows + under);

  /// What the system's bar, or a TV's edge, covers of it below.
  double get under => _tv
      ? _above
      : keyboard > 0
      ? 0
      : safeArea.bottom;

  /// How far a row's ground is from the panel's edge.
  double get _rowSide => _tv ? tvPx(28) : 10;
  static const double _overRows = 4;

  /// Where all words begin: those of the tabs, of the chips, of the captions and
  /// of the rows, whose ground reaches beyond them.
  double get side => _rowSide + 10;

  /// The round corners, at the sides that are inside the window: none beside the
  /// film.
  Radius get corner => fromBelow ? const Radius.circular(20) : Radius.zero;

  // The strip of tabs, or a page's name, and what closes the panel after it.

  /// The room over it, and under it.
  double get headAbove => _tv ? 0 : (fromBelow ? 4 : 10);
  double get headUnder => 2;

  /// How far the strip is from the start side: so far that its first word stands
  /// in line with the others.
  double get headStart => side - NfLinedTabs.reachOn(device);

  /// How far a round button is from the side it stands at: a sign without a disc
  /// is in line with the words, as a TV's disc is. The sign of 20 stands in the
  /// middle of a target of 48.
  double get buttonSide => _tv ? side : side - 14;
  double get headEnd => buttonSide;

  /// The room between the strip and that button, beside what a sign without a disc
  /// has round it in its target.
  double get headGap => _tv ? 4 : 0;

  /// The room round the chips over the rows. On a phone and a tablet a chip has it
  /// above and below in its own target.
  EdgeInsets get chips {
    final high = switch (device) {
      DeviceClass.phone || DeviceClass.tablet => 0.0,
      DeviceClass.desktop || DeviceClass.tv => 8.0,
    };
    return EdgeInsets.symmetric(horizontal: side, vertical: high);
  }

  @override
  bool operator ==(Object other) =>
      other is PanelMetrics &&
      other.device == device &&
      other.window == window &&
      other.safeArea == safeArea &&
      other.keyboard == keyboard &&
      other.rtl == rtl;

  @override
  int get hashCode => Object.hash(device, window, safeArea, keyboard, rtl);
}
