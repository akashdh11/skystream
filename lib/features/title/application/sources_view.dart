/// Everything the sources panel shows, worked out as data (phase 4, 4A-6), so
/// that the panel only draws it.
///
/// Plain Dart: no widget, no provider, no clock.
library;

import 'package:flutter/foundation.dart'
    show immutable, listEquals, mapEquals, visibleForTesting;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaItem,
        StreamResult,
        cleanForLog,
        redactAddresses;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart' show HeightOrder;
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/common/downloads/link_problem.dart' show problemOf;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;
import 'package:skystream/common/extensions/failure_reason.dart'
    show ExtensionProblem;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show GatheredLinks, LinkFinder, LinkFinderState, LinkGap;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show AniListOrigin, LoadedTitle;
import 'package:skystream/common/l10n/anilist_no_sources_text.dart';
import 'package:skystream/common/l10n/app_texts.dart' show englishTexts;
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/l10n/extension_system_name.dart';
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/search/search_fold.dart';
import 'package:skystream/common/sources/link_tester.dart' show LinkTest;
import 'package:skystream/common/sources/source_filter_strip.dart'
    show SourceFilter;
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/core/network/link_probe_service.dart'
    show LinkTestOutcome, LinkTestResult;
import 'package:skystream/features/title/application/sources_by_hand.dart'
    show NuvioAim;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What an open sources panel shows. [SourcesViewMaker] makes it.
///
/// A part that hasn't changed since the last view is the same object, so what
/// selects it isn't built again. It holds no address: one can hold a person's
/// key.
@immutable
final class SourcesView {
  const SourcesView({
    required this.title,
    this.status = const SourcesStatus(),
    this.filters = const [],
    this.canSearch = false,
    this.isSearching = false,
    this.canSearchByHand = false,
    this.aim,
    this.names = const [],
    this.checks = const SourcesSiteChecks(),
    this.sections = const [],
    this.isWaiting = false,
    this.empty,
    this.details = const SourcesDetails(),
  });

  /// What the panel is called: "Stremio Sources" with only that system on,
  /// "Sources" with both on or neither.
  final String title;

  final SourcesStatus status;

  /// The chips that narrow the list, in their order.
  final List<SourceFilter> filters;

  /// Whether there is anything to search, and whether the search is open.
  final bool canSearch, isSearching;

  /// Whether a person can say which title Nuvio's scrapers are asked for: one
  /// of them is on.
  final bool canSearchByHand;

  /// The title they are asked for by hand; null for the panel's own.
  final NuvioAim? aim;

  /// While the search is open, what fills it with a press: the add-ons that
  /// gave links and the providers inside them, each once, A to Z. The one that
  /// is searched for is on.
  final List<SourceFilter> names;

  /// The sites that hold links back until they have checked who asks.
  final SourcesSiteChecks checks;

  /// The links, for a `SourceList`.
  final List<SourceSection> sections;

  /// Whether links may still come. A `SourceList` that has none yet shows
  /// still cards while they may.
  final bool isWaiting;

  /// Why there is nothing to show; null while something is shown, or may still
  /// come.
  final SourcesEmpty? empty;

  final SourcesDetails details;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SourcesView &&
          other.title == title &&
          other.status == status &&
          listEquals(other.filters, filters) &&
          other.canSearch == canSearch &&
          other.isSearching == isSearching &&
          other.canSearchByHand == canSearchByHand &&
          other.aim == aim &&
          listEquals(other.names, names) &&
          other.checks == checks &&
          listEquals(other.sections, sections) &&
          other.isWaiting == isWaiting &&
          other.empty == empty &&
          other.details == details;

  @override
  int get hashCode => Object.hash(
    title,
    status,
    Object.hashAll(filters),
    canSearch,
    isSearching,
    canSearchByHand,
    aim,
    Object.hashAll(names),
    checks,
    Object.hashAll(sections),
    isWaiting,
    empty,
    details,
  );

  @override
  String toString() =>
      'SourcesView($title, $status, ${sections.join(', ')}'
      '${empty == null ? '' : ', $empty'})';
}

/// The sites that hold links back until they have checked who asks, for the
/// app's one box of them (`SiteChecksBox`).
@immutable
final class SourcesSiteChecks {
  const SourcesSiteChecks({
    this.rows = const [],
    this.isOpen = false,
    this.names = const {},
  });

  /// A row a site; none while no finder has met a check.
  final List<SearchCheck> rows;

  /// Whether the person looks at each site.
  final bool isOpen;

  /// What the finders that the rows name are called, by the ids of their lines
  /// in Details.
  final Map<String, String> names;

  @override
  bool operator ==(Object other) =>
      other is SourcesSiteChecks &&
      listEquals(other.rows, rows) &&
      other.isOpen == isOpen &&
      mapEquals(other.names, names);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(rows), isOpen, Object.hashAll(names.keys));
}

/// How far the gathering is, and once it is over, what came of it.
@immutable
final class SourcesStatus {
  const SourcesStatus({this.text, this.isGathering = false, this.share});

  /// Null when nobody could be asked.
  final String? text;

  /// Whether an answer is still to come: a bar shows it.
  final bool isGathering;

  /// How much of the bar is full, from 0 to 1. Null for a bar without an end:
  /// nobody is named yet, or whoever is named is over and a system has yet to
  /// name its own.
  final double? share;

  @override
  bool operator ==(Object other) =>
      other is SourcesStatus &&
      other.text == text &&
      other.isGathering == isGathering &&
      other.share == share;

  @override
  int get hashCode => Object.hash(text, isGathering, share);

  @override
  String toString() => 'SourcesStatus($text, share: $share)';
}

/// Why a panel has nothing to show.
enum SourcesEmptyCause {
  /// Links were found, and the chips and the search hide them all.
  filtered,

  /// The title has no id anyone can be asked by, or one that needs a TMDB key
  /// and there is none.
  noId,

  /// No add-on and no scraper is on.
  noneOn,

  /// Whoever is on has no links for titles of this kind.
  notHandled,

  /// Everyone answered, and has none.
  nothingFound,

  /// Some failed, or all, and the others have none.
  failed,

  /// Links were found, and none of them can be saved: in a panel that saves.
  noneToSave,
}

/// What a person can do about it.
enum SourcesOffer {
  /// Open Extensions.
  extensions,

  /// Ask everyone again: `SourcesViewController.refresh`.
  retry,

  /// Take every chip off and empty the search:
  /// `SourcesViewController.clearFilters`.
  clearFilters,

  /// "Why?": open Details.
  why,

