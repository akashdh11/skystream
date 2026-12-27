import 'package:skystream/common/accounts/service_check.dart' show ServiceCheck;

/// Asks the subtitle services whether they take a key or a sign-in, by the same
/// requests as the player's search for subtitles sends (plan 6E, Ruling
/// 6E-R10).
///
/// The player answers it, and `lib/app` hands it to Settings: a feature may not
/// ask the player's. Each question is over within
/// `kServiceCheckLimit`, or at once when `stopped` completes, and none fails.
abstract interface class SubtitleServiceChecks {
  /// Whether this build has a key of its own for OpenSubtitles.
  bool get openSubtitlesBuiltIn;

  /// Whether OpenSubtitles takes [key], or the build's own when it is empty,
  /// and with it [username] and [password] when both are there.
  Future<ServiceCheck> openSubtitles({
    required String key,
    required String username,
    required String password,
    Future<void>? stopped,
  });

  /// Whether SubDL takes [key].
  Future<ServiceCheck> subDl(String key, {Future<void>? stopped});

  /// The key of the SubDL account that [email] and [password] open, or null
  /// and why there is none.
  Future<({String? key, ServiceCheck check})> fetchSubDlKey({
    required String email,
    required String password,
    Future<void>? stopped,
  });

  /// Whether SubSource takes [key].
  Future<ServiceCheck> subSource(String key, {Future<void>? stopped});
}
