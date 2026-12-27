/// Debrid: a torrent turned into a direct link through the person's
/// Real-Debrid, AllDebrid or TorBox account. It is v2's service in its v3 home
/// (Ruling 2I-7), and TorBox, which v2 didn't have; which account that is,
/// [DebridSettings] says (`debrid_settings.dart`, which this file exports).
///
/// - **Its requests** are each one call on the scheduler's `http` lane
///   ([extensionSchedulerProvider]), on the app's client ([skyDioProvider]),
///   with v2's 20 s timeout and a dio cancel token tied to the call's context.
///   A resolve, which a play waits on, runs at `CallPriority.sources`; a
///   code's check, on screen, at `CallPriority.onScreen`. Each names its API,
///   whose label is its host. The code goes in a header and a magnet in a
///   form, so no address holds either (v2 had AllDebrid's in the query; its
///   documentation asks for this since 2025). **One request is the exception:**
///   TorBox makes a link only for a key in the address ([_TorBox.unlock]). So a
///   failure is logged by its type alone, no request is one that the client's
///   cache keeps, and every request skips the bot-check clearance, whose store
///   files addresses (Ruling 2I-28).
/// - **Their answers** come as text (`ResponseType.plain`), and are decoded
///   after the call: one of [kExtensionHttpHeadBytes] or more in a worker, a
///   smaller one in place (Ruling 2I-23, I2). Real-Debrid's `torrents/info`
///   lists every file of a torrent, so a season pack's passes 16 KiB.
/// - **A refusal** is read in one place, for a check and for a play
///   ([_refusalOf]). A play that hears that the code is wrong tells
///   [DebridKeeper] so before it has its answer (R16).
///
/// The parse runs outside the call, so a code that was refused is no
/// extension's failure. Where a torrent is on its way is told as data
/// ([DebridProgress]), for whoever shows it.
library;

import 'dart:async' show Completer, Timer, unawaited;
import 'dart:convert' show jsonDecode;
import 'dart:isolate' show Isolate;

import 'package:dio/dio.dart' show CancelToken, FormData, Options, ResponseType;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, redactAndCut;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCall,
        ExtensionFailure,
        ExtensionLane,
        kExtensionHttpHeadBytes;
import 'package:skystream/common/extensions/debrid_answer.dart';
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/net/offline_probe.dart'
    show OfflineProbe, offlineProbeProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

export 'package:skystream/common/extensions/debrid_answer.dart';
export 'package:skystream/common/extensions/debrid_settings.dart';

part 'debrid_service.g.dart';

/// The name of the isolate debrid's last answer of [kExtensionHttpHeadBytes]
/// or more was decoded on, for tests: `debrid answer`, a worker's. A smaller
/// answer, decoded in place, leaves it as it is.
@visibleForTesting
String? debugDebridLongAnswerDecodedOn;

/// The app's [DebridService], over its scheduler and its client.
@Riverpod(keepAlive: true)
DebridService debridService(Ref ref) => DebridService(ref);

/// What a request's call gives back: the answer's status and its text.
typedef _Sent = ({int? status, String body});

/// An answer: its status, and its body as v2's client read it ([_answerOf]).
typedef _Answer = ({int? status, Object? data});

/// Turns torrents into direct links through the person's debrid account.
///
/// This is the client-side path: add-ons that already have a debrid key baked
/// into their configured URL keep returning ready links and never reach this
/// code. When they don't, a magnet can still be unrestricted here, which is
/// what makes 4K torrents start at once instead of waiting for peers.
class DebridService {
  /// A service whose requests go through [ref]'s scheduler and client, read
  /// at each request; [realDebridBase], [allDebridBase] and [torBoxBase] are the
  /// services' API addresses, which a test points at its own server.
  DebridService(
    this._ref, {
    String realDebridBase = 'https://api.real-debrid.com/rest/1.0',
    String allDebridBase = 'https://api.alldebrid.com',
    String torBoxBase = 'https://api.torbox.app/v1/api',
  }) : _rdBase = realDebridBase,
       _adBase = allDebridBase,
       _tbBase = torBoxBase;

  final Ref _ref;
  final String _rdBase;
  final String _adBase;
  final String _tbBase;

  /// How long one request may take: v2's.
  static const Duration _timeout = Duration(seconds: 20);

  /// How long a torrent may take until the service holds its file, and how
  /// long it waits between two looks: v2's. Making the link to a file it holds
  /// has its request's own time.
  static const Duration _wait = Duration(seconds: 25);
  static const Duration _pollGap = Duration(seconds: 2);

  /// The person's credentials for any service: their key, in a header. So no
  /// address holds it, and no error does either ([debridCodeOf]).
  static Map<String, String> _bearer(String apiKey) => {
    'Authorization': 'Bearer ${debridCodeOf(apiKey)}',
  };

  /// The clearance interceptor's opt-out, v2's `ClearanceExtra.enabled`
  /// (`lib/core/network/clearance/clearance_interceptor.dart`), which a
  /// request carries set to false. Spelled here, as `app_extension_http.dart`
  /// spells its clearance keys: new code may not import v2's
  /// `lib/core/network/`.
  static const _clearanceEnabledKey = 'clearance.enabled';

  /// One request to [base], a POST of [form] or else a GET: one call on the
  /// `http` lane at [priority], under [scope], named by [base], on the app's
  /// client. Its answer is decoded after the call ([_answerOf]).
  ///
  /// v2's status rule holds: an answer under 500 is the service's to read; a
  /// 500 or more, like a network failure or the timeout, fails the call with
  /// its `ExtensionFailure`. With [anyStatus] it is the service's to read too,
  /// and with [reads503] a 503, which can say what is wrong. Without [follows]
  /// it isn't sent on to another address.
  ///
  /// It skips the bot-check clearance (Ruling 2I-28), which files the address
  /// of a check it meets in a plain file. So a debrid API that answers with a
  /// check fails the request, and the play goes on without debrid, as on any
  /// failure.
  Future<_Answer> _ask(
    String base,
    String path, {
    required CallPriority priority,
    required CallScope scope,
    Map<String, String>? headers,
    Map<String, String>? form,
    bool anyStatus = false,
    bool reads503 = false,
    bool follows = true,
  }) async {
    final sent = await _ref
        .read(extensionSchedulerProvider)
        .run(
          ExtensionCall<_Sent>(
            extension: ExtensionId(ExtensionSystem.stremio, base),
            lane: ExtensionLane.http,
            priority: priority,
            timeout: _timeout,
            scope: scope,
            run: (context) async {
              final cancel = CancelToken();
              unawaited(context.whenCancelled.then((_) => cancel.cancel()));
              final response = await _ref
                  .read(skyDioProvider)
                  .request<String>(
                    '$base$path',
                    data: form == null ? null : FormData.fromMap(form),
                    cancelToken: cancel,
                    options: Options(
                      method: form == null ? 'GET' : 'POST',
                      headers: headers,
                      responseType: ResponseType.plain,
                      sendTimeout: _timeout,
                      receiveTimeout: _timeout,
                      followRedirects: follows,
                      validateStatus: (status) =>
                          status != null &&
                          (anyStatus ||
                              status < 500 ||
                              reads503 && status == 503),
                      extra: const {_clearanceEnabledKey: false},
                    ),
                  );
              return (status: response.statusCode, body: response.data ?? '');
            },
          ),
        );
    return (status: sent.status, data: await _answerOf(sent.body));
  }

