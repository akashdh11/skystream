/// What the sites of a list's links say of them, while somebody chooses one.
library;

import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_downloads/sky_downloads.dart' show EngineLimits;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/link_problem.dart' show webAddressOf;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadCheck, DownloadProblem;

/// Asks one link: `TitleDownloads.look`.
typedef LookAtLink = Future<DownloadCheck?> Function(
  StreamResult link, {
  required CallScope scope,
});

/// Asks the sites of the links in a list what they say of them, each link once,
/// and only those that the list shows ([want], until [leave]). It keeps that in
/// memory for as long as the choice lasts.
///
/// **It goes easy on the sites.** [most] are asked at a time, of one site only
/// one, and the next one there comes [pause] after the answer: by then the site
/// no longer counts the line before, and what it refuses is a verdict on the link.
/// One that says it is busy, or nothing at all, isn't asked again.
///
/// **A pick asks nothing twice.** [take] ends all the others, and gives what is
/// known of the one that was picked, or the answer that is on its way.
final class LinkLooks extends ChangeNotifier {
  LinkLooks(
    this._look, {
    this._sites = const DownloadSites(),
    this.most = 3,
    Duration? pause,
  }) : pause = pause ?? const EngineLimits().companyLingers;

  final LookAtLink _look;
  final DownloadSites _sites;
  final int most;
  final Duration pause;

  /// What came, by the link's address, null where nothing can be said.
  final Map<String, DownloadCheck?> _known = {};

  final Map<String, ({CallScope scope, Future<DownloadCheck?> answer})>
  _running = {};

  /// Those that are to be asked, in the order that the list has shown them.
  final Map<String, StreamResult> _waiting = {};

  /// The sites that were asked, and from when on by [_time] they may be again: null
  /// for one that is asked now.
  final Map<String, Duration?> _asked = {};
  final Stopwatch _time = clock.stopwatch()..start();

  /// Goes on once the first site that somebody waits for may be asked again.
  Timer? _wake;

  /// Those that are asked no more.
  final Set<String> _busy = {};

  bool _isOver = false;

  /// What is known of [link], or null.
  DownloadCheck? of(StreamResult link) => _known[link.url];

  /// The list shows [link].
  void want(StreamResult link) {
    final url = link.url;
    if (_isOver ||
        _known.containsKey(url) ||
        _running.containsKey(url) ||
        _waiting.containsKey(url)) {
      return;
    }
    _waiting[url] = link;
    _next();
  }

  /// The list doesn't show [link] any more: its site isn't asked for it, unless it
  /// is by now.
  void leave(StreamResult link) {
    _waiting.remove(link.url);
    if (_waiting.isEmpty) _wake?.cancel();
  }

  /// The list has gone, and [link] was picked in it, null for none. Nobody else is
  /// asked any more until a list shows them again.
  Future<DownloadCheck?> take(StreamResult? link) {
    _waiting.clear();
    _wake?.cancel();
    for (final MapEntry(key: url, value: (:scope, answer: _))
        in _running.entries.toList()) {
      if (url != link?.url) scope.cancel();
    }
    return switch (link) {
      null => Future.value(),
      StreamResult(:final url) =>
        _running[url]?.answer ?? Future.value(_known[url]),
    };
  }

  void _next() {
    _wake?.cancel();
    _wake = null;
    Duration? first;
    for (final MapEntry(key: url, value: link) in _waiting.entries.toList()) {
      if (_running.length >= most) return;
      final site = switch (webAddressOf(link)) {
        final address? => _sites.siteOf(address),
        null => '',
      };
      if (_busy.contains(site)) {
        _waiting.remove(url);
        continue;
      }
      if (_asked.containsKey(site)) {
        final from = _asked[site];
        if (from == null) continue;
        if (_time.elapsed < from) {
          if (first == null || from < first) first = from;
          continue;
        }
      }
      _waiting.remove(url);
      _asked[site] = null;
      final scope = CallScope();
      _running[url] = (scope: scope, answer: _ask(url, link, site, scope));
    }
    if (first != null) _wake = Timer(first - _time.elapsed, _next);
  }

  Future<DownloadCheck?> _ask(
    String url,
    StreamResult link,
    String site,
    CallScope scope,
  ) async {
    final check = await _look(link, scope: scope);
    _running.remove(url);
    if (_isOver) return check;
    if (check?.problem == DownloadProblem.siteBusy) _busy.add(site);
    _asked[site] = _time.elapsed + pause;
    if (!scope.isCancelled) {
      _known[url] = check;
      notifyListeners();
    }
    _next();
    return check;
  }

  @override
  void dispose() {
    _isOver = true;
    unawaited(take(null));
    super.dispose();
  }
}
