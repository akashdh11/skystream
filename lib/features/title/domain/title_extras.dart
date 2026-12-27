/// What a title brings beside its episodes, as its page lists it: who is in it,
/// its trailers, and what is like it (plan 4C, 4C-R9).
///
/// It comes from an extension: a name may be blank, an address anything.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show Actor, Episode, MultimediaItem, ProviderTitle, TitleTarget, Trailer;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/extensions/title_facts.dart' show TitleTrailer;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, ProviderOrigin;
import 'package:skystream/common/home/home_sources.dart' show homeItemOf;
import 'package:skystream/features/title/domain/episode_scores.dart'
    show hasScore;

/// [address] as an address of the web, or null for anything else: one of another
/// scheme (`javascript:`, `file:`, `intent:`), of no host, or none at all. What
/// an extension sends is not to be trusted with any other.
Uri? webAddressOf(String? address) {
  final uri = Uri.tryParse(address?.trim() ?? '');
  if (uri == null || uri.host.isEmpty) return null;
  return uri.isScheme('https') || uri.isScheme('http') ? uri : null;
}

/// Someone who is in a title.
@immutable
final class CastPerson {
  const CastPerson(this.name, {this.role, this.voice, this.picture});

  final String name;

  /// The part, in the words it is shown in, or null.
  final String? role;

  /// Who speaks the character [name], or null.
  final String? voice;

  /// The address of a picture, or null.
  final String? picture;

  @override
  bool operator ==(Object other) =>
      other is CastPerson &&
      other.name == name &&
      other.role == role &&
      other.voice == voice &&
      other.picture == picture;

  @override
  int get hashCode => Object.hash(name, role, voice, picture);

  @override
  String toString() => 'CastPerson($name)';
}

/// The people of [sent], in their order. One without a name is left out; the same
/// name twice stays, as it can be two parts.
///
/// [roleOf] says one of CloudStream's three roles in the person's language, and
/// gives null for a word it doesn't know, which is then shown as it was sent, as
/// every other role is.
List<CastPerson> castOf(
  List<Actor>? sent, {
  required String? Function(String role) roleOf,
}) => [
  for (final actor in sent ?? const <Actor>[])
    if (_given(actor.name) case final name?)
      CastPerson(
        name,
        role: switch (_given(actor.role)) {
          final role? when actor.roleIsEnum => roleOf(role) ?? role,
          final role => role,
        },
        voice: _given(actor.voiceActor?.name),
        picture: webAddressOf(actor.image) == null ? null : actor.image!.trim(),
      ),
];

/// A trailer as the page shows it.
@immutable
final class ShownTrailer {
  const ShownTrailer(this.address, {this.name, this.still});

  /// Where it plays, a web address.
  final String address;

  /// What it is called, or null: a provider sends no name.
  final String? name;

  /// The address of its own picture, or null.
  final String? still;

  @override
  bool operator ==(Object other) =>
      other is ShownTrailer &&
      other.address == address &&
      other.name == name &&
      other.still == still;

  @override
  int get hashCode => Object.hash(address, name, still);

  /// Without the address, which may hold a key.
  @override
  String toString() => 'ShownTrailer(${name ?? 'no name'})';
}

/// The trailers of [sent] that can be opened: those at a web address, each
/// once. YouTube's have a still.
List<ShownTrailer> trailersOf(List<Trailer>? sent) => _trailersOf(sent, {});

List<ShownTrailer> _trailersOf(List<Trailer>? sent, Set<String> seen) => [
  for (final trailer in sent ?? const <Trailer>[])
    if (webAddressOf(trailer.url) != null &&
        seen.add(youTubeIdOf(trailer.url) ?? trailer.url.trim()))
      ShownTrailer(
        trailer.url.trim(),
        still: switch (youTubeIdOf(trailer.url)) {
          final id? => youTubeStillOf(id),
          null => null,
        },
      ),
];

/// [sent], the videos of a title from TMDB, AniList or an add-on, in their order
/// and each once, with the name each has (DET-12).
List<ShownTrailer> videosOf(List<TitleTrailer> sent) {
  final seen = <String>{};
  return [
    for (final TitleTrailer(:key, :name) in sent)
      if (seen.add(key))
        ShownTrailer(
          Uri.https('www.youtube.com', '/watch', {'v': key}).toString(),
          name: name,
          still: youTubeStillOf(key),
        ),
  ];
}

/// The id of the YouTube video that [address] names, or null when it names none:
/// `youtu.be/<id>`, `youtube.com/watch?v=<id>`, and its `embed/`, `shorts/`,
/// `live/` and `v/`.
String? youTubeIdOf(String address) {
  final uri = webAddressOf(address);
  if (uri == null) return null;
  final String? id;
  try {
    final path = [
      for (final part in uri.pathSegments)
        if (part.isNotEmpty) part,
    ];
    id = switch (uri.host.toLowerCase()) {
      'youtu.be' || 'www.youtu.be' => path.firstOrNull,
      'youtube.com' ||
      'www.youtube.com' ||
      'm.youtube.com' ||
      'music.youtube.com' ||
      'youtube-nocookie.com' ||
      'www.youtube-nocookie.com' => switch (path) {
        ['watch', ...] => uri.queryParameters['v'],
        ['embed' || 'shorts' || 'live' || 'v', final id, ...] => id,
        _ => null,
      },
      _ => null,
    };
  } on FormatException {
    // Bytes that are no text, behind a %.
    return null;
  } on ArgumentError {
    return null;
  }
  return id != null && _youTubeId.hasMatch(id) ? id : null;
}

final _youTubeId = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// YouTube's still of its video [id], 320 by 180.
String youTubeStillOf(String id) => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';

/// Whether [title], a provider's, came without one of the parts that TMDB fills
/// where it can (plan 4G, 4G-R2): its people, its trailers, or what is like it.
bool lacksParts(LoadedTitle title) =>
    castOf(title.item.cast, roleOf: (_) => null).isEmpty ||
    trailersOf(title.item.trailers).isEmpty ||
    !(title.item.recommendations ?? const <MultimediaItem>[]).any(
      (item) => _given(item.title) != null && _given(item.url) != null,
    );

/// Whether [title] has episodes that came without a score, which TMDB may have.
bool lacksScores(LoadedTitle title) =>
    titleKindOf(title) == TitleKind.series &&
    !(title.item.episodes ?? const <Episode>[]).every(hasScore);

/// The most titles that [similarTitlesOf] gives.
const int kSimilarTitles = 20;

/// The titles that the provider of [title] calls like it, in its order, as cards
/// that open with that provider: at most [kSimilarTitles], and none for a title
/// that no provider sent.
///
/// Left out are the title itself, by [target], which its page was opened with, or
/// by the address it answered; a second one of an address; and one without a name
/// or an address.
List<BrowseItem> similarTitlesOf(LoadedTitle title, TitleTarget target) {
  final origin = title.origin;
  if (origin is! ProviderOrigin) return const [];
  final seen = {
    title.item.url,
    if (target case ProviderTitle(:final address)) address,
  };
  final similar = <BrowseItem>[];
  for (final item in title.item.recommendations ?? const <MultimediaItem>[]) {
    if (similar.length == kSimilarTitles) break;
    if (_given(item.title) == null || _given(item.url) == null) continue;
    if (!seen.add(item.url)) continue;
    similar.add(
      homeItemOf(item, plugin: origin.plugin, provider: origin.provider),
    );
  }
  return similar;
}

/// [text] without the space round it, or null when nothing is left.
String? _given(String? text) {
  final given = text?.trim() ?? '';
  return given.isEmpty ? null : given;
}