  /// How long the service has to answer a check of a code, the wait for a place
  /// in line counted (6E-R9). When it didn't, the platform is asked whether the
  /// device is offline: a second more at most ([OfflineProbe]).
  static const Duration _checkTime = Duration(seconds: 8);

  /// Asks [provider] once whose code [apiKey] is: its account, or why there is
  /// none (R14). Cancelling [scope] ends it, and what it gives then means
  /// nothing. It never throws; a failure is logged by its type.
  Future<DebridChecked> verify({
    required DebridProvider provider,
    required String apiKey,
    required CallScope scope,
  }) async {
    final (base, path) = switch (provider) {
      DebridProvider.realDebrid => (_rdBase, '/user'),
      DebridProvider.allDebrid => (_adBase, '/v4/user'),
      DebridProvider.torBox => (_tbBase, '/user/me'),
      DebridProvider.none => throw ArgumentError('There is no service to ask'),
    };
    final asking = CallScope(parent: scope);
    final limit = Timer(_checkTime, asking.cancel);
    try {
      final answer = await _ask(
        base,
        path,
        headers: _bearer(apiKey),
        priority: CallPriority.onScreen,
        scope: asking,
        anyStatus: true,
      );
      return _accountOf(provider, answer, apiKey) ??
          _refusalOf(provider, answer, apiKey) ??
          const DebridRefusal(DebridFault.unreadable);
    } on Object catch (error) {
      if (scope.isCancelled || !_ref.mounted) {
        return const DebridRefusal(DebridFault.noAnswer);
      }
      talker.info('Debrid: a code could not be checked (${error.runtimeType})');
      final offline = await Future.any([
        _ref.read(offlineProbeProvider).isOffline(),
        scope.whenCancelled.then((_) => false),
      ]);
      return DebridRefusal(
        offline ? DebridFault.offline : DebridFault.noAnswer,
      );
    } finally {
      limit.cancel();
      asking.detach();
    }
  }

  /// [magnet]'s file as a direct link, through the person's debrid service.
  ///
  /// **Which file** the link meant is told by [fileName], the name it gave, by
  /// the number in the magnet itself (BEP 53's `so`), and by whether it is an
  /// episode's ([isEpisode]), as [debridFileOf] says. When nobody can tell, debrid has nothing, and the
  /// torrent plays as it is.
  ///
  /// **How long:** the service has 25 s to hold the file, everything counted.
  /// A torrent it knows takes about a second; one it has to fetch first rarely
  /// makes it, and stays in the person's account. The link to a file it holds
  /// may take its request's own 20 s after that.
  ///
  /// **Whoever waits can stop** by cancelling [scope]: what is asked is
  /// cancelled with it, and the answer is [DebridCancelled] at once.
  ///
  /// [onStep] is told where the torrent is, each time that changes, and never
  /// after the answer or a cancel.
  ///
  /// It waits for the settings' first read ([debridSettingsProvider]), so the
  /// first resolve after a launch goes through debrid too (Ruling 2I-20). It
  /// never throws: a failure is logged by its type, and is [DebridNothing],
  /// which says why where another ask can bring something.
  ///
  /// When the service says that the code is wrong, [debridStandingProvider] has
  /// turned to [DebridRefused] before this answers (R16).
  Future<DebridAnswer> unrestrict(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) => _unrestrict(
    magnet,
    fileName: fileName,
    isEpisode: isEpisode,
    way: _alone,
    scope: scope,
    onStep: onStep,
  );

  /// [unrestrict] for a file that is to be saved. Such an ask comes back for the
  /// same torrent, hours later or for the next episode in it. So a torrent that
  /// the account has already isn't added once more. With [wantsSeason] the whole
  /// season of the episode is asked for in a new one ([debridSeasonOf]).
  ///
  /// With [isSent] the download waits for this torrent already. Then one that
  /// has failed there is the answer, and isn't added anew at every look. The same
  /// goes for one that would bring a season, unless a person has just asked for
  /// it ([isAsked]): the episodes before this one have waited for it in vain. And
  /// when the service refuses such a one's file, it is added anew only once.
  ///
  /// [fileName] may be the film's title, which is all that some magnets say
  /// ([debridFileOf]). A play has the torrent itself to go on with, but nothing
  /// saves a film whose file nobody can tell.
  ///
  /// [onStep] is told where the torrent is, as in [unrestrict].
  Future<DebridAnswer> unrestrictForDownload(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    bool wantsSeason = false,
    bool isSent = false,
    bool isAsked = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) => _unrestrict(
    magnet,
    fileName: fileName,
    isEpisode: isEpisode,
    way: (
      looksThere: true,
      wantsSeason: wantsSeason,
      isSent: isSent,
      isAsked: isAsked,
    ),
    scope: scope,
    onStep: onStep,
  );

