/// What a press on a download does, wherever its control stands (plan 4E, Tasks
/// 4E-7 and 4E-8): it begins one, shows how one is doing, or offers what is there.
library;

import 'dart:async' show Completer, Timer, unawaited;

import 'package:flutter/widgets.dart'
    show BuildContext, Directionality, TextDirection, VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToast, NfToastAction, NfToastKind, NfToasts, showNfAlert;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, SettingsPage, StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/background/network_is_metered_provider.dart'
    show networkIsMeteredProvider;
import 'package:skystream/common/downloads/delete_question.dart';
import 'package:skystream/common/downloads/download_progress_dialog.dart';
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/common/downloads/link_looks.dart' show LinkLooks;
import 'package:skystream/common/downloads/link_problem.dart'
    show isMagnet, problemOf;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show debridSettingsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesPurpose, SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;
import 'package:skystream/common/l10n/own_direction.dart'
    show keptInOwnDirection;
import 'package:skystream/common/metadata/title_ids.dart' show TitleIds;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/sources/source_debrid.dart' show debridFileOf;
import 'package:skystream/features/title/application/download_flow.dart';
import 'package:skystream/features/title/application/download_presses.dart';
import 'package:skystream/features/title/application/provider_links.dart';
import 'package:skystream/features/title/application/several_downloads.dart'
    show queueLike;
import 'package:skystream/features/title/application/title_download.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/presentation/download_dialogs.dart';
import 'package:skystream/features/title/presentation/overlay_opener.dart';
import 'package:skystream/features/title/presentation/pick_link.dart';
import 'package:skystream/features/title/presentation/play_elsewhere.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

part 'download_press.g.dart';

/// How long a provider's links wait at most to hear whether debrid is set up.
const Duration _kDebridWait = Duration(seconds: 2);

/// How long the question whether this is mobile data may take.
const Duration _kMeteredWait = Duration(seconds: 1);

/// How long a link that was picked may take to begin before a dialog says what it
/// waits for. Most of them were asked while the list was open.
const Duration _kAtOnce = Duration(milliseconds: 300);

/// The same where its control shows meanwhile that it begins.
const Duration _kInItsRow = Duration(seconds: 2);

/// Which download was pressed: that of [episode], or of the film for null, on
/// [page], and how it was doing, null for none.
typedef DownloadPress = ({
  TitlePageKey page,
  Episode? episode,
  DownloadState? state,
});

/// What a press on a download control does, and a pick of Download in an
/// episode's menu. The context is the page's.
///
/// Every dialog of it opens over the page alone: a second press in the same
/// frame, or one while anything lies over the page, does nothing. The focus goes
/// back to the control, which shows what became of it. A toast says what it can't:
/// how large a download is that has begun without a question, where it goes, and
/// how to take that back; or that a torrent waits for the person's debrid service.
///
/// **Every press counts,** however fast they come. A provider is asked with nothing
/// over the page, and the control shows from the press on that the download is
/// taken ([TakenDownloads]). Those that are pressed meanwhile on the same title
/// stand in line behind it, and go into the queue with its source once it has begun,
/// as ticked ones do; when nothing comes of it, the next one is asked for.
@Riverpod(keepAlive: true)
void Function(BuildContext context, DownloadPress press) downloadPressed(
  Ref ref,
) {
  final lines = <String, List<_Pressed>>{};
  return (context, press) {
    final saves = ref.read(press.page.saves);
    final downloads = ref.read(titleDownloadsProvider);
    if (saves == null || downloads == null || !isOnTop(context)) return;
    if (ref.read(downloadPressesProvider).afterPick.isResting) return;
    final pressed = _Pressed(ref, context, press, saves, downloads);
    final taken = lines[pressed._id.title]
        ?.where((it) => it._id == pressed._id)
        .firstOrNull;
    if (taken != null) return unawaited(taken.showTaken(context));
    // It is in the queue, and the page will hear of it in a moment.
    if (press.state == null &&
        ref.read(takenDownloadsProvider).containsKey(pressed._id)) {
      return;
    }
    unawaited(switch (press.state?.phase) {
      null when saves.title.origin is ProviderOrigin => pressed.standInLine(
        lines,
      ),
      null => pressed.begin(),
      DownloadPhase.done => pressed.offerSaved(),
      DownloadPhase.queued ||
      DownloadPhase.starting ||
      DownloadPhase.running ||
      DownloadPhase.paused ||
      DownloadPhase.waiting ||
      DownloadPhase.failed => pressed.showProgress(),
    });
  };
}

