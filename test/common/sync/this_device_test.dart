import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/sync/this_device.dart';

void main() {
  String linux(String host) => deviceNameOf(
    LinuxDeviceInfo(
      name: 'Linux',
      id: 'made-up',
      prettyName: 'Made Up 1',
      machineId: null,
    ),
    hostName: host,
  );

  test('a computer is called what its network calls it', () {
    expect(linux('living-room'), 'living-room');
  });

  test('a name is short, and may be none', () {
    expect(linux('  ${'ä' * 60} '), 'ä' * 40);
    expect(linux(' '), '');
  });
}
