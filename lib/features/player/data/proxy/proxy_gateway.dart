/// The local proxy as the player's port sees it.
library;

import 'dart:convert';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/core/services/local_proxy_service.dart';

import '../known_servers.dart';
import 'proxy_addresses.dart' show isProxyable, newSessionId;
import 'server_habit.dart' show KnownNames, NamesTried;
import 'several_reads.dart' show SeveralReads, SlowWay;
import 'speed_trial.dart' show TrialResult;

/// One stream's claim on the extension whose interceptor it plays through, and
/// where the engine fetches for it. The extension stays loaded until [close].
final class InterceptorHold {
  const InterceptorHold({
    required this.port,
    required this.token,
    required this.close,
  });

  final int port;

  /// Never logged.
  final String token;

  final void Function() close;

  /// The port alone.
  @override
  String toString() => 'InterceptorHold($port)';
}

/// One [LocalProxyGateway.wrap]: the session that it opened, and its hold on an
/// extension.
final class _Opened {
  _Opened(this.sessionId, this.hold);

  final String sessionId;
  final InterceptorHold? hold;
}

/// Serves a source from the local proxy, in a session of its own.
///
/// The same source gets the same address each time: whoever stores what an
/// address gave finds it again. While it is open more than once, all of these
/// share the session, and it ends with the last of them. Each [wrap] begins
/// without the cookies that its servers have set before, also while the one
/// before it is still open: the app lets go of that only afterwards.
///
/// A source with an interceptor gets a new address each time. What its
/// extension was given of the servers' cookies belongs to that one session.
///
/// For [ProxyReason.headers] and [ProxyReason.dnsOverHttps] that is the same:
/// every session has its source's headers, and the proxy finds every host as
/// the app is set to. A source that names an interceptor goes through it
/// whatever the reason.
final class LocalProxyGateway implements ProxyGateway {
  /// [holdInterceptor] gives the hold for a source's interceptor, null when
  /// that is gone. Without it no such source is served.
  ///
  /// [httpsOnlyIn] gives those cookies in the headers for an address that never
  /// go over plain http, each a name and its value: the app's site checks know
  /// them.
  ///
  /// [known] says under which name a server lets a source in, and which ones a
  /// check has tried there just now.
  LocalProxyGateway({
    required LocalProxyService proxy,
    KnownServers? known,
    Future<InterceptorHold?> Function(String handle)? holdInterceptor,
    Set<(String, String)> Function(Uri uri, Map<String, String> headers)?
    httpsOnlyIn,
  }) : _proxy = proxy,
       _known = known,
       _holdInterceptor = holdInterceptor,
       _httpsOnlyIn = httpsOnlyIn;

  final LocalProxyService _proxy;
  final KnownServers? _known;
  final Future<InterceptorHold?> Function(String handle)? _holdInterceptor;
  final Set<(String, String)> Function(Uri uri, Map<String, String> headers)?
  _httpsOnlyIn;

  /// What is open, by what [wrap] gave for it: that very object. The ones that
  /// are still opening are in [_opening].
  final Map<RemoteSource, _Opened> _open = Map.identity();
  final Set<_Opened> _opening = {};
  bool _closed = false;

  /// The sessions' ids, by what they are made of ([_madeOf]). The one used last
  /// is the last.
  final Map<String, String> _ids = {};
  static const int _maxIds = 32;

  @override
  Future<RemoteSource> wrap(RemoteSource source, ProxyReason reason) =>
      _wrap(source, reason);

  /// [wrap]. With [joins] what plays of [source] already keeps its cookies.
  Future<RemoteSource> _wrap(
    RemoteSource source,
    ProxyReason reason, {
    bool joins = false,
  }) async {
    final isHeld = _proxy.unwrapAddress(source.uri)?.inline ?? false;
    if (isLoopback(source.uri) && !isHeld) return source;
    if (!isHeld && !_canServe(source.uri)) {
      throw ProxyUnavailable(reason, 'the proxy serves http and https alone');
    }
    final handle = source.interceptorHandle;
    if (handle == null && reason == ProxyReason.interceptor) {
      throw ProxyUnavailable(reason, 'the source names no interceptor');
    }
    InterceptorHold? hold;
    _Opened? opened;
    try {
      if (handle != null) {
        hold = await _holdInterceptor?.call(handle);
        if (hold == null) throw StateError('nobody has the interceptor');
        // It came too late. An extension that is held for nobody keeps the
        // place of another.
        if (_closed) throw StateError('the gateway is closed');
      }
      final subtitles = [
        for (final subtitle in source.subtitles)
          handle == null ? subtitle : _plain(subtitle),
      ];
      await _proxy.ensureStarted(verify: true);
      final spec = ProxySessionSpec(
        source: source.uri,
        headers: source.headers,
        subtitleHeaders: {
          for (final subtitle in subtitles)
            if (_canServe(subtitle.uri)) subtitle.uri: subtitle.headers,
        },
        httpsOnly: {
          ...?_httpsOnlyIn?.call(source.uri, source.headers),
          for (final subtitle in subtitles)
            ...?_httpsOnlyIn?.call(subtitle.uri, subtitle.headers),
        },
        interceptor: hold == null
            ? null
            : ProxyInterceptorRoute(
                port: hold.port,
                token: hold.token,
                handle: handle!,
              ),
        overIPv4: reason == ProxyReason.silence,
        isFile: source.mediaType == MediaType.progressive,
      );
      opened = _Opened(_idFor(spec), hold);
      _opening.add(opened);
      final session = await _proxy.openSession(
        spec,
        id: opened.sessionId,
        joins: joins,
        names: _namesFor(source, reason),
      );
      final served = _served(source, subtitles, session);
      if (hold != null && _closed) throw StateError('the gateway is closed');
      _opening.remove(opened);
      _open[served] = opened;
      return served;
    } on Object catch (error) {
      opened == null ? hold?.close() : _letGo(opened);
      // Another error's text may name an address.
      final what = error is StateError ? error.message : '${error.runtimeType}';
      throw ProxyUnavailable(reason, what);
    }
  }

