import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter/widgets.dart' show TextDirection;
import 'package:intl/intl.dart' show Bidi;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFault,
        CatalogFaultCode,
        CatalogRemoval,
        ShelfItem,
        ShelfMark,
        ShelfStatus,
        cloudStreamNameIn;
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/l10n/extension_system_name.dart';
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/l10n/site_check_text.dart';
import 'package:skystream/core/utils/file_size_formatter.dart';
import 'package:skystream/features/extensions/application/install_all.dart'
    show InstallAllCount;
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_filter.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What an extension hub says, in the person's language (plan 6C, §4): the
/// status line, and each part of a row. It draws nothing.
///
/// A name, a host and a repository's own words are set in their own direction.
/// No address is ever among them: a row knows a repository by its name and its
/// host alone ([HubName]).
final class HubTexts {
  HubTexts(
    this.l10n, {
    required this.system,
    this.noun = HubNoun.provider,
    this.quotes = true,
  }) : _page = Bidi.isRtlLanguage(l10n.localeName)
           ? TextDirection.rtl
           : TextDirection.ltr;

  /// What [hub] says.
  HubTexts.of(AppLocalizations l10n, HubSystem hub)
    : this(l10n, system: hub.system, noun: hub.noun, quotes: hub.quotes);

  final AppLocalizations l10n;
  final ExtensionSystem system;

  /// What the system's extensions are called.
  final HubNoun noun;

  /// Whether a row quotes an extension ([HubSystem.quotes]).
  final bool quotes;
  final TextDirection _page;

  /// How many kinds, languages and authors a row names. The rest is the
  /// detail's: what stands at the end of the line would never be seen.
  static const int _kinds = 3, _languages = 3, _authors = 2, _formats = 3;

  /// A provider is installed or it isn't; a scraper is there with its
  /// repository, and on or off.
  bool get _areScrapers => noun == HubNoun.scraper;

  /// How many of the providers that an extension brings a row names, and how
  /// many its detail does.
  static const int _providers = 4, _allProviders = 40;

  bool get _areExtensions => noun == HubNoun.extension;
  bool get _areAddOns => noun == HubNoun.addOn;

  /// [parts] as one line, "Nimbus · EN · Mira"; null when there are none.
  String? _line(Iterable<String?> parts) {
    final some = [
      for (final part in parts)
        if (part != null && part.isNotEmpty)
          keptInOwnDirection(part, page: _page),
    ];
    return some.isEmpty ? null : some.join(' · ');
  }

  // Time.

  /// How long before [now] it was, "2 h ago". A clock that was set back makes
  /// a time to come of it: that is just now.
  String ago(DateTime at, DateTime now) {
    final past = now.difference(at);
    if (past.inMinutes < 1) return l10n.extAgoNow;
    if (past.inHours < 1) return l10n.extAgoMinutes(past.inMinutes);
    if (past.inDays < 1) return l10n.extAgoHours(past.inHours);
    return l10n.extAgoDays(past.inDays);
  }

  /// "checked 2 h ago"; null for [at] null.
  String? checked(DateTime? at, DateTime now) =>
      at == null ? null : l10n.extChecked(ago(at, now));

  // The system's switch.

  String get _name => extensionSystemName(l10n, system);

  /// That the whole system is off, for a page or a detail whose buttons are
  /// dimmed by it.
  String get systemIsOff => l10n.extensionSystemOff(_name);

  /// What the row says that switches the whole system on and off, and under it
  /// what that does.
  ({String title, String line}) systemSwitch({required bool isOn}) =>
      switch (system) {
        ExtensionSystem.nuvio => (
          title: l10n.extNuvioSwitch,
          line: isOn ? l10n.extNuvioOn : l10n.extNuvioOff,
        ),
        ExtensionSystem.cloudstream => (
          title: _name,
          line: isOn ? l10n.cloudStreamOn : l10n.cloudStreamOff,
        ),
        // They have none, and nothing more to say of one.
        ExtensionSystem.skystream || ExtensionSystem.stremio => (
          title: _name,
          line: isOn ? l10n.on : l10n.off,
        ),
      };

  // The status line.

