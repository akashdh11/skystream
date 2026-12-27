import 'dart:io' show Platform;

/// Whether two paths that differ only in the case of their letters are one file
/// on [operatingSystem]: the one this runs on, unless a test names another, as
/// [Platform.operatingSystem] does.
///
/// They are on Windows and macOS, and in Android's shared storage, where
/// downloads go. Linux and iOS tell "On" from "on".
bool pathsIgnoreCase([String? operatingSystem]) =>
    switch (operatingSystem ?? Platform.operatingSystem) {
      'linux' || 'ios' => false,
      _ => true,
    };
