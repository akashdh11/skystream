/// How the SkyStream, CloudStream and Nuvio catalogs fetch (Ruling 2H-6): a
/// listing, a plugin list, a manifest or a plugin's file, each as one call on
/// the scheduler's `http` lane, conditional on a stored etag, cut at its cap
/// (Ruling 2H-7), and past a bot check that answers 200 as Stremio's fetcher
/// gets past one. Stremio's catalog fetches through `StremioRuntime` instead.
///
/// The caps and timeouts each live here, in one place.
library;

import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, asciiAddressOf, publicHostOf;
import 'package:sky_net/sky_net.dart'
    show ChallengeTriage, isWebAddress, siteRootOf, triageChallengePage;

import '../js/bridge/page_check.dart';
import '../js/ports.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lanes.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart';

/// How long a fetch of a listing, a plugin list or a manifest may take, as
/// its call's timeout and the port's (Ruling 2H-6): 30 s.
const Duration kCatalogFetchTimeout = Duration(seconds: 30);

/// The same with a person waiting, who adds a repository or asks for its
/// updates: 40 s, not counting the time that a bot check it meets is worked
/// on, in a hidden page or by the person ([CallContext.holdTimeout]).
const Duration kCatalogPersonFetchTimeout = Duration(seconds: 40);

/// The one of the two for a fetch at [priority]: a person waits on it unless
/// that is `background`.
Duration catalogFetchTimeoutAt(CallPriority priority) =>
    priority == CallPriority.background
    ? kCatalogFetchTimeout
    : kCatalogPersonFetchTimeout;

/// How long a plugin's download may take, as its call's timeout and the
/// port's (Ruling 2H-6): 120 s.
const Duration kCatalogDownloadTimeout = Duration(seconds: 120);

/// The most a listing, a plugin list or a manifest may hold (Ruling 2H-7):
/// 4 MiB.
const int kCatalogListingMaxBytes = 4 * 1024 * 1024;

/// The most plugin lists one SkyStream or CloudStream repository may name,
/// each address counted once: a repository naming more is
/// [CatalogNotARepository], and none of its lists is fetched (Ruling 2H-76).
/// v2's repositories name one to three.
const int kCatalogMaxListsPerRepository = 64;

/// The most one repository's listing may come to, at two points (Rulings
/// 2H-76, 2H-78 and 2H-79): 8 MiB.
/// - **What goes into its build,** counted as it arrives, so no list past it is
///   fetched or built. SkyStream's and CloudStream's: the manifest or document
///   and each plugin list, by the bytes fetched, or, for what is kept as
///   stored, by the length of its stored text; stored lists that are replaced
///   count nothing (Ruling 2H-83), though the text they stand in is in memory
///   while something of it is kept.
/// - **What a catalog writes:** every listing text, in all four systems.
///
/// Passing either is [CatalogTooLarge] with this limit, and the check writes
/// no listing.
const int kCatalogListingFetchMaxBytes = 8 * 1024 * 1024;

/// The most repositories one SkyStream collection may list, each address
/// counted once: a collection listing more is [CatalogNotARepository], at an
/// add and at a pass, before any repository it lists is fetched (Ruling
/// 2H-79 (c)). At a pass it keeps its stored listing.
const int kCatalogMaxRepositoriesPerCollection = 64;

/// The most a system's stored listings may add up to, in SkyStream and in
/// CloudStream (Rulings 2H-79 (d) and 2H-80): 16 MiB, `String.length` each,
/// every row the action read. A removed row has none: its removal dropped it
/// (Ruling 2H-82), so a removal frees its room.
///
/// Only growth past it is refused: a listing longer than its stored one
/// (none for an add) whose total, with it in place of the stored one, would
/// pass this limit is [CatalogTooLarge] with it, and nothing is written. A
/// 304, or a listing that keeps its length or shrinks, never is, even with
/// the total already past it, as an import can leave it.
const int kCatalogSystemListingsMaxBytes = 16 * 1024 * 1024;

/// The most a SkyStream plugin's `.sky` archive may hold (Ruling 2H-7):
/// 16 MiB.
const int kSkyArchiveMaxBytes = 16 * 1024 * 1024;

