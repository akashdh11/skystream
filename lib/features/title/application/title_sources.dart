import 'dart:async' show Timer, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show AniListTitle, MultimediaContentType, TitleTarget, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show TmdbListItem;
import 'package:sky_extensions/sky_extensions.dart' show ExtensionScheduler;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostChecks, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchFanOut, SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart'
    show SearchHit, SearchSources, searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        searchableProvidersProvider,
        titleProvidersIn;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, TmdbOrigin;
import 'package:skystream/common/metadata/title_ids.dart' show KnownTitle;
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_section_grid_source.dart'
    show browseItemOfHit;
import 'package:skystream/common/search/title_closeness.dart';
import 'package:skystream/features/title/application/providers_unread.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_sources.g.dart';

/// What the place of the sources shows. That some providers didn't answer is
/// no state of its own: it is a number beside [cards] or [none].
enum SourcesSlot {
  /// No title has been found yet, and some provider may still have it.
  asking,

  /// The titles found.
  cards,

  /// Every provider has ended, and none has it.
  none,

  /// None could be asked: there is no network.
  offline,

  /// None could be asked: the list of them can't be read.
  unread,

  /// No extension that has films or series is on.
  nobodyOn,

  /// Extensions are off for this launch.
  safeStart,
}

/// A title that a provider has under the name of the page's.
@immutable
final class SourceCard {
  const SourceCard(
    this.hit, {
    required this.providerId,
    required this.providerName,
    required this.isClose,
  });

  final SearchHit hit;
  final String providerId;
  final String providerName;

  /// Whether it is the page's title, as far as names and years say. Any other
  /// has only words of its name.
  final bool isClose;

  @override
  bool operator ==(Object other) =>
      other is SourceCard &&
      other.hit == hit &&
      other.providerId == providerId &&
      other.providerName == providerName &&
      other.isClose == isClose;

  @override
  int get hashCode => Object.hash(hit, providerId, providerName, isClose);

  @override
  String toString() =>
      'SourceCard($providerId${isClose ? ', close' : ''}, $hit)';
}

/// Which of a person's providers have the page's title, as far as they have
/// answered.
@immutable
final class TitleSourcesState {
  const TitleSourcesState({
    this.slot = SourcesSlot.asking,
    this.cards = const [],
    this.top,
    this.asked = 0,
    this.having = 0,
    this.unanswered = 0,
    this.canRetry = false,
    this.isSearching = false,
    this.checks = const [],
    this.isChecksOpen = false,
    this.checkNames = const {},
  });

  final SourcesSlot slot;

  /// In the order they came: a new one is the last, and none moves or goes.
  /// The same list while nothing in it changed.
  final List<SourceCard> cards;

  /// The one of [cards] that Play plays, unseen: a film of the page's name and
  /// year, else the first of its name that says no year ([surelyTheFilm]). Null
  /// while there is none, and for a series: a site has its seasons apart as often
  /// as not, and Play could begin in the middle.
  final SourceCard? top;

  /// How many providers were asked, or are being asked.
  final int asked;

  /// How many of them have the title.
  final int having;

  /// How many of them didn't answer: they failed, were cut short, or couldn't
  /// be loaded.
  final int unanswered;

  /// Whether [TitleSources.retry] asks any of those once more. One that couldn't
  /// be loaded can't be asked.
  final bool canRetry;

  /// Whether some provider may still answer.
  final bool isSearching;

  /// The site checks the search has met, and whether their rows show.
  final List<SearchCheck> checks;
  final bool isChecksOpen;

  /// What the providers that [checks] name are called, by their ids, in the
  /// order they are listed.
  final Map<String, String> checkNames;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TitleSourcesState &&
          other.slot == slot &&
          (identical(other.cards, cards) || listEquals(other.cards, cards)) &&
          other.top == top &&
          other.asked == asked &&
          other.having == having &&
          other.unanswered == unanswered &&
          other.canRetry == canRetry &&
          other.isSearching == isSearching &&
          listEquals(other.checks, checks) &&
          other.isChecksOpen == isChecksOpen &&
          mapEquals(other.checkNames, checkNames);

  @override
  int get hashCode => Object.hash(
    slot,
    Object.hashAll(cards),
    top,
    asked,
    having,
    unanswered,
    canRetry,
    isSearching,
    Object.hashAll(checks),
    isChecksOpen,
    checkNames.length,
  );