  /// Say which title Nuvio's scrapers are asked for:
  /// `SourcesViewController.searchByHand`.
  byHand,

  /// Close the panel.
  close,
}

/// What stands where the links would be, when there are none to show and none
/// to come.
@immutable
final class SourcesEmpty {
  const SourcesEmpty(
    this.cause,
    this.text, [
    this.offers = const [],
    this.hint,
  ]);

  final SourcesEmptyCause cause;
  final String text;

  /// What helps, where [text] says only what is so.
  final String? hint;

  /// The buttons under it, the first one first.
  final List<SourcesOffer> offers;

  @override
  bool operator ==(Object other) =>
      other is SourcesEmpty &&
      other.cause == cause &&
      other.text == text &&
      other.hint == hint &&
      listEquals(other.offers, offers);

  @override
  int get hashCode => Object.hash(cause, text, hint, Object.hashAll(offers));

  @override
  String toString() => redactAddresses(
    'SourcesEmpty(${cause.name}, "$text", '
    '${hint == null ? '' : '"$hint", '}$offers)',
  );
}

/// What the panel's Details say.
@immutable
final class SourcesDetails {
  const SourcesDetails({
    this.asked = '',
    this.finders = const [],
    this.ids = const [],
    this.linkCount = 0,
    this.gaps = const {},
  });

  /// What links were asked for: the title, its year and its episode.
  final String asked;

  /// Everyone who was asked, a line each, Stremio's add-ons first, and each
  /// system that is on and asked nobody.
  final List<SourcesFinder> finders;

  /// The ids they were asked by. Of one that isn't known to everybody only its
  /// kind: an add-on's own can hold an address with a login in it.
  final List<String> ids;

  /// How many links there are, whatever the filters.
  final int linkCount;

  /// Why a system asked nobody.
  final Map<ExtensionSystem, LinkGap> gaps;

  /// What Copy puts on the clipboard, for whoever looks into it: in English,
  /// and with no link's address, no header and no key. An address in a name is
  /// cut to its host ([redactAddresses]), and the rest is cleaned as in every
  /// report that leaves the app ([cleanForLog]).
  String get report {
    final english = englishTexts;
    final asked = [
      for (final finder in finders)
        if (finder.wasAsked) finder,
    ];
    final answered = asked
        .where((finder) => finder.state != LinkFinderState.waiting)
        .length;
    final lines = [
      'SkyStream sources',
      this.asked,
      'Asked by: ${ids.isEmpty ? 'nothing' : ids.join(', ')}',
      '${english.sourcesCount(linkCount)}, '
          '$answered of ${asked.length} answered',
      for (final finder in asked)
        '- ${finder.name} (${extensionSystemName(english, finder.system)}): '
            '${_answerText(english, finder.state, finder.linkCount, finder.problem)}',
      for (final MapEntry(key: system, value: gap) in gaps.entries)
        // One that stopped has a line among those that were asked.
        if (gap != LinkGap.stopped)
          '- ${extensionSystemName(english, system)}: ${gap.name}',
    ];
    return cleanForLog(redactAddresses(lines.join('\n')));
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SourcesDetails &&
          other.asked == asked &&
          listEquals(other.finders, finders) &&
          listEquals(other.ids, ids) &&
          other.linkCount == linkCount &&
          mapEquals(other.gaps, gaps);

  @override
  int get hashCode => Object.hash(
    asked,
    Object.hashAll(finders),
    Object.hashAll(ids),
    linkCount,
  );

  @override
  String toString() => 'SourcesDetails(${finders.length} finders)';
}

/// One line of Details: an add-on or a scraper, and what became of asking it,
/// or a whole system, and why nobody of it was asked.
@immutable
final class SourcesFinder {
  const SourcesFinder({
    required this.id,
    required this.name,
    required this.system,
    required this.state,
    required this.text,
    this.linkCount = 0,
    this.problem,
    this.wasAsked = true,
  });

  /// Its key among the lines, which its stop is named by: never an add-on's
  /// address, which can hold a person's key.
  final String id;

  final String name;
  final ExtensionSystem system;
  final LinkFinderState state;

  /// "9 sources", "Waiting…", or what kept it from answering.
  final String text;

  /// How many of the links are its own.
  final int linkCount;

  /// What kept it from answering.
  final ExtensionProblem? problem;

  /// False for a system that is on, and had nobody to ask or nothing to ask by.
  final bool wasAsked;

  /// Whether it lost its password: until somebody enters it again, asking again
  /// fails too.
  bool get hasLostPassword => problem == ExtensionProblem.passwordLost;

  /// Whether it has a Retry: `SourcesViewController.retry`.
  bool get canRetry => state == LinkFinderState.failed && !hasLostPassword;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SourcesFinder &&
          other.id == id &&
          other.name == name &&
          other.system == system &&
          other.state == state &&
          other.text == text &&
          other.linkCount == linkCount &&
          other.problem == problem &&
          other.wasAsked == wasAsked;

  @override
  int get hashCode =>
      Object.hash(id, name, system, state, text, linkCount, problem, wasAsked);

  @override
  String toString() => 'SourcesFinder($id, ${state.name}, $linkCount links)';
}

/// What the list is narrowed to: the names of the chips that are on, and what
/// is searched for.
///
/// A name stays while its chip is away, as one can be between a refresh and
/// the last answer, and counts again once the chip is back. After the last
/// answer a name without a chip is forgotten ([SourcesViewMaker.settled]).
@immutable
final class SourcesFilters {
  const SourcesFilters() : this._(const {}, null);
  const SourcesFilters._(this._on, this.search, [this._words = const []]);

  static final _blanks = RegExp(r'\s+');

  final Set<String> _on;

  /// What is searched for, as it was typed; null while the search is closed.
  final String? search;

  /// Its words, as they are compared.
  final List<String> _words;

  /// These, searching for [text]; null closes the search. A link is found when
  /// all the words are in it, each in any place and as a part of any word.
  SourcesFilters searching(String? text) => text == search
      ? this
      : SourcesFilters._(_on, text, [
          for (final word in foldForSearch(text ?? '').split(_blanks))
            if (word.isNotEmpty) word,
        ]);

  /// None of these. An open search stays open, with nothing in it.
  SourcesFilters get cleared =>
      const SourcesFilters().searching(search == null ? null : '');

  /// Whether the chip called [name] is on.
  bool isOn(String name) => _on.contains(name);

  /// These after a press of [chip]: one kind of link at a time, and any of the
  /// others at once.
  SourcesFilters toggle(SourceFilter chip) {
    final name = chip.name;
    return SourcesFilters._(
      {
        for (final other in _on)
          if (other != name && !(_isKind(name) && _isKind(other))) other,
        if (name != _allKinds && !_on.contains(name)) name,
      },
      search,
      _words,
    );
  }