  /// What [status] says, and beside it when that was, if it says so.
  ({String text, String? when}) status(HubStatus status, DateTime now) {
    final when = checked(status.checkedAt, now);
    return switch (status) {
      HubSafeStart() => (text: l10n.extensionsOffThisLaunch, when: null),
      HubPaused() => (text: l10n.extHubPaused(_name), when: null),
      HubChecking(total: 0) => (text: l10n.extHubChecking, when: null),
      HubChecking(checked: final looked, :final total) => (
        // The one it looks at now, not the ones it is done with.
        text: (_areAddOns ? l10n.extHubCheckingAddons : l10n.extHubCheckingOf)(
          looked < total ? looked + 1 : total,
          total,
        ),
        when: null,
      ),
      HubUpdating(:final count) => (
        text: switch (noun) {
          HubNoun.provider => l10n.extHubUpdating(count),
          HubNoun.extension => l10n.extHubUpdatingExtensions(count),
          HubNoun.scraper => l10n.extHubUpdatingScrapers(count),
          // Their check is all the update there is.
          HubNoun.addOn => l10n.extHubChecking,
        },
        when: null,
      ),
      HubOffline() => (
        text: switch (noun) {
          HubNoun.provider => l10n.extHubOffline,
          HubNoun.extension => l10n.extHubOfflineExtensions,
          HubNoun.scraper => l10n.extHubOfflineScrapers,
          HubNoun.addOn => l10n.extHubOfflineAddons,
        },
        when: null,
      ),
      HubWantsSignIn() => (text: l10n.wifiSignInTitle, when: null),
      HubNeedsPerson(:final count) => (
        text: l10n.extHubAttention(count),
        when: when,
      ),
      HubNotChecked(:final count, :final only) => (
        text: switch (only?.shown) {
          final name? => l10n.extHubNotCheckedOne(
            keptInOwnDirection(name, page: _page),
          ),
          null when _areAddOns => l10n.extHubNotCheckedAddons(count),
          null => l10n.extHubNotCheckedMany(count),
        },
        when: when,
      ),
      HubBrought(
        :final updated,
        :final fresh,
        :final repositories,
        :final at,
      ) =>
        (
          text: _line([
            if (updated > 0) l10n.extHubUpdated(updated),
            if (fresh > 0) l10n.extCountNew(fresh),
            if (repositories > 0)
              l10n.extensionsNewRepositoriesCount(repositories),
          ])!,
          when: ago(at, now),
        ),
      HubUpToDate() => (text: l10n.extHubUpToDate, when: when),
      HubAtRest(checkedAt: null) => (text: l10n.extNotChecked, when: null),
      HubAtRest() => (
        text: switch (noun) {
          HubNoun.provider => l10n.extHubAutomatic,
          HubNoun.extension => l10n.extHubAutomaticExtensions,
          HubNoun.scraper => l10n.extHubAutomaticScrapers,
          HubNoun.addOn => l10n.extHubAutomaticAddons,
        },
        when: when,
      ),
    };
  }

  // A row.

  /// [version] as a row says it, "v12". Some repositories write the letter
  /// themselves, and some give a word.
  static String versionOf(String version) =>
      version.startsWith(RegExp('[0-9]')) ? 'v$version' : version;

  /// The second line of [row]: where it comes from, and what it is.
  ///
  /// On the page of the repository [on] that is said only of a copy that is from
  /// elsewhere: the page has the name already.
  String? extensionLine(HubExtensionRow row, {String? on}) {
    final ShelfItem(:types, :languages, :formats, :authors, :bytes) = row.item;
    final source = row.source;
    // Many a repository has its author's name, and the line or the page says that
    // already.
    final said = row.isUnlisted
        ? null
        : source?.name.shown?.trim().toLowerCase();
    final by = authors.where((name) => name.trim().toLowerCase() != said);
    return _line([
      if (row.elsewhere case final other?)
        l10n.extInstalledFrom(sourceOf(other))
      else if (on == null || source?.token != on)
        row.isUnlisted ? l10n.extNotInAnyRepository : source?.name.shown,
      if (row.isUnchecked) l10n.extNotCheckedNow,
      if (row.brings?.isUtility ?? false)
        l10n.extAddsRepositories
      else
        ...kinds(types).take(_kinds),
      if (languages.isNotEmpty)
        namesInARow(l10n, languages.take(_languages).map(_code)),
      if (formats.isNotEmpty) namesInARow(l10n, formats.take(_formats)),
      if (by.isNotEmpty) namesInARow(l10n, by.take(_authors)),
      if (bytes != null) formatFileSize(bytes, fractionDigits: 0),
    ]);
  }

  /// The kinds of titles that [types] name, each once: in the app's own words
  /// where it has one, and any other as the extension names it, with a capital
  /// and with the words of it apart. "AsianDrama" is said "Asian Drama".
  List<String> kinds(Iterable<String> types) =>
      {for (final type in types) ?kind(type)}.toList();

  /// The kind that [type] names; null for none.
  String? kind(String type) => switch (hubKindOf(type, tvIsLive: _areAddOns)) {
    null => null,
    'movie' => l10n.movies,
    'series' => l10n.series,
    'live' => l10n.liveStreams,
    'anime' => l10n.anime,
    _ => named(switch (type.trim()) {
      final own => (own[0].toUpperCase() + own.substring(1)).replaceAllMapped(
        _wordInside,
        (at) => '${at[1]} ${at[2]}',
      ),
    }),
  };

  static final RegExp _wordInside = RegExp('([a-z])([A-Z])');

  /// "Providers: Alpha, Beta", what [row]'s extension brings, for its third line
  /// where nothing else is to be said there; null while that isn't known, and for
  /// one that brings none.
  String? brings(HubExtensionRow row) =>
      switch (_providersOf(row, most: _providers)) {
        final names? => l10n.cloudStreamProviders(names),
        null => null,
      };

  /// The providers of [row]'s extension, by name.
  String? providers(HubExtensionRow row) =>
      _providersOf(row, most: _allProviders);

  String? _providersOf(HubExtensionRow row, {required int most}) {
    final all = row.brings?.providers ?? const <String>[];
    if (all.isEmpty) return null;
    final names = namesInARow(l10n, all.take(most).map(named));
    return all.length > most
        ? l10n.extNamesAndMore(names, all.length - most)
        : names;
  }

  static final RegExp _isCode = RegExp(r'^[a-z]{2,3}([-_][a-z0-9]{2,8})*$');

