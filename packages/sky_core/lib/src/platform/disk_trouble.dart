// `sky_downloads` has the same table, in `lib/src/files/disk_trouble.dart`: it
// doesn't depend on this package. The app's `test/common/disk_trouble_test.dart`
// holds the two together.

/// What went wrong with a file, as far as it matters to the app.
enum DiskTrouble {
  /// The drive is full.
  noSpace,

  /// The drive can't hold a file of that size.
  tooLarge,

  /// The system says no: a right is missing, or the drive can't be written.
  refused,

  /// There is no such file or folder.
  missing,

  /// The drive doesn't answer any more.
  gone,

  /// Somebody else has the file open, on Windows mostly a virus scanner. A
  /// moment later it may work.
  heldUp,

  /// Anything else.
  other,
}

/// The kind of trouble behind the error number [code] of the [system], which is
/// named as `Platform.operatingSystem` names it.
DiskTrouble diskTroubleOf(int? code, {required String system}) =>
    switch (system) {
      'windows' => _onWindows(code),
      'macos' || 'ios' => _onDarwin(code) ?? _onUnix(code),
      _ => _onLinux(code) ?? _onUnix(code),
    };

/// Whether [code] is the [system]'s number for a drive that is full.
bool isDiskFull(int? code, {required String system}) =>
    diskTroubleOf(code, system: system) == DiskTrouble.noSpace;

DiskTrouble _onUnix(int? code) => switch (code) {
  28 => DiskTrouble.noSpace,
  27 => DiskTrouble.tooLarge,
  1 || 13 || 30 => DiskTrouble.refused,
  2 || 20 => DiskTrouble.missing,
  5 || 6 || 19 => DiskTrouble.gone,
  16 || 26 => DiskTrouble.heldUp,
  _ => DiskTrouble.other,
};

/// Linux and Android: its quota, a network folder without its server, a drive
/// whose program has ended, a reader without its card.
DiskTrouble? _onLinux(int? code) => switch (code) {
  122 => DiskTrouble.noSpace,
  103 ||
  107 ||
  108 ||
  110 ||
  112 ||
  113 ||
  116 ||
  121 ||
  123 => DiskTrouble.gone,
  _ => null,
};

DiskTrouble? _onDarwin(int? code) => switch (code) {
  69 => DiskTrouble.noSpace,
  57 || 58 || 60 || 64 || 65 || 70 => DiskTrouble.gone,
  _ => null,
};

/// Windows says "access denied" (5) for a right that is missing, and as well
/// for a file that a virus scanner is just looking at.
DiskTrouble _onWindows(int? code) => switch (code) {
  112 || 39 || 1295 => DiskTrouble.noSpace,
  223 => DiskTrouble.tooLarge,
  5 || 19 || 65 => DiskTrouble.refused,
  2 || 3 => DiskTrouble.missing,
  15 ||
  21 ||
  31 ||
  53 ||
  55 ||
  59 ||
  64 ||
  67 ||
  121 ||
  433 ||
  1117 ||
  1167 ||
  1231 ||
  1232 => DiskTrouble.gone,
  32 || 33 => DiskTrouble.heldUp,
  _ => DiskTrouble.other,
};