  Future<DebridAnswer> _unrestrict(
    String magnet, {
    required String? fileName,
    required bool isEpisode,
    required _Way way,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) async {
    // All of this ask waits on a scope of its own, so that nothing of it stays
    // on the caller's, which may live as long as a page.
    final waiting = CallScope(parent: scope);
    try {
      final config = await Future.any<DebridConfig?>([
        _ref.read(debridSettingsProvider.future),
        waiting.whenCancelled.then((_) => null),
      ]);
      if (config == null || scope.isCancelled) return const DebridCancelled();
      if (!config.isConfigured) return const DebridNothing(DebridWhy.off);
      if (magnet.trim().isEmpty) return const DebridNothing();

      DebridProgress? told;
      final isToSave = way.looksThere;
      // How many entries of this torrent the account had, if it had one to use.
      var there = 0;
      var isPacked = false;
      Future<DebridAnswer> ask(_Way way) => _through(
        config,
        magnet,
        fileOf: (files) => debridFileOf(
          files,
          name: fileName,
          index: int.tryParse(_fileInMagnet.firstMatch(magnet)?[1] ?? ''),
          isEpisode: isEpisode,
          mayBeTitle: isToSave,
        ),
        way: way,
        onThere: (entries) => there = entries,
        onPacked: () => isPacked = true,
        scope: waiting,
        tell: (step, [percent]) {
          final now = (step: step, service: config.provider, percent: percent);
          if (scope.isCancelled || now == told) return;
          onStep?.call(told = now);
        },
      );
      var answer = await ask(way);
      if (way.looksThere &&
          !scope.isCancelled &&
          answer is DebridNothing &&
          answer.why == null) {
        if (isPacked) {
          answer = await ask(_alone);
        } else if (there > 0 &&
            !way.isSent &&
            (there == 1 || way.isAsked || !way.wantsSeason)) {
          // The one in the account can be so old that its file is gone. With a
          // second one there an episode before this one has tried that.
          answer = await ask((
            looksThere: false,
            wantsSeason: way.wantsSeason,
            isSent: false,
            isAsked: way.isAsked,
          ));
        }
      }
      return scope.isCancelled ? const DebridCancelled() : answer;
    } finally {
      waiting.cancel();
    }
  }

  /// [magnet]'s link through the service [config] names, or nothing: it has none,
  /// it failed, which is logged, or [scope] was cancelled, by whoever waits or
  /// because the service had no file in time.
  ///
  /// [onThere] hears that the account had the torrent already, and how many
  /// entries of it, and [onPacked] that its files can't be told apart there.
  Future<DebridAnswer> _through(
    DebridConfig config,
    String magnet, {
    required _FileOf fileOf,
    required _Way way,
    required void Function(int entries) onThere,
    required void Function() onPacked,
    required CallScope scope,
    required _Tell tell,
  }) async {
    var step = DebridStep.sending;
    var isLate = false;
    final limit = Timer(_wait, () {
      isLate = true;
      talker.info('Debrid: ${config.provider.label} had no file in time');
      scope.cancel();
    });
    void heard(_Answer answer) {
      final keeper = _ref.read(debridKeeperProvider);
      final refusal = _refusalOf(config.provider, answer, config.apiKey);
      if (refusal?.fault == DebridFault.refused) {
        keeper.refused(config.setup);
      } else if (refusal == null && _isTaken(config.provider, answer)) {
        keeper.accepted(config.setup);
      }
    }

    try {
      final service = switch (config.provider) {
        DebridProvider.allDebrid => _AllDebrid(
          _ask,
          _adBase,
          config.apiKey,
          heard,
        ),
        DebridProvider.torBox => _TorBox(
          _ask,
          _tbBase,
          config.apiKey,
          heard,
          way: way,
          onThere: onThere,
        ),
        // Nobody comes here without a service ([DebridConfig.isConfigured]).
        DebridProvider.realDebrid || DebridProvider.none => _RealDebrid(
          _ask,
          _rdBase,
          config.apiKey,
          heard,
          way: way,
          onThere: onThere,
          onPacked: onPacked,
        ),
      };
      tell(DebridStep.sending);
      final held = await service.find(
        magnet,
        fileOf: fileOf,
        scope: scope,
        tell: (now, [percent]) => tell(step = now, percent),
      );
      if (held != null && !scope.isCancelled) {
        // It holds the file: the limit is over, and the link has its own time.
        limit.cancel();
        tell(DebridStep.unlocking);
        final link = await service.unlock(held, scope: scope);
        return link.url.trim().isEmpty
            ? const DebridNothing()
            : DebridDirect(link);
      }
    } on _Refusal catch (refusal) {
      return DebridNothing(refusal.why);
    } on Object catch (error) {
      if (!scope.isCancelled) {
        talker.warning(
          'Debrid: a magnet could not be resolved (${error.runtimeType})',
        );
        // Whatever stood in the way of a request, another one may get through.
        return DebridNothing(error is ExtensionFailure ? DebridWhy.busy : null);
      }
    } finally {
      limit.cancel();
    }
    if (!isLate) return const DebridNothing();
    // One that never took the magnet doesn't work at it.
    return DebridNothing(
      step == DebridStep.sending ? DebridWhy.busy : DebridWhy.fetching,
    );
  }

  /// [unrestrict] for whoever wants the link alone and can't stop waiting: the
  /// player's registry. Null when there is none.
  Future<DebridLink?> resolveMagnet(
    String magnet, {
    String? preferredFilename,
  }) async => switch (await unrestrict(
    magnet,
    fileName: preferredFilename,
    scope: CallScope(),
  )) {
    DebridDirect(:final link) => link,
    DebridNothing() || DebridCancelled() => null,
  };
}

/// The number of the file a magnet selects (BEP 53): of several the first,
/// which is the one the player plays.
final RegExp _fileInMagnet = RegExp(r'[?&]so=(\d+)');

/// One request to a debrid service: `DebridService._ask`.
typedef _Ask = Future<_Answer> Function(
  String base,
  String path, {
  required CallPriority priority,
  required CallScope scope,
  Map<String, String>? headers,
  Map<String, String>? form,
  bool reads503,
  bool follows,
});

/// How a torrent is asked for: whether one that the account has already will do;
/// whether of a new one the whole season is wanted; whether it was sent there
/// before, for this very download; and whether a person has just asked for it.
typedef _Way = ({bool looksThere, bool wantsSeason, bool isSent, bool isAsked});

/// Added anew, for its one file.
const _Way _alone = (
  looksThere: false,
  wantsSeason: false,
  isSent: false,
  isAsked: false,
);

/// The place of the file that is meant, among those of its torrent, or null.
typedef _FileOf = int? Function(List<DebridFile> files);

/// Tells a step, with how much is fetched.
typedef _Tell = void Function(DebridStep step, [int? percent]);

/// A debrid service's own way from a magnet to a direct link.
abstract class _Unrestricter {
  _Unrestricter(this._ask, this._base, this._apiKey, this._heard);