  /// "en" as "EN"; a language that is written out stays as it is.
  static String _code(String language) =>
      _isCode.hasMatch(language.toLowerCase())
      ? language.toUpperCase()
      : language;

  /// The badge of [item]'s state; null for one that is well.
  String? statusBadge(ShelfItem item) => switch (item.status) {
    ShelfStatus.ok => null,
    ShelfStatus.down => l10n.extBadgeDown,
    ShelfStatus.slow => l10n.extBadgeSlow,
    ShelfStatus.beta => l10n.extBadgeBeta,
  };

  /// Whether [item]'s repository says that it doesn't work.
  static bool isDown(ShelfItem item) => item.status == ShelfStatus.down;

  /// How many badges [item] has.
  static int badgesOf(ShelfItem item) =>
      (item.status == ShelfStatus.ok ? 0 : 1) +
      (item.isNew ? 1 : 0) +
      item.marks.length;

  /// What [item] is marked with (6G-R3): each mark's badge, and the sentence that
  /// says what it means, which a badge has no room for.
  List<({String badge, String means})> marks(ShelfItem item) => [
    for (final mark in ShelfMark.values)
      if (item.marks.contains(mark))
        switch (mark) {
          ShelfMark.offByDefault => (
            badge: l10n.extBadgeOffByDefault,
            means: l10n.extMarkOffByDefault,
          ),
          ShelfMark.limited => (
            badge: l10n.extBadgeLimited,
            means: l10n.extMarkLimited,
          ),
          ShelfMark.notHere => (
            badge: l10n.extBadgeNotHere,
            means: l10n.extMarkNotHere,
          ),
        },
  ];

  /// What [note] says on its row.
  String note(HubNote note) => switch (note) {
    HubWorking(action: HubAction.install) => l10n.extRowInstalling,
    HubWorking(action: HubAction.update, :final version) => switch (version) {
      final to? => l10n.extRowUpdatingTo(_isolated(versionOf(to))),
      null => l10n.extRowUpdating,
    },
    HubWorking(action: HubAction.remove) => l10n.extRowRemoving,
    HubWorking(action: HubAction.load || HubAction.save) => l10n.extRowLoading,
    HubAtSite() => site(note),
    HubFailed(task: HubTask.install) => l10n.extRowInstallFailed,
    HubFailed(task: HubTask.update, :final version) => switch (version) {
      final to? => l10n.extRowUpdateFailedTo(_isolated(versionOf(to))),
      null => l10n.extRowUpdateFailed,
    },
    HubFailed(task: HubTask.remove) => l10n.extRowRemoveFailed,
    HubFailed(task: HubTask.files) => l10n.extFilesMissing,
    HubNotLoading(:final fault, :final words) => firstSentence(
      reason(fault, words: quotes ? words : null),
    ),
    HubAtWindow(:final window) => switch (_windowed(window, quotes: quotes)) {
      (:final what, :final why?) => l10n.extWhy(what, firstSentence(why)),
      (:final what, why: null) => what,
    },
    HubSaid(done: HubDone.installed) => l10n.installed,
    HubSaid(done: HubDone.updated, :final version) => switch (version) {
      final to? => l10n.extRowUpdatedTo(_isolated(versionOf(to))),
      null => l10n.extRowUpdated,
    },
    HubSaid(done: HubDone.removed) => l10n.extRowRemoved,
    HubSaid(done: HubDone.saved) => l10n.extFormSaved,
    HubOff() => l10n.off,
    HubNewer(:final version, isPaused: true) => l10n.extRowNewerPaused(
      _isolated(version),
      _name,
    ),
    HubNewer(:final version) => l10n.extRowNewer(_isolated(version)),
    HubNewSource(:final source) => l10n.extRowMoved(sourceOf(source)),
    HubNoLongerListed() => l10n.catalogErrorNotListed,
    HubTesting() => l10n.extTesting,
    HubTested(count: 0) => l10n.extTestNone,
    HubTested(:final count, :final height) => _line([
      l10n.extTestSources(count),
      if (height != null) l10n.extTestHeight('$height'),
    ])!,
    // A sentence of ours says by itself what is wrong, and has two short lines.
    HubTestFault(:final words?) => l10n.extTestFailedWhy(
      firstSentence(named(words)),
    ),
    final HubTestFault note => switch (_faultOf(note)) {
      final why? => firstSentence(why),
      null => l10n.extTestFailed,
    },
    HubPasswordMissing(:final isLost) =>
      isLost ? l10n.extPasswordMissing : l10n.extFormPasswordShut,
    HubLeftOut(:final beside) => l10n.extLeftOut(named(beside)),
  };

  /// Why a test failed: the extension's own words, or a sentence; null for one
  /// that gave none.
  String? _faultOf(HubTestFault note) => switch (note) {
    HubTestFault(:final words?) => named(words),
    HubTestFault(fault: CatalogFault(code: CatalogFaultCode.loadFailed)) =>
      null,
    HubTestFault(:final fault) => reason(fault),
  };