  /// These without the names that no chip of [chips] has.
  SourcesFilters _among(List<SourceFilter> chips) {
    final names = {for (final chip in chips) chip.name};
    return names.containsAll(_on)
        ? this
        : SourcesFilters._(_on.intersection(names), search, _words);
  }

  static bool _isKind(String name) =>
      name == _allKinds || _Kind.values.any((kind) => kind.name == name);
}

/// The names of the chips that stand for no kind and no scraper.
const _atLeast1080 = '1080p';
const _testedOnly = 'tested';
const _allKinds = 'all';

/// The kinds of link a list can be narrowed to, by the names and in the order
/// of their chips.
enum _Kind {
  direct,
  torrent,
  app;

  /// [link]'s; null for one that has nothing to play or to open.
  static _Kind? of(SourceLink link) => link.opensApp
      ? app
      : link.isTorrent
      ? torrent
      : link.address.isEmpty
      ? null
      : direct;
}

/// What a press of a link gives, or of Play on a title whose add-on has links of
/// its own.
@immutable
final class SourcesPick {
  const SourcesPick(
    this.picked,
    this.links, {
    this.direct,
    this.isPressed = true,
  });

  /// The link that plays.
  final SourceLink picked;

  /// Whether a person pressed that very link. False where Play took the first.
  final bool isPressed;

  /// What the player gets (4A-R10): [picked] first, then the others that were
  /// shown, in that order, those that failed their test last. Empty when
  /// [picked] is no link to play here: it opens another app
  /// ([SourceLink.opensApp]), or has no address.
  final List<SourceLink> links;

  /// What debrid has for [picked], a torrent: it plays first, and the torrent
  /// right after it, to fall back on. Null without debrid.
  final StreamResult? direct;

  /// This pick with [direct].
  SourcesPick through(StreamResult? direct) =>
      SourcesPick(picked, links, direct: direct, isPressed: isPressed);

  @override
  String toString() =>
      redactAddresses('SourcesPick($picked, ${links.length} links)');
}

/// A link that is being saved, and what its row shows of that.
typedef LinkSave = ({SourceLink link, SourceDownload shows});

/// The sections of the list, by their ids and in their order.
enum _Group { top, ready, unavailable }

/// Whom a text is about.
enum _Whom {
  addons,
  scrapers,
  both;

  static _Whom of(Iterable<ExtensionSystem> systems) =>
      switch (systems.toSet().toList()) {
        [ExtensionSystem.stremio] => addons,
        [ExtensionSystem.nuvio] => scrapers,
        _ => both,
      };
}

/// That nobody of [systems], who are on, has sources for this kind of title.
String notHandledText(
  AppLocalizations l10n,
  Iterable<ExtensionSystem> systems,
) => switch (_Whom.of(systems)) {
  _Whom.addons => l10n.sourcesEmptyNotHandledAddons,
  _Whom.scrapers => l10n.sourcesEmptyNotHandledScrapers,
  _Whom.both => l10n.sourcesEmptyNotHandledBoth,
};

/// Makes the views of one open panel, one after the other: [rank] the links,
/// have them tested in that order, then [make] the view.
///
/// It keeps what the last view was made of, so the next one costs what has
/// changed since: links are ranked when one came or went or its test gave it
/// other points, and a row or a text is made when something in it is new. No
/// text of a link is read here.
final class SourcesViewMaker {
  /// For the links to [title], or to its [episode], in [l10n]'s words.
  ///
  /// With [canSave] each row has the button that saves its link, or says there
  /// why it can't be. With [onlySaves] they are for that alone: only those that
  /// can be are shown, without a button of their own, and the others counted.
  /// Which can be is asked once of each link, and no site for it ([problemOf]).
  SourcesViewMaker({
    required LoadedTitle title,
    Episode? episode,
    required AppLocalizations l10n,
    this._canSave = false,
    this._onlySaves = false,
  }) : _title = title,
       _asked = [
         title.item.title,
         if (title.item.year case final year?) '($year)',
         if (episode != null) 'S${episode.season} E${episode.episode}',
       ].join(' '),
       _l10n = l10n;

  static const _systems = [ExtensionSystem.stremio, ExtensionSystem.nuvio];

  final LoadedTitle _title;
  final String _asked;
  final AppLocalizations _l10n;
  final bool _canSave;
  final bool _onlySaves;

  /// Whether a debrid service is set up, through which a torrent can be saved
  /// (4E-R15). It becomes known, and can change, while the panel is open.
  bool get hasDebrid => _hasDebrid;
  bool _hasDebrid = false;
  set hasDebrid(bool isOn) {
    if (_hasDebrid == isOn) return;
    _hasDebrid = isOn;
    for (final link in _links.values.followedBy(_others.values)) {
      link.problem = null;
    }
  }

  /// Which height is best for whoever watches now; null while nobody knows, and
  /// then it is the highest.
  HeightOrder? heights;

  /// How often the links were ranked, how many rows were made, how many links'
  /// texts were put together for the search, and of how many it was asked
  /// whether they can be saved.
  @visibleForTesting
  int debugRankings = 0, debugRows = 0, debugTexts = 0, debugProblems = 0;

  // What [rank] was given last, and what it made of that.
  var _gathered = const GatheredLinks(links: [], finders: []);
  var _filters = const SourcesFilters();
  var _on = _systems;
  var _whom = _Whom.both;
  var _links = <int, _Link>{};

  /// Those that are only counted.
  var _others = const <int, _Link>{};
  var _points = const <(_Link, int)>[];
  var _ranked = const <_Link>[];
  var _chips = const <SourceFilter>[];
  var _names = const <SourceFilter>[];
  var _narrowed = const _Narrowed();

  // What [make] made last, and with which filters.
  var _view = const SourcesView(title: '');
  var _shown = const <_Group, List<_Link>>{};
  var _shownWith = const SourcesFilters();
  var _keepsBack = false;
  LinkSave? _saving;

  /// The texts of the view that is being made, by what they say, and those of
  /// the one before.
  var _texts = <Object, String>{};
  var _lastTexts = const <Object, String>{};

  /// The chip of each scraper that has given links, and the id of each finder's
  /// line.
  final _scrapers = <ExtensionId, SourceFilter>{};
  final _lineIds = <ExtensionId, String>{};