  final _Ask _ask;
  final String _base;
  final String _apiKey;

  /// Told of every answer: whether the code still works.
  final void Function(_Answer answer) _heard;

  /// Hands [magnet] over and waits until the service holds the file it means:
  /// the service's own address of it, for [unlock]. Null as soon as it is
  /// clear that there will be none, and when [scope] is cancelled between two
  /// looks; a request that is cancelled or fails throws, and so does a service
  /// that refuses ([_Refusal]).
  Future<String?> find(
    String magnet, {
    required _FileOf fileOf,
    required CallScope scope,
    required _Tell tell,
  });

  /// The direct link to [held]. A service that makes none refuses ([_Refusal]).
  Future<DebridLink> unlock(String held, {required CallScope scope});

  /// Asks the service for [path] under [scope]: a POST of [form], else a GET.
  /// The code goes with it in a header, unless [path] has it ([hasCode]). Such a
  /// request goes to the service, and nowhere from there.
  Future<_Answer> ask(
    String path, {
    required CallScope scope,
    Map<String, String>? form,
    bool hasCode = false,
  }) async {
    final answer = await _ask(
      _base,
      path,
      headers: hasCode ? null : DebridService._bearer(_apiKey),
      form: form,
      priority: CallPriority.sources,
      scope: scope,
      reads503: true,
      follows: !hasCode,
    );
    _heard(answer);
    return answer;
  }

  /// Waits until the next look, or until [scope] is cancelled.
  static Future<void> pause(CallScope scope) {
    final over = Completer<void>();
    final gap = Timer(DebridService._pollGap, over.complete);
    unawaited(
      scope.whenCancelled.then((_) {
        gap.cancel();
        if (!over.isCompleted) over.complete();
      }),
    );
    return over.future;
  }

  /// How much [done] is of [all], 0 to 100, or null when nobody says.
  static int? percent(Object? done, Object? all) =>
      done is num && all is num && all > 0
      ? (100 * done / all).floor().clamp(0, 100)
      : null;
}

/// Real-Debrid: the magnet is added, its one file selected, and once that is
/// there its link unrestricted.
///
/// Each magnet that is added is an entry of its own in the account, also when its
/// torrent is there already, and files are selected once for each. So a download
/// looks there first, and can select a whole season. AllDebrid needs neither: the
/// same torrent stays the same entry there, with all of its files. TorBox
/// fetches all of them too.
final class _RealDebrid extends _Unrestricter {
  _RealDebrid(
    super._ask,
    super._base,
    super._apiKey,
    super._heard, {
    required this.way,
    required this.onThere,
    required this.onPacked,
  });

  final _Way way;
  final void Function(int entries) onThere;
  final void Function() onPacked;

  /// How large the file is whose link was told by its place among others.
  int? _bytesByPlace;

  /// How many of the account's newest torrents are looked through, and into how
  /// many entries of the one that is meant.
  static const _listed = 500;
  static const _entriesMost = 10;

  static const _failures = {'magnet_error', 'error', 'virus', 'dead'};

  /// The account's entry that has the file which is meant, or is still to be
  /// asked for it, or null. One in which that file is packed with others is the
  /// last to be taken.
  ///
  /// It is over with [magnet] when it was sent already, for this download or for
  /// an episode before it, and has failed, or can't be found again. And with
  /// very many entries of it a season was packed: one more of that is no use.
  /// What failed before a packed one came says nothing: its one file wasn't
  /// asked for yet.
  Future<({String? id, bool isOver, int entries})> _entryOf(
    String magnet, {
    required _FileOf fileOf,
    required CallScope scope,
  }) async {
    final hash = magnetHashOf(magnet);
    if (hash == null) return (id: null, isOver: way.isSent, entries: 0);
    final listed = await ask('/torrents?limit=$_listed', scope: scope);
    // Whoever doesn't know what is there sends nothing.
    if ((listed.status ?? 0) >= 400) {
      _refuse(DebridProvider.realDebrid, listed);
    }
    // The newest first.
    final its = <String>[];
    // How many of them are newer than the last that has failed.
    int? failedAfter;
    var failed = 0;
    if (listed.data case final List<Object?> entries) {
      for (final entry in entries) {
        if (entry
            case {
              'id': final Object id,
              'hash': final String of,
              'status': final Object status,
            }
            when of.toLowerCase() == hash) {
          if (_failures.contains(status)) {
            failedAfter ??= its.length;
            failed++;
          } else {
            its.add('$id');
          }
        }
      }
    }
    final entries = its.length + failed;
    int? packed;
    for (final (n, id) in its.take(_entriesMost).indexed) {
      if (scope.isCancelled) break;
      final info = (await ask('/torrents/info/$id', scope: scope)).data;
      if (info is! Map) continue;
      final files = _filesOf(info['files']);
      if (files.isEmpty || info['status'] == 'waiting_files_selection') {
        return (id: id, isOver: false, entries: entries);
      }
      final at = fileOf(_plain(files));
      if (at == null || !files[at].selected) continue;
      if (!_isPacked(_linksOf(info), files)) {
        return (id: id, isOver: false, entries: entries);
      }
      packed ??= n;
    }
    return (
      id: packed == null ? null : its[packed],
      isOver: switch ((failedAfter, packed)) {
        (null, _) => false,
        (_, null) => way.isSent || way.wantsSeason && !way.isAsked,
        (final after?, final n?) => way.isSent && after <= n,
      },
      entries: entries,
    );
  }

  /// Its files are numbered from 1, in the torrent's own order.
  static List<DebridFile> _plain(
    List<({int id, String path, int bytes, bool selected})> files,
  ) => [
    for (final file in files)
      (path: file.path, bytes: file.bytes, index: file.id - 1),
  ];

  Future<String> _add(String magnet, CallScope scope) async {
    final added = await ask(
      '/torrents/addMagnet',
      form: {'magnet': magnet},
      scope: scope,
    );
    return switch (added.data) {
      {'id': final Object id} => '$id',
      _ => _refuse(DebridProvider.realDebrid, added),
    };
  }

