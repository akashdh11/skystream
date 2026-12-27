/// Where a title page's load stands (plan 2J-8, Ruling 2J-7): the title, or why
/// there is none.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show redactAddresses;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, SavedOrigin;

/// Where a title page's load stands.
///
/// Hand-written values (Ruling 2J-11): every kind is equal by every field, so a
/// widget that watches the state sees an unchanged
/// one as unchanged. Each [toString] cuts any address in it to its host.
@immutable
sealed class TitleViewState {
  const TitleViewState({this.seed});

  /// What the card that opened the page knew of the title (plan 4B, 4B-R3).
  /// Every state of one page has the same, a failed one too. Null when no card
  /// opened it, as after a restart.
  final TitleSeed? seed;

  /// The name the page shows, or null for none: the card's, which stays when
  /// the title has loaded under another. Without one, the target's until the
  /// title has loaded, then the loaded title's.
  ///
  /// It is the page's alone: the player and the history take the loaded
  /// title's.
  String? get name => _given(seed?.item.title) ?? _given(_ownName);

  /// The name the state itself holds.
  String? get _ownName;

  /// Where the load stands: this, but for a saved title that stands in, what it
  /// stands in for ([TitleLoaded.instead]).
  TitleViewState get ofLoad => this;
}

/// [text], or null for a blank one.
String? _given(String? text) =>
    text == null || text.trim().isEmpty ? null : text;

/// What a state's text ends with for [seed].
String _saidOf(TitleSeed? seed) => seed == null ? '' : ', $seed';

/// A state that holds the target's name and nothing else of its own.
sealed class _NameOnly extends TitleViewState {
  const _NameOnly({String? name, super.seed}) : _ownName = name;

  @override
  final String? _ownName;

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is _NameOnly &&
      other._ownName == _ownName &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(runtimeType, _ownName, seed);

  @override
  String toString() =>
      redactAddresses('$runtimeType(${_ownName ?? ''}${_saidOf(seed)})');
}

/// The title loads: what its card knew shows, and still grey shapes for the
/// rest.
final class TitleLoading extends _NameOnly {
  const TitleLoading({super.name, super.seed});
}

/// The title has loaded.
final class TitleLoaded extends TitleViewState {
  const TitleLoaded(this.title, {this.instead, super.seed});

  /// The title, as it loaded. A TMDB series' episodes aren't in it: they come
  /// season by season (`TitleSeasons`).
  final LoadedTitle title;

  /// Where the load stands while [title] is only what was saved of it
  /// ([SavedOrigin]) and stands in for the title itself: why that didn't come, or
  /// that it loads again behind the page. Null once it is here.
  final TitleViewState? instead;

  @override
  TitleViewState get ofLoad => instead ?? this;

  @override
  String? get _ownName => title.item.title;

  @override
  bool operator ==(Object other) =>
      other is TitleLoaded &&
      other.title == title &&
      other.instead == instead &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(TitleLoaded, title, instead, seed);

  @override
  String toString() => redactAddresses(
    'TitleLoaded($title${instead == null ? '' : ', in place of $instead'}'
    '${_saidOf(seed)})',
  );
}

/// The load failed, for [problem]: Retry loads again.
final class TitleFailed extends TitleViewState {
  const TitleFailed(
    this.problem, {
    this.isOffline = false,
    String? name,
    super.seed,
  }) : _ownName = name;

  /// What kept the title from loading. One cut short stopped by a cancel the
  /// page did not ask for: its runtime closed, or its plugin went (Ruling
  /// 2J-51 (4)).
  final ExtensionProblem problem;

  /// Whether the device has no network, which is then what the person is told.
  final bool isOffline;

  @override
  final String? _ownName;

  @override
  bool operator ==(Object other) =>
      other is TitleFailed &&
      other.problem == problem &&
      other.isOffline == isOffline &&
      other._ownName == _ownName &&
      other.seed == seed;

  @override
  int get hashCode =>
      Object.hash(TitleFailed, problem, isOffline, _ownName, seed);

  @override
  String toString() => redactAddresses(
    'TitleFailed($problem${isOffline ? ', offline' : ''}, ${_ownName ?? ''}'
    '${_saidOf(seed)})',
  );
}

/// A TMDB title the page can't ask TMDB for (plan 3K, Rulings 3K-13 and
/// 3K-14): the app has no TMDB key, or TMDB refused the one it has
/// ([refused]).
///
/// No failure: there is nothing to retry until the key changes, a setting
/// Phase 6 owns, so the page offers no Retry, and Retry does nothing here.
/// Its text cuts any address in the name to its host, as every state's does,
/// and holds no key.
final class TitleNeedsTmdbKey extends TitleViewState {
  const TitleNeedsTmdbKey({this.refused = false, String? name, super.seed})
    : _ownName = name;

  /// Whether TMDB refused the key, rather than the app having none.
  final bool refused;

  @override
  final String? _ownName;

  @override
  bool operator ==(Object other) =>
      other is TitleNeedsTmdbKey &&
      other.refused == refused &&
      other._ownName == _ownName &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(TitleNeedsTmdbKey, refused, _ownName, seed);

  @override
  String toString() => redactAddresses(
    'TitleNeedsTmdbKey(${refused ? 'refused' : 'no key'}, ${_ownName ?? ''}'
    '${_saidOf(seed)})',
  );
}

/// The view marks the title's extension failed: it couldn't load, so there
/// is nothing to load again, and the page offers the extensions, not Retry
/// (Ruling 2J-23, M15).
final class TitleExtensionFailed extends _NameOnly {
  const TitleExtensionFailed({super.name, super.seed});
}

/// The title's extension isn't installed, or it is switched off, or its
/// system is: the page offers the extensions, and asks no other.
final class TitleMissing extends _NameOnly {
  const TitleMissing({super.name, super.seed});
}

/// The title's extension is installed and switched on, and still loading:
/// the title loads once it has.
final class TitleWaiting extends _NameOnly {
  const TitleWaiting({super.name, super.seed});
}

/// No details came: no Stremio add-on had the title's meta (Ruling 2J-19),
/// or TMDB or AniList no longer has the title (plan 3K, Ruling 3K-14). The
/// screen words it by the target, a TMDB or an AniList title's apart from a
/// Stremio title's (Ruling 3K-13).
final class TitleNotDescribed extends _NameOnly {
  const TitleNotDescribed({super.name, super.seed});
}

/// This launch leaves extensions out (safe start): the page asks nothing.
final class TitleOffThisLaunch extends _NameOnly {
  const TitleOffThisLaunch({super.name, super.seed});
}
