import 'package:dio/dio.dart' show Dio;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/common/accounts/subtitle_service_checks.dart';

import 'subtitle_providers.dart';

/// Asks the subtitle services whether they take a key, for Settings (plan 6E,
/// Ruling 6E-R10): through the search's own providers, so that what is checked
/// is what the search sends.
///
/// What each service answers to a wrong key was seen on 2026-12-22, with the
/// word "invalid" for a key. What OpenSubtitles and SubDL answer to a wrong
/// password was not: that needs an account.
final class PlayerSubtitleServiceChecks implements SubtitleServiceChecks {
  /// Asks through [_dio], the search's client, for the app in [appVersion].
  PlayerSubtitleServiceChecks(this._dio, {this.appVersion});

  final Dio _dio;

  /// The app's version as Settings shows it, or null until it is read.
  final String? appVersion;

  @override
  bool get openSubtitlesBuiltIn =>
      OpenSubtitlesProvider.buildTimeApiKey.isNotEmpty;

  @override
  Future<ServiceCheck> openSubtitles({
    required String key,
    required String username,
    required String password,
    Future<void>? stopped,
  }) => askService(
    _dio,
    (dio) async {
      final service = OpenSubtitlesProvider(
        dio,
        apiKey: key,
        username: username,
        password: password,
        appVersion: appVersion,
      );
      if (username.isNotEmpty && password.isNotEmpty) {
        return service.verifyCredentials();
      }
      // Its list of languages says yes to a wrong key too. A film that surely
      // has subtitles doesn't.
      final found = await service.search(
        query: 'Inception',
        imdbId: 'tt1375666',
        language: 'en',
      );
      return found.isNotEmpty;
    },
    refusal: (status) => switch (status) {
      // A no to the app's own key says nothing of what was typed.
      403 when key.isEmpty => null,
      403 => ServiceRefusal.key,
      401 => ServiceRefusal.signIn,
      _ => null,
    },
    stopped: stopped,
  );

  @override
  Future<ServiceCheck> subDl(String key, {Future<void>? stopped}) => askService(
    _dio,
    (dio) =>
        SubDLProvider(dio, apiKey: key, appVersion: appVersion).verifyKey(),
    refusal: _wrongKey,
    stopped: stopped,
  );

  @override
  Future<({String? key, ServiceCheck check})> fetchSubDlKey({
    required String email,
    required String password,
    Future<void>? stopped,
  }) async {
    String? key;
    // It signs in, and then asks for the key.
    var answers = 0;
    final check = await askService(
      _dio,
      (dio) async {
        final found = await SubDLProvider(dio).login(email, password);
        key = found.key;
        return key?.isNotEmpty ?? false;
      },
      refusal: (status) {
        answers++;
        return switch (status) {
          200 when answers == 2 => ServiceRefusal.noKey,
          // The sign-in was taken by then.
          _ when answers == 2 => null,
          200 || 400 || 401 || 403 || 422 => ServiceRefusal.signIn,
          _ => null,
        };
      },
      stopped: stopped,
    );
    return (key: check is ServiceAccepted ? key : null, check: check);
  }

  @override
  Future<ServiceCheck> subSource(String key, {Future<void>? stopped}) =>
      askService(
        _dio,
        (dio) => SubSourceProvider(
          dio,
          apiKey: key,
          appVersion: appVersion,
        ).verifyKey(),
        refusal: _wrongKey,
        stopped: stopped,
      );

  static ServiceRefusal? _wrongKey(int status) =>
      status == 401 || status == 403 ? ServiceRefusal.key : null;
}