  @override
  Future<String?> find(
    String magnet, {
    required _FileOf fileOf,
    required CallScope scope,
    required _Tell tell,
  }) async {
    final there = way.looksThere
        ? await _entryOf(magnet, fileOf: fileOf, scope: scope)
        : (id: null, isOver: false, entries: 0);
    if (there.isOver) return null;
    if (there.id != null) onThere(there.entries);
    final id = there.id ?? await _add(magnet, scope);

    tell(DebridStep.reading);
    // Whether this ask has selected what it needs, and whether that is its one
    // file, the one it then has a link of.
    var selected = false;
    var isAlone = false;
    while (!scope.isCancelled) {
      final looked = await ask('/torrents/info/$id', scope: scope);
      final info = looked.data;
      if (looked.status case 401 || 403 || 404 || 503) {
        _refuse(DebridProvider.realDebrid, looked);
      }
      if (info is Map) {
        final files = _filesOf(info['files']);
        final links = _linksOf(info);
        final at = fileOf(_plain(files));
        switch (info['status']) {
          case 'waiting_files_selection' when !selected:
            if (at == null) return null;
            final wanted = way.wantsSeason && there.entries <= _entriesMost
                ? debridSeasonOf(_plain(files), at)
                : [at];
            final chosen = await ask(
              '/torrents/selectFiles/$id',
              form: {
                'files': [for (final at in wanted) files[at].id].join(','),
              },
              scope: scope,
            );
            if ((chosen.status ?? 0) >= 400) {
              _refuse(DebridProvider.realDebrid, chosen);
            }
            selected = true;
            isAlone = wanted.length == 1;
            // A file it holds is there at once.
            continue;
          case 'downloaded':
            if (at == null) return null;
            // Its links may come a look later than its state.
            if (links.isNotEmpty) {
              if (isAlone) return '${links.first}';
              if (_isPacked(links, files)) onPacked();
              if (links.length > 1) _bytesByPlace = files[at].bytes;
              return _linkOf(links, files, at);
            }
          case 'magnet_error' || 'error' || 'virus' || 'dead':
            _refuse(DebridProvider.realDebrid, looked, info['status']);
          case 'downloading':
            tell(
              DebridStep.fetching,
              _Unrestricter.percent(info['progress'], 100),
            );
          case 'queued' || 'compressing' || 'uploading':
            tell(DebridStep.fetching);
        }
      }
      await _Unrestricter.pause(scope);
    }
    return null;
  }

  @override
  Future<DebridLink> unlock(String held, {required CallScope scope}) async {
    final answer = await ask(
      '/unrestrict/link',
      form: {'link': held},
      scope: scope,
    );
    final data = answer.data;
    if (data is! Map || data['download'] == null) {
      _refuse(DebridProvider.realDebrid, answer);
    }
    final bytes = _intOf(data['filesize']);
    if (way.looksThere &&
        _bytesByPlace != null &&
        bytes != null &&
        // 0 is what it doesn't know.
        bytes > 0 &&
        bytes != _bytesByPlace) {
      // The places don't say whose a link is after all. To save another episode
      // under this one's name would be worse than to ask once more.
      onPacked();
      throw const _Refusal(null);
    }
    return DebridLink(
      url: '${data['download']}',
      filename: data['filename']?.toString(),
      sizeBytes: bytes,
    );
  }

  static List<Object?> _linksOf(Map<Object?, Object?> info) =>
      switch (info['links']) {
        final List<Object?> links => links,
        _ => const [],
      };

  static List<({int id, String path, int bytes, bool selected})> _filesOf(
    Object? files,
  ) => [
    if (files is List)
      for (final file in files)
        if (file is Map && file['id'] is num)
          (
            id: (file['id'] as num).toInt(),
            path: '${file['path'] ?? ''}',
            bytes: _intOf(file['bytes']) ?? 0,
            selected: file['selected'] == 1,
          ),
  ];

  /// The link of the file at [at] in a torrent that was in the account
  /// already: it has one for each file that is selected, in the files' order.
  /// Null when that file isn't one of them, or when they are packed.
  static String? _linkOf(
    List<Object?> links,
    List<({int id, String path, int bytes, bool selected})> files,
    int at,
  ) {
    final chosen = files.where((file) => file.selected).toList();
    final place = chosen.indexOf(files[at]);
    return place < 0 || _isPacked(links, files) ? null : '${links[place]}';
  }

  /// Whether there are more or fewer [links] than selected [files], packed
  /// together, so that no place says whose a link is. Without any it isn't known
  /// yet.
  static bool _isPacked(
    List<Object?> links,
    List<({int id, String path, int bytes, bool selected})> files,
  ) =>
      links.isNotEmpty &&
      links.length != files.where((file) => file.selected).length;
}

/// AllDebrid: the magnet is uploaded, and once it is ready the link of its
/// file unlocked. Its status says every file, with its link (the address of
/// version 4.1; the one before is deprecated since October 2024, and answers
/// with an error).
final class _AllDebrid extends _Unrestricter {
  _AllDebrid(super._ask, super._base, super._apiKey, super._heard);

  /// `statusCode`: 0 to 3 are under way, 1 of them downloading, 4 is ready,
  /// and what lies above it is a failure.
  static const _downloading = 1;
  static const _ready = 4;

  @override
  Future<String?> find(
    String magnet, {
    required _FileOf fileOf,
    required CallScope scope,
    required _Tell tell,
  }) async {
    final sent = await ask(
      '/v4/magnet/upload',
      form: {'magnets[]': magnet},
      scope: scope,
    );
    final id = _magnetOf(sent.data)?['id'];
    if (id == null) _refuse(DebridProvider.allDebrid, sent);

    while (!scope.isCancelled) {
      final status = await ask(
        '/v4.1/magnet/status',
        form: {'id': '$id'},
        scope: scope,
      );
      final torrent = _magnetOf(status.data);
      final code = _intOf(torrent?['statusCode']);
      if (torrent == null || code == null || code > _ready) {
        _refuse(DebridProvider.allDebrid, status, code);
      }
      if (code == _ready) {
        final files = <({String path, int bytes, String link})>[];
        _collect(torrent['files'], '', files);
        final at = fileOf([
          for (final file in files)
            (path: file.path, bytes: file.bytes, index: null),
        ]);
        return at == null ? null : files[at].link;
      }
      tell(
        DebridStep.fetching,
        code == _downloading
            ? _Unrestricter.percent(torrent['downloaded'], torrent['size'])
            : null,
      );
      await _Unrestricter.pause(scope);
    }
    return null;
  }

