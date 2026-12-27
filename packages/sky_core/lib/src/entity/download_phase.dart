/// How far a download has come.
///
/// The names are stored with each download, so a value is never renamed.
enum DownloadPhase {
  /// It waits for a free slot: only a few run at once.
  queued,

  /// Its turn has come, and nothing has arrived yet.
  starting,

  /// It is arriving.
  running,

  /// It stopped by itself and goes on by itself: there is no network, or it
  /// pauses before the next try. A [DownloadProblem] can say why.
  waiting,

  /// The person paused it. What has arrived is kept.
  paused,

  /// It is saved, and plays with no network.
  done,

  /// It ended without being saved. A [DownloadProblem] says why, when that is
  /// known.
  failed,
}

/// Why a download failed or waits, or why something can't be saved. The app
/// has one plain sentence for each.
///
/// The names are stored with each download, so a value is never renamed.
enum DownloadProblem {
  /// The device has no room for it.
  noSpace,

  /// The card or the drive can't hold a file this large: one of an old kind
  /// (FAT32) takes none over 4 GB.
  tooLarge,

  /// There is no network.
  noNetwork,

  /// The app may not save files: the person or the system said no.
  noPermission,

  /// The site is busy, or cut the connection. The same link may work later.
  siteBusy,

  /// The site refuses the link, or doesn't answer. A new link may work.
  linkExpired,

  /// This kind can't be saved: a torrent, a protected stream or a live one.
  unsupported,

  /// It was started without a link, and nobody has one that fits.
  noLink,

  /// Its link comes from the person's debrid service, and nobody is signed in
  /// there, or the service doesn't take the sign-in any more.
  debridSignIn,

  /// The person's debrid service doesn't have the file yet. One that waits is
  /// being fetched there; one that has failed didn't come within a day.
  debridFetches,

  /// The person's debrid account takes no more: it is full, has run out, or has
  /// reached a limit.
  debridAccount,

  /// Anything else.
  other,
}
