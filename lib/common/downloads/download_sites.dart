/// What the app has to know of the sites that downloads come from: which site an
/// address is of, and what its bot check has given (plan 5B, R10).
library;

import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent, siteRootOf;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/core/network/clearance/clearance.dart';

/// The sites as the app's own bot-check clearances ([Clearance]) know them.
class DownloadSites {
  const DownloadSites();

  /// The solver's answer for a check that cleared, by its name: its type lives
  /// in a v2 file that new code may not import (`AppHostChecks` does the same).
  static const String _cleared = 'cleared';

  /// Ends when the sites can be told apart. Start-up has begun that, so it waits
  /// for a download in the first second alone.
  Future<void> ready() async {
    if (!Clearance.instance.isReady) await Clearance.instance.init();
  }

  /// What counts as the same site as [address].
  String siteOf(Uri address) => Clearance.instance.isReady
      ? Clearance.instance.siteKeys.siteOf(address.host)
      : address.host;

  /// The cookies that the bot check of [address]'s site has given the app, for
  /// that address. None when there is no such check.
  Map<String, String> cookiesFor(Uri address) =>
      Clearance.instance.forUri(address)?.cookies ?? const {};

  /// What the film of [link] is asked with now: its headers, the cookies of the
  /// bot check, and a browser's name, all as the player sends them
  /// (`playbackHeaders`).
  Map<String, String> headersFor(SavedLink link) {
    final headers = Clearance.instance.withClearance(
      link.address,
      link.headers,
    );
    return {
      ...headers,
      if (!headers.keys.any((name) => name.toLowerCase() == 'user-agent'))
        'User-Agent': kDefaultBrowserUserAgent,
    };
  }

  /// Whether what signs in at [film]'s site may go to [other] too: to the same
  /// site alone, and over a connection as safe as the film's. The player's rule
  /// (`headersBeside`).
  bool isHome(Uri film, Uri other) =>
      Clearance.instance.sameSite(film, other) &&
      (other.isScheme('https') || film.isScheme('http'));

  /// Gets past the bot check of [address] behind the scenes, and answers whether
  /// that went well. [address] can hold a token, and the store of the checks is a
  /// file in clear: only the root of its host is filed there.
  Future<bool> solve(Uri address) async {
    if (!Clearance.instance.isReady) return false;
    final outcome = await Clearance.instance.solver.solve(
      address,
      filedAs: siteRootOf(address),
    );
    return outcome.result.name == _cleared;
  }
}
