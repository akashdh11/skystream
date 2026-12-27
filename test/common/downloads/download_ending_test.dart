// Plan 5B (Task 5B-8; 5B-R15): every line of the table of reasons.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:sky_downloads/sky_downloads.dart' show StopReason, WaitReason;
import 'package:skystream/common/downloads/download_ending.dart';
import 'package:skystream/common/downloads/download_reasons.dart';
import 'package:skystream/common/downloads/saved_files.dart';

void main() {
  test('what a download waits for', () {
    expect(problemOfWait(WaitReason.noNetwork), DownloadProblem.noNetwork);
    expect(problemOfWait(WaitReason.busy), DownloadProblem.siteBusy);
    expect(problemOfWait(WaitReason.app), DownloadProblem.other);
  });

  test("every reason of the executor's has its word", () {
    expect(
      {for (final reason in StopReason.values) reason: problemOfStop(reason)},
      {
        StopReason.refused: DownloadProblem.linkExpired,
        StopReason.botCheck: DownloadProblem.linkExpired,
        StopReason.busy: DownloadProblem.siteBusy,
        StopReason.noSpace: DownloadProblem.noSpace,
        StopReason.tooLarge: DownloadProblem.tooLarge,
        StopReason.noAccess: DownloadProblem.noPermission,
        StopReason.playlist: DownloadProblem.unsupported,
        StopReason.other: null,
      },
    );
  });

  test("where the executor can't tell, the folder does, and only what is "
      'certain is said', () {
    DownloadProblem? other({bool isInReach = true, int? free, int? missing}) =>
        problemOfStop(
          StopReason.other,
          isInReach: isInReach,
          free: free,
          missing: missing,
        );
    expect(other(isInReach: false), DownloadProblem.noPermission);
    expect(other(free: 9, missing: 10), DownloadProblem.noSpace);
    expect(other(free: 10, missing: 10), isNull);
    expect(other(free: 9), isNull);
    expect(other(missing: 10), isNull);
    // A reason that the executor is certain of stays.
    expect(
      problemOfStop(StopReason.refused, isInReach: false, free: 0, missing: 1),
      DownloadProblem.linkExpired,
    );
  });

  test('a film is right when all of it is there', () {
    FileThere there(int bytes) =>
        FileThere(path: '/a.mkv', bytes: bytes, changedAtMs: 0);
    expect(filmLookOf(there(10), size: 10), FilmLook.right);
    expect(filmLookOf(there(10)), FilmLook.right);
    expect(filmLookOf(there(9), size: 10), FilmLook.wrong);
    expect(filmLookOf(there(11), size: 10), FilmLook.wrong);
    expect(filmLookOf(there(0)), FilmLook.wrong);
    expect(filmLookOf(there(0), size: 0), FilmLook.wrong);
    expect(filmLookOf(const FileGone(), size: 10), FilmLook.wrong);
    expect(filmLookOf(const FileOutOfReach(), size: 10), FilmLook.outOfReach);
    expect(filmLookOf(null, size: 10), FilmLook.outOfReach);
  });
}