  /// How it stands with an extension's own window, and why, where it came to
  /// nothing: in its own words when it [quotes] them.
  ({String what, String? why}) _windowed(
    ExtensionWindow window, {
    required bool quotes,
  }) => switch (window) {
    ExtensionWindowOpening(kind: ExtensionWindowKind.settings) => (
      what: l10n.extWindowOpening,
      why: null,
    ),
    ExtensionWindowOpening(kind: ExtensionWindowKind.messages) => (
      what: l10n.extWindowOpeningMessages,
      why: null,
    ),
    ExtensionWindowApplying() => (what: l10n.extWindowApplying, why: null),
    ExtensionWindowFailed(:final problem, :final fault, :final words) => (
      what: switch (problem) {
        ExtensionWindowProblem.noWindow => l10n.extWindowNone,
        ExtensionWindowProblem.noMessages => l10n.extWindowNoMessages,
        ExtensionWindowProblem.notOpened => l10n.extWindowNotOpened,
        ExtensionWindowProblem.stopped => l10n.extWindowStopped,
        ExtensionWindowProblem.notApplied => l10n.extWindowNotApplied,
      },
      why: switch (fault) {
        _ when quotes && words != null => named(words),
        null => null,
        // That it doesn't load is said already, or its window is what counts.
        CatalogFault(code: CatalogFaultCode.loadFailed) => null,
        final fault => reason(fault),
      },
    ),
    ExtensionWindowApplied() ||
    // No row has a note of these.
    ExtensionWindowNone() ||
    ExtensionWindowOpen() => (what: l10n.extWindowApplied, why: null),
  };

  /// Where the site's check stands that [at] is held by, short enough for a
  /// row: the sentences of [siteCheckText] take up to four lines on a phone,
  /// and belong to the detail.
  String site(HubAtSite at) {
    final host = _isolated(siteCheckHostOf(at.host));
    return switch (at.state) {
      HostCheckState.needsPerson => l10n.checkLineNeedsYou(host),
      HostCheckState.opening => l10n.searchCheckStateOpening,
      HostCheckState.checking => l10n.extCheckRunning(host),
      HostCheckState.unreachable => l10n.extCheckUnreachable(host),
      HostCheckState.blocked => l10n.extCheckBlocked(host),
      HostCheckState.sentElsewhere => l10n.extCheckElsewhere(host),
      HostCheckState.stillNotCleared => l10n.extCheckNotCleared(host),
      HostCheckState.outdated => l10n.extCheckOutdated,
      HostCheckState.ineffective => l10n.extCheckRefused(host),
      HostCheckState.keepsAsking => l10n.extCheckKeepsAsking(host),
      HostCheckState.cleared => siteCheckText(
        l10n,
        HostCheckState.cleared,
        canUpdate: at.canUpdate,
      ),
    };
  }

  /// A host and a version go from left to right on every page. On one that goes
  /// the other way each is set apart.
  String _isolated(String text) => switch (_page) {
    TextDirection.rtl => '${Unicode.LRI}$text${Unicode.PDI}',
    TextDirection.ltr => text,
  };

  /// Why something failed, whole; with [isCollection], with a collection.
  String reason(
    CatalogFault fault, {
    String? words,
    bool githubProxy = false,
    bool isCollection = false,
  }) => faultTextOf(
    l10n,
    fault,
    system: system,
    offerGithubProxy: githubProxy,
    isCollection: isCollection,
    words: words,
  );

  /// No space follows a full stop in Chinese and Japanese. A host and a version
  /// have full stops too, and there it is no end.
  static final RegExp _sentenceEnd = RegExp(r'[.।۔]\s|。');

  /// The first of [text]'s sentences, without its full stop: what a row has
  /// room for. The rest says what helps, and the row has a button for that.
  static String firstSentence(String text) {
    // A reason in another direction than its page is set apart as a whole.
    final isApart = text.startsWith(Unicode.FSI) && text.endsWith(Unicode.PDI);
    final said = isApart ? text.substring(1, text.length - 1) : text;
    final end = said.indexOf(_sentenceEnd);
    if (end < 0) return text;
    final first = said.substring(0, end);
    return isApart ? '${Unicode.FSI}$first${Unicode.PDI}' : first;
  }

  /// The second line of [row], a repository or a collection: how many of what it
  /// lists is installed, or what is wrong with its list. [whole], for its own
  /// page, says when it was checked as well.
  String repositoryLine(
    HubRepositoryRow row,
    DateTime now, {
    bool whole = false,
  }) {
    final HubRepositoryRow(:state, :isCollection, :installed) = row;
    if (row.control is HubBusy && row.site == null) return l10n.extHubChecking;
    final when = checked(row.checkedAt, now);
    final lists = row.lists ?? 0;
    return switch (state) {
      HubListState.unread => l10n.extNotChecked,
      HubListState.removed => _line([
        l10n.extRowRemoved,
        if (row.left > 0) l10n.extLeftRow(row.left),
      ])!,
      HubListState.failed => _line([
        row.fault == signInFault ? l10n.wifiSignInTitle : l10n.extRepoFailed,
        when,
      ])!,
      HubListState.empty => _line([l10n.extRepoEmpty, when])!,
      HubListState.listed => _line([
        if (isCollection)
          l10n.extCollectionFollows(lists)
        else if (installed == 0)
          listed(lists)
        // It may list fewer than it did.
        else if (installed > lists)
          installedOf(installed)
        else if (_areScrapers)
          l10n.extOnOfTotal(installed, lists)
        else
          l10n.extInstalledOfTotal(installed, lists),
        if (whole) when,
      ])!,
    };
  }