  @override
  String toString() =>
      'TitleSourcesState(${slot.name}, ${cards.length} cards, '
      '$having of $asked, $unanswered unanswered'
      '${isSearching ? ', searching' : ''}, ${checks.length} checks)';
}

/// The search behind Available Sources (plan 4D, 4D-R6): which SkyStream and
/// CloudStream providers have a TMDB or an AniList title.
///
/// **It starts** when the page says so ([start]), once, and its results stay as
/// long as the page. A TMDB title is searched by the name its card had, so it
/// waits for no details, and is searched also where TMDB can't be reached:
/// there this is the way to play. An AniList title's name is known once it has
/// loaded.
///
/// **By a second name** it asks those that found nothing: an anime's romaji
/// one, else the original title, once the title has loaded, and only where it is
/// in Latin letters and says something else. Until then such a provider counts
/// as one that may still answer.
///
/// **While something covers the page** ([cover], [uncover]) nothing is asked:
/// what runs is cancelled, and asked again on the return.
@riverpod
class TitleSources extends _$TitleSources {
  _Search? _search;

  @override
  TitleSourcesState build(TitleTarget target, Object routeKey) {
    if (ref.read(safeStartDecisionProvider).skipExtensions) {
      return const TitleSourcesState(slot: SourcesSlot.safeStart);
    }
    ref
      ..onDispose(() {
        _search?.end();
        _search = null;
      })
      ..listen(searchableProvidersProvider, (_, next) {
        if (next.value case final view?) _search?.take(view);
      })
      ..listen(providersUnreadProvider, (_, isUnread) {
        if (isUnread) _search?.unread();
      })
      ..listen(titleLoadProvider(target, routeKey), (_, _) {
        _search?.namesChanged();
      });
    return const TitleSourcesState(isSearching: true);
  }

  /// Starts the search, once: from the page's first idle moment.
  void start() {
    if (_search != null || state.slot == SourcesSlot.safeStart) return;
    _search = _Search(
      names: _names,
      sources: ref.read(searchSourcesProvider),
      scheduler: ref.read(extensionSchedulerProvider),
      hostChecks: ref.read(hostChecksProvider),
      tell: (now) {
        if (ref.mounted) state = now;
      },
    );
    final view = ref.read(searchableProvidersProvider).value;
    if (view != null) _search?.take(view);
    if (ref.read(providersUnreadProvider)) _search?.unread();
  }

  /// Something covers the page: another page, the player, the links panel, or
  /// another tab.
  void cover() => _search?.cover();

  /// The page shows again.
  void uncover() {
    _search?.uncover(ref.read(searchableProvidersProvider).value);
    if (ref.read(providersUnreadProvider)) _search?.unread();
  }

  /// Asks those that didn't answer once more, and nobody else. One that
  /// couldn't be loaded can't be asked: it is, by itself, once it has loaded.
  /// Where the list of them can't be read, that is read again. With [everyone]
  /// it asks those too that have nothing: they may only have been kept from the
  /// internet.
  void retry({bool everyone = false}) => state.slot == SourcesSlot.unread
      ? ref.invalidate(searchableProvidersProvider)
      : _search?.retry(everyone: everyone);

  /// Shows the rows of the site checks, or hides them.
  void openChecks(bool isOpen) => _search?.checks.open = isOpen;

  /// Shows [host]'s check to the person.
  Future<bool> verify(String host) =>
      _search?.checks.verify(host) ?? Future.value(false);

  /// Shows each check that needs the person, one after the other, while the
  /// page [stands].
  void verifyAll({required Future<bool> Function() stands}) =>
      unawaited(_search?.checks.verifyAll(stands: stands));

  /// Takes back that [host]'s check is not to open by itself.
  void unsilence(String host) => _search?.checks.unsilence(host);

  /// What the page of [card]'s provider is opened with: the card's own art, and
  /// for the same title the ids this page has. Asked by what the page knows now:
  /// a card can have come before the title's year did, and a namesake of another
  /// year would keep its place in the history under this title's ids.
  TitleSeed seedOf(SourceCard card) {
    final item = browseItemOfHit(card.hit);
    if (!(_search?.isTheTitle(card.hit) ?? false)) return TitleSeed(item);
    final load = ref.read(titleLoadProvider(target, routeKey));
    final loaded = load is TitleLoaded ? load.title.item : null;
    return TitleSeed(
      item,
      tmdbId: switch (target) {
        TmdbTitle(:final id) => id,
        _ => loaded?.tmdbId ?? load.seed?.tmdbId,
      },
      imdbId: loaded?.imdbId ?? load.seed?.imdbId,
      known: load is TitleLoaded && target is TmdbTitle
          ? _knownOf(load.title)
          : null,
    );
  }

