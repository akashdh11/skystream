import 'dart:io' show Process, ProcessException, ProcessStartMode;

import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_outcome.dart';

/// Starts a program: `Process.start`. It has no `runInShell`, so that nobody
/// can ask for one here.
typedef StartProgram = Future<Process> Function(
  String program,
  List<String> arguments, {
  ProcessStartMode mode,
});

/// Starts the players that are commands, on Windows, Linux and macOS.
///
/// The system itself looks for the name on the `PATH`. Asking `which` or
/// `where` first would add nothing: a Linux may lack the one, and the other
/// also finds a `.cmd`, which only a shell can start.
final class CommandPlayers {
  const CommandPlayers(this._start);

  final StartProgram _start;

  /// No such file, no such folder (Windows), a file where a folder should be.
  static const _nowhere = {2, 3, 20};

  /// Tries the name, then each path, until one starts. The player outlives the
  /// app.
  Future<ExternalOutcome> start(CommandCall call) async {
    var isThere = false;
    for (final program in [call.command, ...call.paths]) {
      try {
        await _start(
          program,
          call.arguments,
          mode: ProcessStartMode.detached,
        ).timeout(externalAnswerLimit);
        return ExternalOutcome.started;
      } on ProcessException catch (error) {
        if (!_nowhere.contains(error.errorCode)) isThere = true;
      }
    }
    return isThere ? ExternalOutcome.failed : ExternalOutcome.notInstalled;
  }
}