  @override
  Future<DebridLink> unlock(String held, {required CallScope scope}) async {
    final answer = await ask(
      '/v4/link/unlock',
      form: {'link': held},
      scope: scope,
    );
    if (answer.data case {
      'status': 'success',
      'data': {'link': final Object link} && final Map<Object?, Object?> data,
    }) {
      return DebridLink(
        url: '$link',
        filename: data['filename']?.toString(),
        sizeBytes: _intOf(data['filesize']),
      );
    }
    _refuse(DebridProvider.allDebrid, answer);
  }

  /// The one magnet of an answer: in a list, or alone.
  static Map<Object?, Object?>? _magnetOf(Object? answer) => switch (answer) {
    {
      'status': 'success',
      'data': {'magnets': [final Map<Object?, Object?> magnet, ...]},
    } =>
      magnet,
    {
      'status': 'success',
      'data': {'magnets': final Map<Object?, Object?> magnet},
    } =>
      magnet,
    _ => null,
  };

  /// The files under [nodes], each with its folders' names before its own: a
  /// folder has its entries in `e`, a file its size in `s` and its link in
  /// `l`.
  static void _collect(
    Object? nodes,
    String folder,
    List<({String path, int bytes, String link})> into,
  ) {
    if (nodes is! List) return;
    for (final node in nodes) {
      if (node is! Map) continue;
      final path = '$folder/${node['n'] ?? ''}';
      if (node['l'] case final Object link) {
        into.add((path: path, bytes: _intOf(node['s']) ?? 0, link: '$link'));
      }
      _collect(node['e'], path, into);
    }
  }
}

/// TorBox: the magnet is added, and once its files are there one of them is
/// linked. It fetches every file of a torrent, and lists them when it has them.
/// (Read at api.torbox.app/openapi.json and api-docs.torbox.app on 2026-12-28.)
///
/// What becomes of a magnet that is sent twice isn't said there, and only 60 an
/// hour may be sent of those that it doesn't hold. So a download, which asks
/// again and again, looks in the account first.
final class _TorBox extends _Unrestricter {
  _TorBox(
    super._ask,
    super._base,
    super._apiKey,
    super._heard, {
    required this.way,
    required this.onThere,
  });

  final _Way way;
  final void Function(int entries) onThere;

  /// The file that [find] chose.
  _TorBoxFile? _file;

  /// How many entries of the torrent the account had, when one of them is used.
  int _there = 0;

  /// What a torrent is doing that will never be there: its own words for it, and
  /// qBittorrent's, which it says it passes on.
  static final _failure = RegExp('fail|error|missing|expired');

  /// How often an entry that was just made may not be found yet: an answer can be
  /// 3 s old.
  static const _missesMost = 2;

  static bool _isMissing(_Answer answer) => switch (answer.data) {
    {'error': 'ITEM_NOT_FOUND'} => true,
    _ => false,
  };

  static bool _isGone(_Answer answer) => switch (answer.data) {
    {'error': 'ITEM_NOT_FOUND' || 'DOWNLOAD_NOT_CACHED'} => true,
    _ => false,
  };

  static String _stateOf(Map<Object?, Object?> torrent) =>
      '${torrent['download_state'] ?? ''}'.toLowerCase();

  /// Whether its files can be had. "completed" is not to be taken for it, says
  /// the documentation.
  static bool _isHeld(Map<Object?, Object?> torrent) =>
      torrent['download_finished'] == true &&
      torrent['download_present'] == true;

  /// The account's newest entry of [magnet]'s torrent: one that is there, else
  /// one that is on its way, else null.
  ///
  /// It is over with [magnet] when it was sent already, for this download or for
  /// an episode before it, and has failed, or can't be found again.
  Future<({int? id, bool isOver})> _entryOf(
    String magnet, {
    required CallScope scope,
  }) async {
    final hash = magnetHashOf(magnet);
    if (hash == null) return (id: null, isOver: way.isSent);
    final listed = await ask(
      '/torrents/mylist?files=false&bypass_cache=true',
      scope: scope,
    );
    final entries = switch (listed.data) {
      {'success': true, 'data': final List<Object?> entries} => entries,
      // An empty account is told so.
      _ when _isMissing(listed) => const <Object?>[],
      // Whoever doesn't know what is there sends nothing.
      _ => _refuse(DebridProvider.torBox, listed),
    };
    int? held, coming;
    int newer(int? id, int than) => id == null || than > id ? than : id;
    var its = 0;
    for (final entry in entries) {
      if (entry
          case {'id': final int id, 'hash': final String of} &&
              final Map<Object?, Object?> torrent
          when of.toLowerCase() == hash) {
        its++;
        if (_isHeld(torrent)) {
          held = newer(held, id);
        } else if (!_failure.hasMatch(_stateOf(torrent))) {
          coming = newer(coming, id);
        }
      }
    }
    final id = held ?? coming;
    if (id != null) _there = its;
    return (
      id: id,
      isOver:
          id == null &&
          its > 0 &&
          (way.isSent || way.wantsSeason && !way.isAsked),
    );
  }

  @override
  Future<String?> find(
    String magnet, {
    required _FileOf fileOf,
    required CallScope scope,
    required _Tell tell,
  }) async {
    final there = way.looksThere
        ? await _entryOf(magnet, scope: scope)
        : (id: null, isOver: false);
    if (there.isOver) return null;

    var id = there.id;
    Map<Object?, Object?>? torrent;
    if (id == null) {
      final sent = await ask(
        '/torrents/createtorrent',
        form: {
          'magnet': magnet,
          // Else a torrent of a hundred files comes as one that nobody plays.
          'allow_zip': 'false',
          'details': 'true',
        },
        scope: scope,
      );
      if (sent.data case {
        'success': true,
        'data': final Map<Object?, Object?> added,
      }) {
        // It waits in the account's line, and has no entry yet.
        if (added['queued_id'] != null) {
          throw const _Refusal(DebridWhy.fetching);
        }
        final details = added['details'];
        id = _intOf(
          added['torrent_id'] ?? (details is Map ? details['id'] : null),
        );
        // One that it holds needs no look. Of any other this says nothing yet.
        if (details is Map<Object?, Object?> && _isHeld(details)) {
          torrent = details;
        }
      }
      if (id == null) _refuse(DebridProvider.torBox, sent);
    }

    if (torrent == null) tell(DebridStep.reading);
    var misses = 0;
    while (!scope.isCancelled) {
      if (torrent == null) {
        final looked = await ask(
          '/torrents/myitem?id=$id&bypass_cache=true',
          scope: scope,
        );
        if (looked.data case {
          'success': true,
          'data': final Map<Object?, Object?> item,
        }) {
          torrent = item;
          final failed = _failure.stringMatch(_stateOf(item));
          if (failed != null && !_isHeld(item)) {
            _refuse(DebridProvider.torBox, looked, failed);
          }
        } else if (there.id != null ||
            !_isMissing(looked) ||
            ++misses > _missesMost) {
          _refuse(DebridProvider.torBox, looked);
        }
      }
      if (torrent != null) {
        final files = _isHeld(torrent)
            ? _filesOf(torrent['files'])
            : const <_TorBoxFile>[];
        if (files.isNotEmpty) return _held(id, files, fileOf);
        final state = _stateOf(torrent);
        if (state != 'metadl') {
          tell(
            DebridStep.fetching,
            state == 'downloading'
                ? _Unrestricter.percent(torrent['progress'], 1)
                : null,
          );
        }
      }
      await _Unrestricter.pause(scope);
      torrent = null;
    }
    return null;
  }

