import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'src/compat_fetch.dart';
import 'src/compat_pins.dart';

/// The pins, from the root.
const _pinsPath = 'tool/compat/pins.yaml';

/// How long `pin` waits for one branch's head from `git ls-remote`.
const _headPatience = Duration(seconds: 60);

/// A fetch's folder unless `--out` names one: ignored, never uploaded.
const _defaultSet = 'build/compat';

/// Where `pin` writes unless `--out` names a file: beside the set's folder,
/// never in it, since a fetch refuses a folder that holds anything but a set
/// (Ruling 2K-30, M3).
const _defaultProposal = 'build/compat-pins.proposed.yaml';

/// The bounds the tool runs with: the defaults.
const _patience = FetchPatience();

final _usage =
    '''
Usage: dart run tool/compat/fetch.dart fetch [--out DIR]
       dart run tool/compat/fetch.dart pin [--out FILE]

The compatibility set's tool (plan 2K, Ruling 2K-5): it fetches the set that
tool/compat/pins.yaml pins, and checks each file against its pin. Run it from
the repository root. What it fetches is never committed or uploaded.

  fetch  downloads the pinned files into DIR (default $_defaultSet), flat,
         with fetched.json, which gives each pin's state:
           pinned   its bytes match the pin;
           rebuilt  the listing gives the pinned version, built again: its
                    bytes match the listing's own size and hash, not the pin's;
           movedOn  the listing gives another version: re-pin;
           missing  the listing no longer names it;
           failed   a host could not be reached, answered other than 200,
                    broke off or ran past a bound below, or the bytes match
                    neither the pin nor the listing.
         DIR must be empty, or hold an earlier fetch alone, whose files are
         deleted first.
  pin    writes the current entries as a pins file, to stdout and to FILE
         (default $_defaultProposal), for a person to review
         and copy into $_pinsPath, and fetch the set again. It
         never writes that file, under any name: a FILE that is the pins, or
         links to them, is refused.

A host gets ${_span(_patience.answer)} to answer, and ${_span(_patience.gap)} between two pieces of a file; a whole
file must come within ${_span(_patience.file)} of the asking. git gets ${_span(_headPatience)} for each head.

Exit code:
  0  every row is pinned or rebuilt (fetch), or the proposal was written (pin);
  1  a row is movedOn, missing or failed, with fetched.json still written
     (fetch); or the current entries, heads included, could not be read, with
     nothing written (pin);
  2  the command line or the pins could not be used, the folder was refused,
     or FILE is the pins: nothing is written or asked. Or a file could not be
     written: a fetch may then leave part of a set and no fetched.json, which
     the next fetch refuses until DIR is emptied, and pin may leave FILE
     written in part.
''';

/// The compatibility set's tool: `fetch` and `pin`. `--help` says how to call
/// it.
Future<void> main(List<String> args) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    exitCode = await runFetch(
      args,
      out: stdout,
      err: stderr,
      root: Directory.current,
      raw: _githubRaw,
      client: client,
      head: gitHead,
    );
  } finally {
    client.close(force: true);
  }
}

