import 'package:meta/meta.dart';

import '../diagnostics/redaction.dart' show redactAddresses;
import '../entity/tmdb_kind.dart';
import '../extensions/extension_id.dart';

/// What a title page opens: the title, named as the extension that listed it
/// can find it again (Ruling 2J-1), or by its TMDB or AniList id (plan 3K,
/// Ruling 3K-2).
///
/// A target travels in the page's location, as its query ([toQuery], and
/// [fromQuery] back), so a link names one and a restored page finds it again.
/// The keys are readable and stay the same across versions:
///
/// | Kind | Keys (`?` optional) |
/// |---|---|
/// | [ProviderTitle] | `kind=provider`, `system` (`skystream` or `cloudstream`), `plugin`, `address`, `provider?`, `name?` |
/// | [StremioTitle] | `kind=stremio`, `type`, `id`, `addon?` (16 lowercase hex characters), `name?` |
/// | [TmdbTitle] | `kind=tmdb`, `type` (`movie` or `tv`), `id` (1 to 999,999,999, in decimal), `name?` |
/// | [AniListTitle] | `kind=anilist`, `id` (1 to 999,999,999, in decimal), `name?` |
///
/// An optional that is blank (empty, or only spaces) is left out, written or
/// read. `ExtensionId` has no parser, so `system` and `plugin` travel apart. A
/// TMDB or an AniList title's `id` has one spelling, the one [toQuery] writes:
/// no sign, no leading zero and no space.
///
/// A target never carries a poster, nor an add-on's address: either can hold
/// a key, and a location is logged and saved. So the first frame shows the
/// [name], and a Stremio title names its add-on by a hash of it.
///
/// Two targets are equal when they are of one kind and every field is equal.
/// [toString] is safe to log: every address in it is cut to its host.
@immutable
sealed class TitleTarget {
  const TitleTarget();

  /// The title's name, as the listing showed it, or null when it gave none:
  /// what the page shows while it loads.
  String? get name;

  /// The target as a location's query: the table's keys, with each blank
  /// optional left out.
  Map<String, String> toQuery();

  /// The target that [query] names, or null when it names none.
  ///
  /// It refuses:
  /// - a missing or unknown `kind`;
  /// - a `system` other than `skystream` and `cloudstream`;
  /// - a missing or blank `plugin`, `type` or `id`, or a missing or empty
  ///   `address`;
  /// - for a TMDB title, a `type` other than `movie` and `tv`, exactly;
  /// - for a TMDB or an AniList title, an `id` in any spelling but a positive
  ///   integer's of at most nine digits, with no sign, no leading zero and no
  ///   space.
  ///
  /// It keeps the target, and drops the key, for an `addon` that is not 16
  /// lowercase hex characters: a ref that cannot match any add-on asks the
  /// page's meta chain all the same. It ignores a blank optional, and every
  /// key that is not the kind's.
  static TitleTarget? fromQuery(Map<String, String> query) =>
      switch (query['kind']) {
        _providerKind => ProviderTitle._fromQuery(query),
        _stremioKind => StremioTitle._fromQuery(query),
        _tmdbKind => TmdbTitle._fromQuery(query),
        _aniListKind => AniListTitle._fromQuery(query),
        _ => null,
      };
}

/// A title of a SkyStream or a CloudStream plugin: [address] at [provider] in
/// [plugin].
///
/// [plugin] is an installed SkyStream or CloudStream plugin. [fromQuery]
/// refuses any other system, so a target of another system does not survive
/// its own location.
final class ProviderTitle extends TitleTarget {
  const ProviderTitle(this.plugin, this.address, {this.provider, this.name});

  /// The plugin that listed the title.
  final ExtensionId plugin;

  /// The title's address, as its provider listed it. It is opaque: never
  /// parsed, only handed back to the provider.
  final String address;

