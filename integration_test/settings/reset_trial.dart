/// Runs `factory_reset_trial.dart`, built as an app of its own, once for each
/// place where a Factory Reset can be cut off, and says whether each start
/// afterwards ends it (plan 6F, §8, the condition of 6F-9):
///
/// `dart integration_test/settings/reset_trial.dart APP OUT [CUT…]`
///
/// `APP` is the built program on macOS, Linux and Windows. With `SIM` in the
/// environment, the id of a booted simulator of one's own, it is the `.app` for
/// an iPhone or iPad. The cut `data` is no Factory Reset but Reset Data, whole.
/// The cut `kept-held` is Windows' own: at the start afterwards another process
/// holds the copy of the secure store's file, and the app may not start over
/// with it. Each cut begins on nothing. Every line the app says goes to
/// `OUT/<cut>.log`, and one line a cut to the terminal: `ok`, or what is wrong.
// The printed lines are the result.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:io';

/// The one app this starts and whose folders it deletes.
const _id = 'dev.akash.skystream.resettrial';

final _cuts = [
  'asked',
  'store',
  'note',
  'sign-ins',
  'root-down',
  'settings',
  'files-half',
  'end',
  'whole',
  'start-half',
  'start-owed',
  'start-done',
  'data',
  if (Platform.isWindows) 'kept-held',
];

/// The tables that Reset Data empties and nothing fills again by itself.
const _gathered = [
  'history_entries',
  'bookmarks',
  'episode_progress',
  'episode_watch_overrides',
  'search_history',
];

/// The tables that hold what a person did.
const _theirs = [
  'history_entries',
  'bookmarks',
  'episode_progress',
  'episode_watch_overrides',
  'extension_repositories',
  'extension_plugins',
  'extension_data',
  'tracker_sync',
  'download_titles',
  'download_records',
];

final _sim = Platform.environment['SIM'];
final _folders = <String>{};

/// What one start of the app said, and how it ended: its exit code, `timeout`,
/// or, on a simulator, which passes no code on, 0 or `killed`.
final class _Said {
  _Said(this.values, this.end);

  final Map<String, Object?> values;
  final Object end;

  bool has(String what) => values.containsKey(what);
  bool get ended => end == 0;
  Map<String, Object?> get rows =>
      (values['rows'] as Map<String, Object?>?) ?? const {};
  Set<String> get files => {
    ...?(values['after'] as List<Object?>?)?.cast<String>(),
  };
  int get signIns => (values['sign-ins there'] as int?) ?? 0;
}

Future<_Said> _start(
  String app,
  String out,
  IOSink log,
  String trial, [
  String cut = '',
]) async {
  // A window's program on Windows has no output of its own, nor has a
  // simulator's app: both write what they say into a file.
  final say = File('$out/say.txt').absolute..writeAsStringSync('');
  final told = {
    'TRIAL': trial,
    'CUT': cut,
    if (_sim != null || Platform.isWindows) 'SAY': say.path,
  };
  final sim = _sim;
  final process = sim == null
      ? await Process.start(app, const [], environment: told)
      : await Process.start(
          'xcrun',
          [
            'simctl',
            'launch',
            '--console',
            '--terminate-running-process',
            sim,
            _id,
          ],
          environment: {
            for (final MapEntry(:key, :value) in told.entries)
              'SIMCTL_CHILD_$key': value,
          },
        );
  final text = StringBuffer();
  const lenient = Utf8Decoder(allowMalformed: true);
  final heard = [
    process.stdout.transform(lenient).forEach(text.write),
    process.stderr.transform(lenient).forEach(text.write),
  ];
  Object end = await process.exitCode.timeout(
    const Duration(minutes: 3),
    onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return -1000;
    },
  );
  if (end == -1000) end = 'timeout';
  await Future.wait(heard)
      .timeout(const Duration(seconds: 10), onTimeout: () => const []);
  text.write(say.readAsStringSync());

  final values = <String, Object?>{};
  for (final line in RegExp(r'TRIAL (\{.*\})').allMatches('$text')) {
    final said = jsonDecode(line[1]!) as Map<String, Object?>;
    values.putIfAbsent(said['what']! as String, () => said['value']);
  }
  if (sim != null && end != 'timeout') {
    final whole = trial == 'reset'
        ? values.containsKey('exit')
        : values.containsKey('after');
    end = whole && !values.containsKey('refused') ? 0 : 'killed';
  }
  log.writeln('=== $trial $cut -> $end');
  values.forEach((what, value) => log.writeln('$what: ${jsonEncode(value)}'));
  if (values.isEmpty) log.writeln('it said nothing that counts: $text');
  if (sim == null) {
    final folders = values['folders'] as List<Object?>? ?? const [];
    for (final folder in folders.take(2).cast<String>()) {
      if (!folder.contains(_id)) throw StateError('not the trial\'s: $folder');
      _folders.add(folder);
    }
  }
  if (sim == null) {
    if (values['film folder'] case final String folder) {
      if (!folder.contains(_id)) throw StateError('not the trial\'s: $folder');
      _folders.add(folder);
    }
  }
  return _Said(values, end);
}

