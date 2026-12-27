/// Whether a browser would navigate to a request, so that it can be opened again
/// as a page: a GET that doesn't ask for JSON, and doesn't say that a script asked
/// (`X-Requested-With`).
///
/// [header] returns a request header's value, or null.
bool isPageLoad({
  required String method,
  required String? Function(String name) header,
}) =>
    method.toUpperCase() == 'GET' &&
    !(header('accept') ?? '').toLowerCase().contains('application/json') &&
    header('x-requested-with') == null;

/// Where the bot check of a request to [url] is filed for the person to open
/// again: [url] itself for a page load ([isPageLoad]), and [siteRootOf] for
/// anything else. Whoever has no other way to say where a check is filed opens it
/// there too.
///
/// The store keeps an address in clear, and that of a request that is no page load
/// can hold the person's key, in its path or in its query. A page is filed at its
/// own ([withoutQuery]): the root of its host may show no check.
Uri checkAddressOf(
  Uri url, {
  required String method,
  required String? Function(String name) header,
}) => isPageLoad(method: method, header: header) ? url : siteRootOf(url);

/// [url] as the store files it: its scheme, host, port and path. Its query, its
/// fragment and a user in it stay out, for a page as well: a scraper that calls an
/// interface with the person's key in the query looks like one ([isPageLoad]).
Uri withoutQuery(Uri url) => Uri(
  scheme: url.scheme,
  host: url.host,
  port: url.hasPort ? url.port : null,
  path: url.path,
);

/// The root of [url]'s host, which a page check is given in place of the address
/// asked: a resource address can hold the person's key in its path, and the
/// clearance keeps the path it is given, in clear, in its store (2G's final
/// review, M4).
Uri siteRootOf(Uri url) => Uri(
  scheme: url.scheme,
  host: url.host,
  port: url.hasPort ? url.port : null,
  path: '/',
);
