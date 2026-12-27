import 'package:meta/meta.dart';

/// Where MyAnimeList's client asks: its own addresses by default, a stand-in's in
/// a test or a device suite.
@immutable
final class MalEndpoints {
  const MalEndpoints({
    this.api = 'https://api.myanimelist.net',
    this.site = 'https://myanimelist.net',
  });

  /// The API's root, with no trailing slash: a request is `'$api/v2/…'`.
  final String api;

  /// The site's root, where somebody signs in and the app gets its session.
  final String site;

  @override
  bool operator ==(Object other) =>
      other is MalEndpoints && other.api == api && other.site == site;

  @override
  int get hashCode => Object.hash(api, site);
}

/// One sign-in at MyAnimeList: the [page] where it is done, and what only the
/// app that opened it knows. Make a new one for each.
///
/// Both of those are secrets, so [page], whose address carries them,
/// is for the browser alone and never for a log.
@immutable
final class MalSignIn {
  const MalSignIn._(this.page, this._redirect, this._verifier, this._state);

  /// Where somebody signs in and says yes or no to the app.
  final Uri page;

  final String _redirect;
  final String _verifier;
  final String _state;

  @override
  String toString() => 'MalSignIn';
}

/// A sign-in on [page], with what it is finished with. For the client alone: the
/// package exports neither this nor [malSignInParts].
MalSignIn malSignIn(
  Uri page, {
  required String redirect,
  required String verifier,
  required String state,
}) => MalSignIn._(page, redirect, verifier, state);

/// What [signIn] is finished with.
({String redirect, String verifier, String state}) malSignInParts(
  MalSignIn signIn,
) => (
  redirect: signIn._redirect,
  verifier: signIn._verifier,
  state: signIn._state,
);
