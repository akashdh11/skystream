import 'dart:io';

import 'line_speed.dart';

/// What the engine keeps from one start of the app to the next, in a folder of
/// its own: how fast the line was, and mpv's shaders.
///
/// All of that only helps. So nobody waits for it, and what can't be read or
/// written counts as none.
final class EngineCache {
  /// [folder] needn't be there yet. [line] is what a film has shown of the line.
  EngineCache(String folder, this._line)
    : _shaders = Directory(shadersIn(folder)),
      _speed = File('$folder/line-speed'),
      _newSpeed = File('$folder/line-speed.new');

  /// Where mpv puts its shaders.
  static String shadersIn(String folder) => '$folder/shaders';

  final LineSpeed _line;
  final Directory _shaders;
  final File _speed;
  final File _newSpeed;

  /// What the file says of the line. Null if it says nothing.
  int? _kept;

  Future<void> _last = Future.value();

  /// Reads what is there. It makes the folders too, because on Windows mpv can't:
  /// it splits a path at "/" only.
  Future<void> open() => _do(() async {
    await _shaders.create(recursive: true);
    _kept = int.tryParse((await _speed.readAsString()).trim());
    if (_kept case final kept?) _line.recall(kept);
  });

  /// Keeps how fast the line is by now.
  Future<void> save() => _do(() async {
    final speed = _line.bitsPerSecond;
    if (!_line.isKnown || speed == _kept) return;
    // Whenever the app ends, one whole number is there: the old or the new one.
    await _newSpeed.writeAsString('$speed');
    await _newSpeed.rename(_speed.path);
    _kept = speed;
  });

  /// One after the other.
  Future<void> _do(Future<void> Function() work) =>
      _last = _last.then((_) async {
        try {
          await work();
        } on FileSystemException {
          // The next film begins without it.
        }
      });
}