/// Runs the tool with [args] in [root], the repository's root: it reads
/// [root]'s `tool/compat/pins.yaml`, and a relative path is [root]'s. It
/// reaches the repositories through [raw] and [client] within [patience]'s
/// bounds, and their branches' heads through [head], each within
/// [headPatience]. It writes its report to [out] and its complaints to [err],
/// and returns the exit code `--help` gives: 0, 1 or 2.
///
/// It asks and writes nothing until the command line and the pins are read.
/// `fetch` then asks and writes nothing until its folder passes the folder
/// rule. `pin` asks nothing until its FILE is known not to be the pins under
/// any name, and writes FILE only once the current entries are read: a FILE
/// that cannot be written fails only then, with exit 2.
Future<int> runFetch(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  required Directory root,
  required RawAddress raw,
  required HttpClient client,
  required Future<String> Function(String repository, String ref) head,
  FetchPatience patience = _patience,
  Duration headPatience = _headPatience,
}) async {
  final ({_Verb verb, String? out}) command;
  try {
    command = _parse(args);
  } on _UsageError catch (e) {
    err
      ..writeln('fetch: ${e.message}')
      ..writeln()
      ..write(_usage);
    return 2;
  }
  if (command.verb == _Verb.help) {
    out.write(_usage);
    return 0;
  }
  final pinsFile = File(p.join(root.path, _pinsPath));
  final CompatPins pins;
  try {
    pins = CompatPins.parse(pinsFile.readAsStringSync());
  } on FormatException catch (e) {
    err.writeln('fetch: $_pinsPath: ${e.message}');
    return 2;
  } on FileSystemException catch (e) {
    err.writeln('fetch: $_pinsPath cannot be read: ${_why(e)}.');
    return 2;
  }
  switch (command.verb) {
    case _Verb.fetch:
      final folder = command.out ?? _defaultSet;
      final FetchedSet set;
      try {
        set = await fetchSet(
          pins,
          Directory(_resolve(root, folder)),
          raw: raw,
          client: client,
          patience: patience,
        );
      } on RefusedFolder catch (e) {
        err.writeln(
          'fetch: $folder is refused: ${e.why}. Empty it, or name another '
          'folder with --out.',
        );
        return 2;
      } on FileSystemException catch (e) {
        err.writeln('fetch: $folder could not be used: ${_why(e)}.');
        return 2;
      }
      for (final row in set.rows) {
        out.writeln(_line(row));
      }
      final good = set.rows.where(
        (row) =>
            row.state == FetchState.pinned || row.state == FetchState.rebuilt,
      );
      out.writeln(
        'Wrote ${p.join(folder, fetchedFileName)}: ${good.length} of '
        '${set.rows.length} rows pinned or rebuilt.',
      );
      return set.ok ? 0 : 1;
    case _Verb.pin:
      final target = command.out ?? _defaultProposal;
      final file = File(_resolve(root, target));
      if (_isPins(file, pinsFile)) {
        err.writeln(
          'fetch: $target is $_pinsPath, which pin never writes: review its '
          'proposal, then copy it in by hand.',
        );
        return 2;
      }
      Future<String> boundedHead(String repository, String ref) =>
          head(repository, ref).timeout(
            headPatience,
            onTimeout: () =>
                throw CompatFailure(_headTimedOut(repository, headPatience)),
          );
      final CompatPins current;
      try {
        current = await currentPins(
          pins,
          raw: raw,
          client: client,
          head: boundedHead,
          patience: patience,
        );
      } on CompatFailure catch (e) {
        err.writeln(
          'fetch: the current entries could not be read: ${e.message}. '
          'Nothing was written.',
        );
        return 1;
      }
      final yaml = current.toYaml();
      try {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(yaml);
      } on FileSystemException catch (e) {
        err.writeln('fetch: $target could not be written: ${_why(e)}.');
        return 2;
      }
      out.write(yaml);
      err.writeln(
        'Wrote $target: review it, then copy it into $_pinsPath, and fetch '
        'the set again.',
      );
      return 0;
    case _Verb.help:
      throw StateError('help is answered above');
  }
}

enum _Verb { fetch, pin, help }

class _UsageError implements Exception {
  const _UsageError(this.message);

  final String message;
}

/// The command line, checked: a command and its `--out`, as given.
({_Verb verb, String? out}) _parse(List<String> args) {
  if (args.contains('--help') || args.contains('-h')) {
    return (verb: _Verb.help, out: null);
  }
  if (args.isEmpty) throw const _UsageError('Name a command: fetch or pin.');
  final verb = switch (args.first) {
    'fetch' => _Verb.fetch,
    'pin' => _Verb.pin,
    final other => throw _UsageError('Unknown command "$other".'),
  };
  String? out;
  for (var i = 1; i < args.length; i++) {
    final arg = args[i];
    final String value;
    if (arg == '--out') {
      if (i + 1 == args.length || args[i + 1].startsWith('--')) {
        throw const _UsageError('--out needs a value.');
      }
      value = args[++i];
    } else if (arg.startsWith('--out=')) {
      value = arg.substring('--out='.length);
    } else {
      throw _UsageError('Unexpected argument "$arg".');
    }
    if (value.isEmpty) throw const _UsageError('--out needs a value.');
    if (out != null) throw const _UsageError('--out is given twice.');
    out = value;
  }
  return (verb: verb, out: out);
}