/// The most a `.sky` archive's files may hold unpacked, all together, by
/// the sizes its directory declares and by the decoder's own bounds (Rulings
/// 2H-7 and 2H-39): 32 MiB.
const int kSkyArchiveMaxUnpackedBytes = 32 * 1024 * 1024;

/// The most entries a `.sky` archive may hold, counted at its central
/// directory (Ruling 2H-39): 4,096.
const int kSkyArchiveMaxEntries = 4096;

/// The most a `.sky` archive's `plugin.json` may hold unpacked, by the size
/// its directory declares and by the decoder's own bound (Ruling 2H-43):
/// 1 MiB. It becomes the installed row's details, which every read of the
/// catalog's state decodes; v2's are a few KiB.
const int kSkyPluginJsonMaxBytes = 1024 * 1024;

/// The most a CloudStream plugin's `.cs3` file may hold (Ruling 2H-7):
/// 32 MiB.
const int kCloudStreamPluginMaxBytes = 32 * 1024 * 1024;

/// What a fetch came back with: the answer, or word that it has not changed
/// since the etag the fetch was given.
@immutable
sealed class CatalogFetch {
  const CatalogFetch();
}

/// An answer: its [body], whole, the [etag] it came with, and the address it
/// ended at after its redirects.
final class CatalogFetched extends CatalogFetch {
  const CatalogFetched({required this.body, required this.finalUrl, this.etag});

  final Uint8List body;

  /// The answer's `ETag`, to send with the next fetch; null when it had
  /// none.
  final String? etag;

  final Uri finalUrl;
}

/// The address answered 304 to the etag it was sent: what is stored stands,
/// and is not parsed again.
final class CatalogUnchanged extends CatalogFetch {
  const CatalogUnchanged();
}

/// Fetches for the catalogs: one call on the scheduler's `http` lane per
/// fetch, over the app's [ExtensionHttp] and [ClearanceAccess].
///
/// Nothing here logs, and no address reaches an error or a check: a failure
/// is named by the source's label or a host, and a check is given the site's
/// root.
final class CatalogFetcher {
  CatalogFetcher({
    required this._http,
    required this._scheduler,
    required this._clearance,
  });

  final ExtensionHttp _http;
  final ExtensionScheduler _scheduler;
  final ClearanceAccess _clearance;

