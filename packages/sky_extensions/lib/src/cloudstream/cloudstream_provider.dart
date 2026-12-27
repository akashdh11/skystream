/// One CloudStream provider's calls (plan 2F-6, Rulings 2F-35 to 2F-39): home,
/// search, details and links of one `MainAPI`, over [CloudStreamRuntime].
///
/// A plugin holds several providers; [CloudStreamRuntime.providers] lists
/// them. Each call goes through the runtime's scheduler with the engine's
/// bound (Ruling 2F-4), and the plugin's path, which the runtime adds. The
/// answers are read in the engine client's worker by the parsers of
/// `cloudstream_results.dart`; only what is cheap (stamping an id, resolving
/// subtitles through the local proxy) happens here, on the calling isolate.
///
/// Failures are the runtime's typed ones and propagate: a search that failed
/// is no empty list (v2 answered `[]`).
library;

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, MultimediaItem, StreamResult, SubtitleFile;

import '../js/ports.dart' show StreamAddresses;
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'cloudstream_ids.dart';
import 'cloudstream_plugin_source.dart';
import 'cloudstream_results.dart';
import 'cloudstream_runtime.dart';

/// One MainAPI of an installed plugin. See the library's doc.
final class CloudStreamProvider {
  /// Made by [CloudStreamRuntime.providers] and [CloudStreamRuntime.provider].
  @internal
  CloudStreamProvider.internal(
    this._runtime,
    this.plugin,
    this.info,
    this._addresses,
    this._log,
  );

  final CloudStreamRuntime _runtime;
  final StreamAddresses _addresses;
  final ExtensionLog? _log;

  /// The plugin this provider belongs to.
  final ExtensionId plugin;

  /// What the plugin registered for it: name, home address, languages, types
  /// and home sections.
  final CloudStreamProviderInfo info;

  /// `cs3:<slug>/<internalName>/<providerName>`, which history, bookmarks and
  /// downloads store.
  String get id => CloudStreamProviderId.format(plugin, info.name);

  /// The engine's own bounds (Ruling 2F-4).
  static const _searchBound = Duration(seconds: 60);
  static const _loadBound = Duration(seconds: 60);
  static const _sectionBound = Duration(seconds: 30);

  /// The engine's bound on a `loadLinks` that finds nothing: one that has
  /// found some by [_linksTimeoutMs] ends then.
  static const _linksBound = Duration(seconds: 60);

  /// The engine walks every section, 30 s each, when asked for all of them;
  /// providers have 6 to 12.
  static const _allSectionsBound = Duration(seconds: 30 * 12);

  /// How many sections are in flight at once (the lane may run fewer).
  static const _homeConcurrency = 4;

  /// The `loadLinks` time the engine gives a plugin's own screens and
  /// extractors, in milliseconds.
  static const _linksTimeoutMs = 30000;

