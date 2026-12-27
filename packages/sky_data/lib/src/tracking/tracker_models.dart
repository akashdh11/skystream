import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';

import 'tracker_failure.dart';

/// What a sign-in or a renewal brings (plan 6E, §3).
///
/// [access] and [refresh] are secrets: they go into the secure store and into a
/// request, and never into a text, this one's included.
@immutable
final class TrackerTokens {
  const TrackerTokens({required this.access, this.refresh, this.expiresAt});

  /// What signs a call.
  final String access;

  /// What renews the pair, or null when the service gave none. Of a renewal it
  /// is null when the one that was used stays good: keeping that is the
  /// session's.
  final String? refresh;

  /// When [access] ends, counted from the moment the answer came, by this
  /// device's clock; null when the service named no time. A time stamp of the
  /// service's isn't used: a clock that is a week off would then renew before
  /// every call (Ruling 6E-R1).
  final DateTime? expiresAt;

  @override
  String toString() =>
      'TrackerTokens(${refresh == null ? 'no refresh' : 'refresh'}, '
      'expires: $expiresAt)';
}

/// A code that somebody types, or scans, at the service to sign the app in
/// (RFC 8628); or, where [userCode] is null, a page of their own on which they
/// allow it without one.
///
/// The code the app asks with is a secret, and no member gives it.
@immutable
final class DeviceCode {
  const DeviceCode._({
    required this._secret,
    required String this.userCode,
    required this.page,
    required this.pageWithCode,
    required this.interval,
    required this.expiresAt,
  });

  /// A [page] on which somebody allows the app without a code. The app asks with
  /// [secret] whether they have.
  const DeviceCode.toAllow({
    required this._secret,
    required this.page,
    required this.interval,
    required this.expiresAt,
  }) : userCode = null,
       pageWithCode = null;

  final String _secret;

  /// What the person types, as the service wrote it, or null where the [page]
  /// asks for no code.
  final String? userCode;

  /// Where they type it, or allow the app.
  final Uri page;

  /// The same page with the code filled in, or null when there is none.
  final Uri? pageWithCode;

  /// The wait before each question.
  final Duration interval;

  /// When the code is worth nothing any more.
  final DateTime expiresAt;

  @override
  String toString() => 'DeviceCode(expires: $expiresAt)';
}

/// What the app asks with for [code]'s answer. For the clients alone: the
/// package doesn't export it.
String deviceSecretOf(DeviceCode code) => code._secret;

/// What came of asking whether a [DeviceCode] has been allowed.
@immutable
sealed class DeviceCodeAnswer {
  const DeviceCodeAnswer();
}

/// Nobody has said yes yet.
final class DeviceCodeWaiting extends DeviceCodeAnswer {
  const DeviceCodeWaiting(this.interval, {this.once, this.maybeUsed = false});

  /// The wait before each question from now on, for as long as the code lives.
  final Duration interval;

  /// The longer wait before the next question alone, when the service asked for
  /// one.
  final Duration? once;

  /// Whether the service says the same of a code that somebody has allowed and
  /// that was used since: whoever missed that answer waits for nothing.
  final bool maybeUsed;
}

/// Somebody has said yes.
final class DeviceCodeGranted extends DeviceCodeAnswer {
  const DeviceCodeGranted(this.tokens);

  final TrackerTokens tokens;
}

/// Somebody has said yes to reading alone, so nothing could be written.
final class DeviceCodeReadOnly extends DeviceCodeAnswer {
  const DeviceCodeReadOnly();
}

/// Somebody has said no.
final class DeviceCodeDeclined extends DeviceCodeAnswer {
  const DeviceCodeDeclined();
}

/// The code is worth nothing any more: too old, used, or not known. A new one is
/// the way on.
final class DeviceCodeExpired extends DeviceCodeAnswer {
  const DeviceCodeExpired();
}

/// A title as a tracker is told of it: a film, or a series with the episode that
/// is meant.
@immutable
final class TrackerTitle {
  /// A film.
  const TrackerTitle.film({this.imdbId, this.tmdbId, this.simklId})
    : isFilm = true,
      season = null,
      episode = null;

  /// A series, by its own ids, and one [episode] of [season] where the call is
  /// about one.
  const TrackerTitle.series({
    this.imdbId,
    this.tmdbId,
    this.simklId,
    this.season,
    this.episode,
  }) : isFilm = false;

  final bool isFilm;
  final String? imdbId;
  final int? tmdbId;