/// Saves several episodes at once (4E-R5): all of [episodes], in that order, for
/// each of which a download can begin (`episodesToSave`).
///
/// The person picks a link for the first as for one alone, and is told that the
/// others follow. They are queued behind it without one. [onBegun] is called once
/// the first has begun, and a toast says how many come. Nothing happens to any of
/// them when the person goes back before that.
@Riverpod(keepAlive: true)
void Function(
  BuildContext context,
  TitlePageKey page,
  List<Episode> episodes, {
  required VoidCallback onBegun,
})
episodesDownloadPressed(Ref ref) =>
    (context, page, episodes, {required onBegun}) {
      final saves = ref.read(page.saves);
      final downloads = ref.read(titleDownloadsProvider);
      if (saves == null || downloads == null || !isOnTop(context)) return;
      final first = episodes.first;
      final press = (page: page, episode: first, state: saves.stateOf(first));
      final pressed = _Pressed(
        ref,
        context,
        press,
        saves,
        downloads,
        ticked: episodes.sublist(1),
        onBegun: onBegun,
      );
      unawaited(pressed.begin());
    };

/// Shows the download there is already as a link in the title's sources panel is
/// pressed: the same dialogs, over the panel, whose context it gets. A saved copy
/// is given to `play`, with where to begin, once the panel has gone; and
/// "Select another source" leads back to the panel.
@Riverpod(keepAlive: true)
void Function(BuildContext context, DownloadPress press, PlayFromLinks play)
linkDownloadPressed(Ref ref) => (context, press, play) {
  final saves = ref.read(press.page.saves);
  final downloads = ref.read(titleDownloadsProvider);
  if (saves == null || downloads == null || !isOnTop(context)) return;
  final pressed = _Pressed(ref, context, press, saves, downloads, play: play);
  unawaited(
    press.state?.phase == DownloadPhase.done
        ? pressed.offerSaved()
        : pressed.showProgress(),
  );
};

/// Closes the sources panel and plays a saved copy, from a place in it.
typedef PlayFromLinks = void Function(DownloadedCopy copy, Duration? at);

/// One press, and all that follows from it.
final class _Pressed {
  _Pressed(
    this._ref,
    this._context,
    this._press,
    this._saves,
    this._downloads, {
    this._play,
    this._ticked = const [],
    this._onBegun,
  }) : _l10n = AppLocalizations.of(_context)!,
       _toasts = NfToasts.of(_context),
       _direction = Directionality.of(_context) {
    _name = downloadNameOf(_saves.title, switch (_episode) {
      final episode? => _ref.read(_page.names).of(episode),
      null => null,
    }, _l10n);
  }

  /// What plays a copy, when the press came from the sources panel.
  final PlayFromLinks? _play;

  final Ref _ref;
  final BuildContext _context;
  final DownloadPress _press;
  final TitleSavesState _saves;
  final TitleDownloads _downloads;

  /// The episodes that were ticked after the one that was pressed, and what is
  /// called once that one has begun. Null unless ticked ones are saved at once.
  final List<Episode> _ticked;
  final VoidCallback? _onBegun;

  /// The line it stands in, whose first is asked for; null for one that is in none.
  List<_Pressed>? _line;

  /// Whether it is in the queue, for one that stands in line.
  bool _hasBegun = false;

