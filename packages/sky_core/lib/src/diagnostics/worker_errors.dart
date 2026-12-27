/// Reports an uncaught error of a supervised worker isolate.
///
/// [worker] names the worker, [error] is what it threw, and [stack] is where,
/// when it is known. The report is the app's to record, redact and throttle.
typedef WorkerErrorReporter = void Function(
  String worker,
  Object error,
  StackTrace? stack,
);