  /// [title] as TMDB lists it, for the pages opened from its own.
  static KnownTitle? _knownOf(LoadedTitle title) => switch (title) {
    LoadedTitle(
      origin: TmdbOrigin(:final kind, :final id),
      :final item,
      :final facts,
    ) =>
      (
        title: TmdbListItem(
          kind: kind,
          id: id,
          title: item.title,
          originalTitle: _given(facts?.originalTitle),
          originalLanguage: facts?.originalLanguage,
          releaseDate: item.year == null ? null : DateTime.utc(item.year!),
        ),
        imdbId: _given(item.imdbId),
        minutes: item.duration,
      ),
    _ => null,
  };

  /// The names as the page knows them now.
  _Names _names() {
    final load = ref.read(titleLoadProvider(target, routeKey));
    final title = load is TitleLoaded ? load.title : null;
    final isSettled = switch (load) {
      TitleLoading() || TitleWaiting() => false,
      _ => true,
    };
    if (title == null) {
      return (
        // An AniList card has the name AniList chose, which can be the romaji
        // one: the title says which is the English. When the title doesn't
        // come, that name is still the way to it.
        first: target is AniListTitle && !isSettled ? null : load.name,
        others: const [],
        entry: null,
        isFilm: switch (target) {
          TmdbTitle(:final kind) => kind == TmdbKind.movie,
          _ => load.seed?.item.type == MultimediaContentType.movie,
        },
        year: load.seed?.item.year,
        isSettled: isSettled,
      );
    }
    final anime = title.facts?.entry;
    return (
      first: title.item.title,
      others: [?_given(anime?.romaji), ?_given(title.facts?.originalTitle)],
      entry: _given(anime?.english) ?? _given(anime?.romaji),
      isFilm: _isFilm(title),
      year: title.item.year,
      isSettled: true,
    );
  }

  static bool _isFilm(LoadedTitle title) => switch (title.origin) {
    TmdbOrigin(:final kind) => kind == TmdbKind.movie,
    _ => title.item.contentType == MultimediaContentType.movie,
  };
}

String? _given(String? text) =>
    text == null || text.trim().isEmpty ? null : text;

/// What a title is called, as far as its page knows. [first] is null while it
/// has no name yet, and [isSettled] says that no better ones will come.
typedef _Names = ({
  String? first,
  List<String> others,
  String? entry,
  bool isFilm,
  int? year,
  bool isSettled,
});

/// One provider in the search.
final class _Provider {
  _Provider(this.entry);

  SearchableProvider entry;

  /// Whether it is still among the person's providers.
  bool isListed = true;

  /// How it ended, asked by each name: null while it hasn't.
  SearchSectionStatus? first, second;

  /// Why it failed.
  FailureReason? failure;

  /// Whether it has a card.
  bool hasCards = false;

  String get id => entry.id;

  bool get canBeAsked => isListed && entry.state == SearchableState.ready;

  /// How it ended by the last name it was asked by.
  SearchSectionStatus? get last =>
      first == SearchSectionStatus.none ? second ?? first : first;

  bool get isUnanswered =>
      !hasCards &&
      (last == SearchSectionStatus.failed ||
          last == SearchSectionStatus.cutShort);
}

/// The providers asked by one name.
final class _Round {
  _Round({required this.isFirst});

  final bool isFirst;

  /// Whom [fanOut] was given.
  final share = <String>{};

  SearchFanOut? fanOut;

  SearchSectionStatus? of(_Provider provider) =>
      isFirst ? provider.first : provider.second;

  void put(_Provider provider, SearchSectionStatus? status) =>
      isFirst ? provider.first = status : provider.second = status;

  void end() {
    fanOut?.cancel();
    fanOut = null;
    share.clear();
  }
}

/// The search of one page. Each name has a round of its own, a [SearchFanOut]
/// over those it is to ask, so that Search's own way to ask is used as it is:
/// covered, a round is cancelled, and a new one asks those that still owe an
/// answer.
final class _Search {
  _Search({
    required this._names,
    required this._sources,
    required this._scheduler,
    required HostChecks hostChecks,
    required this._tell,
  }) {
    checks = SearchChecks(
      checks: hostChecks,
      since: clock.now(),
      sections: _sections,
      askAgain: _askAfterCheck,
      onChange: _changed,
    )..follow();
  }

