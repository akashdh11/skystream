import 'package:flutter/widgets.dart' show IconData;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:sky_data/sync.dart' show SyncDeviceKind;

/// Signs that the kit doesn't have: the kinds of devices.
IconData syncDeviceIcon(SyncDeviceKind kind) => switch (kind) {
  SyncDeviceKind.phone => Icons.smartphone_outlined,
  SyncDeviceKind.tablet => Icons.tablet_android_outlined,
  SyncDeviceKind.tv => Icons.tv_outlined,
  SyncDeviceKind.computer => Icons.computer_outlined,
};
