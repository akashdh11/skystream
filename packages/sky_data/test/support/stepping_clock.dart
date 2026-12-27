/// A clock that reads one millisecond later each time it is read, from [first]
/// (milliseconds since the epoch), so that every write a test makes gets a time
/// of its own.
DateTime Function() steppingClock([int first = 1000]) {
  var next = first;
  return () => DateTime.fromMillisecondsSinceEpoch(next++);
}
