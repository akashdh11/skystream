import 'dart:convert';
import 'dart:io';

import 'src/meminfo.dart';

const _usage = '''
Usage: dart run tool/perf/meminfo.dart sample [FILE...]      < dumpsys-meminfo.txt
       dart run tool/perf/meminfo.dart kills <package> <pid> < logcat.txt
       dart run tool/perf/meminfo.dart lowmem                < events-log.txt
       dart run tool/perf/meminfo.dart pressure <pid> [<from> <to>] < logcat.txt

The memory tour's parsers (tool/perf/memory_tour.sh). Each reads its input from
stdin and prints one line of JSON. They import only dart: libraries, so plain
`dart tool/perf/meminfo.dart ...` runs them too, without the package's build
hooks; the tour runs them that way.

  sample   the App Summary of `adb shell dumpsys meminfo <package>`, as an object
           of KB figures: totalPssKb, javaHeapKb, nativeHeapKb, codeKb, stackKb,
           graphicsKb, privateOtherKb, systemKb and swapPssKb. Given FILEs instead of
           stdin, one line per file, in order: its object, or null when it has
           no App Summary, which stderr then explains as `<file>: <why>`
  kills    the logcat lines that report the death of process <pid> of <package>
           (am_kill, am_proc_died, lmkd's Kill and killinfo), as an array. A
           force-stop's or an install's am_kill is left out
  lowmem   the number of am_low_memory events: device memory pressure, not kills
  pressure the number of processes other than <pid> that the low-memory killer
           killed, between the logcat times <from> and <to> (threadtime,
           MM-DD HH:MM:SS.mmm, both included), or in the whole log without them

Exit code: 0 when it printed, 1 when the input or any FILE holds no App Summary
(the process was not running), 2 when the command line could not be used or a
FILE could not be read.
''';

/// The memory tour's parsers, for `tool/perf/memory_tour.sh`. `--help` says
/// how to call it.
Future<void> main(List<String> args) async {
  exitCode = await runMeminfo(
    args,
    input: () =>
        stdin.transform(const Utf8Decoder(allowMalformed: true)).join(),
    out: stdout,
    err: stderr,
  );
}

/// Runs the command [args] on the text [input] returns, which it calls only
/// once the command line is known to be usable and only when no file is
/// named. It writes the JSON to [out] and complaints to [err], and returns the
/// exit code: 0 when it printed, 1 when the input or a file holds no App
/// Summary, 2 for an unusable command line or a file it cannot read.
Future<int> runMeminfo(
  List<String> args, {
  required Future<String> Function() input,
  required StringSink out,
  required StringSink err,
}) async {
  if (args case ['--help' || '-h']) {
    out.write(_usage);
    return 0;
  }
  if (args case ['sample', ...final paths] when paths.isNotEmpty) {
    return _sampleFiles(paths, out: out, err: err);
  }
  final String Function(String) command;
  switch (args) {
    case ['sample']:
      command = (text) => jsonEncode(parseMeminfo(text).toJson());
    case ['kills', final package, final pidArg]
        when package.isNotEmpty && (int.tryParse(pidArg) ?? 0) > 0:
      final pid = int.parse(pidArg);
      command = (text) =>
          jsonEncode(killLinesFor(text, pid: pid, package: package));
    case ['lowmem']:
      command = (text) => '${lowMemoryEvents(text)}';
    case ['pressure', final pidArg, ...final window]
        when (int.tryParse(pidArg) ?? 0) > 0 &&
            (window.isEmpty || (window.length == 2 && window.every(isLogTime))):
      final pid = int.parse(pidArg);
      final (from, to) = window.isEmpty
          ? (null, null)
          : (window.first, window.last);
      command = (text) =>
          '${pressureKills(text, pid: pid, from: from, to: to)}';
    default:
      err
        ..writeln('meminfo: unusable command line: ${args.join(' ')}')
        ..writeln()
        ..write(_usage);
      return 2;
  }
  try {
    out.writeln(command(await input()));
    return 0;
  } on FormatException catch (e) {
    err.writeln('meminfo: ${e.message}');
    return 1;
  }
}

/// `sample FILE...`: every file is read first, so one that cannot be read
/// prints nothing; then one line per file, in order.
int _sampleFiles(
  List<String> paths, {
  required StringSink out,
  required StringSink err,
}) {
  final texts = <String>[];
  for (final path in paths) {
    try {
      texts.add(
        const Utf8Decoder(allowMalformed: true)
            .convert(File(path).readAsBytesSync()),
      );
    } on FileSystemException catch (e) {
      err.writeln(
        'meminfo: cannot read $path: ${e.osError?.message ?? e.message}',
      );
      return 2;
    }
  }
  var missing = false;
  for (final (i, text) in texts.indexed) {
    try {
      out.writeln(jsonEncode(parseMeminfo(text).toJson()));
    } on FormatException catch (e) {
      missing = true;
      out.writeln('null');
      err.writeln('${paths[i]}: ${e.message}');
    }
  }
  return missing ? 1 : 0;
}
