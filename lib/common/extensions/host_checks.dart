/// Host checks (plan 3D, Ruling 3D-13; R3-9, R3-72): the bot checks this app
/// run has met, by host, as Home, Search and the title page read them, over
/// the app's clearance through `clearance.dart`, the one clearance file new
/// code may import, in types of their own; where a provider's calls file
/// their checks ([checkSourceOfProvider]); and 2E's carried helper, which
/// reads a check's source back to its extension ([extensionOfCheckSource]).
///
/// What passes is hosts, a state, two times and the sources' labels: never an
/// address, a cookie, a clearance's token or a header.
library;

import 'package:flutter/foundation.dart' show immutable, setEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamProviderId,
        SkyStreamRegistered,
        SkyStreamRuntime,
        StremioAddon;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;

part 'host_checks.g.dart';

/// Where a host's check stands: the clearance's eleven states, each by its
/// name, but `needsYou`, which is [needsPerson].
enum HostCheckState {
  /// An automatic try is running in a hidden page.
  checking,

  /// The automatic try wants a person: Verify.
  needsPerson,

  /// Verify is getting the check's page.
  opening,

  /// Cleared: by the automatic try, by the person, or already held.
  cleared,

  /// The page didn't load, or the check didn't settle in time.
  unreachable,

  /// A block page, which no check clears.
  blocked,

  /// After its check, the browser was sent to another host
  /// ([HostCheck.elsewhere]).
  sentElsewhere,

  /// The person said they were done, but no clearance was found.
  stillNotCleared,

  /// The device's browser engine (Android System WebView) is too old to pass
  /// the check: nothing is tried until it's updated
  /// ([HostCheck.canUpdate]).
  outdated,

  /// The check passed, but the host refuses the app all the same: no new try
  /// for a while.
  ineffective,

  /// The check came back after every clearance, even after a fresh start.
  keepsAsking;

  /// Whether a person can clear it: Verify.
  bool get wantsPerson =>
      this == needsPerson || this == stillNotCleared || this == keepsAsking;

  /// Whether its own row lets a person look all the same: also a site that
  /// blocks, which waits for nobody, but may let them in on another network or
  /// without a VPN.
  bool get mayBeTried => wantsPerson || this == blocked;

  /// Whether it is still under way: tried by itself, or by a person.
  bool get pending => this == checking || this == opening;
}

/// One host's bot check this app run, as [HostChecks] gives it: never an
/// address.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its [sources] as
/// a set. Its [toString] holds its host, its state, its times, the host it was
/// sent to, the site it moved from, whether it is silenced and its sources,
/// every address in them cut to its host.
@immutable
final class HostCheck {
  const HostCheck({
    required this.host,
    required this.state,
    required this.since,
    required this.metAt,
    this.elsewhere,
    this.movedFrom,
    this.silenced = false,
    this.canUpdate = false,
    this.sources = const {},
  });

  /// The host checked: its site, the new one's when the site moved.
  final String host;

  /// Where the check stands.
  final HostCheckState state;

  /// When [state] began.
  final DateTime since;

  /// The last time a request met the check.
  final DateTime metAt;

  /// The host the browser was sent to after the check
  /// ([HostCheckState.sentElsewhere]), or null.
  final String? elsewhere;

  /// The site [host] moved from, when a request for that site led to it, or
  /// null.
  final String? movedFrom;

  /// Whether the person asked not to have this host's check opened by itself
  /// ("Don't open this automatically", on the check's own page): it then waits
  /// for Verify, in every later run too, until [HostChecks.unsilence] takes
  /// that back.
  final bool silenced;

  /// Whether a store can update the browser engine, at
  /// [HostCheckState.outdated] ([updateBrowser]).
  final bool canUpdate;

  /// The extensions whose requests met the check, by their labels:
  /// `js:<namespace>` (SkyStream), `cs3:<provider id>` (CloudStream), `cs3`
  /// (a CloudStream extension its engine couldn't name), a Nuvio scraper's
  /// `nuvio:<slug>/<name>`, or `stremio:<host>`. [extensionOfCheckSource]
  /// reads one back to its extension.
  final Set<String> sources;

  /// Whether a person can clear it: Verify.
  bool get wantsPerson => state.wantsPerson;

  /// Whether it is still under way.
  bool get pending => state.pending;

