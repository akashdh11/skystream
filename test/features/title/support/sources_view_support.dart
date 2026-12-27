/// What the tests of the sources panel's view and of its controller share:
/// links with a known place in the order, a panel's maker with what it is
/// given, and tests of links that are answered by hand.
library;

import 'dart:async';
import 'dart:ui' show Locale;

import 'package:dio/dio.dart' show Dio;
import 'package:sky_core/sky_core.dart'
    show Episode, ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, NuvioStream, StremioAddon, StremioStream;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/sources/link_tester.dart' show LinkTest;
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/core/network/link_probe_service.dart';
import 'package:skystream/features/title/application/sources_view.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'sources_fakes.dart';

export 'package:skystream/common/extensions/failure_reason.dart';
export 'package:skystream/common/extensions/link_gatherer.dart';
export 'package:skystream/common/sources/link_tester.dart' show LinkTest;
export 'package:skystream/common/sources/source_link.dart';
export 'package:skystream/common/sources/source_row.dart';
export 'package:skystream/core/network/link_probe_service.dart'
    show LinkTestOutcome, LinkTestResult, linkProbeServiceProvider;
export 'package:skystream/features/title/application/sources_view.dart';
export 'package:skystream/l10n/generated/app_localizations.dart';

export 'sources_fakes.dart';

final AppLocalizations english = lookupAppLocalizations(const Locale('en'));

const stremio = ExtensionSystem.stremio;
const nuvio = ExtensionSystem.nuvio;

/// Another scraper, called [id] in its repository.
ExtensionId nuvioScraper(String id) =>
    ExtensionIds.nuvio('https://repo.test/manifest.json', id);

/// A link of the add-on [by]. The higher its picture, the better its place;
/// links of one height stand by their finder's name, and then as given.
///
/// It plays from an address, unless it is a [torrent], [opens] another app, or
/// has nothing to play at all ([empty]). [release] is what it calls itself.
SourceLink addonLink(
  int id, {
  StremioAddon? by,
  int? height = 1080,
  bool torrent = false,
  bool opens = false,
  bool empty = false,
  String? release,
}) {
  final addon = by ?? addonA;
  return SourceLink.stremio(
    id,
    StremioStream(
      addon: addon.id,
      addonName: addon.name,
      url: torrent || opens || empty ? null : 'https://cdn.test/k3y/$id.mkv',
      infoHash: torrent ? '$id'.padLeft(40, 'a') : null,
      externalUrl: opens ? 'https://app.test/k3y/$id' : null,
      name: height == null ? 'Some link' : '${height}p',
      title: release ?? 'Release $id',
    ),
  );
}

/// A link of the scraper [by], placed as [addonLink]'s are.
SourceLink scraperLink(
  int id, {
  ExtensionId? by,
  String? name,
  int? height = 1080,
  String? url,
}) {
  final scraper = by ?? scraperOne;
  return SourceLink.nuvio(
    id,
    NuvioStream(
      url: url ?? 'https://cdn.test/k3y/$id.mkv',
      title: 'Release $id',
      quality: height == null ? null : '${height}p',
      headers: const {'Cookie': 'session=k3y'},
      scraper: scraper,
      scraperName:
          name ?? (scraper == scraperOne ? 'Scraper One' : 'Scraper Two'),
    ),
  );
}

const testRuns = LinkTest(null);

/// A test that found [outcome], with the picture's [height] and the size.
LinkTest tested(
  LinkTestOutcome outcome, {
  int? status,
  int? height,
  int? bytes,
}) => LinkTest(
  LinkTestResult(outcome, status: status, height: height, bytes: bytes),
);

final testWorks = tested(LinkTestOutcome.works);
final testRefused = tested(LinkTestOutcome.refused, status: 403);

/// An add-on or a scraper that was asked.
LinkFinder finder(
  ExtensionId id,
  String name, {
  LinkFinderState state = LinkFinderState.answered,
  int links = 0,
  ExtensionProblem? problem,
}) => LinkFinder(
  id: id,
  name: name,
  state: state,
  linkCount: links,
  problem: problem,
);

LinkFinder failed(ExtensionId id, String name, ExtensionProblem problem) =>
    finder(id, name, state: LinkFinderState.failed, problem: problem);

/// One open panel: what it has, which a test changes, and its view then.
final class Panel {
  Panel({
    LoadedTitle? title,
    Episode? episode,
    AppLocalizations? l10n,
    this.gaps = const {},
    this.byHand = false,
    bool canSave = false,
    bool onlySaves = false,
  }) : maker = SourcesViewMaker(
         title: title ?? tmdbLoaded(),
         episode: episode,
         l10n: l10n ?? english,
         canSave: canSave,
         onlySaves: onlySaves,
       );

  final SourcesViewMaker maker;

  List<SourceLink> links = const [];
  Map<int, LinkTest> tests = const {};
  Map<ExtensionSystem, LinkGap> gaps;

  /// Whether scrapers are on, which a person can name a title to.
  final bool byHand;

  /// Whether the person has switched all of them off.
  bool areAllOff = false;
  bool gathering = false;
  List<String> ids = const [];

  /// Who was asked; null for whoever gave the links.
  List<LinkFinder>? finders;

