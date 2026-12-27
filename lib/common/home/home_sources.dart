/// Home's sources (plan 3D, Ruling 3D-12, with Ruling 3D-29's stop): the seam
/// Home's feed and a section's own grid read the runtimes' homes through.
/// SkyStream's home, cut in its worker, comes as one answer; CloudStream's
/// sections come as they land, an answer a request, resumable at a request.
/// Each title is a [BrowseItem] whose target is a `ProviderTitle`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, listEquals, setEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        MultimediaItem,
        ProviderTitle,
        redactAddresses,
        sectionNameOf;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CloudStreamHomeSection,
        CloudStreamProvider,
        CloudStreamProviderId,
        CloudStreamRuntime,
        ExtensionCancelled,
        SkyStreamProvider,
        SkyStreamRuntime,
        homeFeedTitleOf,
        kHomeFeedMaxItems,
        kHomeFeedMaxSections,
        kHomeFeedMaxTitleUnits;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart'
    show RowShape, shapeTitleOf;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/home/home_feed.dart' show HomeSection;
import 'package:skystream/common/home/home_providers.dart' show HomeProvider;
import 'package:skystream/common/home/section_paging.dart';

part 'home_sources.g.dart';

/// What one request of a provider's home answered, as [HomeSources.sections]
/// gives it.
///
/// A hand-written value (Ruling 2J-11): equal by request, sections and
/// skipped names, its sections one by one and its skipped names as a set.
/// Its [toString] holds its request, each section's key and count, and the
/// skipped names, any address in a key or a name cut to its host.
@immutable
final class HomeAnswer {
  const HomeAnswer(this.request, this.sections, {this.skipped = const {}});

  /// The request that answered it, from 0 in the provider's order:
  /// SkyStream's is 0, CloudStream's its part's.
  final int request;

  /// Its sections, in the provider's order.
  final List<HomeSection> sections;

  /// The names of the sections of this request that Home's sources left out
  /// for holding no title with an address (Ruling 3D-31(b)). The walk named
  /// them, so a later section of the same name took another: a resumed walk
  /// takes them as [HomeSources.sections]' `skipped`, apart from the keys, so
  /// that it names the rest as a whole walk does and stops where it stops
  /// (Ruling 3D-33(a)).
  final Set<String> skipped;

  @override
  bool operator ==(Object other) =>
      other is HomeAnswer &&
      other.request == request &&
      listEquals(other.sections, sections) &&
      setEquals(other.skipped, skipped);

  @override
  int get hashCode => Object.hash(
    request,
    Object.hashAll(sections),
    Object.hashAllUnordered(skipped),
  );

  @override
  String toString() {
    final named = [
      for (final section in sections)
        '${redactAddresses(section.key)} (${section.items.length})',
    ];
    final left = [for (final name in skipped) redactAddresses(name)];
    return 'HomeAnswer($request, [${named.join(', ')}]'
        '${left.isEmpty ? '' : ', skipped [${left.join(', ')}]'})';
  }
}

