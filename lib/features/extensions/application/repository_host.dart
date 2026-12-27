/// A scheme at the start of an address, such as `https://` or `stremio://`.
final RegExp _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*://');

/// The host of the address [url], as the page names a repository that has no
/// name (Review Focus 5): never its path, its query, its user or its
/// password, any of which can hold a key.
///
/// It is the host [url] gives, read with `https://` in front when it has no
/// scheme, as a schemeless address is fetched, and with `https:` in front of a
/// protocol-relative one (`//host/…`). When no host reads (Ruling 2J-32 (4)),
/// it is the text before the first `/`, after any scheme, up to a query, a
/// fragment or a `:`, where a port, or a password, would start; and nothing
/// when that text holds an `@`, which names a user, and may name a password,
/// so no part of it is told. Nothing is an empty text, which the page shows as
/// the system's word for a repository.
String repositoryHostOf(String url) {
  final text = url.trim();
  final hasScheme = _scheme.hasMatch(text);
  final address = hasScheme
      ? text
      : text.startsWith('//')
      ? 'https:$text'
      : 'https://$text';
  final host = Uri.tryParse(address)?.host ?? '';
  if (host.isNotEmpty) return host;
  final rest = hasScheme ? text.substring(_scheme.firstMatch(text)!.end) : text;
  final authority = rest.substring(
    0,
    _endOf(rest, const ['/', r'\', '?', '#']),
  );
  // A user, and maybe a password, runs to an `@`: no part of such an
  // authority is told when it reads no host.
  if (authority.contains('@')) return '';
  // A `:` starts a port, which reads as nothing when no host reads.
  return authority.substring(0, _endOf(authority, const [':'])).trim();
}

/// Where [text] first holds one of [stops], or its length when it holds none.
int _endOf(String text, List<String> stops) {
  var end = text.length;
  for (final stop in stops) {
    final at = text.indexOf(stop);
    if (at >= 0 && at < end) end = at;
  }
  return end;
}
