import 'portable_fields.dart';
import 'portable_record.dart';

/// Whether [address], of a Stremio add-on, can go to the person's other devices:
/// only when nothing in it can be theirs. That is `https`, a host, and
/// `/manifest.json`: with no other part of a path, no query, no fragment and no
/// name before the host.
///
/// Everything else may hold a key or somebody's own settings, and nothing can
/// tell which: such an add-on is added by hand on the other device.
bool isPlainAddonAddress(String address) {
  final uri = Uri.tryParse(address.trim());
  return uri != null &&
      uri.isScheme('https') &&
      uri.host.isNotEmpty &&
      uri.path == '/manifest.json' &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      !address.contains('@');
}

/// Whether [address], of a repository or a site, can go into an open file and to
/// the person's other devices: not with a name before the host, nor with a part
/// that has the look of a key. A name of twenty characters is none yet.
bool isPlainRepositoryAddress(String address) =>
    _isPlain(address, shortestKey: 20);

/// The same for a picture's address, where it costs little to leave one out that
/// has no key in it: the title's page brings the picture again.
bool isPlainPictureAddress(String address) =>
    _isPlain(address, shortestKey: 10);

bool _isPlain(String address, {required int shortestKey}) {
  final uri = Uri.tryParse(address.trim());
  if (uri == null ||
      !uri.isScheme('https') && !uri.isScheme('http') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment) {
    return false;
  }
  try {
    final path = uri.pathSegments;
    // The last one is the file's name, where it has one.
    final folders = path.isNotEmpty && path.last.contains('.')
        ? path.take(path.length - 1)
        : path;
    return !folders.any((part) => _maybeKey(part, shortestKey)) &&
        !uri.queryParametersAll.entries.any(
          (query) =>
              _keyNames.hasMatch(query.key) ||
              query.value.any((value) => _maybeKey(value, 10)),
        );
  } on FormatException {
    // Not to be read: nobody can tell.
    return false;
  }
}

final RegExp _keyNames = RegExp(
  r'key|token|auth|sig|pass|pwd|secret|user|login|session',
  caseSensitive: false,
);

/// Whether [part] of an address has the look of a key: a piece of it that is at
/// least [shortest] characters long and has letters and digits in it, or a long one
/// of any kind. A title's name, `the-long-night-2024`, has shorter pieces.
bool _maybeKey(String part, int shortest) =>
    part.length >= shortest &&
        part
            .split(_between)
            .any(
              (piece) =>
                  piece.length >= 32 ||
                  piece.length >= shortest &&
                      piece.contains(_digit) &&
                      piece.contains(_letter),
            ) ||
    part.contains('=');

final RegExp _between = RegExp('[-_.,:;+~ ]');
final RegExp _digit = RegExp('[0-9]');
final RegExp _letter = RegExp('[A-Za-z]');

/// [body] as it goes to [scope]: a sealed file has all of it. Neither of the others
/// has an address that a key can stand in, and an open file has no add-on's address
/// at all, and no lock.
Map<String, Object?> bodyFor(PortableScope scope, Map<String, Object?> body) {
  if (scope == PortableScope.sealedFile) return body;
  final isOpen = scope == PortableScope.openFile;
  bool hides(String field, Object? value) => switch (field) {
    PortableFields.lock || PortableFields.lockedAt => isOpen,
    PortableFields.addonAddress when isOpen => true,
    _ => _mayHoldKey(field, value),
  };
  return {
    for (final MapEntry(:key, :value) in body.entries)
      if (!hides(key, value)) key: value,
  };
}

/// Whether [value] stays out of a sync as the [field] of a record.
bool _mayHoldKey(String field, Object? value) =>
    value is String &&
    value.isNotEmpty &&
    switch (field) {
      PortableFields.addonAddress => !isPlainAddonAddress(value),
      PortableFields.address ||
      PortableFields.baseAddress => !isPlainRepositoryAddress(value),
      PortableFields.poster ||
      PortableFields.banner ||
      PortableFields.episodePoster => !isPlainPictureAddress(value),
      _ => false,
    };

/// [coming], of another device, as it stands beside what is [here]: an address
/// that was never told stays where the other one has none. It can't know that
/// there is one, so it doesn't say that it is gone.
///
/// The one of an extension's site stays beside another one too: the other device
/// may still tell the one from before. A picture stays with its episode, and goes
/// with it: that of another one is missing where it has such an address there.
Map<String, Object?> withUntold(
  Map<String, Object?>? here,
  Map<String, Object?> coming,
) => {
  ...?here,
  if (here != null &&
      here.containsKey(PortableFields.episodePoster) &&
      coming[PortableFields.episodeKey] != here[PortableFields.episodeKey])
    PortableFields.episodePoster: null,
  ...coming,
  if (here != null)
    for (final MapEntry(:key, :value) in here.entries)
      if (_mayHoldKey(key, value) &&
          (key == PortableFields.baseAddress ||
              const [null, ''].contains(coming[key])) &&
          (key != PortableFields.episodePoster ||
              coming[PortableFields.episodeKey] ==
                  here[PortableFields.episodeKey]))
        key: value,
};