/// What Home asks of the runtimes' homes. A test replaces it.
abstract interface class HomeSources {
  /// [provider]'s home, under [scope] at [priority], as answers: a ready
  /// SkyStream or CloudStream entry of the Home-providers view.
  ///
  /// - **SkyStream:** its home, cut in its worker (`getHomeFeed`), as one
  ///   answer of request 0. It lands whole or not at all, so [from], [taken]
  ///   and [skipped] are CloudStream's alone: a resumed fetch asks again
  ///   whole.
  /// - **CloudStream:** each part of its sections (`homeSections`) as an
  ///   answer of the part's request, once it and every request before it
  ///   have settled. From request [from] on, its sections named against
  ///   [taken], the keys given before [from], and [skipped], the names the
  ///   answers before [from] skipped (Ruling 3D-33(a)): the walk named both,
  ///   so a later section of either name takes another.
  /// - **The cut:** in each section, a title with a blank address is left
  ///   out first, then the first [kHomeFeedMaxItems] are kept, each title's
  ///   text cut to [kHomeFeedMaxTitleUnits] UTF-16 units (Ruling 3D-42(c)),
  ///   its addresses and the section's name whole; a section left with none
  ///   is left out, its name in its answer's [HomeAnswer.skipped], since the
  ///   walk named it (Ruling 3D-31(b)). The home stops at its
  ///   [kHomeFeedMaxSections]th section, [taken]'s counted among them and
  ///   [skipped]'s not, since no section of theirs was given, and closes, its
  ///   calls still running cancelled. An answer left with no section is not
  ///   given. Each section is live.
  /// - **Its shape:** a CloudStream section that its extension marked as one of
  ///   wide pictures has it ([HomeSection.shape]). Any other has none yet: its
  ///   first picture tells.
  /// - **A resumed walk** names its sections as a whole walk does, and stops
  ///   at the same section, when [taken] holds the keys of the answers before
  ///   [from], and [skipped] their skipped names.
  /// - **The end:** a close, or a failure after the answers that came: a
  ///   failure after one or more answers is a section's (CloudStream's
  ///   partial-failure signal), and one with none the home's. A provider its
  ///   runtime no longer serves fails `ExtensionCancelled`; every other
  ///   failure is the runtime's, as it typed it.
  /// - **Its scope:** its calls run under a child of [scope], which it
  ///   cancels when it ends: at the cut, or when its listener stops
  ///   listening, it first stops listening to the runtime's walk, which
  ///   cancels the calls still running with no failure. It never cancels
  ///   [scope].
  ///
  /// A caller's mistake throws at the call: a negative [from] a [RangeError],
  /// and a provider that is no SkyStream or CloudStream one, which Home's
  /// view never lists, an [ArgumentError]. Nothing else does: a runtime that
  /// can't be read fails the home in the stream.
  Stream<HomeAnswer> sections(
    HomeProvider provider, {
    required CallScope scope,
    required CallPriority priority,
    int from = 0,
    Set<String> taken = const {},
    Set<String> skipped = const {},
  });

  /// [provider]'s section [key], for its own grid (a View all), at
  /// [priority], `onScreen` unless given (plan 3E, M9): its titles with an
  /// address, or null when the provider lists no such section.
  ///
  /// - **The key:** a section's name and [key] are compared with every
  ///   leading U+FEFF taken off both ([sectionNameOf]; plan 3E, Ruling 3E-16,
  ///   M6), since a location drops one: a View all restored from its
  ///   location still finds a section whose name has the mark.
  /// - **SkyStream:** the section read in its worker
  ///   (`SkyStreamProvider.getHomeSection`, Ruling 3E-17), so no other
  ///   section crosses to this isolate: its first `kHomeSectionMaxItems`
  ///   (1,000) titles with an address.
  /// - **CloudStream:** [page] of it, from 1, with where it goes on: by one call
  ///   (`homePage`) to the [request] that is known to give it, or to the one
  ///   that the provider names so. Where neither has it, as for a row whose name
  ///   is its answer's own, its sections (`homeSections`) until [key] comes; it
  ///   then stops listening, which cancels the calls still running.
  ///
  /// A later page of a SkyStream section, which has none, is an empty last one.
  ///
  /// Each title's text is cut as the feed cuts it (`homeItemOf`). It fails as
  /// [sections] fails, a section that failed before [key] came among it. Its
  /// calls run under a child of [scope], which it cancels once done; it never
  /// cancels [scope].
  Future<HomeSectionPage?> section(
    HomeProvider provider,
    String key, {
    int page = 1,
    int? request,
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  });
}

/// [HomeSources] over the app's runtimes, each read at each call, so a
/// runtime built again is the one asked.
///
/// - **SkyStream:** the namespace's provider, the plugin's base provider's or
///   its sub-provider's. Each title is `ProviderTitle(plugin, address,
///   provider: subId, name: title)`.
/// - **CloudStream:** `provider(id)`. Each title is `ProviderTitle(plugin,
///   address, provider: info.name, name: title)`.
///
/// Each call is the runtime's own, on its lane, at the priority asked:
/// nothing adds a lane, or wraps a call in `runAll` (rule 11).
///
/// A runtime that can't be read, as when its provider's build threw, fails
/// the home with the read's error: in [sections]' stream, never at the call
/// (the final review's M1), and in [section]'s future.
final class AppHomeSources implements HomeSources {
  /// Sources over the runtimes [skyStream] and [cloudStream] give, each read
  /// at each call.
  AppHomeSources({
    required SkyStreamRuntime Function() skyStream,
    required CloudStreamRuntime Function() cloudStream,
  }) : _skyStream = skyStream,
       _cloudStream = cloudStream;

