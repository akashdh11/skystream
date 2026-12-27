import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sync.dart' show SyncDeviceKind;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/device/tablet_screen.dart';

part 'this_device.g.dart';

/// What this device is called among a person's others, and what it is.
typedef ThisDevice = ({String name, SyncDeviceKind kind});

/// The longest name that goes to the other devices.
const int _longest = 40;

/// What a person knows a device with [info] by: the name they gave it, where the
/// system tells one, else its model. It goes to their other devices, sealed, and
/// nowhere else: no report and no log has it.
String deviceNameOf(BaseDeviceInfo info, {required String hostName}) {
  final names = switch (info) {
    AndroidDeviceInfo(:final name, :final model) => [name, model],
    IosDeviceInfo(:final modelName, :final model) => [modelName, model],
    MacOsDeviceInfo(:final computerName, :final modelName) => [
      computerName,
      modelName,
    ],
    WindowsDeviceInfo(:final computerName) => [computerName],
    _ => [hostName],
  };
  final name = names
      .map((name) => name.trim())
      .firstWhere((name) => name.isNotEmpty, orElse: () => '');
  return name.atMost(_longest);
}

extension on String {
  /// Its first [most] signs.
  String atMost(int most) =>
      runes.length <= most ? this : String.fromCharCodes(runes.take(most));
}

SyncDeviceKind _kindOf(DeviceFacts facts, {String? iosModel}) {
  if (facts.isTv) return SyncDeviceKind.tv;
  if (facts.isDesktopOs) return SyncDeviceKind.computer;
  return isTabletScreen(iosModel: iosModel)
      ? SyncDeviceKind.tablet
      : SyncDeviceKind.phone;
}

@Riverpod(keepAlive: true)
Future<ThisDevice> thisDevice(Ref ref) async {
  final facts = ref.watch(deviceFactsProvider);
  try {
    final info = await DeviceInfoPlugin().deviceInfo;
    return (
      name: deviceNameOf(info, hostName: Platform.localHostname),
      kind: _kindOf(facts, iosModel: info is IosDeviceInfo ? info.model : null),
    );
  } on Object {
    // Its row says then what it is.
    return (name: '', kind: _kindOf(facts));
  }
}