  /// "5 installed", or on.
  String installedOf(int count) =>
      _areScrapers ? l10n.extCountOn(count) : l10n.extCountInstalled(count);

  /// What the list of all that is installed is called, or of all that is on.
  String get installedTitle =>
      _areScrapers ? l10n.enabled : l10n.extListInstalled;

  /// Under it: "9 extensions · 1 update available", and "1 needs attention" in
  /// its place while one waits for the person.
  String installedLine(HubRows rows) => _line([
    listed(rows.installed),
    if (rows.waiting > 0)
      l10n.extHubAttention(rows.waiting)
    else if (rows.updates > 0)
      l10n.cloudStreamUpdatesAvailable(rows.updates),
  ])!;

  /// "14 providers": how many extensions a repository lists.
  String listed(int count) => switch (noun) {
    HubNoun.provider => l10n.extCountProviders(count),
    HubNoun.extension || HubNoun.addOn => l10n.extCountExtensions(count),
    HubNoun.scraper => l10n.extCountScrapers(count),
  };

  /// The way to delete what [count] extensions of a removed repository left:
  /// "Delete their settings".
  String forgetLeft(int count) =>
      count == 1 ? l10n.extLeftForgetOne : l10n.extLeftForget;

  /// How far an "Install all" is: "Installing 3 of 12…", or how it ended,
  /// "58 installed, 2 failed", and what it left alone.
  String installAll(InstallAllCount count) => count.isOver
      ? [installAllEnd(count), ?installAllLeft(count)].join(' · ')
      : l10n.extInstallingOf(count.at, count.total);

  /// "58 installed, 2 failed"; "Stopped, 18 installed" when the person ended it.
  String installAllEnd(InstallAllCount count) => partsInARow(l10n, [
    if (count.isStopped) l10n.extInstallStopped,
    l10n.extCountInstalled(count.installed),
    if (count.failed > 0) l10n.extCountFailed(count.failed),
  ]);

  /// "3 come from another repository"; null for none.
  String? installAllLeft(InstallAllCount count) =>
      count.elsewhere > 0 ? l10n.extCountElsewhere(count.elsewhere) : null;

  /// Why the list of [row] couldn't be read, whole; null when it could, and while
  /// it is being read. [githubProxy] as in [reason].
  String? listFault(HubRepositoryRow row, {required bool githubProxy}) =>
      switch (row) {
        HubRepositoryRow(control: HubBusy()) => null,
        HubRepositoryRow(site: final at?) => siteCheckText(
          l10n,
          at.state,
          elsewhere: at.elsewhere,
          canUpdate: at.canUpdate,
        ),
        HubRepositoryRow(state: HubListState.failed, fault: final fault?) =>
          reason(
            fault,
            githubProxy: githubProxy,
            isCollection: row.isCollection,
          ),
        _ => null,
      };

  /// The third line of [row]: the site its list waits for, else what a check
  /// changed in this visit, else the extension that added it. A collection that it
  /// is from stands on its own page.
  String? repositoryNote(HubRepositoryRow row) => switch (row) {
    HubRepositoryRow(site: final at?) => site(at),
    HubRepositoryRow(changed: final changed?) => _line([
      if (changed.updated.isNotEmpty)
        l10n.extHubUpdated(changed.updated.length),
      if (changed.fresh > 0) l10n.extCountNew(changed.fresh),
      if (changed.gone > 0) l10n.extCountGone(changed.gone),
    ]),
    HubRepositoryRow(addedBy: final name?) => l10n.extAddedBy(named(name)),
    _ => null,
  };

  /// "2 new", at the end of a repository's row; null for none, and where its
  /// third line counts them.
  String? freshCount(HubRepositoryRow row) =>
      row.fresh > 0 && (row.changed?.fresh ?? 0) == 0
      ? l10n.extCountNew(row.fresh)
      : null;

  /// [freshCount] as a number alone, for a list without room for the word.
  String? freshNumber(HubRepositoryRow row) =>
      freshCount(row) == null ? null : '${row.fresh}';

  /// What [row] is called.
  String nameOf(HubRow row) => switch (row) {
    HubExtensionRow(:final item) => item.name,
    HubRepositoryRow(:final name) => name.shown ?? l10n.repositoryGeneric,
  };

  /// The repository [name] where a person decides whether to trust it: what it
  /// calls itself, and where it is.
  String trusted(HubName? name) {
    final said = name?.name, place = name?.place;
    return switch ((said, place)) {
      (null, null) => l10n.repositoryGeneric,
      (null, final place?) => _isolated(place),
      (final said?, null) => _own(said),
      (final said?, final place?) => '${_own(said)} (${_isolated(place)})',
    };
  }

  String _own(String text) => keptInOwnDirection(text, page: _page);

  // A row's control.