  final SkyStreamRuntime Function() _skyStream;
  final CloudStreamRuntime Function() _cloudStream;

  @override
  Stream<HomeAnswer> sections(
    HomeProvider provider, {
    required CallScope scope,
    required CallPriority priority,
    int from = 0,
    Set<String> taken = const {},
    Set<String> skipped = const {},
  }) {
    RangeError.checkNotNegative(from, 'from');
    final plugin = provider.plugin;
    switch (plugin.system) {
      case ExtensionSystem.skystream:
        final SkyStreamProvider? found;
        try {
          found = _skyStreamProviderOf(provider);
        } on Object catch (error, stack) {
          // Its runtime can't be read: the home's failure, in the stream.
          return Stream.error(error, stack);
        }
        if (found == null) return Stream.error(ExtensionCancelled(plugin));
        final served = found;
        return _answers(
          scope,
          counted: 0,
          walk: (child) =>
              Stream.fromFuture(
                served.getHomeFeed(scope: child, priority: priority),
              ).map(
                (home) => (
                  request: 0,
                  sections: [
                    for (final MapEntry(:key, :value) in home.entries)
                      (name: key, items: value, wide: false, hasNext: null),
                  ],
                ),
              ),
          itemOf: (item) =>
              homeItemOf(item, plugin: plugin, provider: provider.provider),
        );
      case ExtensionSystem.cloudstream:
        final CloudStreamProvider? found;
        try {
          found = _cloudStreamProviderOf(provider);
        } on Object catch (error, stack) {
          // Its runtime can't be read: the home's failure, in the stream.
          return Stream.error(error, stack);
        }
        if (found == null) return Stream.error(ExtensionCancelled(plugin));
        final served = found;
        // The walk names its sections against the keys and the skipped names
        // alike; only the keys count toward the cut (Ruling 3D-33(a)).
        final named = {...taken, ...skipped};
        return _answers(
          scope,
          counted: taken.length,
          walk: (child) => served
              .homeSections(
                scope: child,
                priority: priority,
                from: from,
                taken: named,
              )
              .map(
                (part) => (
                  request: part.request,
                  sections: [
                    for (final section in part.sections)
                      (
                        name: section.name,
                        items: section.items,
                        wide: section.widePictures,
                        hasNext: section.hasNext,
                      ),
                  ],
                ),
              ),
          itemOf: (item) => homeItemOf(
            item,
            plugin: served.plugin,
            provider: served.info.name,
          ),
        );
      case ExtensionSystem.stremio || ExtensionSystem.nuvio:
        throw _noHome(provider);
    }
  }

