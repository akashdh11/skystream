/// Asks a link's site whether the link can be saved (plan 5B, R11).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart' show Dio, DioException, Options;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show StreamResult, TmdbConfig;
import 'package:sky_downloads/sky_downloads.dart'
    show
        AskAgain,
        Asker,
        BotCheck,
        EngineLimits,
        FilmFollows,
        PlaylistInstead,
        Refused,
        SiteLink,
        Standing,
        StopSign,
        StreamFound,
        StreamIsFilm,
        StreamLists,
        StreamNotRead,
        StreamParts,
        StreamRefused,
        StreamWish,
        TryAgain,
        TryAgainReason,
        Verdict;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/link_problem.dart';
import 'package:skystream/common/downloads/made_up_list.dart';
import 'package:skystream/common/downloads/stream_choice.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider, skyDioProvider;

part 'site_check.g.dart';

/// The [LinkCheck] that asks the site, with the headers, the names and the
/// reading of the answer that the download itself will use. So what it lets
/// through isn't refused a moment later for a reason of ours.
///
/// It reads the first kilobyte, closes the line, and writes nothing. Where that
/// is a playlist it reads the lists too, and chooses as the download will. It
/// never throws: what goes wrong is an answer too.
final class SiteCheck implements LinkCheck {
  SiteCheck({
    required this._asker,
    required this._sites,
    required this._isOnline,
    required this._choice,
    this.solveLimit = const Duration(minutes: 2),
  });

  final Asker _asker;
  final DownloadSites _sites;

  /// Whether the internet is there, asked only when a site has said nothing
  /// ([isInternetThere]).
  final Future<bool> Function() _isOnline;

  /// What of a stream the person wants.
  final StreamChoice _choice;

  /// How long the site's bot check may take.
  final Duration solveLimit;

  @override
  Future<LinkAnswer> ask(
    StreamResult link, {
    required bool inCompany,
    int? room,
    StreamWish? wish,
    bool quietly = false,
    required CallScope scope,
  }) async {
    if (problemOf(link) case final problem?) return _no(problem);
    await _sites.ready();
    final madeUp = isMadeUp(link) ? await readMadeUp(link) : null;
    // As a download keeps it: without the cookies of a bot check, which are
    // put in anew for each request.
    final address = madeUp?.first ?? webAddressOf(link)!;
    final saved = SavedLink.of(
      link,
      siteOf: _sites.siteOf,
      checkCookies: {..._sites.cookiesFor(address).keys},
      madeUp: madeUp,
      choice: wish ?? (await _choice()).within(room),
    );
    // A made-up list that can't be read, or that names nothing on the web.
    if (saved == null) return _no(DownloadProblem.unsupported);
    if (madeUp != null) {
      return _askLists(
        saved,
        text: madeUp.text,
        inCompany: inCompany,
        quietly: quietly,
        scope: scope,
      );
    }
    var verdict = await _verdictOn(saved, inCompany: inCompany, scope: scope);
    if (!quietly && verdict is BotCheck && await _getsPast(address, scope)) {
      verdict = await _verdictOn(saved, inCompany: inCompany, scope: scope);
    }
    // Nobody waits for the answer any more.
    if (scope.isCancelled) return _no(DownloadProblem.other);
    return switch (verdict) {
      FilmFollows(:final size) => LinkAnswer(bytes: size),
      PlaylistInstead() => _askLists(
        saved,
        inCompany: inCompany,
        quietly: quietly,
        scope: scope,
      ),
      _ => _against(verdict, quietly: quietly),
    };
  }

  /// What [verdict] says against a link.
  Future<LinkAnswer> _against(Verdict verdict, {required bool quietly}) async =>
      switch (verdict) {
        BotCheck() when quietly => const LinkAnswer(wantsCheck: true),
        // A minute later it can be well. Whether the internet is there matters
        // once somebody has picked the link.
        TryAgain() when quietly => _no(DownloadProblem.siteBusy),
        _ => _no(await _problemIn(verdict)),
      };

  Future<Verdict> _verdictOn(
    SavedLink link, {
    required bool inCompany,
    required CallScope scope,
  }) => _ask(
    siteLinkOf(link, _sites),
    inCompany: inCompany,
    stopped: scope.whenCancelled,
  );

  /// Asks for what [link] leads to, a film or a stream's part ([isPart]), and
  /// closes the line.
  Future<Verdict> _ask(
    SiteLink link, {
    required bool inCompany,
    required Future<void> stopped,
    bool isPart = false,
  }) async {
    final answered = await _asker.ask(
      link,
      Standing.nothing(inCompany: inCompany),
      from: isPart ? null : 0,
      stopped: stopped,
    );
    await answered.body?.close();
    return answered.verdict;
  }

  /// What the lists behind [link] say, the first of which is [text] where it
  /// stands nowhere.
  Future<LinkAnswer> _askLists(
    SavedLink link, {
    String? text,
    required bool inCompany,
    required bool quietly,
    required CallScope scope,
  }) async {
    final stop = StopSign();
    unawaited(scope.whenCancelled.then((_) => stop.give()));
    final look = await StreamLists(_asker).look(
      siteLinkOf(link, _sites, isForLists: true),
      link.wish,
      // Nothing is kept of it.
      mark: '',
      text: text,
      inCompany: inCompany,
      stop: stop,
    );
    if (stop.isGiven) return _no(DownloadProblem.other);
    switch (look) {
      case StreamFound(:final parts):
        return LinkAnswer(
          isStream: true,
          bytes:
              parts.sizeGuess ??
              await _guessOf(
                parts,
                link,
                inCompany: inCompany,
                quietly: quietly,
                stop: stop,
              ),
        );
      case StreamIsFilm(:final link):
        final verdict = await stop.during(
          (stopped) => _ask(link, inCompany: inCompany, stopped: stopped),
        );
        return switch (verdict) {
          FilmFollows(:final size) => LinkAnswer(bytes: size),
          _ => _against(verdict, quietly: quietly),
        };
      // It called itself a playlist, and isn't one that anybody reads.
      case StreamRefused() ||
          StreamNotRead(isHeldBack: true) ||
          StreamNotRead(verdict: FilmFollows()):
        return _no(DownloadProblem.unsupported);
      case StreamNotRead(:final verdict):
        return _against(verdict, quietly: quietly);
    }
  }