  /// Ends the asking of the provider, for one that stands in line.
  final CallScope _scope = CallScope();

  /// Begins with the press: what comes right after it is the second of two.
  final SecondPress _second = SecondPress()..begin();

  /// The episodes that are saved after this one, from the same source.
  List<Episode> get _others => [
    ..._ticked,
    for (final it in _behind) ?it._episode,
  ];

  /// The control, for the focus.
  final Opener _opener = Opener();

  TitlePageKey get _page => _press.page;
  Episode? get _episode => _press.episode;

  // Read with the press: what has to be said may come after the page has gone.
  final AppLocalizations _l10n;
  final NfToasts _toasts;
  final TextDirection _direction;
  late final String _name;

  late final DownloadId _id = DownloadId.of(_saves.item, _episode);
  late final SourcesRequest _request = SourcesRequest(
    title: _saves.title,
    episode: _episode,
  );

  /// How the download is doing, as the page knows it.
  ProviderListenable<DownloadState?> get _state =>
      _page.saves.select((saves) => saves?.stateOf(_episode));

  late final DownloadPresses _presses = _ref.read(downloadPressesProvider);
  late final TakenDownloads _taken = _ref.read(takenDownloadsProvider.notifier);

  /// Takes the download, and shows that at once. It is asked for now, or in its turn
  /// when another one of [lines] with the same title comes first.
  Future<void> standInLine(Map<String, List<_Pressed>> lines) async {
    if (!_saves.offersNew) return;
    final title = _id.title;
    if (lines[title] case final line?) {
      _line = line..add(this);
      return _taken.put(_id, TakenDownload.waits);
    }
    final line = _line = lines[title] = [this];
    try {
      while (line.isNotEmpty) {
        final first = line.first;
        await first._beginInTurn();
        first._leave();
      }
    } finally {
      _leaveAll(line);
      lines.remove(title);
    }
  }

  /// It is in the queue by now ([_hasBegun]), or nothing comes of it.
  void _leave() {
    _line?.remove(this);
    final isUnheard =
        _hasBegun && _context.mounted && _ref.read(_state) == null;
    isUnheard ? _taken.begun(_id) : _taken.drop(_id);
  }

  static void _leaveAll(Iterable<_Pressed> those) {
    for (final it in [...those]) {
      it._leave();
    }
  }

  /// Those that stand in line behind it.
  List<_Pressed> get _behind => [
    for (final it in _line ?? const <_Pressed>[])
      if (it != this) it,
  ];

  /// Nothing comes of those behind it either: the person went back.
  void _callOffOthers() => _leaveAll(_behind);

  Future<void> _beginInTurn() async {
    _taken.put(_id, TakenDownload.asks);
    final looks = LinkLooks(_downloads.look);
    try {
      await _beginWith(looks, isForAnother: false, isInLine: true);
    } finally {
      looks.dispose();
    }
  }

  /// Says what it waits for, over the page of [context], where Cancel takes it back.
  /// Nothing where it is about to begin, and for the second of two quick presses.
  Future<void> showTaken(BuildContext context) async {
    final how = _ref.read(takenDownloadsProvider).waitOf(_id);
    if (how == null || _second.isResting) return;
    final opener = Opener();
    final isOff = await showNfAlert<bool>(
      context,
      builder: (_) => WaitsForTurn(id: _id, how: how),
    );
    opener.focus();
    // It can have gone on in the same moment.
    if (!(isOff ?? false) || _ref.read(takenDownloadsProvider)[_id] != how) {
      return;
    }
    how == TakenDownload.asks ? _scope.cancel() : _leave();
  }