  /// Every link of [gathered], as [tests] left it, in the order to test them
  /// in (`LinkTester.test`): best first, and those that [filters] hide last.
  List<SourceLink> rank(
    GatheredLinks gathered,
    Map<int, LinkTest> tests,
    SourcesFilters filters,
  ) {
    _gathered = gathered;
    _filters = filters;
    _on = [
      for (final system in _systems)
        if (gathered.gaps[system] != LinkGap.noneOn) system,
    ];
    _whom = _Whom.of(_on);
    final links = <int, _Link>{}, others = <int, _Link>{};
    for (final given in gathered.links) {
      final link = switch (_links[given.id] ?? _others[given.id]) {
        final link? when identical(link.given, given) => link,
        _ => _Link(given),
      };
      final isCounted = _onlySaves && _problemOf(link) != null;
      (isCounted ? others : links)[given.id] = link;
    }
    _links = links;
    _others = others;
    _learn(tests);
    final points = [
      for (final link in _links.values) (link, link.tested.scoreBy(heights)),
    ];
    if (!listEquals(points, _points)) {
      debugRankings++;
      _points = points;
      final MultimediaItem(:title, :year) = _title.item;
      final links = [for (final link in _links.values) link.tested];
      _ranked = [
        for (final link in rankLinks(
          links,
          title: title,
          year: year,
          heights: heights,
        ))
          _links[link.id]!,
      ];
    }
    _narrow();
    final shown = <SourceLink>[], hidden = <SourceLink>[];
    for (final link in _ranked) {
      // "Tested" hides a link until it is tested, so it has no say in this.
      (_narrowed.takes(link) ? shown : hidden).add(link.tested);
    }
    return shown..addAll(hidden);
  }

  /// The view of the links last ranked, after [tests].
  ///
  /// The row of the link that is [saving] shows how that is going.
  ///
  /// The link [held] keeps the group it had in the last view (4A-R6), whatever
  /// has come and whatever a test has found since; only a chip that was pressed
  /// since can hide it. [unavailableOpen] is what the person made of the
  /// section of those that failed, or null when they haven't touched it.
  ///
  /// [checks] are the site checks of the list's finders, each known by its
  /// [lineIdOf], and [areChecksOpen] whether the person looks at each site.
  SourcesView make(
    Map<int, LinkTest> tests, {
    int? held,
    bool? unavailableOpen,
    List<SearchCheck> checks = const [],
    bool areChecksOpen = false,
    bool canSearchByHand = false,
    bool Function()? areAllOff,
    NuvioAim? aim,
    LinkSave? saving,
  }) {
    _saving = saving;
    _learn(tests);
    _lastTexts = _texts;
    _texts = {};
    final isTesting = _links.values.any(
      (link) => link.reach == SourceReach.checking,
    );
    final sections = _sections(held, unavailableOpen);
    final isWaiting =
        _gathered.isGathering ||
        _narrowed.isTestedOnly &&
            _links.values.any(
              (link) =>
                  link.reach == SourceReach.checking && _narrowed.mayTake(link),
            );
    final details = SourcesDetails(
      asked: _asked,
      finders: _finders(),
      ids: {for (final id in _gathered.ids) _openIdOf(id)}.toList(),
      linkCount: _links.length,
      gaps: _gathered.gaps,
    );
    final view = SourcesView(
      title: _titleText(),
      status: _keep(_status(isTesting: isTesting), _view.status),
      filters: _chips,
      canSearch: _links.isNotEmpty || _filters.search != null,
      isSearching: _filters.search != null,
      canSearchByHand: canSearchByHand,
      aim: aim,
      names: _names,
      checks: _keep(
        SourcesSiteChecks(
          rows: checks,
          isOpen: areChecksOpen,
          names: _checkNames(checks, details.finders),
        ),
        _view.checks,
      ),
      sections: listEquals(sections, _view.sections)
          ? _view.sections
          : sections,
      isWaiting: isWaiting,
      empty: sections.isEmpty && !isWaiting
          ? _keep(
              _empty(
                details.finders,
                canSearchByHand: canSearchByHand,
                areAllOff: areAllOff,
                aim: aim,
              ),
              _view.empty,
            )
          : null,
      details: _keep(details, _view.details),
    );
    return _view = _keep(view, _view);
  }

  /// The filters of the last view, once nobody is asked any more without those
  /// whose chips have gone: a Retry that brings such a chip back doesn't switch
  /// it on over the list the person is reading. That is no press of theirs, so
  /// the held link stays where it is. A round that ends with no link at all, as
  /// without a connection, shows no chip and forgets none.
  SourcesFilters settled() {
    if (!_gathered.isGathering && _links.isNotEmpty) {
      _filters = _shownWith = _filters._among(_view.filters);
    }
    return _filters;
  }

  /// Whether the last view kept the held link, or the section it is in, from
  /// where it belongs, so that the end of the hold is a reason for another.
  bool get keepsBack => _keepsBack;

  /// What a press of [row] gives, or null when the last view doesn't show it.
  SourcesPick? pick(int row) {
    final shown = [for (final group in _Group.values) ...?_shown[group]];
    final picked = shown.where((link) => link.id == row).firstOrNull;
    if (picked == null) return null;
    return SourcesPick(picked.tested, [
      if (picked.isPlayable) ...[
        picked.tested,
        for (final isUnavailable in const [false, true])
          for (final link in shown)
            if (link.isPlayable &&
                link.isUnavailable == isUnavailable &&
                !identical(link, picked))
              link.tested,
      ],
    ]);
  }

  /// Whom [line] is about, or null when it is a whole system.
  ExtensionId? finderOf(SourcesFinder line) => _lineIds.entries
      .where((entry) => entry.value == line.id)
      .firstOrNull
      ?.key;

  /// The key of [finder]'s line, which tells nothing of an address.
  String lineIdOf(ExtensionId finder) =>
      _lineIds[finder] ??= finder.system == ExtensionSystem.stremio
      ? '${finder.system.name}:${stremioAddonRef(finder)}'
      : finder.key;

  /// What those that [checks] name are called, in the order of their [lines].
  static Map<String, String> _checkNames(
    List<SearchCheck> checks,
    List<SourcesFinder> lines,
  ) {
    if (checks.isEmpty) return const {};
    final named = {for (final check in checks) ...check.sectionIds};
    return {
      for (final line in lines)
        if (named.contains(line.id)) line.id: line.name,
    };
  }

  /// What the saving of [link] has met: it won't do, whatever its address said,
  /// because of [problem].
  void refuse(SourceLink link, DownloadProblem problem) {
    for (final own in _links.values) {
      if (!own.given.isSameAs(link)) continue;
      own
        ..refused = problem
        ..isUseless = _onlySaves;
    }
  }

