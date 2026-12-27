/// The kind of device the app runs on, which decides its theme density, its
/// inputs and where its overlays open.
enum DeviceClass {
  /// A handset: a mobile OS whose shortest side is under 600 dp.
  phone,

  /// A mobile OS whose shortest side is 600 dp or more.
  tablet,

  /// macOS, Windows or Linux, whatever the size of the window.
  desktop,

  /// A television or a TV box, whatever the size of the screen.
  tv,
}

/// How wide the window is, in the four steps the layouts change at.
enum WindowClass {
  /// Under 600 dp.
  compact,

  /// 600 dp up to 840 dp.
  medium,

  /// 840 dp up to 1200 dp.
  expanded,

  /// 1200 dp and wider.
  large;

  /// The class of a window [dp] wide.
  static WindowClass forWidth(double dp) {
    if (dp < 600) return compact;
    if (dp < 840) return medium;
    if (dp < 1200) return expanded;
    return large;
  }
}

/// The navigation chrome a screen wears, which `FormFactor.navChrome` picks.
enum NavChrome {
  /// The floating icon pill at the bottom of a compact window.
  bottomPill,

  /// The icon pill at the top of a window under 480 dp tall, which hides while
  /// the page scrolls down.
  landscapeTopPill,

  /// The icon pill at the top of a medium or expanded window.
  iconTopPill,

  /// The top pill with a label beside each icon, in a large window.
  labelledTopPill,

  /// The rail down the start edge of a TV.
  tvRail,
}

/// What an overlay is for, which `FormFactor.overlayFor` turns into the kind of
/// overlay that suits the device.
enum OverlayIntent {
  /// A form, or any other short input.
  form,

  /// A choice to pick from, such as a list of options.
  picker,

  /// The detail of one item, such as an extension, an add-on or a Debrid
  /// account.
  detail,

  /// A menu of actions.
  menu,

  /// A surface the user browses, such as a long list of items. A TV gives it
  /// the whole screen.
  browseSurface,
}

/// How an overlay opens: its surface and, where it has one, its width.
enum OverlayKind {
  /// A sheet that rises from the bottom edge.
  bottomSheet,

  /// A small panel anchored to where it was opened.
  popover,

  /// A centred dialog 560 dp wide.
  dialog560,

  /// A sheet 400 dp wide, at the end edge.
  sideSheet400,

  /// The TV's full-height side panel, 720 board px (360 dp) wide.
  tvPanel720,

  /// A surface over the whole screen.
  fullScreen,
}