  /// Begins the download (4E-R7): the provider is asked for its links, a person
  /// picks one where several will do, it is checked, and it starts ([_save]).
  ///
  /// The one that is called as what they picked for another episode last is taken
  /// without the list, but not when they want another one ([isForAnother]), nor for
  /// several episodes at once.
  ///
  /// "Select another source" offers the same links again, without asking for
  /// them, and says of each that was tried why it didn't do. What their sites say
  /// of them stands in the list as it comes ([LinkLooks]).
  ///
  /// A torrent is among those that will do while debrid is set up (4E-R15). What
  /// debrid says for itself or the account is nothing against the torrent.
  ///
  /// The links of a title that no provider gave are its sources panel's, which
  /// opens for saving (4E-R9).
  Future<void> begin({bool isForAnother = false}) async {
    if (!_saves.offersNew || _play != null) return;
    if (_saves.title.origin is! ProviderOrigin) {
      final request = SourcesRequest(
        title: _saves.title,
        episode: _episode,
        purpose: SourcesPurpose.download,
      );
      return _ref
          .read(_page.linksWanted.notifier)
          .open(
            request,
            together: _onBegun == null
                ? null
                : (count: _others.length + 1, follow: _follow),
          );
    }
    final looks = LinkLooks(_downloads.look);
    try {
      await _beginWith(looks, isForAnother: isForAnother, isInLine: false);
    } finally {
      looks.dispose();
    }
  }

  Future<void> _beginWith(
    LinkLooks looks, {
    required bool isForAnother,
    required bool isInLine,
  }) async {
    final failed = <String, String>{};
    final l10n = _l10n;
    // More of them can be pressed while this one is asked for.
    LinkPurpose purpose() {
      final others = _others.length;
      final firstOf = others == 0
          ? null
          : l10n.titleDownloadFirstOf(others + 1);
      return LinkPurpose(
        title: [l10n.titleSelectSource, ?firstOf].join(' · '),
        icon: NfIcons.download,
        about: firstOf == null && !isInLine
            ? null
            : [?firstOf, _name].join(' · '),
        problem: (link) =>
            failed[link.url] ??
            switch (problemOf(
              link,
              // Asked for a torrent alone, as in [_knowDebrid].
              hasDebrid: isMagnet(link) && _hasDebrid,
            )) {
              null => _saidAgainst(looks.of(link), l10n),
              final problem => downloadProblemText(l10n, problem),
            },
        noneWillDo: l10n.titleDownloadNone,
        ready: _knowDebrid,
        looks: looks,
        usual: isForAnother || _ticked.isNotEmpty
            ? null
            : (links) => _presses.usualIn(_id, links),
      );
    }

    var picked = isInLine
        ? await _askInLine(purpose)
        : await askForLink(_context, _request, purpose());
    while (picked != null &&
        (isInLine || _context.mounted && isOnTop(_context))) {
      final PickedLink(:link, :label, :all, :isChosen) = picked;
      if (isChosen) _presses.afterPick.begin();
      final answer = await _save(
        link,
        label,
        hasAnother: all.hasAnother(link, purpose()),
        known: looks.take(link),
      );
      if (answer is DownloadGoesOn) {
        _hasBegun = true;
        _presses.begun(_id, link, isChosen: isChosen);
      }
      switch (answer) {
        case null:
          return _callOffOthers();
        case DownloadGoesOn(link: final saved)
            when _onBegun != null || _canFollow(saved):
        case DownloadIsThere(link: final saved) when _canFollow(saved):
          return _follow(saved);
        case _ when !_context.mounted:
          return;
        case DownloadGoesOn(link: final saved):
          // A clock on its control doesn't say what it waits for.
          if (isMagnet(saved)) {
            _toasts.show(NfToast(_l10n.libraryDebridFetches));
          }
          return;
        case DownloadIsThere():
          _onBegun?.call();
          final state = _ref.read(_state);
          return state?.phase == DownloadPhase.done
              ? offerSaved()
              : showProgress();
        case WantsAnotherLink(:final problem):
          if (speaksAgainstSource(problem, isByDebrid: isMagnet(link))) {
            failed[link.url] = downloadProblemText(l10n, problem);
          }
          picked = _context.mounted
              ? await pickAnother(_context, all, purpose())
              : null;
          if (picked == null) _callOffOthers();
        case WantsAnotherFolder():
          _callOffOthers();
          return _ref
              .read(appNavigatorProvider)
              .openSettings(SettingsPage.network);
      }
    }
  }

