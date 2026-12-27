import 'engine_disk.dart';

/// The kind of trouble behind the error number [code] of the [system], which is
/// named as `Platform.operatingSystem` names it.
DiskTrouble diskTroubleOf(int? code, {required String system}) =>
    switch (system) {
      'windows' => _onWindows(code),
      'macos' || 'ios' => _onDarwin(code) ?? _onUnix(code),
      _ => _onLinux(code) ?? _onUnix(code),
    };

/// Whether [code] says that another process has the lock.
bool isLockedByAnother(int? code, {required String system}) => switch (system) {
  'windows' => code == 33 || code == 32,
  'macos' || 'ios' => code == 35 || code == 13,
  _ => code == 11 || code == 13,
};

/// Whether [code] says that the drive knows no locks at all, as some network
/// folders don't.
bool knowsNoLocks(int? code, {required String system}) => switch (system) {
  'windows' => code == 1 || code == 50,
  'macos' || 'ios' => const {45, 77, 78, 102}.contains(code),
  _ => const {37, 38, 95}.contains(code),
};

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