  /// Whether a link other than [link] may still do for saving: none that has
  /// been tried and can't be reached.
  bool hasAnotherToSave(SourceLink link) => _links.values.any(
    (other) =>
        other.refused == null &&
        !other.isUnavailable &&
        !other.given.isSameAs(link) &&
        _problemOf(other) == null,
  );

  /// What [link] itself says against saving it, asked once.
  DownloadProblem? _problemOf(_Link link) {
    if (link.problem case (final known,)) return known;
    debugProblems++;
    final stream = link.given.toStreamResult();
    // One that opens another app has no file.
    final problem = stream == null
        ? DownloadProblem.unsupported
        : problemOf(stream, hasDebrid: _hasDebrid);
    link.problem = (problem,);
    return problem;
  }

  /// What the button at the end of [link]'s row does.
  SourceDownload _downloadOf(_Link link, SourceDownload? saving) {
    if (!_canSave || _onlySaves) return SourceDownload.hidden;
    if (saving != null) return saving;
    return switch (link.refused ?? _problemOf(link)) {
      null => SourceDownload.offered,
      final problem => SourceDownload.off(downloadProblemText(_l10n, problem)),
    };
  }

  void _learn(Map<int, LinkTest> tests) {
    for (final link in _links.values) {
      link.learn(tests[link.id], _l10n);
    }
  }

  /// [last] when [made] says the same, so that who draws it sees no change.
  static T _keep<T extends Object>(T made, T? last) =>
      last != null && made == last ? last : made;

  /// The text that says [what], from [make] unless the last view had it.
  String _say(Object what, String Function() make) =>
      _texts[what] ??= _lastTexts[what] ?? make();

  // -- The chips --------------------------------------------------------------

  /// Works out the chips, and what those that are on leave of the list.
  void _narrow() {
    final chips = _chipsNow();
    if (!listEquals(chips, _chips)) _chips = chips;
    final names = _namesNow();
    if (!listEquals(names, _names)) _names = names;
    final words = _filters._words;
    if (words.isNotEmpty) {
      for (final link in _links.values) {
        link.text ??= _textOf(link.given);
      }
    }
    final on = {
      for (final chip in _chips)
        if (chip.selected) chip.name,
    };
    _narrowed = _Narrowed(
      isHighOnly: on.contains(_atLeast1080),
      isTestedOnly: on.contains(_testedOnly),
      kind: _Kind.values.where((kind) => on.contains(kind.name)).firstOrNull,
      scrapers: {
        for (final MapEntry(key: id, value: chip) in _scrapers.entries)
          if (on.contains(chip.name)) id,
      },
      words: words,
    );
  }

  /// What a search looks through in [link]: who found it and what it says of
  /// itself, folded as the words are.
  String _textOf(SourceLink link) {
    debugTexts++;
    final said = [
      link.finderName,
      link.title,
      ?link.detail,
      // It isn't on the row when the link has a title as well.
      ?link.stremio?.description,
      ?link.language,
    ].join('\n');
    // A Hindi word that is typed as far as its nasal.
    return [foldForSearch(said), ...nasalSpellingsForSearch(said)].join('\n');
  }

  List<SourceFilter> _namesNow() {
    final search = _filters.search;
    if (search == null) return const [];
    final seen = <String>{};
    final names = <String, String>{};
    for (final SourceLink(:finderName, :provider, :system) in [
      for (final link in _links.values) link.given,
    ]) {
      // A scraper has a chip of its own among the filters.
      if (system != ExtensionSystem.stremio) continue;
      for (final name in [finderName.trim(), provider?.trim() ?? '']) {
        if (name.isNotEmpty && seen.add(name)) {
          names.putIfAbsent(name.toLowerCase(), () => name);
        }
      }
    }
    final wanted = search.trim().toLowerCase();
    return [
      for (final MapEntry(key: name, value: label) in names.entries)
        SourceFilter(name: name, label: label, selected: name == wanted),
    ]..sort(_byLabel);
  }

  List<SourceFilter> _chipsNow() {
    if (_links.isEmpty && !_gathered.isGathering) return const [];
    final kinds = <_Kind>{};
    final givers = <ExtensionId>{};
    for (final link in _links.values) {
      if (link.kind case final kind?) kinds.add(kind);
      final finder = link.given.finder;
      if (finder.system != ExtensionSystem.nuvio || !givers.add(finder)) {
        continue;
      }
      final label = _nameOf(finder, link.given.finderName);
      if (_scrapers[finder]?.label != label) {
        _scrapers[finder] = SourceFilter(name: finder.key, label: label);
      }
    }
    // Until the last answer is in, a chip that is on stays without its links:
    // the first link after a refresh may be of another kind.
    bool isAwaited(String name) => _gathered.isGathering && _filters.isOn(name);
    final kindsThere = [
      for (final kind in _Kind.values)
        if (kinds.contains(kind) || isAwaited(kind.name)) kind,
    ];
    final scrapersThere = [
      for (final MapEntry(key: id, value: chip) in _scrapers.entries)
        if (givers.contains(id) || isAwaited(chip.name)) chip,
    ]..sort(_byLabel);
    SourceFilter chip(String name, String label) =>
        SourceFilter(name: name, label: label, selected: _filters.isOn(name));
    return [
      // The same in every language.
      chip(_atLeast1080, '1080p+'),
      if (_whom == _Whom.scrapers) chip(_testedOnly, _l10n.sourcesTested),
      if (kindsThere.length > 1 ||
          kindsThere.any((kind) => isAwaited(kind.name))) ...[
        SourceFilter(
          name: _allKinds,
          label: _l10n.all,
          selected: !kindsThere.any((kind) => _filters.isOn(kind.name)),
        ),
        for (final kind in kindsThere)
          chip(kind.name, switch (kind) {
            _Kind.direct => _l10n.sourcesDirect,
            _Kind.torrent => _l10n.torrent,
            _Kind.app => _l10n.sourcesOpensApp,
          }),
      ],
      if (scrapersThere.length > 1 ||
          scrapersThere.any((scraper) => isAwaited(scraper.name)))
        for (final scraper in scrapersThere) chip(scraper.name, scraper.label),
    ];
  }

  static int _byLabel(SourceFilter a, SourceFilter b) {
    final byLabel = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    return byLabel != 0 ? byLabel : a.name.compareTo(b.name);
  }

