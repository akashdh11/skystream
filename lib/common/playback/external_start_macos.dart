import 'dart:io' show ProcessResult;

import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_outcome.dart';

/// Runs a program to its end: `Process.run`.
typedef RunProgram = Future<ProcessResult> Function(
  String program,
  List<String> arguments,
);

/// Starts macOS's apps, by `open -a`, which ends once the app has the address.
final class MacPlayers {
  const MacPlayers(this._run);

  final RunProgram _run;

  Future<ExternalOutcome> open(MacOpenCall call) async {
    final end = await _run('/usr/bin/open', [
      '-a',
      call.app,
      call.address,
    ]).timeout(externalAnswerLimit);
    if (end.exitCode == 0) return ExternalOutcome.started;
    // It ends with 1 for a file that isn't there too. Its text names the
    // address, so nothing of it is logged.
    return '${end.stderr}'.contains('Unable to find application')
        ? ExternalOutcome.notInstalled
        : ExternalOutcome.failed;
  }
}
