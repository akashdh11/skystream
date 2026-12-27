/// [d] as a short phrase for a log line or a message: milliseconds below one
/// second (`500 ms`), whole seconds otherwise (`10 s`).
String durationText(Duration d) => d < const Duration(seconds: 1)
    ? '${d.inMilliseconds} ms'
    : '${d.inSeconds} s';