  final _Names Function() _names;
  final SearchSources _sources;
  final ExtensionScheduler _scheduler;
  final void Function(TitleSourcesState now) _tell;

  late final SearchChecks checks;

  /// The providers by their ids, in the order they are listed.
  final _providers = <String, _Provider>{};
  final _first = _Round(isFirst: true), _second = _Round(isFirst: false);

  /// The name each round asks by, once it is known.
  String? _firstName, _secondName;

  final _targets = <TitleTarget>{};
  var _cards = const <SourceCard>[];

  bool _hasView = false;
  bool _isUnread = false;
  bool _isCovered = false;
  bool _hasEnded = false;
  Timer? _telling;

  /// Whether it is asking them just now. At each ask a round tells of all its
  /// providers, also of the last answer of those whose turn is only coming: they
  /// would count as answered, and not be asked.
  bool _isAsking = false;

  /// Takes up the person's providers ([titleProvidersIn]).
  void take(SearchableProviders view) {
    if (_hasEnded) return;
    _hasView = true;
    _isUnread = false;
    final listed = {
      for (final entry in titleProvidersIn(view)) entry.id: entry,
    };
    for (final provider in _providers.values) {
      provider.isListed = listed.containsKey(provider.id);
    }
    for (final entry in listed.values) {
      final known = _providers[entry.id];
      if (known == null) {
        _providers[entry.id] = _Provider(entry);
      } else {
        known.entry = entry;
      }
    }
    _askOwed();
    for (final round in [_first, _second]) {
      _hand(round);
    }
    _sectionsChanged();
  }

  /// The person's providers can't be read, and never were.
  void unread() {
    if (_hasView || _isUnread) return;
    _isUnread = true;
    _changed();
  }

  /// The title loaded, or won't.
  void namesChanged() {
    _askOwed();
    _changed();
  }

  void cover() {
    if (_isCovered || _hasEnded) return;
    _isCovered = true;
    _first.end();
    _second.end();
    // Those that are gone, and whose last call was cancelled with the rest.
    _providers.removeWhere(
      (_, provider) => !provider.isListed && provider.first == null,
    );
    checks.leave();
  }

  void uncover(SearchableProviders? view) {
    if (!_isCovered || _hasEnded) return;
    _isCovered = false;
    view == null ? _askOwed() : take(view);
    checks.follow();
  }

  void retry({required bool everyone}) {
    if (_isCovered) return;
    for (final provider in _providers.values) {
      if (!provider.canBeAsked || provider.hasCards) continue;
      if (everyone) {
        if (_mayAnswer(provider)) continue;
        provider.first = null;
      } else {
        if (!provider.isUnanswered) continue;
        if (provider.first != SearchSectionStatus.none) provider.first = null;
      }
      provider.second = null;
    }
    _askOwed();
    _changed();
  }

  void end() {
    _hasEnded = true;
    _telling?.cancel();
    _first.end();
    _second.end();
    checks.end();
  }

  // -- Asking ----------------------------------------------------------------

  /// Asks everyone who still owes an answer and isn't being asked.
  void _askOwed() {
    if (_hasEnded || !_hasView) return;
    // Covered as well: whoever has a second name coming has not found "none".
    _nameThem();
    if (_isCovered || _firstName == null) return;
    final again = <_Round>{};
    _isAsking = true;
    for (final provider in _providers.values.toList()) {
      if (!provider.isListed) continue;
      if (provider.first == null || !provider.canBeAsked) {
        if (_ask(_first, provider)) again.add(_first);
      } else if (_owesSecond(provider)) {
        if (_ask(_second, provider)) again.add(_second);
      }
    }
    _isAsking = false;
    for (final round in again) {
      if (round.fanOut case final fanOut?) _heard(round, fanOut.sections);
    }
    _start(_first, _firstName);
    _start(_second, _secondName);
  }

  bool _owesSecond(_Provider provider) =>
      _secondName != null &&
      provider.first == SearchSectionStatus.none &&
      provider.second == null;

