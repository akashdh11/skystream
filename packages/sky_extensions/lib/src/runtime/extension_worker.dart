/// The package's workers: every `Isolate.run` sky_extensions makes goes
/// through [runExtensionWorker], which counts it while it is out (Ruling
/// 2H-81), and the package calls no Flutter `compute`.
/// `test/architecture/extension_workers_test.dart` keeps it so.
library;

import 'dart:async';
import 'dart:isolate';

import 'package:meta/meta.dart';

/// How many of the package's workers are out: begun, and their answer not
/// yet back. For a test that drives the package on fake time: a worker runs
/// on real time, so fake time holds while one is out, and no timer (a fetch's
/// timeout, a pass's run limit) ends before it answers, however loaded the
/// machine.
///
/// It counts every worker this package starts, its runtimes' and sources'
/// included. Workers outside the package are not counted: the Nuvio join's
/// manifest read (`lib/app/extensions/nuvio_join.dart`), for example, and
/// sky_data's merge worker, which the CloudStream join reaches through
/// `mergeDetails`.
@visibleForTesting
int get debugExtensionWorkersOut => _out;
int _out = 0;

/// [computation] in a worker isolate named [debugName], as `Isolate.run`
/// runs it, and counted in [debugExtensionWorkersOut] until its answer, or
/// its throw, is back. [computation] is a top-level function, or a closure
/// that captures only the values it reads.
Future<R> runExtensionWorker<R>(
  FutureOr<R> Function() computation, {
  required String debugName,
}) async {
  _out++;
  try {
    return await Isolate.run(computation, debugName: debugName);
  } finally {
    _out--;
  }
}
