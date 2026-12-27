import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';

void main() {
  test('error codes have the names mpv gives them', () {
    // The numbers are client.h's, the words mpv_error_string's.
    expect(MpvError.propertyUnavailable, -10);
    expect(mpvErrorName(-10), 'property unavailable');
    expect(MpvError.loadingFailed, -13);
    expect(mpvErrorName(-13), 'loading failed');
    expect(MpvError.unknownFormat, -17);
    expect(mpvErrorName(-17), 'unrecognized file format');
    expect(MpvError.generic, -20);
    expect(mpvErrorName(-20), 'something happened');
    // Zero and above is success, and a later mpv may know more errors.
    expect(mpvErrorName(MpvError.success), 'success');
    expect(mpvErrorName(1), 'success');
    expect(mpvErrorName(-21), 'unknown error');
  });

  test('an exception says what mpv refused, and why', () {
    const refused = MpvException(MpvError.command, 'command sub-add');
    expect(refused.name, 'error running command');
    expect(
      refused.toString(),
      'MpvException(command sub-add: error running command)',
    );
  });

  test('a failed start says why, for the viewer', () {
    const failed = MpvStartException('The player library is missing.');
    expect(failed.message, 'The player library is missing.');
    expect(
      failed.toString(),
      'MpvStartException(The player library is missing.)',
    );
  });

  test('end-file reasons map from their numbers', () {
    expect(MpvEndFileReason.fromCode(0), MpvEndFileReason.eof);
    expect(MpvEndFileReason.fromCode(2), MpvEndFileReason.stop);
    expect(MpvEndFileReason.fromCode(3), MpvEndFileReason.quit);
    expect(MpvEndFileReason.fromCode(4), MpvEndFileReason.error);
    expect(MpvEndFileReason.fromCode(5), MpvEndFileReason.redirect);
    // mpv has no 1, and a later one may know more.
    expect(MpvEndFileReason.fromCode(1), MpvEndFileReason.unknown);
    expect(MpvEndFileReason.fromCode(6), MpvEndFileReason.unknown);
  });
}