  /// The one of torrent [id]'s [files] that is meant, as [unlock] asks for it.
  /// Null when nobody can tell: also where some are packed together, and what is
  /// in that isn't said.
  String? _held(int id, List<_TorBoxFile> files, _FileOf fileOf) {
    if (files.any((file) => file.isPacked)) return null;
    final at = fileOf([
      for (final file in files)
        // What its number counts isn't said.
        (path: file.path, bytes: file.bytes, index: null),
    ]);
    if (at == null) return null;
    final file = _file = files[at];
    return 'torrent_id=$id&file_id=${file.id}';
  }

  /// **Its address holds the key:** the service takes it nowhere else here. So
  /// the address is made in this one place, and nobody is told of it. It asks for
  /// the link in the answer, and not to be sent on to the film.
  @override
  Future<DebridLink> unlock(String held, {required CallScope scope}) async {
    final key = debridCodeOf(_apiKey);
    final code = Uri.encodeQueryComponent(key);
    final answer = await ask(
      '/torrents/requestdl?$held&redirect=false&token=$code',
      hasCode: true,
      scope: scope,
    );
    if (answer.data case {'success': true, 'data': final String link}) {
      // A link is kept, for a download say. So one with the key in it, as the
      // service has them for other uses, is none.
      final seen = link.toLowerCase();
      if ([key, code].any((key) => seen.contains(key.toLowerCase()))) {
        // Nobody has seen a real one yet. If they are so, no play gets a link,
        // and this says why.
        talker.warning('Debrid: TorBox gave a link with the key in it');
        throw const _Refusal(null);
      }
      return DebridLink(
        url: link,
        filename: _file?.name,
        sizeBytes: _file?.bytes,
      );
    }
    // The one in the account can be so old that its files are gone. Only then is
    // it added anew: nothing else would be another one the next time.
    if (_there > 0 && _isGone(answer)) onThere(_there);
    _refuse(DebridProvider.torBox, answer);
  }

  static List<_TorBoxFile> _filesOf(Object? files) => [
    if (files is List)
      for (final file in files)
        if (file case {'id': final int id} && final Map<Object?, Object?> said)
          (
            id: id,
            path: '${said['name'] ?? said['short_name'] ?? ''}',
            name: '${said['short_name'] ?? said['name'] ?? ''}',
            bytes: _intOf(said['size']) ?? 0,
            isPacked: said['zipped'] == true,
          ),
  ];
}

/// A file of a torrent at TorBox: its number there, its path in the torrent, its
/// name alone, its size, and whether it is an archive that the service has made.
typedef _TorBoxFile = ({
  int id,
  String path,
  String name,
  int bytes,
  bool isPacked,
});

// -- What an answer says of the code -------------------------------------------

/// The account that [answer] to a check of [code] names, or null when it names
/// none.
DebridAccount? _accountOf(DebridProvider service, _Answer answer, String code) {
  if (answer.status != 200) return null;
  final Map<Object?, Object?> user;
  final bool? premium;
  switch ((service, answer.data)) {
    case (DebridProvider.realDebrid, final Map<Object?, Object?> data)
        when !data.containsKey('error') &&
            const ['id', 'username', 'email', 'type'].any(data.containsKey):
      user = data;
      premium = switch (user['type']) {
        final String type => type == 'premium',
        _ => null,
      };
    case (
      DebridProvider.allDebrid,
      {'status': 'success', 'data': {'user': final Map<Object?, Object?> data}},
    ):
      user = data;
      final says = [user['isPremium'], user['isTrial']].whereType<bool>();
      premium = says.isEmpty ? null : says.contains(true);
    case (
          DebridProvider.torBox,
          {'success': true, 'data': final Map<Object?, Object?> data},
        )
        when const ['id', 'email', 'plan'].any(data.containsKey):
      user = data;
      premium = switch (user['plan']) {
        // 0 is the free one.
        final num plan => plan > 0,
        _ => null,
      };
    default:
      return null;
  }
  // An account of TorBox has no other name than its address.
  final said = user[service == DebridProvider.torBox ? 'email' : 'username'];
  final name = _wordsOf(said, without: [code]);
  return DebridAccount(name: name.isEmpty ? null : name, premium: premium);
}

/// Whether [answer], which refuses nothing, shows that the service took the
/// code. A page that a network puts in between doesn't.
bool _isTaken(DebridProvider service, _Answer answer) =>
    switch ((service, answer.data)) {
      (DebridProvider.allDebrid, {'status': 'success'}) => true,
      (DebridProvider.torBox, {'success': true}) => true,
      (DebridProvider.realDebrid, Map<Object?, Object?>()) =>
        (answer.status ?? 500) < 300,
      _ => false,
    };

/// What [answer] refuses, or null when it refuses nothing, or nothing that can
/// be read. The one place that reads this, for a check and for a play.
///
/// The numbers and names are the services' own (api.real-debrid.com and
/// docs.alldebrid.com, read on 2026-12-23, and api.torbox.app/openapi.json, read
/// on 2026-12-28). **One of each is a clear no, and two of TorBox's.** What isn't
/// known here is told in the service's words, without [code]: a wrong entry
/// would call a good code bad.
DebridRefusal? _refusalOf(DebridProvider service, _Answer answer, String code) {
  final _Error(:name, :said, :secret) = _Error.of(service, answer.data);
  final known = switch (name) {
    '8' || 'AUTH_BAD_APIKEY' || 'BAD_TOKEN' => DebridFault.refused,
    // TorBox's for a code of the right shape that it doesn't know. With a 500
    // it couldn't look.
    'AUTH_ERROR' when answer.status == 403 => DebridFault.refused,
    '14' || 'AUTH_USER_BANNED' => DebridFault.locked,
    '22' || 'NO_SERVER' => DebridFault.blocked,
    // With a secret it has sent the person a mail, and says so.
    'AUTH_BLOCKED' => secret == null ? DebridFault.blocked : DebridFault.said,
    '5' || '34' || 'RATE_LIMIT_EXCEEDED' => DebridFault.tooMany,
    '-1' ||
    '25' ||
    'MAINTENANCE' ||
    'GENERIC' ||
    'AUTH_UNAVAILABLE' => DebridFault.service,
    _ => switch (answer.status ?? 0) {
      429 => DebridFault.tooMany,
      >= 500 => DebridFault.service,
      _ => DebridFault.said,
    },
  };
  if (known != DebridFault.said) return DebridRefusal(known);
  final without = [code, ?secret];
  final words = [
    _wordsOf(said, without: without),
    _wordsOf(name, without: without),
  ].where((words) => words.isNotEmpty).firstOrNull;
  return words == null ? null : DebridRefusal(known, message: words);
}

/// The error that an answer names. It is a class, not a record, whose text
/// would hold [secret].
final class _Error {
  const _Error({this.name, this.said, this.secret});