  /// Simkl's own id, as the lookup gave it.
  final String? simklId;

  /// The episode's season. 0 is the specials, so a caller whose source says 0
  /// for "none given" has to tell the two apart.
  final int? season;
  final int? episode;

  /// Whether it says all that a play is told by: a film, or an episode.
  bool get isPlayable => isFilm || (season != null && episode != null);

  /// Its kind alone.
  @override
  String toString() => 'TrackerTitle(${isFilm ? 'film' : 'series'})';
}

// How the clients read what every service of OAuth 2 sends alike.

/// How long a code or a token can live at the most, in seconds: ten years. A
/// larger number is no time a clock can add.
const int _mostSeconds = 315360000;

/// What [query] says, the part of an address after its `?` or its `#`, by name:
/// empty when an escape in it can't be read. The address comes from a web page.
Map<String, String> queryOf(String query) {
  try {
    return Uri.splitQueryString(query);
  } on Object {
    return const {};
  }
}

/// The object that [data] is, or [TrackerUnreadable].
Map<String, Object?> trackerObjectOf(Object? data) =>
    data is Map<String, Object?> ? data : throw const TrackerUnreadable();

/// The tokens in [data], a 2xx of a service. Without one to sign with it is
/// [TrackerUnreadable].
TrackerTokens trackerTokensOf(Object? data) {
  final answer = trackerObjectOf(data);
  final access = _textOf(answer['access_token']);
  if (access == null) throw const TrackerUnreadable();
  final seconds = _secondsOf(answer['expires_in']);
  return TrackerTokens(
    access: access,
    refresh: _textOf(answer['refresh_token']),
    expiresAt: seconds == null
        ? null
        : clock.now().add(Duration(seconds: seconds)),
  );
}

/// The code in [data], whose page is [pageName] there (RFC 8628 says
/// `verification_uri`, Trakt `verification_url`).
///
/// Each page has to be an https address of [site], the service's own. Without a
/// code to type, one to ask with or a page there is no sign-in, and it is
/// [TrackerUnreadable]; a page with the code in it that isn't one is left out,
/// and [filledIn] makes one of the code, for a service known to take it so.
/// [lives] is how long a code lives when the service names no time, given the
/// wait between two questions.
DeviceCode deviceCodeOf(
  Object? data, {
  required String pageName,
  required String site,
  required Duration Function(Duration interval) lives,
  Uri Function(String userCode)? filledIn,
}) {
  final answer = trackerObjectOf(data);
  final secret = _textOf(answer['device_code']);
  final userCode = _textOf(answer['user_code']);
  final page = _pageOf(answer[pageName], site);
  if (secret == null || userCode == null || page == null) {
    throw const TrackerUnreadable();
  }
  final interval = Duration(seconds: _secondsOf(answer['interval']) ?? 5);
  final seconds = _secondsOf(answer['expires_in']);
  return DeviceCode._(
    secret: secret,
    userCode: userCode,
    page: page,
    pageWithCode:
        _pageOf(answer['${pageName}_complete'], site) ??
        filledIn?.call(userCode),
    interval: interval,
    expiresAt: clock.now().add(
      seconds == null ? lives(interval) : Duration(seconds: seconds),
    ),
  );
}

/// What RFC 8628 (3.5) adds to the wait after a question that came too soon,
/// for good.
const Duration _slower = Duration(seconds: 5);

/// The wait from now on when the service finds [interval] too short, and asked
/// for [retryAfter], if anything.
DeviceCodeWaiting slowerThan(Duration interval, [Duration? retryAfter]) {
  final next = interval + _slower;
  return DeviceCodeWaiting(
    next,
    once: retryAfter != null && retryAfter > next ? retryAfter : null,
  );
}

/// [value] when it is text with more than white space in it.
String? _textOf(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// [value] as whole seconds, when it is a number above 0.
int? _secondsOf(Object? value) => value is num && value.isFinite && value >= 1
    ? math.min(value, _mostSeconds).toInt()
    : null;

/// [value] as an address, when it is an https one of [site] or of a host under
/// it, and hides no other host behind a user name.
Uri? _pageOf(Object? value, String site) {
  final page = value is String ? Uri.tryParse(value) : null;
  if (page == null || !page.isScheme('https') || page.userInfo.isNotEmpty) {
    return null;
  }
  final host = page.host.toLowerCase();
  return host == site || host.endsWith('.$site') ? page : null;
}