  /// Whether a request of [source] met it: [source] among its [sources], or,
  /// for a CloudStream provider's (`cs3:<provider id>`), `cs3`, which
  /// CloudStream files a request under when its engine can't say whose it
  /// is. The rule [HostChecks.since] reads the clearance's checks by, written
  /// once for every reader (3G-6b's review, m-6).
  bool metBy(String source) =>
      sources.contains(source) ||
      source.startsWith(CloudStreamProviderId.prefix) &&
          sources.contains(_anyCloudStream);

  /// Whether [source] is one it names: its own label among [sources]. `cs3`
  /// names no one ([nameless]).
  bool names(String source) =>
      source != _anyCloudStream && sources.contains(source);

  /// Whether a CloudStream extension its engine couldn't name met it: `cs3`
  /// among its [sources]. Any CloudStream provider may be the one ([metBy]).
  bool get nameless => sources.contains(_anyCloudStream);

  @override
  bool operator ==(Object other) =>
      other is HostCheck &&
      other.host == host &&
      other.state == state &&
      other.since == since &&
      other.metAt == metAt &&
      other.elsewhere == elsewhere &&
      other.movedFrom == movedFrom &&
      other.silenced == silenced &&
      other.canUpdate == canUpdate &&
      setEquals(other.sources, sources);

  @override
  int get hashCode => Object.hash(
    host,
    state,
    since,
    metAt,
    elsewhere,
    movedFrom,
    silenced,
    canUpdate,
    Object.hashAllUnordered(sources),
  );

  @override
  String toString() {
    final sentTo = switch (elsewhere) {
      final away? => ', sent to ${redactAddresses(away)}',
      null => '',
    };
    final moved = switch (movedFrom) {
      final from? => ', moved from ${redactAddresses(from)}',
      null => '',
    };
    final labels = [for (final source in sources) redactAddresses(source)];
    return 'HostCheck(${redactAddresses(host)}, ${state.name} since '
        '${since.toIso8601String()}, met ${metAt.toIso8601String()}'
        '$sentTo$moved${silenced ? ', silenced' : ''}'
        '${canUpdate ? ', can update' : ''}, '
        '[${labels.join(', ')}])';
  }
}

/// The bot checks this app run has met, by host (R3-9): what Home's feed,
/// Search's check section and the title page's check line read, and Verify.
/// Not saved: after a restart, a host's next check is a new automatic try. A
/// test replaces it.
abstract interface class HostChecks {
  /// Fires after any check changes. Once the checks can be read, it is one
  /// broadcast stream that a listen reaches at once, so a change right after
  /// the listen is heard. Before then, each read is a stream of its own,
  /// which takes one listener and forwards the changes from then on: a
  /// reader that listens before then reads what it needs once after
  /// listening.
  Stream<void> get changes;

  /// The newest check met at [since] or after that a request of [checkSource]
  /// met, or null. A check filed under `cs3`, a CloudStream extension its
  /// engine couldn't name, counts for every CloudStream source,
  /// `cs3:<provider id>`.
  HostCheck? latestFor(String checkSource, {required DateTime since});

  /// Every check met at [since] or after, in the order they were first met;
  /// with [sources], only those a request of one of them met, a check filed
  /// under `cs3` counting for every `cs3:` source.
  List<HostCheck> since(DateTime since, {Set<String>? sources});

  /// [host]'s check shown to a person to finish (Verify), once no other check
  /// shows: whether the host cleared. Any host of a site will do, for a check
  /// is the site's: a stored failure names the one that answered
  /// (`cdn.example.com` for `example.com`).
  ///
  /// The check can take a while to come, and shows over whatever is up by then.
  /// So a page that the person may have left meanwhile gives [stillWanted]: once
  /// it says no, none shows, and the host cleared only if something else did it
  /// meanwhile. Null is a yes.
  Future<bool> verify(String host, {bool Function()? stillWanted});

  /// Takes back the person's "Don't open this automatically" for [host]
  /// ([HostCheck.silenced]), for good. It fires no change of its own, as no
  /// check changes: whoever calls it reads the checks again.
  void unsilence(String host);
}