  SourcesFilters filters = const SourcesFilters();
  int? held;
  bool? open;
  LinkSave? saving;

  /// The numbers of the links as they were given to the tester.
  List<int> order = const [];

  /// Makes its view, as each frame with something new does.
  SourcesView show() {
    order = [for (final link in maker.rank(gathered, tests, filters)) link.id];
    final view = maker.make(
      tests,
      held: held,
      unavailableOpen: open,
      saving: saving,
      canSearchByHand: byHand,
      areAllOff: () => areAllOff,
    );
    filters = maker.settled();
    return view;
  }

  GatheredLinks get gathered => GatheredLinks(
    links: links,
    finders: finders ?? _givers(),
    ids: ids,
    gaps: gaps,
    isGathering: gathering,
  );

  List<LinkFinder> _givers() {
    final counts = <ExtensionId, int>{};
    final names = <ExtensionId, String>{};
    for (final link in links) {
      counts.update(link.finder, (count) => count + 1, ifAbsent: () => 1);
      names[link.finder] = link.finderName;
    }
    return [
      for (final MapEntry(key: id, value: count) in counts.entries)
        finder(id, names[id]!, links: count),
    ];
  }

  /// Presses the chips called [names], one after the other.
  void press(List<String> names) {
    for (final name in names) {
      final chip = show().filters.singleWhere((chip) => chip.name == name);
      filters = filters.toggle(chip);
    }
  }
}

/// A panel with only one system on.
Panel stremioPanel({LoadedTitle? title, AppLocalizations? l10n}) =>
    Panel(title: title, l10n: l10n, gaps: const {nuvio: LinkGap.noneOn});
Panel nuvioPanel({LoadedTitle? title, AppLocalizations? l10n}) =>
    Panel(title: title, l10n: l10n, gaps: const {stremio: LinkGap.noneOn});

/// The numbers of [view]'s rows, section by section.
Map<String, List<int>> rowsOf(SourcesView view) => {
  for (final section in view.sections)
    section.id: [for (final row in section.rows) row.id],
};

/// The words on [view]'s chips, those that are on in brackets.
List<String> chipsOf(SourcesView view) => [
  for (final chip in view.filters)
    chip.selected ? '[${chip.label}]' : chip.label,
];

/// The row of the link [id].
SourceRow rowOf(SourcesView view, int id) => view.sections
    .expand((section) => section.rows)
    .singleWhere((row) => row.id == id);

/// The English texts, which note each one that has a number in it as it is
/// made.
class CountingEnglish extends AppLocalizationsEn {
  final List<String> built = [];

  String _note(String text) {
    built.add(text);
    return text;
  }

  @override
  String sourcesOfSystem(String system) => _note(super.sourcesOfSystem(system));

  @override
  String sourcesFromAddons(int links, int addons) =>
      _note(super.sourcesFromAddons(links, addons));

  @override
  String sourcesFound(int count) => _note(super.sourcesFound(count));

  @override
  String sourcesCount(int count) => _note(super.sourcesCount(count));

  @override
  String sourcesCountUnavailable(int count, int unavailable) =>
      _note(super.sourcesCountUnavailable(count, unavailable));

  @override
  String sourcesWorking(int count) => _note(super.sourcesWorking(count));

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) =>
      _note(super.sourcesWorkingUnavailable(working, unavailable));

  @override
  String sourcesUnavailable(int count) =>
      _note(super.sourcesUnavailable(count));

  @override
  String sourcesReady(int count) => _note(super.sourcesReady(count));

  @override
  String sourcesBlocked(int status) => _note(super.sourcesBlocked(status));

  @override
  String sourcesNotFound(int status) => _note(super.sourcesNotFound(status));

  @override
  String extensionFailedHttp(String host, String status) =>
      _note(super.extensionFailedHttp(host, status));
}

/// A test of the link at [url] that was asked for under [scope].
final class FakeLinkTest {
  FakeLinkTest(this.url, this.scope);

  final String url;
  final CallScope scope;
  final _answer = Completer<LinkTestResult>();

  bool get isAnswered => _answer.isCompleted;

  void answer(LinkTest test) => _answer.complete(test.result);
}

/// The app's service, with every test answered by hand. One whose scope ends
/// is over, as the app's is.
final class FakeLinkProbe extends LinkProbeService {
  FakeLinkProbe() : super(Dio());

  /// The tests asked for, in their order.
  final asked = <FakeLinkTest>[];

  /// The tests that run.
  List<FakeLinkTest> get running => [
    for (final test in asked)
      if (!test.isAnswered) test,
  ];

  /// The last part of each address asked for, in order.
  List<String> get names => [
    for (final test in asked) test.url.split('/').last,
  ];

  /// The last test of the address that ends in [name].
  FakeLinkTest operator [](String name) =>
      asked.lastWhere((test) => test.url.endsWith('/$name'));

  @override
  Future<LinkTestResult> test(
    String url, {
    Map<String, String>? headers,
    required CallScope scope,
  }) {
    final test = FakeLinkTest(url, scope);
    asked.add(test);
    unawaited(
      scope.whenCancelled.then((_) {
        if (!test.isAnswered) test.answer(tested(LinkTestOutcome.untested));
      }),
    );
    return test._answer.future;
  }
}
