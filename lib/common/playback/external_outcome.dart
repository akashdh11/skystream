/// How the start of another maker's player ended.
enum ExternalOutcome {
  /// The player took the call. Whether the link plays there is not known.
  started,

  /// The player isn't on this device.
  notInstalled,

  /// The player is there, or may be, and didn't take the call.
  failed,
}

/// How long the system may take over an answer. One that comes later counts for
/// nothing: the caller has gone on without that player.
const externalAnswerLimit = Duration(seconds: 10);