  /// The error in [data], or one without anything.
  factory _Error.of(DebridProvider service, Object? data) => switch ((
    service,
    data,
  )) {
    (DebridProvider.realDebrid, final Map<Object?, Object?> error) => _Error(
      // It may be left out, and may come as text.
      name: switch (error['error_code']) {
        final num number => '${number.toInt()}',
        final String text => text.trim(),
        _ => null,
      },
      said: error['error'],
    ),
    (DebridProvider.allDebrid, {'error': final Map<Object?, Object?> error}) =>
      _Error(
        name: switch (error['code']) {
          final String name => name.trim(),
          _ => null,
        },
        said: error['message'],
        secret: switch (error['token']) {
          final Object token when '$token'.trim().isNotEmpty => '$token',
          _ => null,
        },
      ),
    // Every answer of its has words, and only one with an error is a no.
    (
      DebridProvider.torBox,
      {'error': final String name} && final Map<Object?, Object?> error,
    ) =>
      _Error(name: name.trim(), said: error['detail']),
    _ => const _Error(),
  };

  /// The service's number or name for it.
  final String? name;

  /// The service's words for it.
  final Object? said;

  /// What AllDebrid sends with a new location's error, for its own site. It is
  /// as good as a code: it is only cut out of the words, and kept nowhere.
  final String? secret;
}

/// What a service [said], to be shown: one line of 200 characters at most,
/// without tags, and with each secret of [without] cut out. Empty when it said
/// nothing.
String _wordsOf(Object? said, {required List<String> without}) {
  if (said is! String) return '';
  final secrets = [
    for (final secret in without)
      if (debridCodeOf(secret) case final sent when sent.isNotEmpty)
        // As it was sent, and as it was typed: with anything between its
        // characters that a header can't hold.
        RegExp(
          sent.split('').map(RegExp.escape).join(r'[^\x21-\x7E]*'),
          caseSensitive: false,
        ),
  ];
  String cut(String text) =>
      secrets.fold(text, (text, secret) => text.replaceAll(secret, '\u2026'));
  return redactAndCut(
    // Again once the tags are gone, which may have split one.
    cut(cut(said).replaceAll(_tag, ' ')).replaceAll(_blank, ' ').trim(),
    max: 200,
  ).trimRight();
}

final RegExp _tag = RegExp('<[^>]*>');

/// Spaces, line ends, and characters that nobody sees.
final RegExp _blank = RegExp(r'[\s\p{Cc}\p{Cf}]+', unicode: true);

// -- The rest ------------------------------------------------------------------

/// A service said no.
final class _Refusal implements Exception {
  const _Refusal(this.why);

  final DebridWhy? why;
}

/// [provider] won't take a torrent, or gave it up. The log says so with the
/// answer's status, and its own word or number for the torrent's [state];
/// nothing else of what it said, nor what was asked.
Never _refuse(DebridProvider provider, _Answer answer, [Object? state]) {
  talker.info(
    'Debrid: ${provider.label} has no link for a torrent '
    '(HTTP ${answer.status}${state == null ? '' : ', $state'})',
  );
  final why = switch (provider) {
    DebridProvider.allDebrid => whyAllDebridRefused,
    DebridProvider.torBox => whyTorBoxRefused,
    DebridProvider.realDebrid || DebridProvider.none => whyRealDebridRefused,
  };
  // That the code is wrong is read in one place, the one that [DebridKeeper]
  // hears of too: a row never asks for a sign-in while Settings says that all
  // is well. The words of a refusal aren't wanted here, so no code is cut out.
  final isRefused =
      _refusalOf(provider, answer, '')?.fault == DebridFault.refused;
  throw _Refusal(
    isRefused ? DebridWhy.signIn : why(answer.data, answer.status),
  );
}

int? _intOf(Object? value) => value is num ? value.toInt() : null;

/// An answer's [body] as v2's client read it: its JSON, the text itself when
/// it is not JSON, or null when it is empty.
///
/// A body of [kExtensionHttpHeadBytes] or more (`String.length`) is decoded
/// in one `Isolate.run`, `debrid answer`; a smaller one in place
/// (Ruling 2I-23, I2). A top-level function, so the closure it sends captures
/// [body] alone.
Future<Object?> _answerOf(String body) async {
  if (body.length < kExtensionHttpHeadBytes) return _valueOf(body);
  final read = await Isolate.run(
    () => (value: _valueOf(body), isolate: Isolate.current.debugName),
    debugName: 'debrid answer',
  );
  debugDebridLongAnswerDecodedOn = read.isolate;
  return read.value;
}

/// [body]'s JSON, else [body] itself, or null when it is empty. It never
/// throws.
Object? _valueOf(String body) {
  if (body.isEmpty) return null;
  try {
    return jsonDecode(body);
  } on FormatException {
    return body;
  }
}