/// What a list that failed for a site's check reads: which host's Verify it
/// offers, and when to ask again (plan 3S, Task 3S-16).
extension ChecksInTheWay on HostChecks {
  /// What [verify] takes after a call of [plugin]'s [provider] has come to
  /// nothing: the host of the newest check it has met that wants a person or is
  /// under way, else null.
  ///
  /// The failure's own host is no use: a check is filed, and passed, by site
  /// (`example.com` for `addon.example.com`). Nor is a check that has cleared:
  /// a list that asked again for it might never stop.
  ///
  /// Only an add-on's runtime says itself that a check stopped the call
  /// (`ExtensionNeedsPerson`). It needs no [began]: the call may have joined one
  /// already on its way, as a search joins its suggestions', which met the check
  /// before. A SkyStream or a CloudStream provider fails with any error at all,
  /// or answers nothing, so there it is a check met since the call [began]: an
  /// older one doesn't explain a time-out of today.
  String? hostToVerify(
    ExtensionId plugin,
    String? provider, {
    DateTime? began,
  }) {
    HostCheck? newest;
    for (final check in since(
      began ?? _runStart,
      sources: {checkSourceOfProvider(plugin, provider)},
    )) {
      if (!check.wantsPerson && !check.pending) continue;
      if (newest == null || !check.metAt.isBefore(newest.metAt)) newest = check;
    }
    return newest?.host;
  }

  /// Whether [host]'s check is cleared.
  bool hasCleared(String host) => since(
    _runStart,
  ).any((check) => check.host == host && check.state == HostCheckState.cleared);
}

/// Before any check: they are this app run's alone.
final _runStart = DateTime.fromMillisecondsSinceEpoch(0);

/// [HostChecks] over the app's clearance: the one given, else
/// `Clearance.instance`, read at each call (Ruling 3D-13).
///
/// - [changes] is its checks' own stream once it is ready, which a listen
///   reaches at once (Ruling 3D-32); read before then, a stream that
///   forwards its checks' changes once its `init()` has completed.
/// - [latestFor] and [since] read its checks, each made a [HostCheck]: its
///   state by its name, `needsYou` as [HostCheckState.needsPerson]; its host
///   the check's site, and its [HostCheck.elsewhere] the host the browser was
///   sent to; its sources kept only as labels of the five forms
///   [HostCheck.sources] names, holding no address: no `://`, nor its
///   JSON-escaped `:\/\/` or `\/\/` (Ruling 3D-32). So a catalog fetch's
///   repository, a Nuvio repository's `nuvio:<host>` among them, is left out
///   (I6, N7). A source is matched as the clearance's own check matches one
///   (`SiteCheck.metBy`): its own, or `cs3` for every `cs3:` source.
/// - [verify] is the solver's own, which shows the check to a person.
/// - [HostCheck.silenced] is the store's own list of the sites the person
///   silenced, as it stands at the read, and [unsilence] takes a site off it.
///
/// Before the clearance is ready, [latestFor] and [since] find nothing,
/// [verify] answers false, asking nothing, and [unsilence] does nothing. It
/// holds nothing of its own, logs nothing, and reads of the clearance's store
/// that list alone: never its records, which hold cookies and the addresses
/// checks were met at. Verify loads a check's page at the address the store
/// kept, which, as the store loads, holds no v2.9.0 TMDB key (plan 3A's
/// scrub); the challenge browser's own cache is beyond that scrub.
final class AppHostChecks implements HostChecks {
  /// Host checks over [clearance], else over `Clearance.instance`: a test
  /// passes a clearance of its own, since the app's can't be set back to
  /// unready.
  const AppHostChecks({Clearance? clearance}) : _clearance = clearance;

  final Clearance? _clearance;

  /// The solver's answer for a check that cleared, by its name: its type
  /// lives in `clearance_solver.dart`, which new code may not import.
  static const _cleared = 'cleared';

  /// The clearance's own check state that is [HostCheckState.needsPerson],
  /// by its name: its type lives in `site_checks.dart`, which new code may
  /// not import.
  static const _needsYou = 'needsYou';

  @override
  Stream<void> get changes {
    final clearance = _clearance ?? Clearance.instance;
    // Ready: no hop through init(), whose completed future would start the
    // listen a microtask late and miss a change made in between.
    if (clearance.isReady) return clearance.checks.changes;
    return Stream.fromFuture(clearance.init()).asyncExpand(
      (_) => clearance.isReady
          ? clearance.checks.changes
          : const Stream<void>.empty(),
    );
  }

  @override
  HostCheck? latestFor(String checkSource, {required DateTime since}) {
    HostCheck? latest;
    for (final check in _met(since, {checkSource})) {
      if (latest == null || check.metAt.isAfter(latest.metAt)) latest = check;
    }
    return latest;
  }

  @override
  List<HostCheck> since(DateTime since, {Set<String>? sources}) =>
      List.unmodifiable(_met(since, sources));