  /// Settles the names to ask by, each once.
  void _nameThem() {
    final names = _names();
    _firstName ??= switch (_given(names.first)) {
      final name? => withoutSeason(name, isFilm: names.isFilm),
      null => null,
    };
    final first = _firstName;
    if (first == null || !names.isSettled) return;
    _secondName ??= [?names.first, ...names.others]
        .map((name) => withoutSeason(name, isFilm: names.isFilm))
        .where((name) => isOtherLatinName(name, than: first))
        .firstOrNull;
  }

  /// Puts [provider] into [round], or has it asked there once more. Whether the
  /// round, which has begun, has something to tell of that.
  bool _ask(_Round round, _Provider provider) {
    final fanOut = round.fanOut;
    if (round.share.add(provider.id)) {
      if (fanOut != null) _hand(round);
      return fanOut != null;
    }
    if (fanOut == null) return false;
    final section = _sectionOf(fanOut, provider.id);
    if (section == null || section.status == SearchSectionStatus.searching) {
      return false;
    }
    if (fanOut.askAgain(provider.id)) return true;
    round.put(provider, section.status);
    return false;
  }

  static SearchSection? _sectionOf(SearchFanOut fanOut, String id) =>
      fanOut.sections.where((section) => section.provider.id == id).firstOrNull;

  /// Starts [round] by [name], if it has anyone to ask and hasn't started.
  void _start(_Round round, String? name) {
    if (round.fanOut != null || round.share.isEmpty || name == null) return;
    late final SearchFanOut fanOut;
    fanOut = round.fanOut = SearchFanOut(
      query: name,
      providers: _shareOf(round),
      sources: _sources,
      scheduler: _scheduler,
      onChange: (sections) {
        if (identical(round.fanOut, fanOut)) _heard(round, sections);
      },
      keep: (query, titles) =>
          closeTitlesFirstOf(query, titles, _titleNames(_names())),
    );
    _heard(round, fanOut.sections);
  }

  /// Hands [round] its providers as they are listed now.
  void _hand(_Round round) => round.fanOut?.update(_shareOf(round));

  SearchableProviders _shareOf(_Round round) => SearchableProviders([
    for (final provider in _providers.values)
      if (provider.isListed && round.share.contains(provider.id))
        provider.entry,
  ]);

  /// Asks the provider of the section [id] again, whose site let the person in.
  /// It may have found nothing only because of the check, so by both names.
  bool _askAfterCheck(String id) {
    final provider = _providers[id];
    if (_isCovered || provider == null || !provider.canBeAsked) return false;
    if (provider.hasCards || _mayAnswer(provider)) return false;
    provider
      ..first = null
      ..second = null;
    _askOwed();
    _changed();
    return true;
  }

  // -- Answers ---------------------------------------------------------------

  void _heard(_Round round, List<SearchSection> sections) {
    if (_isAsking) return;
    for (final section in sections) {
      final provider = _providers[section.provider.id];
      if (provider == null) continue;
      final status = section.status == SearchSectionStatus.searching
          ? null
          : section.status;
      if (round.of(provider) == status) continue;
      round.put(provider, status);
      provider.failure = section.failure;
      if (section.hits.isNotEmpty) _add(provider, section.hits);
    }
    _askOwed();
    _sectionsChanged();
  }

  /// Adds [provider]'s [hits] behind the cards that stand, the close ones
  /// first. The filter has put those with the name in front already, and knows
  /// no year.
  void _add(_Provider provider, List<SearchHit> hits) {
    final names = _names();
    final titleNames = _titleNames(names);
    final close = <SourceCard>[], others = <SourceCard>[];
    for (final hit in hits) {
      if (!_targets.add(hit.target)) continue;
      final isClose = _isTitle(hit, names, titleNames);
      (isClose ? close : others).add(
        SourceCard(
          hit,
          providerId: provider.id,
          providerName: provider.entry.name,
          isClose: isClose,
        ),
      );
    }
    if (close.isEmpty && others.isEmpty) return;
    provider.hasCards = true;
    _cards = List.unmodifiable([..._cards, ...close, ...others]);
  }

  /// The card that Play plays ([TitleSourcesState.top]). It is asked again as
  /// more is known of the title: a card can have come before its year did.
  SourceCard? _top() {
    final names = _names();
    // Without a year any film of the name would do, so one that is still to come
    // is waited for.
    if (!names.isFilm || (names.year == null && !names.isSettled)) return null;
    final cards = [
      for (final card in _cards)
        if (_mayBeAFilm(card.hit) &&
            // The page of one that was switched off since leads nowhere.
            (_providers[card.providerId]?.isListed ?? false))
          card,
    ];
    if (cards.isEmpty) return null;
    final at = surelyTheFilm(
      [
        for (final card in cards)
          (title: card.hit.title, year: card.hit.year, from: card.providerId),
      ],
      _titleNames(names),
      year: names.year,
    );
    return at == null ? null : cards[at];
  }

