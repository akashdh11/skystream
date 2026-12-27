/// Whether the film of a download that has ended is there (plan 5B, R15).
library;

import 'package:skystream/common/downloads/saved_files.dart';

/// What the look at a file says of a film that should be there.
enum FilmLook {
  /// It is there, and whole.
  right,

  /// Nothing is there, or not all of it.
  wrong,

  /// Nobody can say: its folder doesn't answer.
  outOfReach,
}

/// Whether [look] found the whole film, which has [size] bytes as far as
/// somebody knows. An empty file is never one, and a shorter one than the site
/// said isn't finished.
FilmLook filmLookOf(FileLook? look, {int? size}) => switch (look) {
  FileThere(:final bytes) when bytes > 0 && (size == null || bytes == size) =>
    FilmLook.right,
  FileThere() || FileGone() => FilmLook.wrong,
  null || FileOutOfReach() => FilmLook.outOfReach,
};