  /// What [finder] is called: [name], or for one that has none, its id in its
  /// repository, or its system's name. An address in a name is cut to its host,
  /// as in a link's own words ([SourceLink]).
  String _nameOf(ExtensionId finder, String name) => name.trim().isNotEmpty
      ? name.contains('://')
            ? redactAddresses(name)
            : name
      : finder.system == ExtensionSystem.nuvio
      ? ExtensionIds.nuvioParts(finder).scraperId
      : extensionSystemName(_l10n, finder.system);

  // -- The sections -----------------------------------------------------------

  List<SourceSection> _sections(int? held, bool? unavailableOpen) {
    // A chip pressed since is the person's word on the held link too.
    final kept = _links.containsKey(held) && identical(_filters, _shownWith)
        ? _Group.values
              .where(
                (at) => _shown[at]?.any((link) => link.id == held) ?? false,
              )
              .firstOrNull
        : null;
    final shown = {for (final group in _Group.values) group: <_Link>[]};
    var keepsBack = false;
    var hasBest = false, hasTop = kept == _Group.top;
    for (final link in _ranked) {
      final isHeld = kept != null && link.id == held;
      final isLetThrough =
          _narrowed.takes(link) && (!_narrowed.isTestedOnly || link.works);
      if (!isLetThrough && !isHeld) continue;
      if (isHeld) {
        final belongs = !isLetThrough
            ? null
            : link.isUnavailable
            ? _Group.unavailable
            : hasBest
            ? _Group.ready
            : _Group.top;
        keepsBack = belongs != kept;
        shown[kept]!.add(link);
      } else if (link.isUnavailable) {
        shown[_Group.unavailable]!.add(link);
      } else {
        shown[hasTop ? _Group.ready : _Group.top]!.add(link);
        hasTop = true;
      }
      hasBest = hasBest || isLetThrough && !link.isUnavailable;
    }

    final isAlone = shown[_Group.top]!.isEmpty && shown[_Group.ready]!.isEmpty;
    final isHeldOpen = !isAlone && kept == _Group.unavailable;
    _keepsBack = keepsBack || isHeldOpen && unavailableOpen == null;
    _shown = shown;
    _shownWith = _filters;
    final last = {for (final section in _view.sections) section.id: section};
    return [
      for (final MapEntry(key: group, value: links) in shown.entries)
        if (links.isNotEmpty)
          _keep(
            _section(group, [
              for (final link in links) _row(link),
            ], isOpen: unavailableOpen ?? (isAlone || isHeldOpen)),
            last[group.name],
          ),
    ];
  }

  SourceSection _section(
    _Group group,
    List<SourceRow> rows, {
    required bool isOpen,
  }) {
    final count = rows.length;
    return switch (group) {
      _Group.top => SourceSection(
        id: group.name,
        heading: _l10n.sourcesTopPick,
        tone: SourceSectionTone.topPick,
        rows: rows,
      ),
      _Group.ready => SourceSection(
        id: group.name,
        heading: _say((group, count), () => _l10n.sourcesReady(count)),
        rows: rows,
      ),
      _Group.unavailable => SourceSection(
        id: group.name,
        heading: _say((group, count), () => _l10n.sourcesUnavailable(count)),
        tone: SourceSectionTone.faded,
        rows: rows,
        open: isOpen,
      ),
    };
  }

  /// [link]'s row, the last one again unless something in it is new.
  SourceRow _row(_Link link) {
    final system = _whom == _Whom.both
        ? extensionSystemName(_l10n, link.given.system)
        : null;
    final saving = switch (_saving) {
      (link: final saved, :final shows) when link.given.isSameAs(saved) =>
        shows,
      _ => null,
    };
    final download = _downloadOf(link, saving);
    final (reach, reason) = switch (link.refused) {
      _ when _onlySaves && (saving?.isChecking ?? false) => (
        SourceReach.checking,
        null,
      ),
      final problem? when link.isUseless => (
        SourceReach.unreachable,
        downloadProblemText(_l10n, problem),
      ),
      _ => (link.reach, link.reason),
    };
    final last = link.row;
    if (last != null &&
        identical(link.rowOf, link.tested) &&
        last.reach == reach &&
        last.reason == reason &&
        last.system == system &&
        last.download == download) {
      return last;
    }
    debugRows++;
    link.rowOf = link.tested;
    return link.row = link.tested.row(
      system: system,
      reach: reach,
      reason: reason,
      download: download,
    );
  }

  // -- The header -------------------------------------------------------------

  String _titleText() {
    if (_onlySaves) return _l10n.download;
    final only = switch (_whom) {
      _Whom.addons => ExtensionSystem.stremio,
      _Whom.scrapers => ExtensionSystem.nuvio,
      _Whom.both => null,
    };
    if (only == null) return _l10n.sources;
    return _say(
      only,
      () => _l10n.sourcesOfSystem(extensionSystemName(_l10n, only)),
    );
  }

  SourcesStatus _status({required bool isTesting}) {
    if (!_gathered.isGathering) {
      return SourcesStatus(text: _outcome(isTesting: isTesting));
    }
    final words = switch (_whom) {
      _Whom.addons => _l10n.sourcesAsking,
      _Whom.scrapers => _l10n.sourcesSearching,
      _Whom.both => _l10n.sourcesSearchingLinks,
    };
    final GatheredLinks(:answered, :asked) = _gathered;
    if (asked == 0) return SourcesStatus(text: words, isGathering: true);
    return SourcesStatus(
      text: _say((words, answered, asked), () => '$words $answered/$asked'),
      isGathering: true,
      share: answered < asked ? answered / asked : null,
    );
  }

  /// What came of it, over all the links, or null when nobody was asked.
  String? _outcome({required bool isTesting}) {
    final links = _links.length;
    final others = _others.length;
    if (others > 0) {
      return _say(
        (links, others),
        () => links == 0
            ? _l10n.sourcesFound(others)
            : _l10n.sourcesCountNotSaved(links, others),
      );
    }
    if (links == 0) {
      final wasAsked =
          _gathered.finders.isNotEmpty ||
          _gathered.gaps.containsValue(LinkGap.stopped);
      return wasAsked ? _l10n.sourcesFound(0) : null;
    }
    int count(bool Function(_Link link) test) =>
        _links.values.where(test).length;
    // Said once, when the tests are over: a screen reader hears each new count.
    final down = isTesting ? 0 : count((link) => link.isUnavailable);
    switch (_whom) {
      case _Whom.addons:
        final givers = _gathered.finders
            .where((finder) => finder.linkCount > 0)
            .length;
        return _say((
          _whom,
          links,
          givers,
        ), () => _l10n.sourcesFromAddons(links, givers));
      case _Whom.scrapers:
        final up = count((link) => link.works);
        // None has a result when nobody could be asked for one.
        if (isTesting || up + down == 0) {
          return _say((_whom, links), () => _l10n.sourcesFound(links));
        }
        return _say(
          (_whom, up, down),
          () => down == 0
              ? _l10n.sourcesWorking(up)
              : _l10n.sourcesWorkingUnavailable(up, down),
        );
      case _Whom.both:
        return _say(
          (_whom, links, down),
          () => down == 0
              ? _l10n.sourcesCount(links)
              : _l10n.sourcesCountUnavailable(links, down),
        );
    }
  }

