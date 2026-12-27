/// What the tests of a downloader need: a film that is a function of its place,
/// a small stream, a server that misbehaves, and a disk that loses what was not
/// synced.
///
/// This library is not part of `package:sky_downloads/sky_downloads.dart`. It
/// imports no test package: what fails throws, so it runs inside whichever
/// test framework calls it, on a device too.
library;

export 'src/testing/executor_cases.dart';
export 'src/testing/film_server.dart';
export 'src/testing/lossy_disk.dart';
export 'src/testing/name_server.dart';
export 'src/testing/seed_film.dart';
export 'src/testing/small_stream.dart';
export 'src/testing/valve.dart';
