/// mpv's error codes (`enum mpv_error` in its `client.h`). Zero and above mean
/// success.
abstract final class MpvError {
  static const success = 0;
  static const eventQueueFull = -1;
  static const noMem = -2;
  static const uninitialized = -3;
  static const invalidParameter = -4;
  static const optionNotFound = -5;
  static const optionFormat = -6;
  static const optionError = -7;
  static const propertyNotFound = -8;
  static const propertyFormat = -9;
  static const propertyUnavailable = -10;
  static const propertyError = -11;
  static const command = -12;
  static const loadingFailed = -13;
  static const aoInitFailed = -14;
  static const voInitFailed = -15;
  static const nothingToPlay = -16;
  static const unknownFormat = -17;
  static const unsupported = -18;
  static const notImplemented = -19;
  static const generic = -20;
}

/// What mpv calls one of its error codes.
String mpvErrorName(int code) => switch (code) {
  >= MpvError.success => 'success',
  MpvError.eventQueueFull => 'event queue full',
  MpvError.noMem => 'memory allocation failed',
  MpvError.uninitialized => 'core not initialized',
  MpvError.invalidParameter => 'invalid parameter',
  MpvError.optionNotFound => 'option not found',
  MpvError.optionFormat => 'unsupported format for accessing option',
  MpvError.optionError => 'error setting option',
  MpvError.propertyNotFound => 'property not found',
  MpvError.propertyFormat => 'unsupported format for accessing property',
  MpvError.propertyUnavailable => 'property unavailable',
  MpvError.propertyError => 'error accessing property',
  MpvError.command => 'error running command',
  MpvError.loadingFailed => 'loading failed',
  MpvError.aoInitFailed => 'audio output initialization failed',
  MpvError.voInitFailed => 'video output initialization failed',
  MpvError.nothingToPlay => 'no audio or video data played',
  MpvError.unknownFormat => 'unrecognized file format',
  MpvError.unsupported => 'not supported',
  MpvError.notImplemented => 'operation not implemented',
  MpvError.generic => 'something happened',
  _ => 'unknown error',
};

/// mpv couldn't be started.
final class MpvStartException implements Exception {
  const MpvStartException(this.message);

  /// Why, in words for the viewer: `The player library is missing. Reinstall the
  /// app.`
  final String message;

  @override
  String toString() => 'MpvStartException($message)';
}

/// mpv refused a request.
final class MpvException implements Exception {
  const MpvException(this.code, this.what);

  /// One of [MpvError].
  final int code;

  /// What was asked for: `command loadfile`, `set pause` or `get duration`.
  /// Never the value, which can hold an address or a header.
  final String what;

  /// What mpv calls the error.
  String get name => mpvErrorName(code);

  @override
  String toString() => 'MpvException($what: $name)';
}