  // -- The details ------------------------------------------------------------

  List<SourcesFinder> _finders() {
    final last = {for (final line in _view.details.finders) line.id: line};
    return [
      for (final system in _systems) ...[
        for (final finder in _gathered.finders)
          if (finder.system == system)
            if (_line(finder) case final line) _keep(line, last[line.id]),
        if (_systemLine(system, _gathered.gaps[system]) case final line?)
          _keep(line, last[line.id]),
      ],
    ];
  }

  /// The line of a whole [system], which is on and asked nobody because of
  /// [gap]; null for one that is off, or that asked.
  SourcesFinder? _systemLine(ExtensionSystem system, LinkGap? gap) {
    SourcesFinder line(
      String text, {
      LinkFinderState state = LinkFinderState.answered,
      ExtensionProblem? problem,
      bool wasAsked = false,
    }) => SourcesFinder(
      id: system.name,
      name: extensionSystemName(_l10n, system),
      system: system,
      state: state,
      text: text,
      problem: problem,
      wasAsked: wasAsked,
    );
    return switch (gap) {
      LinkGap.stopped => line(
        extensionProblemText(_l10n, ExtensionProblem.cutShort),
        state: LinkFinderState.failed,
        problem: ExtensionProblem.cutShort,
        wasAsked: true,
      ),
      LinkGap.noId => line(_noIdText(system)),
      LinkGap.notHandled => line(
        extensionProblemText(_l10n, ExtensionProblem.notHandled),
        problem: ExtensionProblem.notHandled,
      ),
      LinkGap.noneOn || null => null,
    };
  }

  /// Why [system] has nothing to ask by. Scrapers look an IMDb id up with a
  /// key, so a title that has one lacks that.
  String _noIdText(ExtensionSystem system) =>
      system == ExtensionSystem.nuvio &&
          (_title.item.imdbId?.trim().isNotEmpty ?? false)
      ? _l10n.titleNeedsTmdbKey
      : _l10n.sourcesEmptyNoId;

  SourcesFinder _line(LinkFinder finder) {
    final LinkFinder(:id, :system, :state, :linkCount, :problem) = finder;
    return SourcesFinder(
      id: lineIdOf(id),
      name: _nameOf(id, finder.name),
      system: system,
      state: state,
      text: _say((
        state,
        linkCount,
        problem,
      ), () => _answerText(_l10n, state, linkCount, problem)),
      linkCount: linkCount,
      problem: problem,
    );
  }

  // -- The empty state --------------------------------------------------------

  /// Why there is nothing to show: the first of v2's reasons that holds.
  SourcesEmpty _empty(
    List<SourcesFinder> finders, {
    required bool canSearchByHand,
    required bool Function()? areAllOff,
    required NuvioAim? aim,
  }) {
    final lines = [
      for (final line in finders)
        if (line.wasAsked) line,
    ];
    final again = [SourcesOffer.retry, if (lines.isNotEmpty) SourcesOffer.why];
    if (_links.isNotEmpty) {
      // Asking again would bring links that the same chips hide.
      return SourcesEmpty(
        SourcesEmptyCause.filtered,
        _l10n.sourcesEmptyFiltered,
        const [SourcesOffer.clearFilters],
      );
    }
    if (_others.isNotEmpty) {
      return SourcesEmpty(
        SourcesEmptyCause.noneToSave,
        _l10n.titleDownloadNone,
        const [SourcesOffer.close],
      );
    }
    if (_title.origin case AniListOrigin(:final why) when aim == null) {
      return SourcesEmpty(
        SourcesEmptyCause.noId,
        aniListNoSourcesText(_l10n, why),
        [if (canSearchByHand) SourcesOffer.byHand],
      );
    }
    if (_on.isEmpty) {
      const offers = [SourcesOffer.extensions, SourcesOffer.retry];
      return areAllOff?.call() ?? false
          ? SourcesEmpty(
              SourcesEmptyCause.noneOn,
              _l10n.providersAllOff,
              offers,
              _l10n.providersAllOffBody,
            )
          : SourcesEmpty(
              SourcesEmptyCause.noneOn,
              _l10n.sourcesEmptyNoneOn,
              offers,
            );
    }
    final able = _on.where((at) => _gathered.gaps[at] != LinkGap.noId);
    if (able.isEmpty) {
      return SourcesEmpty(SourcesEmptyCause.noId, _noIdText(_on.last), [
        if (canSearchByHand) SourcesOffer.byHand,
      ]);
    }
    final asked = lines.where(
      (line) => line.problem != ExtensionProblem.notHandled,
    );
    if (asked.isEmpty) {
      return SourcesEmpty(
        SourcesEmptyCause.notHandled,
        notHandledText(_l10n, able),
        [
          if (canSearchByHand) SourcesOffer.byHand,
          if (!canSearchByHand || lines.isEmpty) SourcesOffer.extensions,
          if (lines.isNotEmpty) SourcesOffer.why,
        ],
      );
    }
    final whom = _Whom.of(asked.map((line) => line.system));
    final failed = asked.where((line) => line.state == LinkFinderState.failed);
    if (failed.isEmpty) {
      return SourcesEmpty(
        SourcesEmptyCause.nothingFound,
        switch (whom) {
          _Whom.addons => _l10n.sourcesEmptyNothingFoundAddons,
          _Whom.scrapers => _l10n.sourcesEmptyNothingFound,
          _Whom.both => _l10n.sourcesEmptyNothingFoundBoth,
        },
        canSearchByHand ? const [SourcesOffer.byHand, SourcesOffer.why] : again,
      );
    }
    // Retry helps nobody once every scraper lost its password and no add-on
    // failed.
    final needsPasswords =
        failed.every((line) => line.hasLostPassword) &&
        asked.every(
          (line) =>
              line.hasLostPassword || line.system == ExtensionSystem.stremio,
        );
    final offers = needsPasswords
        ? const [SourcesOffer.extensions, SourcesOffer.why]
        : again;
    final (down, all) = (failed.length, asked.length);
    if (down < all) {
      return SourcesEmpty(SourcesEmptyCause.failed, switch (whom) {
        _Whom.addons => _l10n.sourcesEmptySomeFailedAddons(down, all),
        _Whom.scrapers => _l10n.sourcesEmptySomeFailed(down, all),
        _Whom.both => _l10n.sourcesEmptySomeFailedBoth(down, all),
      }, offers);
    }
    final problems = {for (final line in failed) line.problem};
    return SourcesEmpty(
      SourcesEmptyCause.failed,
      // "Something went wrong" says less than the sentence.
      problems.length == 1 && problems.single != ExtensionProblem.other
          ? failed.first.text
          : switch (whom) {
              _Whom.addons => _l10n.sourcesEmptyAllFailedAddons,
              _Whom.scrapers => _l10n.sourcesEmptyAllFailed,
              _Whom.both => _l10n.sourcesEmptyAllFailedBoth,
            },
      offers,
    );
  }
}

/// What the chips that are on leave of the list.
final class _Narrowed {
  const _Narrowed({
    this.isHighOnly = false,
    this.isTestedOnly = false,
    this.kind,
    this.scrapers = const {},
    this.words = const [],
  });