  /// What [row]'s button says, and what a screen reader calls it: the word
  /// alone says nothing of which of a hundred it belongs to. Null for a row
  /// without one, or one at work, whose name says that.
  ({String? label, String name})? control(HubRow row) {
    final name = nameOf(row);
    String named(String word) => '$word, $name';
    return switch (row.control) {
      HubNoControl() => null,
      HubBusy() => (label: null, name: named(_workOf(row))),
      HubCancel() => (label: l10n.cancel, name: named(l10n.cancel)),
      HubSettings() => (label: l10n.settings, name: named(l10n.settings)),
      HubInstall(copy: true) => (
        label: l10n.extInstallCopy,
        name: l10n.extInstallCopyNamed(name),
      ),
      HubInstall() => (label: l10n.install, name: l10n.extInstallNamed(name)),
      HubUpdate() => (
        label: l10n.cloudStreamUpdate,
        name: named(l10n.cloudStreamUpdate),
      ),
      HubWay(:final way) => switch (wayLabel(way)) {
        final word? => (label: word, name: named(word)),
        null => null,
      },
    };
  }

  String _workOf(HubRow row) => switch (row) {
    HubExtensionRow(note: final HubNote at) => note(at),
    HubRepositoryRow(site: final at?) => site(at),
    _ => l10n.extHubChecking,
  };

  /// The word on the button that [way] is; null for none.
  String? wayLabel(FaultWay way) => switch (way) {
    FaultWay.none => null,
    FaultWay.retry => l10n.retry,
    FaultWay.network => l10n.network,
    FaultWay.verify => l10n.clearanceVerify,
    FaultWay.browser => l10n.extUpdateWebView,
    FaultWay.signIn => l10n.wifiSignInOpen,
  };

  // The detail.

  /// [name] in a sentence, or by itself.
  String named(String name) => keptInOwnDirection(name, page: _page);

  /// What [source] is called.
  String sourceOf(HubSource source) =>
      named(source.name.shown ?? l10n.repositoryGeneric);

  /// What [act]'s button says. Under way it says that, in [detail]'s words.
  String act(HubAct act, HubDetail detail) => switch (act) {
    HubAct(isBusy: true) => switch (detail.row.note) {
      final note? => this.note(note),
      null => l10n.extHubChecking,
    },
    HubAct(kind: HubActKind.install) => l10n.install,
    HubAct(kind: HubActKind.again) => l10n.retry,
    HubAct(kind: HubActKind.verify) => l10n.clearanceVerify,
    HubAct(kind: HubActKind.network) => l10n.network,
    HubAct(kind: HubActKind.browser) => l10n.extUpdateWebView,
    HubAct(kind: HubActKind.signIn) => l10n.wifiSignInOpen,
    HubAct(kind: HubActKind.update) => l10n.cloudStreamUpdate,
    HubAct(isCancel: true) => l10n.cancel,
    HubAct(kind: HubActKind.settings) => l10n.settings,
    HubAct(kind: HubActKind.support, :final count) => l10n.extSupportCount(
      count,
    ),
    HubAct(kind: HubActKind.link, :final host) => l10n.extOpenSite(
      _isolated(siteCheckHostOf(host!)),
    ),
    // One that didn't work is tried again by the same button.
    HubAct(kind: HubActKind.test) => switch (detail.row.note) {
      HubNotLoading() || HubTestFault() => l10n.retry,
      _ => l10n.extTest,
    },
    HubAct(kind: HubActKind.stopTest) => l10n.cancel,
    HubAct(kind: HubActKind.useKept, :final kept) => switch (kept!.name) {
      final name? => l10n.extKeptUseFrom(trusted(name)),
      null => l10n.extKeptUseOld,
    },
    HubAct(kind: HubActKind.installFrom, :final from) => l10n.extInstallFrom(
      sourceOf(from!.source),
    ),
    HubAct(kind: HubActKind.remove) => l10n.cloudStreamRemove,
    HubAct(kind: HubActKind.forget) => l10n.extForget,
  };

  /// The verb of [act] alone, where [this.act] says more than that.
  String? verb(HubAct act) => switch (act.kind) {
    HubActKind.installFrom => l10n.install,
    HubActKind.useKept => l10n.extKeptUse,
    HubActKind.forget => l10n.delete,
    _ => null,
  };

  /// That the settings [kept] is about are there, and that the copy that is
  /// there can't read them.
  String kept(HubKept kept) => switch (kept.name) {
    final name? => l10n.extKeptFrom(trusted(name)),
    null => l10n.extKeptOld,
  };

