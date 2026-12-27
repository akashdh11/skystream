import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

/// One place extensions come from, in one [system]: a repository, a collection
/// of repositories or a Stremio add-on, as `ExtensionRepositoryStore` keeps it.
///
/// Times are UTC. The listing is not here, as it can be large: read it with
/// `ExtensionRepositoryStore.listing`.
@immutable
final class ExtensionRepository {
  const ExtensionRepository({
    required this.system,
    required this.url,
    required this.kind,
    required this.state,
    required this.addedAt,
    this.name,
    this.position = 0,
    this.enabled = true,
    this.lastCheckedAt,
    this.lastUpdatedAt,
    this.lastError,
    this.etag,
  });

  /// A kind: a repository of plugins.
  static const String repositoryKind = 'repository';

  /// A kind: a repository that lists other repositories.
  static const String collectionKind = 'collection';

  /// A kind: a Stremio add-on, by the address of its manifest.
  static const String addonKind = 'addon';

  /// A state: in use.
  static const String activeState = 'active';

  /// A state: taken away by the user; kept so a collection does not add it back.
  static const String removedState = 'removed';

  final ExtensionSystem system;

  /// Its address. Of one that was removed it is what stands for that, which holds
  /// nothing of it (`removedAddressOf`): never compare it, ask `repositoryAt`.
  final String url;
  final String kind;
  final String state;
  final String? name;

  /// Where the user put it in its list.
  final int position;

  /// Whether it is in use.
  final bool enabled;
  final DateTime addedAt;
  final DateTime? lastCheckedAt;

  /// When a refresh last succeeded.
  final DateTime? lastUpdatedAt;

  /// The message of the last failed refresh, redacted; null once one succeeds.
  final String? lastError;
  final String? etag;

  /// This one with [url] for its address.
  ExtensionRepository at(String url) => ExtensionRepository(
    system: system,
    url: url,
    kind: kind,
    state: state,
    addedAt: addedAt,
    name: name,
    position: position,
    enabled: enabled,
    lastCheckedAt: lastCheckedAt,
    lastUpdatedAt: lastUpdatedAt,
    lastError: lastError,
    etag: etag,
  );

  @override
  bool operator ==(Object other) =>
      other is ExtensionRepository &&
      other.system == system &&
      other.url == url &&
      other.kind == kind &&
      other.state == state &&
      other.name == name &&
      other.position == position &&
      other.enabled == enabled &&
      other.addedAt == addedAt &&
      other.lastCheckedAt == lastCheckedAt &&
      other.lastUpdatedAt == lastUpdatedAt &&
      other.lastError == lastError &&
      other.etag == etag;

  @override
  int get hashCode => Object.hash(
    system,
    url,
    kind,
    state,
    name,
    position,
    enabled,
    addedAt,
    lastCheckedAt,
    lastUpdatedAt,
    lastError,
    etag,
  );
}

/// One extension's row in `ExtensionPluginStore`: what is installed, the
/// user's choices about it, and when it was seen and last checked.
///
/// [id] is the extension's own id (its `system` and `id` are the table's
/// `system` and `package_name`). Times are UTC. The install details are not
/// here, as they can be large: read them with `ExtensionPluginStore.details`.
@immutable
final class ExtensionPluginRecord {
  const ExtensionPluginRecord({
    required this.id,
    this.name,
    this.repositoryUrl,
    this.installedVersion,
    this.enabled = true,
    this.pinned = false,
    this.customBaseUrl,
    this.seenAt,
    this.lastCheckedAt,
    this.filesMissing = false,
  });

  final ExtensionId id;
  final String? name;
  final String? repositoryUrl;

  /// The installed version, or null when it is not installed.
  final String? installedVersion;
  final bool enabled;
  final bool pinned;
  final String? customBaseUrl;

  /// When it was first seen in a listing.
  final DateTime? seenAt;
  final DateTime? lastCheckedAt;

  /// Whether it is installed and its files are gone: its catalog found them
  /// missing and has not got them again. Read from the failure rows with the
  /// row; no write takes it from here.
  final bool filesMissing;

  bool get installed => installedVersion != null;

  /// Whether it can run: installed, with its files there. What runs an
  /// extension, searches it or offers it as a source asks this, and not
  /// [installed].
  bool get usable => installed && !filesMissing;

  @override
  bool operator ==(Object other) =>
      other is ExtensionPluginRecord &&
      other.id == id &&
      other.name == name &&
      other.repositoryUrl == repositoryUrl &&
      other.installedVersion == installedVersion &&
      other.enabled == enabled &&
      other.pinned == pinned &&
      other.customBaseUrl == customBaseUrl &&
      other.seenAt == seenAt &&
      other.lastCheckedAt == lastCheckedAt &&
      other.filesMissing == filesMissing;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    repositoryUrl,
    installedVersion,
    enabled,
    pinned,
    customBaseUrl,
    seenAt,
    lastCheckedAt,
    filesMissing,
  );
}

/// The kinds of failure `ExtensionFailureStore` keeps besides 2B's call kinds
/// (`timeout`, `outOfMemory`, `tooLarge`, `crashed`, `network`, `needsPerson`,
/// `error`). `cancelled` is never stored.
abstract final class ExtensionFailureKinds {
  /// The extension's code failed to load.
  static const load = 'load';

  /// An install failed.
  static const install = 'install';

  /// An update failed.
  static const update = 'update';

  /// A repository refresh failed.
  static const repository = 'repository';
}

/// The last failure of one [kind] for one extension, as
/// `ExtensionFailureStore` keeps it. [failedAt] is UTC; [attempts] counts the
/// failures of that kind since it was last cleared.
@immutable
final class ExtensionFailureRecord {
  const ExtensionFailureRecord({
    required this.id,
    required this.kind,
    required this.message,
    required this.failedAt,
    required this.attempts,
    this.appVersion,
  });

  final ExtensionId id;
  final String kind;

  /// The message, redacted and cut to 500 characters.
  final String message;
  final DateTime failedAt;
  final int attempts;

  /// The app version that failed, when the caller gave it.
  final String? appVersion;

  @override
  bool operator ==(Object other) =>
      other is ExtensionFailureRecord &&
      other.id == id &&
      other.kind == kind &&
      other.message == message &&
      other.failedAt == failedAt &&
      other.attempts == attempts &&
      other.appVersion == appVersion;

  @override
  int get hashCode =>
      Object.hash(id, kind, message, failedAt, attempts, appVersion);
}