  /// A site can have a series of a film's name: "Fargo", "Westworld".
  static bool _mayBeAFilm(SearchHit hit) => switch (hit.type) {
    MultimediaContentType.series ||
    MultimediaContentType.anime ||
    MultimediaContentType.livestream => false,
    MultimediaContentType.movie || MultimediaContentType.other || null => true,
  };

  /// Whether [hit] is the page's title, by what the page knows of it now.
  bool isTheTitle(SearchHit hit) {
    final names = _names();
    return _isTitle(hit, names, _titleNames(names));
  }

  static bool _isTitle(SearchHit hit, _Names names, TitleNames titleNames) =>
      isCloseTitle(
        hit.title,
        hitYear: hit.year,
        names: titleNames,
        year: names.year,
      );

  TitleNames _titleNames(_Names names) => TitleNames(
    names.first ?? _firstName ?? '',
    others: [?_firstName, ...names.others],
    entry: names.entry,
    isFilm: names.isFilm,
  );

  /// Whether [provider] may still bring a title.
  bool _mayAnswer(_Provider provider) {
    // Without a name nobody is asked, and once there will be none, nobody
    // will be.
    if (provider.first == null) {
      return _firstName != null || !_names().isSettled;
    }
    if (!provider.isListed || provider.first != SearchSectionStatus.none) {
      return false;
    }
    if (provider.second != null) return false;
    return _secondName != null || !_names().isSettled;
  }

  /// The providers that were asked, as the site checks follow them.
  Iterable<SearchSection> _sections() => [
    for (final provider in _providers.values)
      if (provider.entry.state == SearchableState.ready)
        SearchSection(
          provider: provider.entry,
          status: provider.hasCards
              ? SearchSectionStatus.results
              : _mayAnswer(provider)
              ? SearchSectionStatus.searching
              : provider.last ?? SearchSectionStatus.none,
        ),
  ];

  // -- Telling ---------------------------------------------------------------

  void _sectionsChanged() {
    checks.sectionsChanged();
    _changed();
  }

  /// Tells of all that changed in this turn at once: with forty providers,
  /// answers come in bursts.
  void _changed() {
    if (_hasEnded) return;
    _telling ??= Timer(Duration.zero, () {
      _telling = null;
      _tell(_now());
    });
  }

  TitleSourcesState _now() {
    // One that ended without a title may still bring some, once its site's
    // check is through.
    final atCheck = searchSectionsUnderCheck(checks.rows);
    var asked = 0, having = 0, unanswered = 0, offline = 0;
    var canRetry = false;
    var isSearching = _firstName == null && !_names().isSettled;
    for (final provider in _providers.values) {
      final hasAnswered =
          provider.first == SearchSectionStatus.results ||
          provider.first == SearchSectionStatus.none;
      if (!provider.isListed && !hasAnswered) continue;
      asked++;
      if (provider.hasCards) {
        having++;
      } else if (_mayAnswer(provider) || atCheck.contains(provider.id)) {
        isSearching = true;
      } else if (provider.isUnanswered) {
        unanswered++;
        canRetry = canRetry || provider.canBeAsked;
        if (provider.failure == FailureReason.offline) offline++;
      }
    }
    if (!_hasView) isSearching = !_isUnread;
    final named = {for (final row in checks.rows) ...row.sectionIds};
    return TitleSourcesState(
      slot: _cards.isNotEmpty
          ? SourcesSlot.cards
          : _isUnread
          ? SourcesSlot.unread
          : _hasView && asked == 0
          ? SourcesSlot.nobodyOn
          : isSearching
          ? SourcesSlot.asking
          : offline == asked
          ? SourcesSlot.offline
          : SourcesSlot.none,
      cards: _cards,
      top: _top(),
      asked: asked,
      having: having,
      unanswered: unanswered,
      canRetry: canRetry,
      isSearching: isSearching && asked + (_hasView ? 0 : 1) > 0,
      checks: checks.rows,
      isChecksOpen: checks.open,
      checkNames: {
        for (final provider in _providers.values)
          if (named.contains(provider.id)) provider.id: provider.entry.name,
      },
    );
  }
}