  /// What [detail] says over its buttons, and more about it; null while there is
  /// nothing to say, and while something is under way: its button says that.
  /// [githubProxy] as in [reason]. Without [quotes] it leaves out what the
  /// extension wrote itself.
  ({String title, String? more})? state(
    HubDetail detail, {
    required bool githubProxy,
    bool quotes = true,
  }) => switch (detail.row.note) {
    final HubAtSite note => switch ((
      site(note),
      siteCheckText(
        l10n,
        note.state,
        elsewhere: note.elsewhere,
        canUpdate: note.canUpdate,
      ),
    )) {
      (final short, final whole) => (
        title: short,
        more: whole == short ? null : whole,
      ),
    },
    final HubFailed note => (
      title: this.note(note),
      more: reason(note.fault, githubProxy: githubProxy),
    ),
    HubNotLoading(:final fault, :final words) => (
      title: reason(
        fault,
        words: quotes ? words : null,
        githubProxy: githubProxy,
      ),
      more: null,
    ),
    HubAtWindow(:final window) => switch (_windowed(window, quotes: quotes)) {
      (:final what, :final why) => (title: what, more: why),
    },
    final HubTested note when note.count == 0 => (
      title: this.note(note),
      more: l10n.extTestNoneWhy,
    ),
    final HubTestFault note => (
      title: l10n.extTestFailed,
      more: _faultOf(note),
    ),
    final HubPasswordMissing note => (
      title: this.note(note),
      more: note.isLost ? l10n.extPasswordMissingWhy : null,
    ),
    final HubLeftOut note => (title: this.note(note), more: l10n.extLeftOutWhy),
    final HubSaid note when note.done == HubDone.removed => (
      title: this.note(note),
      more: switch (detail.own) {
        [HubAct(kind: HubActKind.install, :final from?), ...] =>
          l10n.extDetailUndo(sourceOf(from.source)),
        _ => null,
      },
    ),
    // Where its updates come from is one of the facts under it.
    final HubNote note
        when note is! HubOff && note is! HubWorking && note is! HubNewSource =>
      (title: this.note(note), more: null),
    _ when detail.row.isUnlisted && !detail.isAtWork => (
      title: l10n.extNotInAnyRepository,
      more: l10n.extDetailUnlisted,
    ),
    _ => null,
  };

  /// What is known about [detail]'s extension, in the plan's order. [providers]
  /// says how many of its providers are off, if any are.
  List<({String label, String value})> facts(
    HubDetail detail, {
    String? providers,
  }) {
    final ShelfItem(:id, :authors, :languages, :types, :formats, :bytes) =
        detail.item;
    final version = detail.row.version;
    final offered = detail.offered;
    return [
      if (providers != null) (label: l10n.extFormProviders, value: providers),
      if (detail.updatesFrom case final source?)
        (label: l10n.extDetailUpdatesFrom, value: sourceOf(source)),
      if (detail.alsoIn.isNotEmpty)
        (
          label: l10n.extDetailAlsoIn,
          value: [
            for (final copy in detail.alsoIn)
              _line([
                copy.source.name.shown ?? l10n.repositoryGeneric,
                if (copy.version case final version?) versionOf(version),
              ])!,
          ].join('\n'),
        ),
      if (version != null)
        (
          label: l10n.version,
          value: offered == null || offered == version
              ? named(version)
              : l10n.extDetailVersionNewer(
                  _isolated(version),
                  _isolated(offered),
                ),
        ),
      if (authors.isNotEmpty)
        (
          label: l10n.extDetailAuthors,
          value: namesInARow(l10n, authors.map(named)),
        ),
      if (languages.isNotEmpty)
        (
          label: l10n.extDetailLanguages,
          value: namesInARow(l10n, languages.map(_code).map(named)),
        ),
      if (types.isNotEmpty)
        (label: l10n.extDetailTypes, value: namesInARow(l10n, kinds(types))),
      if (formats.isNotEmpty)
        (
          label: l10n.extDetailFormats,
          value: namesInARow(l10n, formats.map(named)),
        ),
      if (bytes != null)
        (
          label: l10n.extDetailSize,
          value: named(formatFileSize(bytes, fractionDigits: 0)),
        ),
      // A scraper's is made of its repository's address, and tells nobody
      // anything; CloudStream's begins with it.
      if (!_areScrapers)
        (
          label: l10n.extDetailPackage,
          value: named(
            system == ExtensionSystem.cloudstream
                ? cloudStreamNameIn(id)
                : id.id,
          ),
        ),
    ];
  }

  /// What a repository's removal does, as long as its plan isn't known.
  String get removalAtOnce =>
      _areScrapers ? l10n.extRemoveScrapers : l10n.extRemoveRepoOnly;

  /// What [plan], a repository's removal, will do (6C-R15): whole sentences.
  /// [nameOf] gives the name of the repository at an address. Of scrapers it
  /// says how many are on: [on], as the repository's row does. The plan names
  /// also those that are switched on and can't run on this device.
  String removal(
    CatalogRemoval plan, {
    required String? Function(String url) nameOf,
    int? on,
  }) {
    final CatalogRemoval(:goes, :moves, :to, :stays, :collections) = plan;
    String name(String url) => named(nameOf(url) ?? l10n.repositoryGeneric);
    // Of scrapers nothing moves and nothing stays: they are their repository's.
    if (_areScrapers) {
      return [
        l10n.extRemoveScrapers,
        l10n.extRemoveScrapersOn(on ?? goes.length),
      ].join(' ');
    }
    return [
      if (goes.isNotEmpty) ...[
        _areExtensions
            ? l10n.extRemoveRepoGoesExtensions(goes.length)
            : l10n.extRemoveRepoGoes(goes.length),
        l10n.extRemoveRepoSettings,
      ] else
        l10n.extRemoveRepoOnly,
      if (goes.isEmpty && moves.isEmpty && stays.isEmpty)
        l10n.extRemoveRepoNothing,
      if (to != null) l10n.extRemoveRepoMoves(moves.length, name(to)),
      if (stays.isNotEmpty)
        _areExtensions
            ? l10n.extRemoveRepoStaysExtensions(stays.length)
            : l10n.extRemoveRepoStays(stays.length),
      for (final url in collections) l10n.extRemoveRepoUnfollows(name(url)),
    ].join(' ');
  }