  /// The provider within [plugin] that listed the title: a CloudStream
  /// provider's name, or a SkyStream sub-provider's id. Null for a SkyStream
  /// plugin's base provider.
  final String? provider;

  @override
  final String? name;

  /// The systems whose plugins a provider title names, by the `system` key.
  static const Map<String, ExtensionSystem> _systems = {
    'skystream': ExtensionSystem.skystream,
    'cloudstream': ExtensionSystem.cloudstream,
  };

  static ProviderTitle? _fromQuery(Map<String, String> query) {
    final system = _systems[query['system']];
    final plugin = _given(query['plugin']);
    final address = query['address'];
    if (system == null ||
        plugin == null ||
        address == null ||
        address.isEmpty) {
      return null;
    }
    return ProviderTitle(
      ExtensionId(system, plugin),
      address,
      provider: _given(query['provider']),
      name: _given(query['name']),
    );
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _providerKind,
    'system': plugin.system.name,
    'plugin': plugin.id,
    'address': address,
    'provider': ?_given(provider),
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is ProviderTitle &&
      other.plugin == plugin &&
      other.address == address &&
      other.provider == provider &&
      other.name == name;

  @override
  int get hashCode =>
      Object.hash(ProviderTitle, plugin, address, provider, name);

  /// The plugin by its label, and every address cut to its host.
  @override
  String toString() => redactAddresses(
    'ProviderTitle(${plugin.label}, $address'
    '${provider == null ? '' : ', provider: $provider'}'
    '${name == null ? '' : ', name: $name'})',
  );
}

/// A title of the Stremio add-ons: their `meta` of [type] and [id].
///
/// It never carries an add-on's address, which can hold the person's key.
/// [addonRef] names the add-on whose catalog listed the title, by the first
/// 16 hex characters of the SHA-256 of its `ExtensionId.key`, which the page
/// matches against the enabled add-ons; when none matches, the page asks
/// `meta(type, id)` with no add-on.
final class StremioTitle extends TitleTarget {
  const StremioTitle(this.type, this.id, {this.addonRef, this.name});

  /// The meta's type, such as `movie` or `series`.
  final String type;

  /// The meta's id, such as `tt0111161`.
  final String id;

  /// The ref of the add-on that listed the title, or null for none. A target
  /// writes it to a location only when it is a ref, 16 lowercase hex
  /// characters, so nothing else, an add-on's address least of all, reaches
  /// one.
  final String? addonRef;

  @override
  final String? name;

  static StremioTitle? _fromQuery(Map<String, String> query) {
    final type = _given(query['type']);
    final id = _given(query['id']);
    if (type == null || id == null) return null;
    return StremioTitle(
      type,
      id,
      addonRef: _ref(query['addon']),
      name: _given(query['name']),
    );
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _stremioKind,
    'type': type,
    'id': id,
    'addon': ?_ref(addonRef),
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is StremioTitle &&
      other.type == type &&
      other.id == id &&
      other.addonRef == addonRef &&
      other.name == name;

  @override
  int get hashCode => Object.hash(StremioTitle, type, id, addonRef, name);

  /// Every address cut to its host: a target holds none of an add-on's, but
  /// an id is the add-on's to choose.
  @override
  String toString() => redactAddresses(
    'StremioTitle($type, $id'
    '${addonRef == null ? '' : ', addon: $addonRef'}'
    '${name == null ? '' : ', name: $name'})',
  );
}

/// A title of TMDB's: the film or the series [id], of [kind] (plan 3K,
/// Ruling 3K-2).
///
/// Its location is its kind, its id and its name, and nothing else: no
/// poster, and never a key (D1). [fromQuery] reads the id only in the one
/// spelling [toQuery] writes, so `fromQuery(toQuery())` is the same target,
/// and a restored page is the same page. Nine digits stay within
/// JavaScript's safe integers, far above any id TMDB gives.
///
/// A target of an id outside 1 to 999,999,999 does not survive its own
/// location, and no history key holds it (`titleKeyOf` gives none).
final class TmdbTitle extends TitleTarget {
  const TmdbTitle(this.kind, this.id, {this.name});

