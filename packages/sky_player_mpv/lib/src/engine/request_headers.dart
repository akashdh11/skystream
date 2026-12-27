/// Those of a source's [headers] that can go out with a request. Left out is
/// what HTTP can't carry, what has no value, and what each request says by
/// itself.
///
/// `Host` is among them, though it counts at the source's own address only. mpv
/// sends its headers everywhere, so it must not get that one.
///
/// A value may have letters outside ASCII. mpv sends them as they are.
Map<String, String> sendableHeaders(Map<String, String> headers) => {
  for (final MapEntry(key: name, :value) in headers.entries)
    if (_name.hasMatch(name) &&
        _value.hasMatch(value) &&
        !_saidByEachRequest.contains(name.toLowerCase()))
      name: value,
};

/// Those of a source's [headers] that go with a request to the last of [hops],
/// the http and https addresses the source has led to, its own first.
///
/// They belong to the source, whichever host serves it. Only two are bound to
/// its scheme, host and port: `Authorization` ends at the redirect that leaves
/// them, and no later hop has it, and `Host` names a site that no other server
/// knows.
///
/// The request is dart:io's, which writes ASCII only. A value with other letters
/// is left out.
Map<String, String> headersForHop(List<Uri> hops, Map<String, String> headers) {
  bool isAtSource(Uri hop) => hop.origin == hops.first.origin;
  return {
    for (final MapEntry(key: name, :value) in sendableHeaders(headers).entries)
      if (_ascii.hasMatch(value) &&
          switch (name.toLowerCase()) {
            'authorization' => hops.every(isAtSource),
            'host' => isAtSource(hops.last),
            _ => true,
          })
        name: value,
  };
}

/// The characters HTTP allows in the name of a header.
final _name = RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");

/// Something to see, and nothing that would end the line, or the text for mpv.
final _value = RegExp(r'^[\t ]*[^\x00-\x20\x7F][^\x00-\x08\x0A-\x1F\x7F]*$');

final _ascii = RegExp(r'^[\x00-\x7F]*$');

/// A source's `Range`, or a condition, would bring other bytes than were asked
/// for. The Android engine leaves out the same ones.
const _saidByEachRequest = {
  ...{'accept-encoding', 'connection', 'content-length', 'if-match'},
  ...{'if-modified-since', 'if-none-match', 'if-range'},
  ...{'if-unmodified-since', 'range', 'transfer-encoding'},
};