  @override
  Future<HomeSectionPage?> section(
    HomeProvider provider,
    String key, {
    int page = 1,
    int? request,
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final plugin = provider.plugin;
    final wanted = sectionNameOf(key);
    switch (plugin.system) {
      case ExtensionSystem.skystream:
        final served = _skyStreamProviderOf(provider);
        if (served == null) throw ExtensionCancelled(plugin);
        if (page > 1) return const HomeSectionPage([]);
        final child = CallScope(parent: scope);
        try {
          // The worker finds the section by the same rule, and cuts it.
          final items = await served.getHomeSection(
            wanted,
            scope: child,
            priority: priority,
          );
          if (items == null) return null;
          return HomeSectionPage(
            _wholeItems(
              items,
              (item) =>
                  homeItemOf(item, plugin: plugin, provider: provider.provider),
            ),
          );
        } finally {
          child.cancel();
        }
      case ExtensionSystem.cloudstream:
        final served = _cloudStreamProviderOf(provider);
        if (served == null) throw ExtensionCancelled(plugin);
        final child = CallScope(parent: scope);
        HomeSectionPage pageOf(CloudStreamHomeSection section, int request) =>
            HomeSectionPage(
              _wholeItems(
                section.items,
                (item) => homeItemOf(
                  item,
                  plugin: served.plugin,
                  provider: served.info.name,
                ),
              ),
              paging: (request: request, hasNext: section.hasNext),
            );
        // [page] by one call to [request], or null where its answer hasn't the
        // section: found by its name alone, since one that has ended is left out
        // of an answer that goes on for others.
        Future<HomeSectionPage?> ask(int request) async {
          final sections = await served.homePage(
            request: request,
            page: page,
            scope: child,
            priority: priority,
          );
          CloudStreamHomeSection? found;
          for (final section in sections) {
            final name = sectionNameOf(section.name);
            if (name == wanted) return pageOf(section, request);
            // The walk calls a name that another request has given already
            // "Popular (2)".
            if (_isNumbered(wanted, name)) found = section;
          }
          return found == null ? null : pageOf(found, request);
        }

        try {
          if (request != null) {
            final asked = await ask(request);
            if (asked != null || page > 1) return asked;
          } else {
            final named = served.info.sections.indexWhere(
              (name) => sectionNameOf(name) == wanted,
            );
            if (named >= 0) {
              final asked = await ask(named);
              if (asked != null) return asked;
            }
          }
          // Leaving the loop stops listening, which ends the walk and cancels its
          // calls still running, with no failure: a later page would wait behind
          // them.
          int? from;
          walk:
          await for (final part in served.homeSections(
            scope: child,
            priority: priority,
          )) {
            for (final section in part.sections) {
              if (sectionNameOf(section.name) != wanted) continue;
              if (page == 1) return pageOf(section, part.request);
              from = part.request;
              break walk;
            }
          }
          return from == null ? null : await ask(from);
        } finally {
          child.cancel();
        }
      case ExtensionSystem.stremio || ExtensionSystem.nuvio:
        throw _noHome(provider);
    }
  }

  /// Whether [key] is [name] with the number that tells it from an earlier one.
  static bool _isNumbered(String key, String name) =>
      key.startsWith('$name (') &&
      RegExp(r'^\d+\)$').hasMatch(key.substring(name.length + 2));

  /// The SkyStream provider of [provider]'s namespace, or null when its
  /// runtime serves none.
  SkyStreamProvider? _skyStreamProviderOf(HomeProvider provider) {
    final packageName = provider.plugin.id;
    final subId = provider.provider;
    return _skyStream().provider(
      subId == null
          ? SkyStreamRuntime.baseNamespaceOf(packageName)
          : SkyStreamRuntime.subNamespaceOf(packageName, subId),
    );
  }

  /// The CloudStream provider [provider] names, or null when its runtime
  /// serves none: a plugin-wide entry names none.
  CloudStreamProvider? _cloudStreamProviderOf(HomeProvider provider) {
    final name = provider.provider;
    return name == null
        ? null
        : _cloudStream().provider(
            CloudStreamProviderId.format(provider.plugin, name),
          );
  }
}

/// What one request of a home answered, as the runtimes give it: its
/// sections' names and titles, in order, each with whether its extension said
/// that its pictures are wide, and that a page follows (null for one that has no
/// pages).
typedef _Part = ({
  int request,
  List<({String name, List<MultimediaItem> items, bool wide, bool? hasNext})>
  sections,
});

/// The answers of the parts [walk] gives under a child of [scope], made
/// from its listen, cut as [HomeSources.sections] says, with [counted]
/// sections counted already; each title made by [itemOf].
///
/// It stops at the cut by cancelling its subscription to [walk], which ends
/// the walk and cancels its calls still running with no failure; and when
/// its own listener stops listening, the same way. Its child is cancelled
/// after, which is then harmless; a scope is never cancelled while its walk
/// is still listened to (Ruling 3D-29).
Stream<HomeAnswer> _answers(
  CallScope scope, {
  required int counted,
  required Stream<_Part> Function(CallScope child) walk,
  required BrowseItem Function(MultimediaItem item) itemOf,
}) {
  late final StreamController<HomeAnswer> answers;
  StreamSubscription<_Part>? parts;
  CallScope? child;
  var count = counted;

  // Stops listening to the walk, then cancels its child.
  void stop() {
    final listened = parts;
    parts = null;
    if (listened != null) unawaited(listened.cancel());
    child?.cancel();
  }

  void onPart(_Part part) {
    final sections = <HomeSection>[];
    final skipped = <String>{};
    for (final (:name, :items, :wide, :hasNext) in part.sections) {
      final kept = _cutItems(items, itemOf);
      if (kept.isEmpty) {
        // Named by the walk all the same: a resumed walk must take its name.
        skipped.add(name);
        continue;
      }
      sections.add(
        HomeSection(
          name,
          kept,
          live: true,
          // An extension that says nothing hasn't said "posters": most never set
          // the mark, so its pictures tell.
          shape: wide ? RowShape.wide : null,
          judgedBy: wide ? shapeTitleOf(kept)?.posterUrl : null,
          paging: hasNext == null
              ? null
              : (request: part.request, hasNext: hasNext),
        ),
      );
      if (++count == kHomeFeedMaxSections) break;
    }
    if (sections.isNotEmpty) {
      answers.add(
        HomeAnswer(
          part.request,
          List.unmodifiable(sections),
          skipped: Set.unmodifiable(skipped),
        ),
      );
    }
    if (count >= kHomeFeedMaxSections) {
      stop();
      unawaited(answers.close());
    }
  }

  answers = StreamController<HomeAnswer>(
    onListen: () {
      if (count >= kHomeFeedMaxSections) {
        // The cut has come already: nothing to ask.
        unawaited(answers.close());
        return;
      }
      final walkScope = child = CallScope(parent: scope);
      try {
        parts = walk(walkScope).listen(
          onPart,
          onError: answers.addError,
          onDone: () {
            stop();
            unawaited(answers.close());
          },
        );
      } on Object catch (error, stack) {
        stop();
        answers
          ..addError(error, stack)
          ..close().ignore();
      }
    },
    onCancel: stop,
  );
  return answers.stream;
}

/// [items] as a section of Home's feed holds them: a title with a blank
/// address left out first, then the first [kHomeFeedMaxItems] kept, each
/// made by [itemOf].
List<BrowseItem> _cutItems(
  List<MultimediaItem> items,
  BrowseItem Function(MultimediaItem item) itemOf,
) {
  final kept = <BrowseItem>[];
  for (final item in items) {
    if (item.url.trim().isEmpty) continue;
    kept.add(itemOf(item));
    if (kept.length == kHomeFeedMaxItems) break;
  }
  return List.unmodifiable(kept);
}

/// [items] as a section's own grid holds them: every title with an address,
/// each made by [itemOf].
List<BrowseItem> _wholeItems(
  List<MultimediaItem> items,
  BrowseItem Function(MultimediaItem item) itemOf,
) => List.unmodifiable([
  for (final item in items)
    if (item.url.trim().isNotEmpty) itemOf(item),
]);

/// What a Stremio add-on or a Nuvio scraper asked for a home throws: Home's
/// view lists neither (D4).
ArgumentError _noHome(HomeProvider provider) => ArgumentError.value(
  provider,
  'provider',
  'Home lists no Stremio add-on and no Nuvio scraper',
);

/// [item], a title of [plugin]'s [provider] (a SkyStream sub-provider's id,
/// or a CloudStream provider's name; null for a SkyStream plugin's base
/// provider), as Home shows it: its title cut to [kHomeFeedMaxTitleUnits]
/// UTF-16 units ([homeFeedTitleOf]; Ruling 3D-42(c)), so CloudStream's
/// titles are cut as SkyStream's worker cuts its own; its target
/// `ProviderTitle(plugin, item.url, provider: provider, name: <the cut
/// title>)`; its art and their headers as the plugin sent them, every
/// address whole; its type, year and score. A blank poster, backdrop
/// (`bannerUrl`) or logo is none, and empty headers are none.
BrowseItem homeItemOf(
  MultimediaItem item, {
  required ExtensionId plugin,
  String? provider,
}) {
  final headers = item.headers;
  final title = homeFeedTitleOf(item.title);
  return BrowseItem(
    title: title,
    target: ProviderTitle(plugin, item.url, provider: provider, name: title),
    posterUrl: _artOf(item.posterUrl),
    backdropUrl: _artOf(item.bannerUrl),
    logoUrl: _artOf(item.logoUrl),
    artHeaders: headers == null || headers.isEmpty
        ? null
        : Map.unmodifiable(headers),
    type: item.contentType,
    year: item.year,
    score: item.score,
  );
}

/// [address], or null when it is missing or blank.
String? _artOf(String? address) =>
    address == null || address.trim().isEmpty ? null : address;

/// Home's sources (Ruling 3D-12): [AppHomeSources] over the runtimes, read at
/// each call. The feed and a section's own grid read it; a test replaces it.
@Riverpod(keepAlive: true)
HomeSources homeSources(Ref ref) => AppHomeSources(
  skyStream: () => ref.read(skyStreamRuntimeProvider),
  cloudStream: () => ref.read(cloudStreamRuntimeProvider),
);
