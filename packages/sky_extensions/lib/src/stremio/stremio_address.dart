import 'package:sky_data/sky_data.dart' show ExtensionIds;

/// Stremio's address rules: how a manifest address is normalised and how a
/// resource address is built from it.
///
/// The query string of a manifest address is part of the add-on's
/// configuration and survives into every resource address, and so does a key
/// in its path (`https://host/<key>/manifest.json`).
abstract final class StremioAddress {
  /// Accepts bare hosts, `stremio://` links and deep configuration addresses.
  /// This is [ExtensionIds.normalizeStremioAddress], the one rule.
  static String normalize(String address) =>
      ExtensionIds.normalizeStremioAddress(address);

  /// Whether [address] normalises to one with an authority and a host with a
  /// dot in it. `localhost:11470` is refused; `127.0.0.1:7000` passes.
  static bool looksValid(String address) {
    final uri = Uri.tryParse(normalize(address));
    return uri != null && uri.hasAuthority && uri.host.contains('.');
  }

  /// The address of the file that [address], as a person typed it, leads to
  /// where [normalize] asks for a manifest below it: one whose path ends in
  /// `.json`, in any case, and not in `/manifest.json`. Null for every other
  /// address.
  static String? typedFileOf(String address) {
    final typed = address.trim().split('#').first.split('?').first;
    if (!typed.toLowerCase().endsWith('.json') ||
        typed.endsWith('/manifest.json') ||
        !looksValid(address)) {
      return null;
    }
    final manifestUrl = normalize(address);
    final query = manifestUrl.indexOf('?');
    final file =
        '${baseOf(manifestUrl)}'
        '${query < 0 ? '' : manifestUrl.substring(query)}';
    // A host alone has no path, whatever it ends in.
    return Uri.parse(file).path.isEmpty ? null : file;
  }

  /// The text of [manifestUrl] before its first `?`, less a trailing
  /// `/manifest.json`.
  static String baseOf(String manifestUrl) {
    final path = manifestUrl.split('?').first;
    const suffix = '/manifest.json';
    return path.endsWith(suffix)
        ? path.substring(0, path.length - suffix.length)
        : path;
  }

  /// Where the add-on at [address] is set up on its website, with the setup it
  /// has: `{base}/configure[?{manifest query}]`. Null for what is no address.
  ///
  /// It holds the person's key as [address] does. It is for the browser alone:
  /// never shown, logged or stored (6G-R8).
  static Uri? configureOf(String address) {
    if (!looksValid(address)) return null;
    final manifestUrl = normalize(address);
    final query = manifestUrl.indexOf('?');
    return Uri.tryParse(
      '${baseOf(manifestUrl)}/configure'
      '${query < 0 ? '' : manifestUrl.substring(query)}',
    );
  }

  /// `{base}/{resource}/{type}/{id}[/{extra}].json[?{manifest query}]`.
  ///
  /// [resource] and [type] are not encoded, [id] is. The [extra] arguments
  /// keep their order, skip blank values, encode values, and make one path
  /// segment before `.json`, as `skip=100&genre=Action`.
  static Uri resourceUrl(
    String manifestUrl, {
    required String resource,
    required String type,
    required String id,
    Map<String, String> extra = const {},
  }) {
    final base = baseOf(manifestUrl);
    final queryIndex = manifestUrl.indexOf('?');
    final query = queryIndex < 0 ? '' : manifestUrl.substring(queryIndex + 1);

    final buffer = StringBuffer(
      '$base/$resource/$type/${Uri.encodeComponent(id)}',
    );
    final parts = [
      for (final entry in extra.entries)
        if (entry.value.isNotEmpty)
          '${entry.key}=${Uri.encodeComponent(entry.value)}',
    ];
    if (parts.isNotEmpty) buffer.write('/${parts.join('&')}');
    buffer.write('.json');
    if (query.isNotEmpty) buffer.write('?$query');
    return Uri.parse(buffer.toString());
  }
}
