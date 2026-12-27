import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a release build has no diagnostics, and nothing throws', () async {
    const diagnostics = SkyPlayerDarwinDiagnostics();
    expect(await diagnostics.ffmpegLine(), isNull);
    expect(await diagnostics.mpvInfo(), isNull);
    expect(await diagnostics.setFacts(mpvPipOnMac: true), isFalse);
    expect(await diagnostics.sendAllToMpv(true), isFalse);
    expect((await diagnostics.textsInAVPlayer()).offered, isEmpty);
  });
}