  final bool isHighOnly;

  /// Whether only links that a test found to work are left. [takes] says
  /// nothing of it.
  final bool isTestedOnly;
  final _Kind? kind;

  /// Whose links are left; empty for everyone's.
  final Set<ExtensionId> scrapers;

  /// What a link has to have in its text or in its quality, all of it.
  final List<String> words;

  bool takes(_Link link) => (!isHighOnly || link.isHigh) && mayTake(link);

  /// Whether they let [link] through, whatever height its test finds.
  bool mayTake(_Link link) =>
      (kind == null || link.kind == kind) &&
      (scrapers.isEmpty || scrapers.contains(link.given.finder)) &&
      words.every(link.has);
}

/// A link of the list, with what was made of it.
final class _Link {
  _Link(this.given) : tested = given, kind = _Kind.of(given);

  /// The link as its finder gave it.
  final SourceLink given;
  final _Kind? kind;

  /// The link with the height and the size that its test found.
  SourceLink tested;

  /// What its test found; null while there is no answer.
  LinkTestResult? _found;

  /// How its row shows that, and why it failed.
  SourceReach reach = SourceReach.notChecked;
  String? reason;

  /// What a search looks through; null until there was one.
  String? text;

  /// What it says itself against saving it, null until that was asked, and again
  /// once debrid has come or gone.
  (DownloadProblem?,)? problem;

  /// What its saving has met, or null, and whether it is of no use for that.
  DownloadProblem? refused;
  bool isUseless = false;

  /// Its row, and the link that was made of.
  SourceRow? row;
  SourceLink? rowOf;

  int get id => given.id;

  bool get isUnavailable =>
      isUseless ||
      reach == SourceReach.unreachable ||
      reach == SourceReach.notVideo;

  bool get works =>
      reach == SourceReach.reachable || reach == SourceReach.unseekable;

  bool get isPlayable => !given.opensApp && given.address.isNotEmpty;

  bool get isHigh => switch (SourceTier.ofHeight(tested.facts.height)) {
    SourceTier.p2160 || SourceTier.p1440 || SourceTier.p1080 => true,
    _ => false,
  };

  /// Whether [word] is in what it says, or in the names of its quality: the
  /// one on its badge, and "2160p" where that says "4K".
  bool has(String word) =>
      (text?.contains(word) ?? false) ||
      switch (SourceTier.ofHeight(tested.facts.height)) {
        null => false,
        SourceTier.p2160 => '4k 2160p'.contains(word),
        SourceTier.p1440 => '2k 1440p'.contains(word),
        final tier => tier.label.contains(word),
      };

  /// Takes in how its [test] stands.
  void learn(LinkTest? test, AppLocalizations l10n) {
    reach = test?.reach ?? SourceReach.notChecked;
    final found = test?.result;
    if (found == _found) return;
    _found = found;
    final (height, bytes) = (found?.height, found?.bytes);
    tested = height == null && bytes == null
        ? given
        : given.tested(height: height, bytes: bytes);
    reason = found != null && isUnavailable ? _reasonOf(found, l10n) : null;
  }
}

/// Why a link that failed its test can't be played, in v2's words.
String? _reasonOf(LinkTestResult found, AppLocalizations l10n) =>
    switch (found.outcome) {
      LinkTestOutcome.refused => switch (found.status) {
        403 => l10n.sourcesBlocked(403),
        404 => l10n.sourcesNotFound(404),
        // The same in every language.
        final status? => 'HTTP $status',
        null => l10n.sourcesUnreachable,
      },
      LinkTestOutcome.unreachable => l10n.sourcesUnreachable,
      LinkTestOutcome.timedOut => l10n.sourcesTimedOut,
      LinkTestOutcome.notVideo => l10n.playerSourceNotVideo,
      LinkTestOutcome.works ||
      LinkTestOutcome.unseekable ||
      LinkTestOutcome.untested => null,
    };

/// [id] as Details show it: whole when it is of a kind that everybody knows, and
/// only its kind when more stands behind that. Of any other nothing is shown,
/// not even how it begins: an add-on may put a name or a key there, and people
/// post this report.
String _openIdOf(String id) =>
    _knownId.hasMatch(id) ? id : '${_kindOfId.stringMatch(id) ?? ''}…';

/// An id of IMDb, of TMDB or of an anime list, with the season and the episode
/// where it has them.
final _knownId = RegExp(
  r'^(tt\d+|(tmdb|tvdb|kitsu|mal|anidb):\d+)(:\d+)*$',
  caseSensitive: false,
);
final _kindOfId = RegExp(
  r'^(tt\d+|imdb|tmdb|tvdb|tvmaze|trakt|simkl|kitsu|mal|anidb|anilist|yt_id'
  '|https?):',
  caseSensitive: false,
);

/// What became of asking an add-on or a scraper.
String _answerText(
  AppLocalizations l10n,
  LinkFinderState state,
  int links,
  ExtensionProblem? problem,
) => switch (state) {
  LinkFinderState.waiting => l10n.sourcesWaiting,
  LinkFinderState.failed => extensionProblemText(
    l10n,
    problem ?? ExtensionProblem.other,
  ),
  LinkFinderState.answered when problem != null => extensionProblemText(
    l10n,
    problem,
  ),
  LinkFinderState.answered when links > 0 => l10n.sourcesCount(links),
  LinkFinderState.answered => l10n.sourcesNoneForTitle,
};