  /// What the proxy needn't find out again about the name of [source]. The one for
  /// [ProxyReason.agent] is that its server is known for that; where it isn't, the
  /// engine was refused under the source's own.
  KnownNames _namesFor(RemoteSource source, ProxyReason reason) {
    final server = SeveralReads.serverOf(source.uri);
    final habit = _known?.habitOfNames(server);
    return (
      habit: habit,
      tried: reason == ProxyReason.agent && habit == null
          ? NamesTried.own
          : _known?.hasTriedNames(server) ?? false
          ? NamesTried.both
          : NamesTried.none,
    );
  }

  @override
  void release(RemoteSource wrapped) {
    if (_open.remove(wrapped) case final opened?) _letGo(opened);
  }

  /// Ends [opened], and its session when nobody else has that open.
  void _letGo(_Opened opened) {
    _opening.remove(opened);
    final id = opened.sessionId;
    if (![..._open.values, ..._opening].any((it) => it.sessionId == id)) {
      _proxy.closeSession(id);
    }
    opened.hold?.close();
  }

  String _idFor(ProxySessionSpec spec) {
    if (spec.interceptor != null) return newSessionId();
    final made = _madeOf(spec);
    final id = _ids.remove(made) ?? newSessionId();
    if (_ids.length >= _maxIds) _ids.remove(_ids.keys.first);
    return _ids[made] = id;
  }

  /// All that [spec] says, as one text. It has the source's headers in it, and
  /// is for nobody else to see.
  static String _madeOf(ProxySessionSpec spec) => jsonEncode([
    '${spec.source}',
    spec.headers,
    for (final MapEntry(:key, :value) in spec.subtitleHeaders.entries)
      ['$key', value],
    [
      for (final (name, value) in spec.httpsOnly) [name, value],
    ],
  ]);

  /// What connections to the film in [source] bring, by which the app decides
  /// whether opening it for [ProxyReason.slowHost] is worth it. [at] is the
  /// place that plays, from 0 to 1, and [lasts] how long the film is, if that
  /// is known. It takes some seconds, and reads over three connections at most
  /// beside the engine's own.
  ///
  /// [source] is one from the web, or what this proxy already serves. Null for
  /// any other, for one that goes through an interceptor, and when the proxy
  /// can't be asked. It never throws.
  Future<TrialResult?> measure(
    RemoteSource source, {
    required double at,
    Duration? lasts,
    Duration? within,
  }) async {
    if (source.interceptorHandle != null) return null;
    if (!_canServe(source.uri)) {
      return _proxy.measure(source.uri, at: at, lasts: lasts, within: within);
    }
    try {
      final wrapped = await _wrap(source, ProxyReason.slowHost, joins: true);
      try {
        return await _proxy.measure(
          wrapped.uri,
          at: at,
          lasts: lasts,
          within: within,
        );
      } finally {
        release(wrapped);
      }
    } on ProxyUnavailable {
      return null;
    }
  }

  /// Ends what [measure] does at [source]'s server.
  void endTrial(RemoteSource source) => _proxy.endTrial(source.uri);

  /// From now on the proxy reads the server of [source] as [way] says.
  void readSlow(RemoteSource source, SlowWay way) =>
      _proxy.readSlow(source.uri, way);

  /// Whether that still holds: the proxy ends it where it hasn't helped.
  /// [source] is a film that [lasts] so long, and is read by what it needs from
  /// now on.
  Future<bool> stillSlow(RemoteSource source, {required Duration lasts}) =>
      _proxy.stillSlow(source.uri, lasts: lasts);

  /// Ends every stream that plays through an interceptor, and lets go of the
  /// extensions.
  void close() {
    _closed = true;
    for (final MapEntry(key: wrapped, value: opened)
        in _open.entries.toList()) {
      if (opened.hold != null) release(wrapped);
    }
  }

  static RemoteSource _served(
    RemoteSource source,
    List<ExternalSubtitle> subtitles,
    ProxySessionAddress session,
  ) => RemoteSource(
    uri: session.of(source.uri),
    mediaType: source.mediaType,
    clearKeys: source.clearKeys,
    drm: source.drm,
    licenseUri: source.licenseUri,
    licenseHeaders: source.licenseHeaders,
    subtitles: [
      for (final subtitle in subtitles)
        if (_canServe(subtitle.uri))
          _at(session.of(subtitle.uri), subtitle)
        else
          subtitle,
    ],
    isLiveHint: source.isLiveHint,
    isKnownFilm: source.isKnownFilm,
  );

  /// [subtitle] as its site has it, when it is a plugin's address of this proxy.
  /// An interceptor sees a subtitle's requests too, and has to know the site.
  ExternalSubtitle _plain(ExternalSubtitle subtitle) {
    final given = _proxy.unwrapAddress(subtitle.uri);
    return given == null || given.inline
        ? subtitle
        : _at(given.url, subtitle, headers: given.headers);
  }

  static ExternalSubtitle _at(
    Uri uri,
    ExternalSubtitle subtitle, {
    Map<String, String> headers = const {},
  }) => ExternalSubtitle(
    uri: uri,
    language: subtitle.language,
    label: subtitle.label,
    headers: headers,
    charset: subtitle.charset,
    mimeType: subtitle.mimeType,
  );

  /// Not a file, and not what a server of the app's has already: a subtitle may
  /// be a plugin's address of this proxy.
  static bool _canServe(Uri uri) => !isLoopback(uri) && isProxyable(uri);
}