Future<void> _fresh(String app) async {
  if (_sim case final sim?) {
    await Process.run('xcrun', ['simctl', 'uninstall', sim, _id]);
    final put = await Process.run('xcrun', ['simctl', 'install', sim, app]);
    if (put.exitCode != 0) throw StateError('not installed: ${put.stderr}');
    return;
  }
  for (final path in _folders) {
    // Windows deletes nothing that somebody still has open, and lets go of what an
    // app had a moment after its end.
    final folder = Directory(path);
    for (var tries = 1; folder.existsSync(); tries++) {
      try {
        folder.deleteSync(recursive: true);
      } on FileSystemException {
        if (tries == 20) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }
  if (Platform.isMacOS) await Process.run('defaults', ['delete', _id]);
}

/// Takes away the `Skystream` in the Downloads folder that the trial's films lay
/// in, once nothing is in it: another trial stops at one that it doesn't know.
void _leaveNoFilmFolder() {
  for (final path in _folders.where((path) => path.endsWith(' film'))) {
    final films = Directory(path).parent;
    if (films.existsSync() && films.listSync().isEmpty) films.deleteSync();
  }
}

/// Whether the temporary folder is every app's: elsewhere it is this app's own.
final bool _sharesTemp =
    _sim == null && (Platform.isLinux || Platform.isWindows);

/// Whether [now] still has the picture that the app kept as [plant] ran.
bool _hasPicture(_Said plant, _Said now) {
  final name = plant.values['picture'] as String?;
  if (name == null || !plant.files.any((file) => file.endsWith(name))) {
    throw StateError('no picture was planted');
  }
  return now.files.any((file) => file.endsWith(name));
}

/// What is wrong with the films that [reset] planted, as the start [after] it
/// found them: a finished one stays whatever happens, and the part of another
/// goes once it [isErased]. A Mac has none, nor has a virtual machine whose
/// Downloads folder is its host's.
List<String> _filmsWrong(_Said reset, _Said after, {required bool isErased}) {
  if (_sim == null && Platform.isMacOS) return const [];
  switch (reset.values['film folder']) {
    case false when _sim == null:
      return const [];
    case null:
      return ['nothing was said of a film folder'];
  }
  bool isFilm(Object? path) => '$path'.endsWith('.mp4');
  final planted = reset.values['films planted'] as List<Object?>? ?? const [];
  if (!planted.any(isFilm) || planted.every(isFilm)) {
    return ['no films were planted: $planted'];
  }
  final films = after.values['films'] as List<Object?>? ?? const [];
  return [
    if (!films.any(isFilm)) 'the finished film is gone',
    if (films.every(isFilm) != isErased)
      isErased
          ? 'an unfinished film is there: $films'
          : 'the unfinished film went',
  ];
}

/// Whether [file] is one that the trial put there, or v2's.
bool _isPlanted(String file) =>
    RegExp(r'planted|xx|x(\.|$)|TorrServer|config\.db|\.hive|\.qbc')
        .hasMatch(file);

Future<List<String>> _tryCut(
  String app,
  String out,
  IOSink log,
  String cut,
) async {
  final wrong = <String>[];
  final plant = await _start(app, out, log, 'plant');
  if (((plant.rows['history_entries'] as int?) ?? 0) == 0) {
    wrong.add('the import brought nothing (${plant.end})');
  }
  // A Mac's build that isn't signed is refused the store. A simulator's isn't.
  if ((_sim != null || Platform.isWindows) &&
      (plant.has('store') || plant.signIns == 0)) {
    wrong.add('the store took ${plant.signIns} sign-ins');
  }
  if (cut == 'data') {
    return [...wrong, ...await _resetData(app, out, log, plant)];
  }
  final atStart = cut.startsWith('start-');
  final reset = await _start(
    app,
    out,
    log,
    'reset',
    atStart
        ? 'note'
        : cut == 'whole'
        ? ''
        : cut == 'kept-held'
        ? 'settings'
        : cut,
  );
  if (cut == 'whole') {
    if (!reset.ended || !reset.has('exit')) {
      wrong.add('the reset ended with ${reset.end}');
    }
  } else if (cut == 'files-half') {
    if (reset.ended) wrong.add('it was over before the cut');
  } else if (!reset.has('cut')) {
    wrong.add('it was not cut');
  }
  if (reset.has('survived')) wrong.add('it survived the cut');
  if (atStart) {
    final killed = await _start(app, out, log, 'look', cut);
    if (killed.ended) wrong.add('the start was over before the cut');
    if (cut != 'start-half' && !killed.has('cut')) wrong.add('it was not cut');
    if (killed.has('survived')) wrong.add('the start survived the cut');
  }
  if (Platform.isWindows && !reset.has('kept copy')) {
    wrong.add('no copy of the store was planted');
  }
  if (cut == 'kept-held') {
    final [support, ...] = plant.values['folders']! as List<Object?>;
    // Dart opens a file on Windows so that nobody can delete it meanwhile.
    final hold = File('$support/flutter_secure_storage.dat.kept').openSync();
    final held = await _start(app, out, log, 'look');
    hold.closeSync();
    if (!held.has('did not start')) {
      wrong.add('it started over with a copy of the sign-ins there');
    }
  }
  final one = await _start(app, out, log, 'look');
  final two = await _start(app, out, log, 'look');
  if (!one.ended || !two.ended) {
    wrong.add('the starts afterwards ended with ${one.end} and ${two.end}');
  }

  wrong.addAll(
    _filmsWrong(reset, one, isErased: cut != 'asked' && cut != 'store'),
  );
  final planted = plant.files.where(_isPlanted).toSet();
  final hasPicture = _hasPicture(plant, one);
  if (cut == 'asked' || cut == 'store') {
    // Nothing was begun, so nothing has changed.
    for (final table in ['history_entries', 'bookmarks']) {
      if (one.rows[table] != plant.rows[table]) wrong.add('$table changed');
    }
    final gone = planted.difference(one.files);
    if (gone.isNotEmpty) wrong.add('files went: ${gone.take(5)}');
    if (one.signIns != plant.signIns) wrong.add('sign-ins went');
    if (!hasPicture) wrong.add('our picture went');
  } else {
    // A note that says "done" takes nothing with it but itself.
    final done = cut == 'start-done';
    for (final table in [..._theirs, if (!done) 'search_history']) {
      if (one.rows[table] case final rows?) wrong.add('$table: $rows rows');
    }
    if (done && !one.rows.containsKey('search_history')) {
      wrong.add('the search before the cut is gone');
    }
    if (hasPicture) wrong.add('our picture is there');
    final left = planted.intersection(one.files)..remove('T/trial-theirs.file');
    if (left.isNotEmpty) wrong.add('files are there: ${left.take(5)}');
    if (one.files.any((file) => file.contains('trial-fill'))) {
      wrong.add('what the folder was filled up with is there');
    }
    if (one.files.any((file) => file.endsWith('.dat.kept'))) {
      wrong.add('a copy of the sign-ins is there');
    }
    if (one.signIns > 0) wrong.add('${one.signIns} sign-ins are there');
    if (plant.signIns > 0) {
      for (final said in ['store', 'still owed after ms']) {
        if (one.has(said)) wrong.add('$said: ${one.values[said]}');
      }
    }
    if (one.files.any((file) => file.contains('factory_reset.json'))) {
      wrong.add('the note is there');
    }
    if (_sharesTemp && !one.files.contains('T/trial-theirs.file')) {
      wrong.add("others' picture is gone");
    }
  }
  if (!two.rows.containsKey('search_history')) {
    wrong.add('what the first start gathered was gone at the second');
  }
  log.writeln(
    'planted ${planted.length} files, ${plant.signIns} sign-ins, '
    '${plant.rows.length} tables',
  );
  return wrong;
}

/// Reset Data on what [plant] left, and a start afterwards that must not bring
/// anything back.
Future<List<String>> _resetData(
  String app,
  String out,
  IOSink log,
  _Said plant,
) async {
  final wrong = <String>[];
  final reset = await _start(app, out, log, 'data');
  final after = await _start(app, out, log, 'look');
  if (!reset.ended || !after.ended) {
    wrong.add('the starts ended with ${reset.end} and ${after.end}');
  }
  wrong.addAll(
    [...?reset.values['said'] as List<Object?>?].map((said) => '$said'),
  );
  final written = reset.values['not as written'] as List<Object?>?;
  if (written == null) wrong.add('it did not say what is there');
  wrong.addAll([...?written].take(8).map((line) => '$line'));
  for (final start in [reset, after]) {
    for (final table in _gathered) {
      if (start.rows[table] case final rows?) wrong.add('$table: $rows rows');
    }
  }
  for (final table in _theirs.where((table) => !_gathered.contains(table))) {
    if (after.rows[table] != plant.rows[table] && table != 'tracker_sync') {
      wrong.add('$table: ${after.rows[table]} rows of ${plant.rows[table]}');
    }
  }
  final going = (reset.values['sign-ins that go'] as int?) ?? 0;
  if (plant.signIns > 0 && after.signIns != plant.signIns - going) {
    wrong.add('${after.signIns} sign-ins of ${plant.signIns}');
  }
  if (_hasPicture(plant, reset)) wrong.add('our picture is there');
  if (_sharesTemp && !reset.files.contains('T/trial-theirs.file')) {
    wrong.add("others' picture is gone");
  }
  return wrong;
}

Future<void> main(List<String> arguments) async {
  final [app, out, ...named] = arguments;
  Directory(out).createSync(recursive: true);
  if (_sim == null) {
    // Once to learn the folders, so that the first cut begins on nothing too.
    final log = File('$out/first.log').openWrite();
    await _start(app, out, log, 'look');
    await log.close();
  }
  var bad = 0;
  for (final cut in named.isEmpty ? _cuts : named) {
    await _fresh(app);
    final watch = Stopwatch()..start();
    final log = File('$out/$cut.log').openWrite();
    final wrong = await _tryCut(app, out, log, cut);
    await log.close();
    print(
      '${cut.padRight(11)} ${wrong.isEmpty ? 'ok' : 'WRONG: ${wrong.join('; ')}'}'
      '  (${watch.elapsed.inSeconds} s)',
    );
    if (wrong.isNotEmpty) bad++;
  }
  if (_sim case final sim?) {
    await Process.run('xcrun', ['simctl', 'uninstall', sim, _id]);
  } else {
    await _fresh(app);
    _leaveNoFilmFolder();
  }
  exit(bad == 0 ? 0 : 1);
}