  /// Asks for the link of the one that is first in its line. Null when nothing comes
  /// of it: then that has been said.
  Future<PickedLink?> _askInLine(LinkPurpose Function() purpose) async {
    final answer = await askQuietly(
      _context,
      _request,
      purpose,
      read: _ref.read,
      scope: _scope,
      onHeard: () => _taken.put(_id, TakenDownload.begins),
      l10n: _l10n,
    );
    switch (answer) {
      case QuietlyPicked(:final picked):
        return picked;
      case NobodyPicked():
        _callOffOthers();
      case NoLinkFound(why: final why?):
        _sayLost(why);
      case NoLinkFound():
        break;
    }
    return null;
  }

  /// Says that nothing came of the download, because of [why]: the page has gone,
  /// whose dialog would.
  void _sayLost(String why) => _toasts.show(
    NfToast(
      '${keptInOwnDirection(_name, page: _direction)} · $why',
      title: _l10n.libraryDownloadFailed,
      kind: NfToastKind.error,
    ),
  );

  /// Whether others are saved from a source like [link]. One that debrid still
  /// fetches is nothing that those in line could be like: each has its own turn.
  bool _canFollow(StreamResult link) =>
      _others.isNotEmpty && (_line == null || !isMagnet(link));

  /// The first of several has begun with [link], and the others are queued behind it,
  /// whatever becomes of the page: those that were ticked with it, or those in line,
  /// also the ones that are pressed while this goes on.
  Future<void> _follow(StreamResult link) async {
    // Asked for once the page has gone, they would be looked for anew.
    final found = _context.mounted ? _ref.read(_page.foundIds) : null;
    _onBegun?.call();
    var count = 1, total = 1;
    Future<bool> queue(List<Episode> others) async {
      total += others.length;
      final queued = await queueLike(
        link,
        others,
        downloads: _downloads,
        item: (episode) => _itemOf(episode, found),
      );
      count += queued;
      return queued == others.length;
    }

    await queue(_ticked);
    for (
      var next = _behind.firstOrNull;
      next != null;
      next = _behind.firstOrNull
    ) {
      next._hasBegun = await queue([?next._episode]);
      next._leave();
    }
    _toasts.show(
      // Ticked alone, and a torrent still: it waits until debrid has the file.
      isMagnet(link)
          ? NfToast(_l10n.libraryDebridFetches)
          : count == total
          ? NfToast(_l10n.titleDownloadsBegun(count))
          : NfToast(
              _l10n.titleDownloadsBegunSome(count, total),
              kind: NfToastKind.error,
            ),
    );
  }

  /// The title as [episode] is saved, with the ids that the page has [found]
  /// since, for whoever plays the copy.
  MultimediaItem _itemOf(Episode? episode, TitleIds? found) =>
      found?.on(_saves.item, episode: episode) ?? _saves.item;

  /// Whether the person's debrid service is known to be set up.
  bool get _hasDebrid =>
      _ref.read(debridSettingsProvider).value?.isConfigured ?? false;

  /// Learns whether debrid is set up, where one of the [links] needs it. Only
  /// then: on a Linux the question can open the window for the key ring's
  /// password. A store that takes too long counts as one without a setup.
  Future<void> _knowDebrid(List<StreamResult> links) async {
    if (!links.any(isMagnet)) return;
    try {
      await _ref.read(debridSettingsProvider.future).timeout(_kDebridWait);
    } on Object {
      // It is off then, as for a play.
    }
  }

