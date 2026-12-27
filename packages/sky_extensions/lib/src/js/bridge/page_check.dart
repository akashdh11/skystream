/// What every reader of a plugin or catalog answer shares of the page check
/// (Rulings 2D-24, 2D-28, 2E-5 and 2H-6): which answers may be a check that
/// answers 200, the text of a body's head, where such a check's marks are,
/// and what a refused answer stands for.
///
/// The bridge slots read the first two. Stremio's fetcher and the catalog
/// fetcher read the rest as well.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:sky_net/sky_net.dart'
    show ChallengeTriage, triageChallengeBody, triageChallengeHeaders;

import '../ports.dart';

/// Whether [response] may be a check page that answers 200, as v2's
/// `triagePage` read one: a 200 with no content type, or an HTML one. Such a
/// check, Anubis' or HostAdmin's, is in the body, which the client never reads
/// while it streams.
bool mayBeCheckPage(ExtensionHttpResponse response) {
  if (response.statusCode != 200) return false;
  for (final MapEntry(:key, :value) in response.headers.entries) {
    if (key.toLowerCase() != 'content-type') continue;
    return value.join(',').toLowerCase().contains('html');
  }
  return true;
}

/// The start of [response]'s body as text: the head the port kept aside, at
/// most [kExtensionHttpHeadBytes] bytes, decoded as UTF-8 with any malformed
/// bytes as U+FFFD. The body itself is never read, or copied, on the main
/// isolate (Ruling 2D-28).
String headTextOf(ExtensionHttpResponse response) {
  final head = response.head;
  return utf8.decode(
    head.length > kExtensionHttpHeadBytes
        ? Uint8List.sublistView(head, 0, kExtensionHttpHeadBytes)
        : head,
    allowMalformed: true,
  );
}

/// What a refused [response] (any status but a success) stands for, as
/// sky_net's triage reads it (Ruling 2G-5): its headers first, and its head
/// when they leave it unsure. A [ChallengeTriage.challenge] needs a person, a
/// [ChallengeTriage.block] is the network's, and anything else is the status.
ChallengeTriage triageRefusal(ExtensionHttpResponse response) {
  final triage = triageChallengeHeaders(
    response.statusCode,
    (name) => headerOf(response.headers, name),
  );
  return triage == ChallengeTriage.unsure
      ? triageChallengeBody(headTextOf(response))
      : triage;
}

/// The value of header [name] in [headers], whatever the case of either, or
/// null. Several values come joined with `,`.
///
/// The port copies the headers into a map that, unlike dio's, minds case, so
/// every header is read through this.
String? headerOf(Map<String, List<String>> headers, String name) {
  final wanted = name.toLowerCase();
  for (final MapEntry(:key, :value) in headers.entries) {
    if (key.toLowerCase() == wanted) return value.join(',');
  }
  return null;
}
