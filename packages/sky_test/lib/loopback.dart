/// What holds a test's sockets to the loopback interface ([LoopbackOnly],
/// [LoopbackDirect]).
///
/// It is a library of its own beside `sky_test.dart`, which exports it, because
/// every test file of a package loads the package's `flutter_test_config.dart`,
/// and that one needs little of sky_test.
library;

export 'src/net/loopback_only.dart';
