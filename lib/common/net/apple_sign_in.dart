/// Whether the Wi-Fi first wants a sign-in, on an iPhone, an iPad and a Mac
/// ([AppleSignIn]).
library;

import 'dart:convert' show latin1;
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sky_net/sky_net.dart'
    show SkyHttpConfig, isWebAddress, skyHttpClient;
import 'package:skystream/common/links/open_link.dart' show openInBrowser;
import 'package:skystream/common/net/offline_probe.dart' show connectionTypes;
import 'package:skystream/common/net/sign_in_source.dart';

/// How long [AppleSignIn.isWanted] takes at most, every redirect included.
@visibleForTesting
const Duration kAppleSignInMost = Duration(seconds: 5);

/// Asks for the page that Apple's systems ask for themselves when they join a
/// Wi-Fi: they tell an app nothing of what they found.
///
/// A network that wants a sign-in answers in Apple's place, with a page of its
/// own or a redirect to one. So the request goes the network's own way, past the
/// person's DNS over HTTPS and past a proxy, and it says nothing of who asks.
final class AppleSignIn implements SignInSource {
  AppleSignIn({
    @visibleForTesting Uri? known,
    @visibleForTesting this._types = connectionTypes,
    @visibleForTesting this._lookup = InternetAddress.lookup,
    @visibleForTesting this._open = openInBrowser,
  }) : _known = known ?? Uri.parse('http://captive.apple.com$_path');

  static const String _path = '/hotspot-detect.html';

  /// How many redirects are followed.
  static const int _redirectsMost = 5;

  /// Apple's page is far shorter. Whatever is longer is another one.
  static const int _bytesMost = 1024;

  final Uri _known;
  final Future<List<ConnectivityResult>> Function() _types;
  final Future<List<InternetAddress>> Function(String host) _lookup;
  final Future<bool> Function(Uri address) _open;

  /// The page to sign in at, from the last answer that told of one. An answer
  /// that wants none takes it back.
  Uri? _page;

  @override
  bool get asksTheNetwork => true;

  @override
  Future<bool> isWanted() async {
    final client = skyHttpClient(const SkyHttpConfig())
      ..userAgent = null
      ..findProxy = (_) => 'DIRECT';
    // How far it was led. It counts whatever becomes of the rest: only a network
    // that wants something leads away from Apple's page.
    Uri? ledTo;
    try {
      final isKnown = await _ask(
        client,
        (address) => ledTo = address,
      ).timeout(kAppleSignInMost);
      if (isKnown) {
        _page = null;
        return false;
      }
    } on Object {
      // No answer, or no more of it.
    } finally {
      client.close(force: true);
    }
    if (ledTo == null) return false;
    _page = ledTo;
    return true;
  }

  @override
  Future<bool> open() async => switch (_page) {
    final page? => _open(page),
    null => false,
  };

  /// Whether Apple's page is there. Where another one is, [led] hears its
  /// address, and that of each redirect on the way.
  Future<bool> _ask(HttpClient client, void Function(Uri address) led) async {
    if (!(await _types()).contains(ConnectivityResult.wifi)) {
      throw const _NoAnswer();
    }
    var at = _known;
    for (var redirects = 0; ; redirects++) {
      final answer = await _get(client, at);
      if (answer.isRedirect) {
        final to = answer.headers.value(HttpHeaders.locationHeader);
        final next = to == null ? null : at.resolve(to);
        if (next == null || !isWebAddress(next)) throw const _NoAnswer();
        led(at = next);
        if (redirects == _redirectsMost || await _isNearby(at.host)) {
          return false;
        }
        continue;
      }
      switch (answer.statusCode) {
        case HttpStatus.ok when await _isApples(answer):
          return true;
        case HttpStatus.ok || HttpStatus.networkAuthenticationRequired:
          led(at);
          return false;
        default:
          throw const _NoAnswer();
      }
    }
  }

  static Future<HttpClientResponse> _get(HttpClient client, Uri address) async {
    final request = await client.getUrl(address);
    request
      ..followRedirects = false
      ..persistentConnection = false
      ..headers.removeAll(HttpHeaders.acceptEncodingHeader);
    return request.close();
  }

  /// Whether [host] stands in the network itself, as many a sign-in page does.
  /// Asking there makes an iPhone and a Mac ask the person whether the app may
  /// find devices nearby. The browser that opens the page needs no such leave.
  Future<bool> _isNearby(String host) async =>
      (await _lookup(host)).any((address) {
        if (address.isLinkLocal) return true;
        final bytes = address.rawAddress;
        return switch (address.type) {
          InternetAddressType.IPv4 => switch ((bytes[0], bytes[1])) {
            (10, _) || (192, 168) => true,
            (172, final second) => second >= 16 && second < 32,
            (100, final second) => second >= 64 && second < 128,
            _ => false,
          },
          _ => bytes[0] & 0xfe == 0xfc,
        };
      });

  /// Whether [answer] is Apple's page: one whose text is "Success", and nothing
  /// more.
  static Future<bool> _isApples(HttpClientResponse answer) async {
    final bytes = <int>[];
    await for (final piece in answer) {
      bytes.addAll(piece);
      if (bytes.length > _bytesMost) return false;
    }
    return latin1.decode(bytes).replaceAll(_noText, '').trim() == 'Success';
  }

  /// What of a page isn't its text: the head, and every tag.
  static final RegExp _noText = RegExp(
    r'<head\b.*?</head\s*>|<[^>]*>',
    caseSensitive: false,
    dotAll: true,
  );
}

/// Nothing was said of a sign-in.
final class _NoAnswer implements Exception {
  const _NoAnswer();
}
