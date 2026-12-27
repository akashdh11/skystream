import 'package:flutter/widgets.dart' show Size, TargetPlatform;
import 'package:nightfall/nightfall.dart' show DeviceClass;

/// A device and window to lay a test out for: the window's logical size, the
/// density of its screen and the platform, and from them what
/// `FormFactorScope` is told about the device.
///
/// `pumpNf` and `applyPreset` size the test view from one.
enum FormFactorPreset {
  /// A handset held upright: 390 × 844 dp at density 3.
  phonePortrait(Size(390, 844), 3, TargetPlatform.android),

  /// A handset on its side: 844 × 390 dp at density 3.
  phoneLandscape(Size(844, 390), 3, TargetPlatform.android),

  /// A tablet held upright: 834 × 1194 dp at density 2.
  tabletPortrait(Size(834, 1194), 2, TargetPlatform.android),

  /// A tablet on its side: 1194 × 834 dp at density 2.
  tabletLandscape(Size(1194, 834), 2, TargetPlatform.android),

  /// A desktop window of 1440 × 900 dp at density 1.
  desktop(Size(1440, 900), 1, TargetPlatform.linux),

  /// A desktop window dragged down to 500 × 700 dp, density 1.
  desktopNarrow(Size(500, 700), 1, TargetPlatform.linux),

  /// A 1920 × 1080 px television panel at density 2, so 960 × 540 dp.
  tv(Size(960, 540), 2, TargetPlatform.android, isTv: true);

  const FormFactorPreset(
    this.logicalSize,
    this.devicePixelRatio,
    this.targetPlatform, {
    this.isTv = false,
  });

  /// The size of the window, in dp.
  final Size logicalSize;

  /// How many physical pixels one dp covers.
  final double devicePixelRatio;

  /// The platform: Android for the handsets, the tablets and the TV, and Linux
  /// for the desktops.
  final TargetPlatform targetPlatform;

  /// Whether the device is a TV.
  final bool isTv;

  /// The size of the window, in physical pixels.
  Size get physicalSize => logicalSize * devicePixelRatio;

  /// Whether the OS is macOS, Windows or Linux.
  bool get isDesktopOs => switch (targetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => false,
  };

  /// The class of device `FormFactor.resolve` gives this preset: a phone or a
  /// tablet by its shortest side, a desktop for both desktop windows however
  /// narrow, and the TV.
  DeviceClass get device => switch (this) {
    phonePortrait || phoneLandscape => DeviceClass.phone,
    tabletPortrait || tabletLandscape => DeviceClass.tablet,
    desktop || desktopNarrow => DeviceClass.desktop,
    tv => DeviceClass.tv,
  };

  /// Whether a mouse comes with the device: a desktop has one, and the others
  /// have none until one is plugged in.
  bool get hasPointer => isDesktopOs;
}
