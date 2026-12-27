import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, immutable;
import 'package:flutter/widgets.dart';

import 'adaptive_types.dart';
import 'form_factor_scope.dart'
    show FormFactorScope, peekScopedFormFactor, scopedFormFactor;

/// The shortest side, in dp, from which a device that is neither a TV nor a
/// desktop is a tablet and not a phone.
const double _tabletShortestSide = 600;

/// Under this window height, in dp, the navigation is the landscape pill,
/// unless the device is a TV.
const double _shortWindowHeight = 480;

/// What the app is laid out for: the device, the window and the pointer, and
/// the answers every screen needs from them, namely its navigation chrome,
/// whether Settings shows two panes and how an overlay opens.
@immutable
class FormFactor {
  const FormFactor({
    required this.device,
    required this.window,
    required this.windowSize,
    required this.orientation,
    required this.hasPointer,
    this.safeArea = EdgeInsets.zero,
  });

  /// The kind of device. It follows the current window, so a tablet in split
  /// screen is a phone.
  final DeviceClass device;

  /// How wide the window is.
  final WindowClass window;

  /// The size of the window, in dp.
  final Size windowSize;

  /// The shape of the window: landscape when it is wider than it is tall.
  final Orientation orientation;

  /// Whether a mouse or a trackpad drives the app, so hover and right click
  /// apply.
  final bool hasPointer;

  /// The parts of the window the system covers, such as a notch, the system
  /// bars and rounded corners. The keyboard does not change it.
  final EdgeInsets safeArea;

  /// The navigation chrome to show.
  ///
  /// A TV has its rail. Otherwise a window under 480 dp tall has the landscape
  /// pill, however wide it is, and a taller one has the bottom pill when
  /// compact, the icon top pill when medium or expanded and the labelled top
  /// pill when large.
  NavChrome get navChrome {
    if (isTv) return NavChrome.tvRail;
    if (windowSize.height < _shortWindowHeight) {
      return NavChrome.landscapeTopPill;
    }
    return switch (window) {
      WindowClass.compact => NavChrome.bottomPill,
      WindowClass.medium || WindowClass.expanded => NavChrome.iconTopPill,
      WindowClass.large => NavChrome.labelledTopPill,
    };
  }

  /// Whether this is a TV.
  bool get isTv => device == DeviceClass.tv;

  /// Whether Settings shows its sections beside their pages: always on a TV,
  /// and on any other device but a phone once the window is expanded or wider.
  bool get twoPaneSettings =>
      isTv ||
      (device != DeviceClass.phone &&
          window.index >= WindowClass.expanded.index);

  /// How an overlay for [intent] opens.
  ///
  /// A TV shows a panel, or the whole screen for a browse surface. Elsewhere a
  /// browse surface is a sheet while the shortest side is under 600 dp and a
  /// dialog from there. Any other intent is a sheet on a phone or in a compact
  /// window; otherwise a form or a picker is a dialog, a detail is a side
  /// sheet and a menu is a popover.
  OverlayKind overlayFor(OverlayIntent intent) {
    if (isTv) {
      return intent == OverlayIntent.browseSurface
          ? OverlayKind.fullScreen
          : OverlayKind.tvPanel720;
    }
    // The first arm that matches wins.
    return switch (intent) {
      OverlayIntent.browseSurface =>
        windowSize.shortestSide < _tabletShortestSide
            ? OverlayKind.bottomSheet
            : OverlayKind.dialog560,
      _ when device == DeviceClass.phone || window == WindowClass.compact =>
        OverlayKind.bottomSheet,
      OverlayIntent.form || OverlayIntent.picker => OverlayKind.dialog560,
      OverlayIntent.detail => OverlayKind.sideSheet400,
      OverlayIntent.menu => OverlayKind.popover,
    };
  }

  /// Works out the form factor of a window of size [windowSize].
  ///
  /// The device is a TV when [isTv], else a desktop when [isDesktopOs], else a
  /// phone when the shortest side is under 600 dp, else a tablet. The window
  /// class comes from the width and the orientation from the shape.
  static FormFactor resolve({
    required bool isTv,
    required bool isDesktopOs,
    required Size windowSize,
    required bool hasPointer,
    EdgeInsets safeArea = EdgeInsets.zero,
  }) => FormFactor(
    device: _deviceFor(
      isTv: isTv,
      isDesktopOs: isDesktopOs,
      windowSize: windowSize,
    ),
    window: WindowClass.forWidth(windowSize.width),
    windowSize: windowSize,
    orientation: windowSize.width > windowSize.height
        ? Orientation.landscape
        : Orientation.portrait,
    hasPointer: hasPointer,
    safeArea: safeArea,
  );

  /// The form factor [context] is laid out for.
  ///
  /// Under a [FormFactorScope] this is the scope's value, and [context]
  /// rebuilds only when that value changes. With no scope above [context], this
  /// reads the nearest [MediaQuery]: the window size and the view padding,
  /// never a TV, and a desktop with a pointer on macOS, Windows and Linux only.
  /// It then rebuilds [context] when the size or the view padding changes.
  static FormFactor of(BuildContext context) =>
      maybeOf(context) ??
      _ofWindow(MediaQuery.sizeOf(context), MediaQuery.viewPaddingOf(context));

  /// The form factor [context] is laid out for as it stands, without following
  /// it: it answers as [of] does, and a change doesn't build [context] again.
  ///
  /// It is for code that asks once and not for a build, such as a router's
  /// redirect: a router that followed the form factor would read its location
  /// again at each step of a resized window. What a build lays out goes by [of].
  static FormFactor peek(BuildContext context) {
    final scoped = peekScopedFormFactor(context);
    if (scoped != null) return scoped;
    final window = context.getInheritedWidgetOfExactType<MediaQuery>()!.data;
    return _ofWindow(window.size, window.viewPadding);
  }

  /// The form factor of a window with no [FormFactorScope] above it.
  static FormFactor _ofWindow(Size size, EdgeInsets viewPadding) {
    final isDesktopOs = switch (defaultTargetPlatform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => false,
    };
    return resolve(
      isTv: false,
      isDesktopOs: isDesktopOs,
      windowSize: size,
      hasPointer: isDesktopOs,
      safeArea: viewPadding,
    );
  }

  /// The form factor of the [FormFactorScope] above [context], or null when
  /// there is none. It rebuilds [context] when the scope's value changes.
  static FormFactor? maybeOf(BuildContext context) => scopedFormFactor(context);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FormFactor &&
          other.device == device &&
          other.window == window &&
          other.windowSize == windowSize &&
          other.orientation == orientation &&
          other.hasPointer == hasPointer &&
          other.safeArea == safeArea;

  @override
  int get hashCode => Object.hash(
    device,
    window,
    windowSize,
    orientation,
    hasPointer,
    safeArea,
  );

  @override
  String toString() =>
      'FormFactor(${device.name}, ${window.name}, $windowSize, '
      '${orientation.name}, pointer: $hasPointer, safeArea: $safeArea)';
}

DeviceClass _deviceFor({
  required bool isTv,
  required bool isDesktopOs,
  required Size windowSize,
}) {
  if (isTv) return DeviceClass.tv;
  if (isDesktopOs) return DeviceClass.desktop;
  return windowSize.shortestSide < _tabletShortestSide
      ? DeviceClass.phone
      : DeviceClass.tablet;
}