  /// What [check], which nobody had asked for yet, says against its link, in one
  /// plain sentence. Null for nothing, and for what has to do with this moment
  /// alone: then a pick asks once more.
  static String? _saidAgainst(DownloadCheck? check, AppLocalizations l10n) =>
      switch (check?.problem) {
        final problem? &&
            (DownloadProblem.linkExpired ||
                DownloadProblem.unsupported ||
                DownloadProblem.noSpace ||
                DownloadProblem.tooLarge) =>
          downloadProblemText(l10n, problem),
        _ => null,
      };

  /// Whether a download would use the person's mobile data, or null when nobody
  /// knows. It ends soon, and never with an error.
  Future<bool?> _isOnMobileData() async {
    try {
      return await _ref.read(networkIsMeteredProvider)().timeout(_kMeteredWait);
    } on Object {
      return null;
    }
  }

  /// Saves [link], which the person has picked: it begins at once, and a toast says
  /// so. A dialog comes only where there is something to say or to wait for: what
  /// is wrong with it, that it goes elsewhere than it did, that it takes a while.
  ///
  /// It asks first for a torrent, of which debrid hears nothing before that
  /// (4E-R15), and for mobile data, until they have said yes to that once.
  ///
  /// [known] is what the list has heard of the link.
  Future<DownloadAnswer?> _save(
    StreamResult link,
    String label, {
    required bool hasAnother,
    required Future<DownloadCheck?> known,
  }) async {
    final isTorrent = isMagnet(link);
    final flow = DownloadFlow(
      downloads: _downloads,
      item: _itemOf(
        _episode,
        // Not of a page that has gone: they would be looked for anew.
        _context.mounted ? _ref.read(_page.foundIds) : null,
      ),
      episode: _episode,
      link: link,
      byDebrid: isTorrent
          ? ({required scope, required onStep}) => debridFileOf(
              _ref.read,
              link,
              isEpisode: _request.playedEpisode != null,
              wantsSeason: _others.isNotEmpty,
              scope: scope,
              onStep: onStep,
            )
          : null,
      canWait: _others.isEmpty,
      known: known,
    );
    final isMetered = await _isOnMobileData();
    final asks = isTorrent || isMetered != false && !_presses.isMobileDataFine;
    if (!asks) {
      flow.download();
      await _settles(flow, within: _line == null ? _kAtOnce : _kInItsRow);
    }
    // A site's check can have opened over the page.
    if (flow.step is! DownloadBegun && _context.mounted) {
      await comesOnTop(_context);
    }
    DownloadAnswer? answer;
    if (flow.step case DownloadBegun(:final isNew)) {
      flow.dispose();
      answer = isNew ? DownloadGoesOn(flow.link) : DownloadIsThere(flow.link);
    } else {
      if (!_context.mounted) {
        _sayNotBegun(flow.step, isMetered: isMetered ?? false);
        flow.dispose();
        return null;
      }
      // Its number is only for a link without a name, and has gone into the label.
      final detail = ProviderLink(link, 0).detailIn(_l10n);
      answer = await showNfAlert<DownloadAnswer>(
        _context,
        builder: (_) => ConfirmDownload.of(
          flow,
          name: _name,
          source: [label, ?detail],
          hasAnother: hasAnother,
          others: _others.length,
          isByDebrid: isTorrent,
          isOnMobileData: isMetered ?? false,
        ),
      );
      // Not where no dialog was: the person may have gone on by now.
      _opener.focus();
    }
    if (answer is DownloadGoesOn) {
      if (asks) {
        if (isMetered ?? false) _presses.isMobileDataFine = true;
      } else if (_others.isEmpty) {
        _sayBegun(label, flow.check);
      }
    }
    return answer;
  }