  /// The provider's home (v2's `getHome`): its sections' items by section
  /// name, in the provider's order and then each answer's own. It is
  /// [homeSections] collected (Ruling 3D-11).
  ///
  /// - No main page: `{}`, with no call.
  /// - Named sections: one `mainPage` call each, four at once at most, or one
  ///   after the other where the provider's site bears no more
  ///   ([CloudStreamProviderInfo.oneSectionAtATime]). Otherwise one call for
  ///   all of them.
  /// - A nameless section takes the provider's name; a name seen already
  ///   keeps both, the later one as "name (2)", "(3)" and on.
  /// - A failed or empty section is dropped. It throws only when nothing came
  ///   and something failed: the first failure in section order.
  ///
  /// Its items carry no provider, as v2's.
  Future<Map<String, List<MultimediaItem>>> getHome({
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final home = <String, List<MultimediaItem>>{};
    try {
      await for (final part in homeSections(scope: scope, priority: priority)) {
        for (final section in part.sections) {
          home[section.name] = section.items;
        }
      }
    } on ExtensionFailure {
      // The walk's partial-failure signal: once sections came, a failure is
      // a section's, not the home's.
      if (home.isEmpty) rethrow;
    }
    return home;
  }

  /// The provider's home as it lands (Ruling 3D-11): a part per request that
  /// answered a section, in the provider's order.
  ///
  /// - **Its requests** are [getHome]'s: one `mainPage` call per named
  ///   section, in the provider's order, or one for all of them when none is
  ///   named; four in flight at most. No main page asks nothing, and the
  ///   stream closes.
  /// - **From request [from] on,** which may not be negative: a request
  ///   before it is not asked, and a [from] past the last request asks
  ///   nothing. Each request that answered a section gives its part once it
  ///   and every request before it have settled, its sections named as
  ///   [getHome] names them, a name in [taken] or given earlier counting as
  ///   used. A request that failed, or answered no section with items, gives no
  ///   part.
  /// - **The end:** after the last part, the stream ends with the first
  ///   failure in request order whenever a request failed, or a section inside
  ///   its answer, which is how the engine tells of one, though sections
  ///   came (the partial-failure signal); otherwise it closes. An error that
  ///   is no [ExtensionFailure] is a bug: nothing more is asked, and the
  ///   stream ends with it once the requests in flight have settled.
  /// - **Its scope:** its calls run under a child of [scope], which it
  ///   cancels when its listener stops listening. It never cancels [scope].
  ///
  /// A resumed walk passes as [from] the first request it has no part for,
  /// and as [taken] the names of the sections of the parts before it: it asks
  /// that request and every one after it, and names them as a whole walk
  /// would.
  Stream<CloudStreamHomePart> homeSections({
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
    int from = 0,
    Set<String> taken = const {},
  }) {
    RangeError.checkNotNegative(from, 'from');
    final names = _homeRequests;
    // What each request that has settled answered, or failed with, until it
    // is given out. One can have both: a section that failed beside others.
    final answers = <int, List<CloudStreamHomeSection>>{};
    final failures = <int, (ExtensionFailure, StackTrace)>{};
    final used = {...taken};
    // The first failure in request order, and the first bug.
    (ExtensionFailure, StackTrace)? failed;
    (Object, StackTrace)? bug;
    var next = from;
    var given = from;
    var stopped = false;
    late final CallScope walk;
    late final StreamController<CloudStreamHomePart> parts;

    String nameOf(CloudStreamHomeSection section) {
      final name = _uniqueName(used, _ownName(section));
      used.add(name);
      return name;
    }

    // Gives out, in order, each request that has settled, up to the first
    // that has not.
    void giveSettled() {
      while (true) {
        final failure = failures.remove(given);
        final answer = answers.remove(given);
        if (failure == null && answer == null) return;
        failed ??= failure;
        if (answer != null && answer.isNotEmpty) {
          parts.add(
            CloudStreamHomePart(given, [
              for (final section in answer)
                CloudStreamHomeSection(
                  nameOf(section),
                  section.items,
                  widePictures: section.widePictures,
                  hasNext: section.hasNext,
                ),
            ]),
          );
        }
        given++;
      }
    }

    Future<void> worker() async {
      while (!stopped && bug == null && next < names.length) {
        final index = next++;
        try {
          final answer = await _askHome(names[index], 1, walk, priority);
          answers[index] = answer.sections;
          if (answer.error case final words?) {
            failures[index] = (_sectionFailure(words), StackTrace.current);
          }
        } on ExtensionFailure catch (error, stack) {
          // Only the runtime's typed failures: anything else is a bug, and
          // propagates.
          failures[index] = (error, stack);
        }
        if (!stopped) giveSettled();
      }
    }

    // Once every worker is done: the bug, else the first failure, then the
    // close. Nothing once the listener has gone.
    void end() {
      if (stopped) return;
      if (bug ?? failed case (final error, final stack)) {
        parts.addError(error, stack);
      }
      parts.close();
    }

    parts = StreamController<CloudStreamHomePart>(
      onListen: () {
        walk = CallScope(parent: scope);
        final count = names.length - from;
        if (count <= 0) {
          parts.close();
          return;
        }
        var working = 0;
        final atOnce = info.oneSectionAtATime ? 1 : _homeConcurrency;
        for (var i = 0; i < atOnce && i < count; i++) {
          working++;
          worker()
              .then<void>(
                (_) {},
                onError: (Object error, StackTrace stack) {
                  bug ??= (error, stack);
                },
              )
              .whenComplete(() {
                if (--working == 0) end();
              });
        }
      },
      onCancel: () {
        stopped = true;
        walk.cancel();
      },
    );
    return parts.stream;
  }

  /// Page [page], counted from 1, of what one request of [homeSections]
  /// answers: how a row goes on whose section says [hasNext]. [request] is that
  /// of its [CloudStreamHomePart].
  ///
  /// - **Its names are the extension's own,** a nameless section's the
  ///   provider's. No "(2)" is added, for one page doesn't know the others: a
  ///   request can answer several rows, and a caller finds its own by that
  ///   name.
  /// - A section with no items is left out: past its last page a row is gone.
  /// - A request the provider doesn't have (any more) answers nothing, with no
  ///   call.
  /// - A section that failed counts only when no other came, and then fails
  ///   the call.
  ///
  /// [hasNext]: CloudStreamHomeSection.hasNext
  Future<List<CloudStreamHomeSection>> homePage({
    required int request,
    required int page,
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    RangeError.checkNotNegative(request, 'request');
    if (page < 1) throw RangeError.range(page, 1, null, 'page');
    final names = _homeRequests;
    if (request >= names.length) return const [];
    final answer = await _askHome(names[request], page, scope, priority);
    if (answer.error case final words? when answer.sections.isEmpty) {
      throw _sectionFailure(words);
    }
    return [
      for (final section in answer.sections)
        CloudStreamHomeSection(
          _ownName(section),
          section.items,
          widePictures: section.widePictures,
          hasNext: section.hasNext,
        ),
    ];
  }

  /// What the provider's home is asked for with: its named sections, or null,
  /// all of them at once, when none is named. None without a main page.
  List<String?> get _homeRequests => !info.hasMainPage
      ? const []
      : info.sections.isEmpty
      ? const [null]
      : info.sections;

  /// One `mainPage` call: page [page] of [section], or of all when it is null.
  Future<CloudStreamHomeAnswer> _askHome(
    String? section,
    int page,
    CallScope scope,
    CallPriority priority,
  ) async {
    final result = await _runtime.call(
      plugin,
      'mainPage',
      {'provider': info.name, 'page': page, 'section': ?section},
      scope: scope,
      priority: priority,
      engineBound: section == null ? _allSectionsBound : _sectionBound,
      parse: parseCloudStreamHome,
    );
    return result! as CloudStreamHomeAnswer;
  }

  /// Why a section inside an answer failed, by the engine's [words].
  ExtensionFailure _sectionFailure(String words) =>
      _runtime.failureInAnswer(plugin, words, bound: _sectionBound);

  /// [section]'s own name, or the provider's when it has none.
  String _ownName(CloudStreamHomeSection section) =>
      section.name.isEmpty ? info.name : section.name;

  /// [name], or "name (2)", "name (3)"... the first not in [taken].
  static String _uniqueName(Set<String> taken, String name) {
    if (!taken.contains(name)) return name;
    for (var n = 2; ; n++) {
      final candidate = '$name ($n)';
      if (!taken.contains(candidate)) return candidate;
    }
  }

  /// A search: the items, each with this provider's id, and whether there is
  /// another page. A failure is typed, never an empty answer.
  Future<CloudStreamItems> search(
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final result = await _runtime.call(
      plugin,
      'search',
      {'provider': info.name, 'query': query, 'page': 1},
      scope: scope,
      priority: priority,
      engineBound: _searchBound,
      parse: parseCloudStreamItems,
    );
    final items = result! as CloudStreamItems;
    return CloudStreamItems(
      stampCloudStreamItems(items.items, id),
      items.hasNext,
    );
  }

  /// The details of [url]: the item with the address asked for, this
  /// provider's id, and its episodes.
  ///
  /// At `onScreen` or `sources` priority its plugin loads at once, past the
  /// loaded-set cap if need be (Ruling 2F-101: a person's title never waits
  /// behind other calls), and the cap is restored when the calls end. So call
  /// it for one title a person opened, never as a fan-out over providers: ten
  /// such calls at once load ten plugins whatever the cap. A caller that needs
  /// a fan-out (a cross-provider sources page) first lets one exempt `load` be
  /// in flight at a time and gates the rest (Ruling 2F-102).
  Future<MultimediaItem> load(
    String url, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final result = await _runtime.call(
      plugin,
      'load',
      {'provider': info.name, 'url': url},
      scope: scope,
      priority: priority,
      engineBound: _loadBound,
      parse: parseCloudStreamDetails,
    );
    return finishCloudStreamDetails(
      result! as MultimediaItem,
      url: url,
      packageName: id,
      providerName: info.name,
    );
  }

  /// The links of [url], an episode token (v2's `loadStreams`).
  ///
  /// - A `cs3torrent:` token answers one torrent stream, with no engine call.
  /// - Otherwise the extractor-only plugins load first, then `loadLinks` runs
  ///   with the token's data ([CloudStreamRuntime.callLinks]). [scope]'s
  ///   cancel ends it at once, while they load too.
  /// - Subtitles that carry headers resolve through
  ///   [StreamAddresses.proxy]; one that cannot is left out, with a warning
  ///   that names the provider and the error's type.
  /// - No links is an empty answer, with [CloudStreamLinks.screenTookPlay]
  ///   when the plugin's full-screen window took Play. Neither is a failure.
  /// - In the [CallPriority.background] nobody waits for them, as for those of
  ///   the next episode while this one plays: no check and no screen of the
  ///   plugin's comes up (Task 4B-10).
  Future<CloudStreamLinks> loadStreams(
    String url, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
  }) async {
    final ({String data, bool torrent}) token;
    try {
      token = CloudStreamTokens.decodeEpisode(url);
    } on FormatException {
      // A stored token (history, bookmarks) that cannot be read: typed, with
      // no engine call (Ruling 2F-40).
      throw ExtensionFailed(
        plugin,
        "the episode's address could not be read",
        isOurs: true,
      );
    }
    final (:data, :torrent) = token;
    if (torrent) {
      return CloudStreamLinks([
        StreamResult(url: data, source: 'Torrent', providerName: info.name),
      ]);
    }
    final result = await _runtime.callLinks(
      plugin,
      {'provider': info.name, 'data': data, 'timeoutMs': _linksTimeoutMs},
      scope: scope,
      priority: priority,
      engineBound: _linksBound,
      parse: parseCloudStreamLinks,
    );
    final pending = result! as CloudStreamPendingLinks;
    if (pending.partialError case final partial?) {
      // Counts only: no address of the answer.
      _warn('$id: $partial; left out');
    }
    if (pending.streams.isEmpty) {
      return CloudStreamLinks(const [], screenTookPlay: pending.screenTookPlay);
    }
    return pending.toLinks(
      providerName: info.name,
      subtitles: await _subtitles(pending.subtitles),
    );
  }

  /// [pending] as files: an address that needs headers goes through the local
  /// proxy, on this isolate.
  Future<List<SubtitleFile>> _subtitles(
    List<CloudStreamPendingSubtitle> pending,
  ) async {
    final files = <SubtitleFile>[];
    for (final subtitle in pending) {
      var url = subtitle.url;
      final headers = subtitle.headers;
      if (headers != null && headers.isNotEmpty) {
        try {
          url = await _addresses.proxy(url, headers: headers);
        } on Object catch (error) {
          _warn('$id: a subtitle could not be served (${error.runtimeType})');
          continue;
        }
      }
      files.add(
        SubtitleFile(url: url, label: subtitle.lang, lang: subtitle.lang),
      );
    }
    return files;
  }

  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop a call.
    }
  }

  @override
  String toString() => 'CloudStreamProvider($id)';
}