/// [path], read against [root] when it is relative.
String _resolve(Directory root, String path) =>
    p.isAbsolute(path) ? path : p.join(root.path, path);

/// Whether writing [target] would write [pins]: whether [target]'s real path,
/// every symbolic link followed, at its end or among its folders, is the
/// pins' own, or the same file by another name, such as a hard link or
/// another spelling. Nothing at [target] is not the pins, which exist; nor is
/// a link that leads nowhere, since writing it makes a file where it leads.
bool _isPins(File target, File pins) {
  if (FileSystemEntity.typeSync(target.path, followLinks: false) ==
      FileSystemEntityType.notFound) {
    return false;
  }
  try {
    return FileSystemEntity.identicalSync(
      target.resolveSymbolicLinksSync(),
      pins.resolveSymbolicLinksSync(),
    );
  } on FileSystemException {
    return false;
  }
}

/// [wait] as the usage and the messages give it: whole seconds, or else
/// milliseconds.
String _span(Duration wait) => wait.inMilliseconds % 1000 == 0
    ? '${wait.inSeconds} s'
    : '${wait.inMilliseconds} ms';

/// Why `pin` gave up on a head: git did not give it within [wait]. It names
/// the remote, `github.com/<repository>`, without a scheme.
String _headTimedOut(String repository, Duration wait) =>
    'git ls-remote timed out on github.com/$repository after ${_span(wait)}';

/// What the file system said, without the stack.
String _why(FileSystemException e) =>
    [e.message, ?e.osError?.message].where((s) => s.isNotEmpty).join(': ');

/// [row] as one line of the report.
String _line(FetchedRow row) => [
  '${row.system} ${row.name}: ${row.state.name}',
  if (row.version != null) ' v${row.version}',
  if (row.file != null) ', ${row.file}',
  if (row.reason != null) ' (${row.reason})',
].join();

/// The real [RawAddress]: a file of a GitHub repository, as its raw host
/// serves it.
Uri _githubRaw(String repository, String ref, String path) =>
    Uri.https('raw.githubusercontent.com', '/$repository/$ref/$path');

/// The commit at the head of the branch [ref] of [repository] on GitHub, from
/// `git ls-remote`: no API call, so no rate limit (Ruling 2K-5). It never
/// waits on a prompt for a password. Past [_headPatience] it kills git and
/// lets go of its output, so the tool exits once `pin` gives up on the head.
/// A killed git leaves its HTTP helper behind, which would linger on a
/// stalled connection, so git runs under its own low-speed bound: below 1
/// byte a second for 60 s, the helper gives up (Ruling 2K-39).
///
/// [executable] is the git it runs: `git` on the path, unless a test stands a
/// script in for it.
Future<String> gitHead(
  String repository,
  String ref, {
  String executable = 'git',
}) async {
  final Process git;
  try {
    git = await Process.start(
      executable,
      [
        'ls-remote',
        '--exit-code',
        '${Uri.https('github.com', '/$repository')}',
        'refs/heads/$ref',
      ],
      environment: const {
        'GIT_TERMINAL_PROMPT': '0',
        'GIT_HTTP_LOW_SPEED_LIMIT': '1',
        'GIT_HTTP_LOW_SPEED_TIME': '60',
      },
    );
  } on ProcessException {
    throw const CompatFailure('git could not be run');
  }
  final output = StringBuffer();
  final reading = git.stdout
      .transform(const Utf8Decoder(allowMalformed: true))
      .listen(output.write);
  final read = reading.asFuture<void>();
  final errors = git.stderr.listen(null);
  final int code;
  try {
    final ended = await Future.wait<Object?>([git.exitCode, read])
        .timeout(_headPatience);
    code = ended.first as int;
  } on TimeoutException {
    git.kill(ProcessSignal.sigkill);
    throw CompatFailure(_headTimedOut(repository, _headPatience));
  } finally {
    await reading.cancel();
    await errors.cancel();
  }
  if (code == 0) {
    for (final line in const LineSplitter().convert('$output')) {
      if (line.split('\t') case [final commit, final name]
          when name == 'refs/heads/$ref') {
        return commit;
      }
    }
  }
  throw CompatFailure(
    'git ls-remote gave no head for $ref in $repository on github.com '
    '(exit $code)',
  );
}