  /// [address], fetched as one call on the `http` lane, for [source], at
  /// [priority], under [scope], with [timeout] as the call's timeout and the
  /// port's ([catalogFetchTimeoutAt] unless given).
  ///
  /// [source] is an id of the resolved http(s) address, never of the text a
  /// row stores, so its label, which is the check source and the subject of
  /// a failure, names a host (Ruling 2H-6).
  ///
  /// - **The host** may have letters beyond ASCII ([asciiAddressOf]), as an
  ///   address in a repository's file can.
  /// - **The request** is a GET. With [etag] it sends `If-None-Match`, and a
  ///   304 is [CatalogUnchanged]. A person waits on it unless [priority] is
  ///   `background`.
  /// - **The body** is cut at [maxBytes], and one that was cut is
  ///   [CatalogTooLarge] (Ruling 2H-7). A success ends as [CatalogFetched].
  /// - **A 200 page that may be a bot check** (no content type, or HTML) is
  ///   given to [ClearanceAccess.clearPageCheck] once, at the site's root,
  ///   with the label as the check source. Cleared, the request goes once
  ///   more, marked `retried`, and that answer is read by these same rules.
  ///   Not cleared, or standing after that resend, a page sky_net reads as a
  ///   check (`triageChallengePage`) is [CatalogNeedsPerson], naming the
  ///   host it ended on, at any priority; any other such page is the answer,
  ///   for the caller to read.
  /// - **Any other status** is triaged ([triageRefusal]): a check that needs
  ///   a person is [CatalogNeedsPerson], naming the host the request ended
  ///   on; a block, or any other status, is [CatalogUnreachable].
  ///
  /// [typed] says that [address] is what a person typed, now or when they added
  /// it, and not an address out of a repository's file: an address that is
  /// none is theirs to mend, or the file's owner's ([catalogCodeOfNoAddress]).
  ///
  /// It throws [CatalogError]s: an address that is no web address is
  /// [CatalogNotARepository], and nothing is sent; a failure of the port, or
  /// the call's timeout, is [CatalogUnreachable]; a throw of anything else is
  /// [CatalogUnexpected]. A cancel of [scope] is never one: it throws
  /// [ExtensionCancelled], untyped.
  Future<CatalogFetch> fetch(
    Uri address, {
    required ExtensionId source,
    required int maxBytes,
    required CallPriority priority,
    required CallScope scope,
    String? etag,
    Duration? timeout,
    bool typed = false,
  }) async {
    final url = _asked(address);
    final limit = timeout ?? catalogFetchTimeoutAt(priority);
    if (scope.isCancelled) throw ExtensionCancelled(source);
    if (!isWebAddress(url)) {
      throw CatalogNotARepository(
        system: source.system,
        subject: source.label,
        cause: 'the address is no web address',
        code: catalogCodeOfNoAddress(typed: typed),
      );
    }
    final _Outcome outcome;
    try {
      outcome = await _scheduler.run(
        ExtensionCall<_Outcome>(
          extension: source,
          lane: ExtensionLane.http,
          priority: priority,
          timeout: limit,
          scope: scope,
          run: (context) => _attempt(
            _Fetch(
              url: url,
              source: source,
              maxBytes: maxBytes,
              priority: priority,
              etag: etag,
              timeout: limit,
              typed: typed,
            ),
            context,
          ),
        ),
      );
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure catch (failure) {
      // The call's own timeout: no answer came in time.
      throw CatalogUnreachable.after(
        failure,
        system: source.system,
        subject: source.label,
        host: url.host,
        typed: typed,
      );
    }
    return switch (outcome) {
      _Answered(:final fetch) => fetch,
      _Refused(:final error) => throw error,
    };
  }

  /// [address] as it is asked for: [Uri] writes the letters beyond ASCII of a
  /// host as it does those of a path, which no name server knows.
  static Uri _asked(Uri address) {
    if (!address.host.contains('%')) return address;
    try {
      final host = asciiAddressOf(Uri.decodeComponent(address.host));
      return address.replace(host: host);
    } on FormatException {
      return address;
    }
  }

  /// The call's run. A [CatalogError] is answered, not thrown: the scheduler
  /// would make any error it is not given as a failure an
  /// `ExtensionFailed` of its text. A cancel is thrown, and the scheduler,
  /// which has ended the call already, drops it.
  Future<_Outcome> _attempt(_Fetch fetch, CallContext context) async {
    try {
      return _Answered(await _read(fetch, context));
    } on CatalogError catch (error) {
      return _Refused(error);
    } on ExtensionCancelled {
      rethrow;
    } on Object catch (error) {
      return _Refused(
        CatalogUnexpected(
          system: fetch.source.system,
          subject: fetch.source.label,
          cause: error,
        ),
      );
    }
  }

  /// [fetch] sent under the scope of its call, [context], and its answer read
  /// as [CatalogFetcher.fetch] says. While a check is worked on for a person
  /// who waits, the call's timeout stands still.
  Future<CatalogFetch> _read(_Fetch fetch, CallContext context) async {
    final scope = context.scope;
    final source = fetch.source;
    final etag = fetch.etag;
    final conditional = etag != null && etag.isNotEmpty;
    final personWaiting = fetch.priority != CallPriority.background;
    final request = ExtensionHttpRequest(
      method: 'GET',
      url: fetch.url,
      headers: {if (conditional) 'If-None-Match': etag},
      maxBytes: fetch.maxBytes,
      cutAtCap: true,
      personWaiting: personWaiting,
      checkSource: source.label,
      timeout: fetch.timeout,
      onCheckWait: personWaiting
          ? ({required waiting}) => context.holdTimeout(held: waiting)
          : null,
    );
    var response = await _send(request, scope, fetch);
    var checked = false;
    while (true) {
      final status = response.statusCode;
      if (status == 304 && conditional) return const CatalogUnchanged();
      if (status < 200 || status > 299) throw _refusal(response, source);
      if (response.truncated) {
        throw CatalogTooLarge(
          system: source.system,
          subject: source.label,
          limitBytes: fetch.maxBytes,
        );
      }
      if (mayBeCheckPage(response)) {
        if (!checked) {
          checked = true;
          final bool cleared;
          if (personWaiting) context.holdTimeout(held: true);
          try {
            cleared = await _clearance.clearPageCheck(
              siteRootOf(fetch.url),
              status,
              headTextOf(response),
              headers: response.headers,
              personWaiting: personWaiting,
              stillWaiting: () => !scope.isCancelled,
              checkSource: source.label,
            );
          } finally {
            if (personWaiting) context.holdTimeout(held: false);
          }
          if (scope.isCancelled) throw ExtensionCancelled(source);
          if (cleared) {
            response = await _send(
              request.copyWith(retried: true),
              scope,
              fetch,
            );
            continue;
          }
        }
        // Not cleared, or standing after the one resend: a check only a
        // person can pass, never a listing.
        if (_isCheckPage(response)) {
          throw CatalogNeedsPerson(
            system: source.system,
            subject: response.finalUrl.host,
          );
        }
      }
      final answeredEtag = headerOf(response.headers, 'etag');
      return CatalogFetched(
        body: response.body.materialize().asUint8List(),
        etag: answeredEtag == null || answeredEtag.isEmpty
            ? null
            : answeredEtag,
        finalUrl: response.finalUrl,
      );
    }
  }

  /// [request]'s response, for [fetch], under [scope]. The port's failure is
  /// [CatalogUnreachable], as the network's; once [scope] is cancelled, the
  /// request is read no further.
  Future<ExtensionHttpResponse> _send(
    ExtensionHttpRequest request,
    CallScope scope,
    _Fetch fetch,
  ) async {
    final source = fetch.source;
    final ExtensionHttpResponse response;
    try {
      response = await _http.send(request, scope: scope);
    } on ExtensionHttpException catch (error) {
      if (scope.isCancelled) throw ExtensionCancelled(source);
      throw CatalogUnreachable.after(
        ExtensionNetworkFailed(
          source,
          error.message,
          reason: error.reason,
          limitBytes: error.limitBytes,
          failedHost: error.host,
        ),
        system: source.system,
        subject: source.label,
        host: request.url.host,
        typed: fetch.typed,
      );
    }
    if (scope.isCancelled) throw ExtensionCancelled(source);
    return response;
  }

  /// Whether [response], a 200 page, is a bot check, as sky_net's
  /// `triageChallengePage` reads its head: Anubis', or HostAdmin's.
  static bool _isCheckPage(ExtensionHttpResponse response) =>
      triageChallengePage(
        response.statusCode,
        (name) => headerOf(response.headers, name),
        headTextOf(response),
      ) ==
      ChallengeTriage.challenge;

  /// The error a refused [response] stands for, from the host it ended on:
  /// a bot check, a block, or its status ([triageRefusal]).
  static CatalogError _refusal(
    ExtensionHttpResponse response,
    ExtensionId source,
  ) {
    final host = response.finalUrl.host;
    final status = response.statusCode;
    return switch (triageRefusal(response)) {
      ChallengeTriage.challenge => CatalogNeedsPerson(
        system: source.system,
        subject: host,
      ),
      ChallengeTriage.block => CatalogUnreachable(
        system: source.system,
        subject: source.label,
        cause: '${publicHostOf(host)} blocked this connection',
        code: CatalogFaultCode.refused,
        number: status,
        host: host,
      ),
      ChallengeTriage.none || ChallengeTriage.unsure => CatalogUnreachable(
        system: source.system,
        subject: source.label,
        cause: 'HTTP $status from ${publicHostOf(host)}',
        code: catalogCodeOfStatus(status),
        number: status,
        host: host,
      ),
    };
  }
}

/// What one fetch asks for.
final class _Fetch {
  const _Fetch({
    required this.url,
    required this.source,
    required this.maxBytes,
    required this.priority,
    required this.etag,
    required this.timeout,
    required this.typed,
  });

  final Uri url;
  final ExtensionId source;
  final int maxBytes;
  final CallPriority priority;
  final String? etag;
  final Duration timeout;
  final bool typed;
}

/// What a fetch's call ended with: an answer, or the error it refused with.
sealed class _Outcome {
  const _Outcome();
}

final class _Answered extends _Outcome {
  const _Answered(this.fetch);

  final CatalogFetch fetch;
}

final class _Refused extends _Outcome {
  const _Refused(this.error);

  final CatalogError error;
}