  /// What a toast says of the [end] of a work on [name], when nobody sees its
  /// row (6C-R14); null for one that says nothing. Not what GitHub proxy could
  /// do: it has two lines.
  ({String text, String? title})? told(HubWork? end, String name) {
    final who = named(name);
    return switch (end) {
      HubWorkDone(:final action) => switch (action) {
        HubAction.install => (text: l10n.extToastInstalled(who), title: null),
        HubAction.update => (text: l10n.extToastUpdated(who), title: null),
        HubAction.remove => (
          text: l10n.cloudStreamUninstalled(who),
          title: null,
        ),
        HubAction.load || HubAction.save => null,
      },
      HubWorkFailed(action: HubAction.load) => null,
      HubWorkFailed(:final action, :final fault) => (
        text: reason(fault),
        title: switch (action) {
          HubAction.update => l10n.extToastUpdateFailed(who),
          HubAction.remove => l10n.extToastRemoveFailed(who),
          _ => l10n.extToastInstallFailed(who),
        },
      ),
      HubWorkRuns() || null => null,
    };
  }

  /// What [act] waits for, or why it is dimmed, for who can't see that. [note] is
  /// what its row says.
  String? waits(HubAct act, HubNote? note) => switch (act.nothing) {
    HubNothing.none => l10n.extFormNothing,
    HubNothing.off => l10n.off,
    null => act.isOff && note != null ? this.note(note) : null,
  };

  /// The question before [name] is removed: what stays of it.
  String removeBody(String name) => _areExtensions
      ? '${l10n.extRemoveBodyBookmarks(name)} ${l10n.extRemoveRepoSettings}'
      : l10n.extRemoveBody(name);

  /// What leads to all that is known about an extension, on a TV.
  String get about => switch (noun) {
    HubNoun.provider => l10n.extAboutProvider,
    HubNoun.extension || HubNoun.addOn => l10n.extAboutExtension,
    HubNoun.scraper => l10n.extAboutScraper,
  };

  /// What a toast says once all of a repository's were switched on or off:
  /// [count] of them, for the others were already.
  String switchedAll({required bool on, required int count}) =>
      on ? l10n.extTurnedOn(count) : l10n.extTurnedOff(count);

  // The page.

  /// The title and the line of a hub without a repository.
  ({String title, String body}) get firstRun => switch (noun) {
    HubNoun.provider => (
      title: l10n.extFirstRunTitle,
      body: l10n.extFirstRunBody,
    ),
    HubNoun.extension || HubNoun.addOn => (
      title: l10n.extFirstRunExtensionsTitle,
      body: l10n.extFirstRunExtensionsBody,
    ),
    HubNoun.scraper => (
      title: l10n.extFirstRunScrapersTitle,
      body: l10n.extFirstRunScrapersBody,
    ),
  };

  /// In the place of the row of all that is installed, while nothing is.
  String get nothingInstalled => switch (noun) {
    HubNoun.provider => l10n.extNothingInstalled,
    HubNoun.extension || HubNoun.addOn => l10n.extNothingInstalledExtensions,
    HubNoun.scraper => l10n.extNothingOn,
  };

  /// The hint of the search field, over [count] extensions.
  String searchHint(int count) => switch (noun) {
    HubNoun.provider => l10n.extSearchHint(count),
    HubNoun.extension => l10n.extSearchHintExtensions(count),
    HubNoun.scraper => l10n.extSearchHintScrapers(count),
    HubNoun.addOn => l10n.extAddonSearchHint(count),
  };

  /// That a search for [query] found nothing.
  String noMatch(String query) => switch (noun) {
    HubNoun.provider => l10n.extNoMatch(query),
    HubNoun.extension => l10n.extNoMatchExtensions(query),
    HubNoun.scraper => l10n.extNoMatchScrapers(query),
    HubNoun.addOn => l10n.extAddonNoMatch(query),
  };

  /// The caption over the rows of [section], "In use · 3"; without a [count], the
  /// word alone. [isAll] says of the repositories that there are no others.
  String caption(HubSectionKind section, int count, {bool isAll = false}) {
    final name = switch (section) {
      HubSectionKind.installed => _areScrapers ? l10n.enabled : l10n.installed,
      HubSectionKind.inUse => l10n.extReposInUse,
      HubSectionKind.listed => l10n.extSectionListed,
      HubSectionKind.repositories =>
        isAll ? l10n.repositories : l10n.extReposMore,
      HubSectionKind.collections => l10n.extReposFollowed,
    };
    return count > 0 ? '$name · $count' : name;
  }

  /// A chip of a page's filter, "Movies", or with how many it takes, "All 42".
  String filter(String name, [int? count]) =>
      count == null ? name : '$name $count';

  /// That only what is there now shows: "Installed 5".
  String filterThere(int count) =>
      filter(_areScrapers ? l10n.on : l10n.installed, count);

  /// The language [code] by [nameOf], the app's table of them, with its region:
  /// "Portuguese (BR)". One that the table doesn't know stays as it is written.
  String language(String code, String? Function(String code) nameOf) {
    final parts = code.split('-');
    final name = _isCode.hasMatch(code) ? nameOf(parts.first) : null;
    return name == null
        ? named(_code(code))
        : parts.length == 1
        ? name
        : '$name (${parts.skip(1).join('-').toUpperCase()})';
  }
}
