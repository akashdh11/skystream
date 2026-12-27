import 'package:flutter/foundation.dart';
import 'package:version/version.dart';

/// A version of the app as GitHub has published it.
@immutable
final class AppRelease {
  const AppRelease({
    required this.tag,
    required this.version,
    required this.page,
    required this.notes,
    required this.files,
    this.isPreRelease = false,
  });

  /// The release GitHub describes in [json], or null when that isn't one we can
  /// read: another shape, a tag that is no version, or a page that is no secure
  /// address.
  static AppRelease? tryParse(Object? json) {
    if (json is! Map) return null;
    final tag = json['tag_name'];
    final page = _address(json['html_url']);
    if (tag is! String || page == null) return null;
    final version = versionOfTag(tag);
    if (version == null) return null;
    final assets = json['assets'];
    return AppRelease(
      tag: tag,
      version: version,
      page: page,
      isPreRelease: json['prerelease'] == true || version.isPreRelease,
      notes: switch (json['body']) {
        final String notes => notes,
        _ => '',
      },
      files: [
        if (assets is List)
          for (final asset in assets) ?ReleaseFile.tryParse(asset),
      ],
    );
  }

  /// As it stands at GitHub, such as `v3.1.0`: what a declined release is
  /// remembered by.
  final String tag;

  final Version version;

  /// The release's page.
  final Uri page;

  /// What is new in it, in GitHub's markdown.
  final String notes;

  final List<ReleaseFile> files;

  /// Whether it is marked as a pre-release, or its tag is that of one, such as
  /// `v3.2.0-beta.1`.
  final bool isPreRelease;
}

/// A file of a release.
@immutable
final class ReleaseFile {
  const ReleaseFile({
    required this.name,
    required this.address,
    required this.size,
    this.sha256,
  });

  /// One of GitHub's `assets`, or null when it has no name or no secure address.
  static ReleaseFile? tryParse(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final address = _address(json['browser_download_url']);
    if (name is! String || name.isEmpty || address == null) return null;
    return ReleaseFile(
      name: name,
      address: address,
      size: switch (json['size']) {
        final int size when size > 0 => size,
        _ => null,
      },
      sha256: switch (json['digest']) {
        final String digest => _sha256.firstMatch(digest)?[1]!.toLowerCase(),
        _ => null,
      },
    );
  }

  final String name;
  final Uri address;

  /// How many bytes it has, or null when GitHub didn't say.
  final int? size;

  /// Its SHA-256 in lower-case hexadecimal digits, or null for an older release,
  /// which has none.
  final String? sha256;

  static final RegExp _sha256 = RegExp(
    r'^sha256:([0-9a-f]{64})$',
    caseSensitive: false,
  );
}

/// The version a release's [tag] names, with or without a `v` in front, or null
/// when it names none.
Version? versionOfTag(String tag) {
  try {
    return Version.parse(tag.trim().replaceFirst(RegExp('^[vV]'), ''));
  } on FormatException {
    return null;
  }
}

Uri? _address(Object? text) {
  final address = text is String ? Uri.tryParse(text) : null;
  return address != null && address.isScheme('https') && address.host.isNotEmpty
      ? address
      : null;
}