  @override
  Future<bool> verify(String host, {bool Function()? stillWanted}) async {
    final clearance = _clearance ?? Clearance.instance;
    if (!clearance.isReady) return false;
    final solver = clearance.solver;
    final outcome = await solver.verify(
      solver.siteKeys.siteOf(host),
      stillWanted: stillWanted,
    );
    return outcome.result.name == _cleared;
  }

  @override
  void unsilence(String host) {
    final clearance = _clearance ?? Clearance.instance;
    if (!clearance.isReady) return;
    clearance.store.setQuiet(clearance.solver.siteKeys.siteOf(host), false);
  }

  /// The clearance's checks met at [since] or after, in the order first met,
  /// each a [HostCheck]; with [sources], those a request of one of them met.
  /// None before the clearance is ready.
  Iterable<HostCheck> _met(DateTime since, Set<String>? sources) {
    final clearance = _clearance ?? Clearance.instance;
    if (!clearance.isReady) return const [];
    return clearance.checks
        .since(since)
        .where((check) => sources == null || sources.any(check.metBy))
        .map(
          (check) => HostCheck(
            host: check.site,
            state: _stateOf(check.state.name),
            since: check.since,
            metAt: check.metAt,
            elsewhere: check.elsewhere,
            movedFrom: check.movedFrom,
            silenced: clearance.store.isQuiet(check.site),
            canUpdate:
                check.state.name == HostCheckState.outdated.name &&
                clearance.solver.engineUpdatable,
            sources: Set.unmodifiable(check.sources.where(_isLabel)),
          ),
        );
  }

  /// The [HostCheckState] of the clearance's check state [name]: the one of
  /// its name, but `needsYou`'s, which is [HostCheckState.needsPerson].
  static HostCheckState _stateOf(String name) => name == _needsYou
      ? HostCheckState.needsPerson
      : HostCheckState.values.byName(name);
}

/// Opens the store's page of the device's browser engine: what "Update" does
/// for a check that [HostCheck.canUpdate].
Future<void> updateBrowser() => Clearance.instance.updateBrowser();

/// The app's host checks (Ruling 3D-13): [AppHostChecks] over
/// `Clearance.instance`, read at each call. Home's feed, Search's check
/// section and the title page's check line read it; a test replaces it.
@Riverpod(keepAlive: true)
HostChecks hostChecks(Ref ref) => const AppHostChecks();

/// The source a request of [plugin]'s [provider] files its checks under, as
/// the registry files them (OV2 §4.13): what [HostChecks.latestFor] and
/// [HostChecks.since] take.
/// - **SkyStream:** `js:` and the provider's namespace: the plugin's base
///   namespace ([SkyStreamRuntime.baseNamespaceOf]) with no [provider], else
///   the sub-provider's ([SkyStreamRuntime.subNamespaceOf]).
/// - **CloudStream:** the provider's id ([CloudStreamProviderId.format]); with
///   no [provider] named, `cs3`, which CloudStream files a request under when
///   it can't say whose it is.
/// - **Nuvio** and **Stremio:** the extension's label, which a scraper's and
///   an add-on's requests file their checks under.
String checkSourceOfProvider(ExtensionId plugin, String? provider) =>
    switch ((plugin.system, provider)) {
      (ExtensionSystem.skystream, null) =>
        '$_js${SkyStreamRuntime.baseNamespaceOf(plugin.id)}',
      (ExtensionSystem.skystream, final subId?) =>
        '$_js${SkyStreamRuntime.subNamespaceOf(plugin.id, subId)}',
      (ExtensionSystem.cloudstream, null) => _anyCloudStream,
      (ExtensionSystem.cloudstream, final name?) =>
        CloudStreamProviderId.format(plugin, name),
      (ExtensionSystem.nuvio || ExtensionSystem.stremio, _) => plugin.label,
    };