  /// How large the stream of [parts] is about, by three of them from its middle:
  /// a film begins and ends with small ones. Null when their site doesn't say.
  /// [quietly] it is asked for one at a time.
  Future<int?> _guessOf(
    StreamParts parts,
    SavedLink link, {
    required bool inCompany,
    required bool quietly,
    required StopSign stop,
  }) async {
    final all = parts.picture.parts;
    final from = math.max(0, all.length ~/ 2 - 1);
    final some = all.sublist(from, math.min(all.length, from + 3));
    final site = siteLinkOf(link, _sites, isForLists: true);
    Future<Verdict> ask(int k) => stop.during(
      (stopped) => _ask(
        site.at(some[k].address),
        inCompany: inCompany,
        stopped: stopped,
        isPart: true,
      ),
    );
    final verdicts = quietly
        ? [for (final k in some.asMap().keys) await ask(k)]
        : await Future.wait([for (final k in some.asMap().keys) ask(k)]);
    var bytes = 0;
    var time = Duration.zero;
    for (final (k, verdict) in verdicts.indexed) {
      if (verdict case FilmFollows(:final size?)) {
        bytes += some[k].range?.length ?? size;
        time += some[k].time;
      }
    }
    if (time == Duration.zero) return null;
    return bytes * parts.length.inMilliseconds ~/ time.inMilliseconds;
  }

  /// Gets past the bot check of [address], unless [scope] ends first.
  Future<bool> _getsPast(Uri address, CallScope scope) async {
    if (scope.isCancelled) return false;
    try {
      return await Future.any([
        _sites.solve(address).timeout(solveLimit, onTimeout: () => false),
        scope.whenCancelled.then((_) => false),
      ]);
    } on Object {
      return false;
    }
  }

  Future<DownloadProblem> _problemIn(Verdict verdict) async =>
      switch (verdict) {
        PlaylistInstead() => DownloadProblem.unsupported,
        // Some sites give one film at a time.
        Refused(inCompany: true) => DownloadProblem.siteBusy,
        BotCheck() || Refused() => DownloadProblem.linkExpired,
        TryAgain(:final why) => switch (why) {
          TryAgainReason.busy ||
          TryAgainReason.notUnderstood => DownloadProblem.siteBusy,
          // The site has said nothing, or a hotel has answered in its place.
          // Without the internet that is no news of the link.
          TryAgainReason.unreachable ||
          TryAgainReason.cut ||
          TryAgainReason.signIn =>
            await _isOnline()
                ? DownloadProblem.linkExpired
                : DownloadProblem.noNetwork,
        },
        // Neither comes here: the first is no problem, and the asker settles
        // the second itself.
        FilmFollows() || AskAgain() => DownloadProblem.other,
      };

  static LinkAnswer _no(DownloadProblem problem) =>
      LinkAnswer(problem: problem);
}

/// [link] as a site is asked for it, with the cookies that the app has of it
/// now. [isForLists]: for a stream's lists and parts, which its rules are for.
SiteLink siteLinkOf(
  SavedLink link,
  DownloadSites sites, {
  bool isForLists = false,
}) => SiteLink(
  '${link.address}',
  site: link.site,
  headers: sites.headersFor(link),
  homeCookies: {...sites.cookiesFor(link.address).keys},
  rules: isForLists ? link.rules : null,
);

/// Two addresses that the app uses anyway. Whoever can't reach a site asks them
/// whether anybody can be reached.
const List<String> internetWitnesses = [
  TmdbConfig.baseUrl,
  'https://api.github.com/',
];

/// Whether the internet is there: one of the [internetWitnesses] answers,
/// whatever it says. Both are asked at once, since either can be blocked where
/// the person lives.
Future<bool> isInternetThere(
  Dio dio, {
  Duration within = const Duration(seconds: 6),
}) {
  final found = Completer<bool>();
  Future<void> ask(String address) async {
    try {
      await dio.head<void>(
        address,
        options: Options(followRedirects: false, validateStatus: (_) => true),
      );
      if (!found.isCompleted) found.complete(true);
    } on DioException {
      // The other one may still answer.
    }
  }

  unawaited(
    Future.wait([for (final address in internetWitnesses) ask(address)])
        .then((_) {
          if (!found.isCompleted) found.complete(false);
        }),
  );
  return found.future.timeout(within, onTimeout: () => false);
}

/// Asks sites for the app itself. A person waits for its answer, so it gives a
/// site less time than a download does.
@Riverpod(keepAlive: true)
Asker siteAsker(Ref ref) {
  final asker = Asker.through(
    ref.watch(dohResolverProvider),
    limits: const EngineLimits(
      connectWithin: Duration(seconds: 10),
      answerWithin: Duration(seconds: 15),
    ),
  );
  ref.onDispose(asker.close);
  return asker;
}

/// The app's [LinkCheck].
@Riverpod(keepAlive: true)
LinkCheck linkCheck(Ref ref) => SiteCheck(
  asker: ref.watch(siteAskerProvider),
  sites: const DownloadSites(),
  isOnline: () => isInternetThere(ref.read(skyDioProvider)),
  choice: ref.watch(streamChoiceProvider),
);
