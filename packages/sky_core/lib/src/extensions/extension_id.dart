import 'package:meta/meta.dart';

import '../diagnostics/public_host.dart' show publicHostOf;
import '../diagnostics/redaction.dart' show redactAddresses;

/// The four extension systems the app can run. The `system` column of the
/// extension tables holds [name] as plain text.
enum ExtensionSystem {
  /// SkyStream's own JavaScript extensions.
  skystream,

  /// CloudStream extensions, run through the Kotlin bridge.
  cloudstream,

  /// Nuvio scrapers.
  nuvio,

  /// Stremio add-ons.
  stremio,
}

/// Names one installed extension: the system it belongs to and the id that
/// system gives it. Two ids are equal when both parts are equal.
@immutable
final class ExtensionId {
  /// An id for the extension [id] of [system].
  const ExtensionId(this.system, this.id);

  /// The system this extension belongs to.
  final ExtensionSystem system;

  /// The id the system gives the extension, kept exactly as it was given.
  final String id;

  /// The system name, a colon and the id, such as
  /// `skystream:com.example.plugin`: the full id, for storage.
  ///
  /// It can hold a credential (a Stremio manifest URL carries the person's
  /// key in its path), so it is never logged. Log [label], or the id itself.
  String get key => '${system.name}:$id';

  /// A form safe to log: for an id that is an address of any scheme (an
  /// add-on's `https` manifest, or its `stremio://` install link), the system
  /// name, a colon and the host, without a label of it that looks like a key
  /// ([publicHostOf]); for an id that holds an address but does not
  /// parse as one, the first address in it, cut to its host and named the same
  /// way ([redactAddresses]), and nothing of what stands beside it; for one that
  /// opens as an address and names no host (`https:/x`), the system name alone;
  /// otherwise the [key].
  String get label {
    final uri = Uri.tryParse(id.trim());
    if (uri != null && uri.hasAuthority && uri.host.isNotEmpty) {
      return '${system.name}:${publicHostOf(uri.host)}';
    }
    if (id.contains('://') || id.contains(r':\/\/')) {
      final cut = _firstAddress.firstMatch(redactAddresses(id))?[0];
      return cut == null ? system.name : '${system.name}:$cut';
    }
    return _noAddress.hasMatch(id) ? system.name : key;
  }

  /// An address as [redactAddresses] leaves one.
  static final _firstAddress = RegExp(
    r'(?<![a-z0-9+.\-])[a-z][a-z0-9+.\-]*:(?://[^\s/]*/|\\/\\/[^\s/\\]*\\/)…',
    caseSensitive: false,
  );

  static final _noAddress = RegExp(
    r'^\s*[a-z][a-z0-9+.\-]*:\\?/',
    caseSensitive: false,
  );

  @override
  bool operator ==(Object other) =>
      other is ExtensionId && other.system == system && other.id == id;

  @override
  int get hashCode => Object.hash(system, id);

  @override
  String toString() => label;
}