  /// A film or a series: the `type` key, `movie` or `tv`.
  final TmdbKind kind;

  /// The title's TMDB id, of its [kind]: TMDB numbers its films and its
  /// series apart.
  final int id;

  @override
  final String? name;

  /// The kinds a TMDB title's `type` names, exactly.
  static const Map<String, TmdbKind> _kinds = {
    'movie': TmdbKind.movie,
    'tv': TmdbKind.tv,
  };

  static TmdbTitle? _fromQuery(Map<String, String> query) {
    final kind = _kinds[query['type']];
    final id = query['id'];
    if (kind == null || id == null || !_idPattern.hasMatch(id)) {
      return null;
    }
    return TmdbTitle(kind, int.parse(id), name: _given(query['name']));
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _tmdbKind,
    'type': kind.name,
    'id': '$id',
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is TmdbTitle &&
      other.kind == kind &&
      other.id == id &&
      other.name == name;

  @override
  int get hashCode => Object.hash(TmdbTitle, kind, id, name);

  /// Every address cut to its host: an id holds none, but a name is the
  /// listing's to choose.
  @override
  String toString() => redactAddresses(
    'TmdbTitle(${kind.name}, $id${name == null ? '' : ', name: $name'})',
  );
}

/// An anime of AniList's: the title [id] (plan 3K, Ruling 3K-2).
///
/// Its location is its id and its name, and nothing else: no poster, and no
/// format. [fromQuery] reads the id only in the one spelling [toQuery]
/// writes, so `fromQuery(toQuery())` is the same target, and a restored page
/// is the same page. Nine digits stay within AniList's 32-bit `Int`.
///
/// Its page loads AniList's details and ani.zip's mapping, and opens it as
/// the TMDB title they link it to once TMDB confirms the link, else from
/// AniList's own details (Ruling 3K-9). So the target alone holds no history
/// key (`titleKeyOf` gives none): an AniList title's key is the checked
/// load's.
final class AniListTitle extends TitleTarget {
  const AniListTitle(this.id, {this.name});

  /// The title's AniList id.
  final int id;

  @override
  final String? name;

  static AniListTitle? _fromQuery(Map<String, String> query) {
    final id = query['id'];
    if (id == null || !_idPattern.hasMatch(id)) return null;
    return AniListTitle(int.parse(id), name: _given(query['name']));
  }

  @override
  Map<String, String> toQuery() => {
    'kind': _aniListKind,
    'id': '$id',
    'name': ?_given(name),
  };

  @override
  bool operator ==(Object other) =>
      other is AniListTitle && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(AniListTitle, id, name);

  /// Every address cut to its host: an id holds none, but a name is the
  /// listing's to choose.
  @override
  String toString() => redactAddresses(
    'AniListTitle($id${name == null ? '' : ', name: $name'})',
  );
}

/// The `kind` of each target.
const String _providerKind = 'provider';
const String _stremioKind = 'stremio';
const String _tmdbKind = 'tmdb';
const String _aniListKind = 'anilist';

/// An add-on ref: 16 lowercase hex characters.
final RegExp _refPattern = RegExp(r'^[0-9a-f]{16}$');

/// A TMDB or an AniList id as [TmdbTitle.toQuery] and [AniListTitle.toQuery]
/// write one: a positive integer in decimal, of at most nine digits, with no
/// sign and no leading zero.
final RegExp _idPattern = RegExp(r'^[1-9][0-9]{0,8}$');

/// [value] as it is, or null when it is missing, empty or only spaces.
String? _given(String? value) =>
    value == null || value.trim().isEmpty ? null : value;

/// [value], or null when it is not an add-on ref.
String? _ref(String? value) =>
    value != null && _refPattern.hasMatch(value) ? value : null;
