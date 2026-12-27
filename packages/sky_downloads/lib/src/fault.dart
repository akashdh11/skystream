/// What may be told of an [error] that nobody has thought of: its type, and
/// where in this package it came up. Its own text can hold an address or a path,
/// so nobody reads that.
String faultOf(Object error, StackTrace trace) {
  final place = _place.firstMatch('$trace')?.group(1);
  return '${error.runtimeType}${place == null ? '' : ' at $place'}';
}

final RegExp _place = RegExp(
  r'package:sky_downloads/(?:src/)?([\w/]+\.dart:\d+)',
);
