import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/eye.dart';
import 'support/harness.dart';
import 'support/origin.dart';
import 'support/party_rows.dart';

/// What a watch party asks of this engine: the rows and what they measure stand
/// in support/party_rows.dart, which knows no engine and came from Apple's. No part
/// of the suite: a busy device has other figures. The films come first, and then
/// `tool/accept.sh SERIAL --file party.dart`:
///
///     packages/sky_player_darwin/tool/party/mkparty.sh tool/qoe/media
///
/// The figures are in the lines with PARTY in tests.log.
void main() {
  useDevice();

  for (final (what, type, end) in [
    ('one file', MediaType.progressive, '.mkv'),
    ('HLS', MediaType.hls, '/index.m3u8'),
  ]) {
    group('$what,', () {
      late ScreenEye eye;
      partyRows(
        eye: _Late(() => eye),
        // A keyframe that is 0.3 s away will do, and one picture less than that.
        lands: const Duration(milliseconds: 350),
        film: (name) {
          eye.forget();
          return RemoteSource(
            uri: mediaUri('party', 'party/$name$end'),
            mediaType: type,
          );
        },
        newEngine: (tester) async {
          eye = await ScreenEye.open();
          return (await Harness.start(tester)).engine;
        },
      );
    });
  }
}

/// The eye that is open by then.
final class _Late implements PartyEye {
  const _Late(this._eye);

  final ScreenEye Function() _eye;

  @override
  Future<int?> number() => _eye().number();

  @override
  ({Duration place, double rate})? clock() => _eye().clock();
}