/// The extension a check's [source] names (2E's helper, its meaning kept:
/// OV2:1004; R3-9), or null when it names no one extension:
/// - `cs3:<provider id>`: its plugin ([CloudStreamProviderId.parse]);
/// - `nuvio:<id>`: the scraper, when the id holds a `/`, as a scraper's
///   `<slug>/<name>` does; a Nuvio repository's `nuvio:<host>` names none
///   (N7);
/// - `js:<namespace>`: the one plugin of [skyStream] serving the namespace,
///   its base namespace counting, since a call with no namespace files under
///   it, and so its settings' and its bootstrap's, where a dynamic plugin is
///   asked for its sub-providers before any is known (Ruling 3D-32, amending
///   3D-13);
/// - `stremio:<host>`: the one add-on of [stremio] whose label it is.
///
/// Null for `cs3`, which names no CloudStream extension, for a namespace two
/// plugins share (a namespace writes every character outside `[A-Za-z0-9]` as
/// `_`, so `a.b` and `a_b` share one, and its settings' and bootstrap's) or
/// a host two add-ons share, and for any source that is no label of these
/// forms, an address among them.
ExtensionId? extensionOfCheckSource(
  String source, {
  List<SkyStreamRegistered> skyStream = const [],
  List<StremioAddon> stremio = const [],
}) {
  if (!_isLabel(source)) return null;
  if (source.startsWith(CloudStreamProviderId.prefix)) {
    return CloudStreamProviderId.parse(source)?.$1;
  }
  if (source.startsWith(_nuvio)) {
    return ExtensionId(ExtensionSystem.nuvio, source.substring(_nuvio.length));
  }
  if (source.startsWith(_js)) {
    final namespace = source.substring(_js.length);
    return _one({
      for (final plugin in skyStream)
        if (_filesUnder(plugin, namespace)) plugin.plugin,
    });
  }
  if (source.startsWith(_stremio)) {
    return _one({
      for (final addon in stremio)
        if (addon.id.label == source) addon.id,
    });
  }
  return null;
}

/// What a SkyStream source starts with: the JS bridge files a request under
/// `js:` and its namespace.
const _js = 'js:';

/// The source CloudStream files a request under when it can't say which
/// provider's it is (`cloudStreamCheckSource`).
const _anyCloudStream = 'cs3';

/// What a Nuvio scraper's label starts with.
final _nuvio = '${ExtensionSystem.nuvio.name}:';

/// What a Stremio add-on's label starts with.
final _stremio = '${ExtensionSystem.stremio.name}:';

/// A SkyStream namespace: every character outside `[A-Za-z0-9]` is written
/// `_` ([SkyStreamRuntime.baseNamespaceOf]).
final _namespace = RegExp(r'^[A-Za-z0-9_]+$');

/// A host, as an add-on's label holds it: no path, query, fragment, sign-in
/// or space.
final _host = RegExp(r'^[^\s/\\?#@]+$');

/// Whether [source] is a label [HostCheck.sources] keeps (I6, N7): one of
/// `js:<namespace>`, `cs3:<provider id>`, `cs3`, `nuvio:<id>` whose id holds a
/// `/`, or `stremio:<host>`, holding no address: no `://`, nor its
/// JSON-escaped form `:\/\/`, which sky_core reads as an address too
/// (`redactAddresses`), nor a bare escaped `\/\/` (Ruling 3D-32).
bool _isLabel(String source) {
  if (source.contains('://') || source.contains(r'\/\/')) return false;
  if (source == _anyCloudStream) return true;
  if (source.startsWith(_js)) {
    return _namespace.hasMatch(source.substring(_js.length));
  }
  if (source.startsWith(CloudStreamProviderId.prefix)) {
    return CloudStreamProviderId.parse(source) != null;
  }
  if (source.startsWith(_nuvio)) {
    return source.substring(_nuvio.length).contains('/');
  }
  if (source.startsWith(_stremio)) {
    return _host.hasMatch(source.substring(_stremio.length));
  }
  return false;
}

/// Whether a request of [plugin] files under [namespace]: its base
/// namespace, its settings' and its bootstrap's, each made from its package
/// name, or a namespace it serves.
bool _filesUnder(SkyStreamRegistered plugin, String namespace) {
  final packageName = plugin.plugin.id;
  final own = _ownNamespaces[packageName] ??= {
    SkyStreamRuntime.baseNamespaceOf(packageName),
    SkyStreamRuntime.settingsNamespaceOf(packageName),
    SkyStreamRuntime.bootstrapNamespaceOf(packageName),
  };
  return own.contains(namespace) ||
      (plugin.providers?.any((served) => served.namespace == namespace) ??
          false);
}

/// The namespaces made from each package name, once: every source of every check
/// is looked up among all that is registered.
final Map<String, Set<String>> _ownNamespaces = {};

/// The one id of [ids], or null when there is none or more than one.
ExtensionId? _one(Set<ExtensionId> ids) => ids.length == 1 ? ids.single : null;