  /// Says that a download which is as far as [step] doesn't begin: the page has gone,
  /// and there was something to ask or to say first.
  void _sayNotBegun(DownloadStep step, {required bool isMetered}) {
    final others = _others.length;
    if (others > 0) {
      return _toasts.show(
        NfToast(
          _l10n.titleDownloadsBegunSome(0, others + 1),
          kind: NfToastKind.error,
        ),
      );
    }
    _sayLost(switch (step) {
      DownloadStopped(:final problem) => downloadProblemText(_l10n, problem),
      _ when isMetered => _l10n.titleDownloadOnMobileData,
      _ => _l10n.titleDownloadNone,
    });
  }

  /// Completes once [flow] has come to rest, or has taken longer than [within].
  static Future<void> _settles(
    DownloadFlow flow, {
    required Duration within,
  }) async {
    final done = Completer<void>();
    void look() {
      final isMoving = switch (flow.step) {
        DownloadChecking() || DownloadStarting() => true,
        _ => false,
      };
      if (!isMoving && !done.isCompleted) done.complete();
    }

    final timer = Timer(within, () {
      if (!done.isCompleted) done.complete();
    });
    flow.addListener(look);
    look();
    await done.future;
    timer.cancel();
    flow.removeListener(look);
  }

  /// Says that the link called [label] is being saved, how large it is and where it
  /// goes, by what its [check] said. What this press has begun can be taken back:
  /// not one that had failed, of which something had arrived.
  void _sayBegun(String label, DownloadCheck? check) {
    final l10n = _l10n;
    _toasts.show(
      NfToast(
        [
          keptInOwnDirection(label, page: _direction),
          if (check != null) ...[
            l10n.downloadSizeIn(check),
            l10n.downloadPlaceIn(check),
          ],
        ].join(' · '),
        title: l10n.titleDownloadBegun,
        action: _press.state == null
            ? NfToastAction(label: l10n.libraryUndo, onPressed: _takeBack)
            : null,
      ),
    );
  }

  /// Ends the download, and the next episode doesn't take its source by itself.
  void _takeBack() {
    _presses.undone(_id);
    unawaited(_downloads.cancel(_id));
  }

  /// Shows how the one on its way is doing, or why it failed. Its Cancel does what
  /// Undo in the toast does, which a remote and a keyboard don't reach.
  Future<void> showProgress() async {
    final orders = downloadOrdersOf(_downloads, _id);
    final wantsAnother = await showDownloadProgress(
      _context,
      orders: (
        pause: orders.pause,
        resume: orders.resume,
        retry: orders.retry,
        drop: _takeBack,
      ),
      name: _name,
      state: _state,
      otherWay: _saves.offersNew || _play != null
          ? _l10n.selectAnotherSource
          : null,
    );
    if (!wantsAnother) return;
    // What opens next gives the focus back to where it is now.
    _opener.focus();
    if (_context.mounted && isOnTop(_context)) {
      await begin(isForAnother: true);
    }
  }

  /// Offers what is saved: Play now, or Delete, which asks first.
  Future<void> offerSaved() async {
    // Looked for once, and heard by the dialog alone.
    final file = _downloads.copyOf(_saves.item, _episode)..ignore();
    final answer = await showNfAlert<SavedAnswer>(
      _context,
      builder: (_) => AlreadyDownloaded(name: _name, state: _state, copy: file),
    );
    _opener.focus();
    if (answer == null || !_context.mounted || !isOnTop(_context)) return;
    switch (answer) {
      case PlaySaved(:final copy):
        final at = _ref
            .read(_page.watch)
            ?.resumeIn(_request.playedEpisode ?? _episode);
        final from = at == null ? null : Duration(milliseconds: at.positionMs);
        if (_play case final play?) return play(copy, from);
        await _ref
            .read(_page.launch.notifier)
            .playCopy(
              _request,
              copy,
              sourceName: _l10n.downloaded,
              prompts: PlayElsewhere(_context),
              at: from,
            );
      case DeleteSaved(:final isReachable):
        await deleteDownload(
          _context,
          _downloads,
          _id,
          name: _name,
          bytes: _ref.read(_state)?.totalBytes,
          isReachable: isReachable,
        );
    }
  }
}
