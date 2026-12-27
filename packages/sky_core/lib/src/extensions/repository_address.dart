/// Whether [a] and [b] are two spellings of one repository's address: scheme
/// and host in any case, a default port written out or not, escapes in any
/// case, with or without a trailing slash, and space around either. Another
/// scheme, port, path, query or fragment is another address.
///
/// v2's rule (`ExtensionsController.sameAddress`), ported: each is trimmed,
/// its trailing slashes are taken off, and it is read as a `Uri`, whose text
/// is compared; one that does not parse is compared as it is. The slashes go
/// by a scan rather than v2's regex, which reads a long run of slashes not at
/// the end again from each one.
bool sameAddress(String a, String b) => addressKeyOf(a) == addressKeyOf(b);

/// What [sameAddress] compares: one text for every spelling of [address]. For
/// a caller that looks one of many up, or keeps one to compare with later.
String addressKeyOf(String address) {
  final trimmed = address.trim();
  var end = trimmed.length;
  while (end > 0 && trimmed.codeUnitAt(end - 1) == 0x2F) {
    end--;
  }
  final bare = trimmed.substring(0, end);
  return Uri.tryParse(bare)?.toString() ?? bare;
}
