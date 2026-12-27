import 'dart:convert';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../plain.dart';
import 'mark.dart';
import 'part_place.dart';
import 'site_rules.dart';
import 'stream_wish.dart';
import 'versioned_file.dart';

/// What to fetch, and where to: the file `recipe.json` of a download. The app
/// says it, and the engine never changes it. Beside it the app can leave a word
/// for an engine that comes later: an empty file `paused` or `cancelled`
/// (`LeftOrder`).
///
/// It holds a link and headers, cookies among them. None of that, no title and
/// no path, may stand in a log or in an error.
final class Recipe with Plain {
  /// A recipe. The [part] has to lie where [partPath] puts it, and the [target]
  /// below the same folder: the engine writes nowhere else.
  factory Recipe({
    required String id,
    required DateTime added,
    required String address,
    required String site,
    required String target,
    required String part,
    Map<String, String> headers = const {},
    Set<String> homeCookies = const {},
    bool justChosen = false,
    int? size,
    int there = 0,
    bool isStream = false,
    StreamWish wish = const StreamWish(),
    SiteRules? rules,
  }) {
    final place = _placeOf(id: id, target: target, part: part);
    if (place == null || (size != null && size < 0) || there < 0) {
      // Without saying which: it could be a path or a title.
      throw ArgumentError('No recipe: its id, a path or a size is wrong.');
    }
    return Recipe._(
      id: id,
      added: plainMoment(added),
      address: address,
      site: site,
      target: target,
      part: part,
      headers: Map.unmodifiable(headers),
      homeCookies: Set.unmodifiable(homeCookies),
      justChosen: justChosen,
      size: size,
      there: there,
      isStream: isStream,
      wish: wish,
      rules: rules,
      place: place,
    );
  }

  const Recipe._({
    required this.id,
    required this.added,
    required this.address,
    required this.site,
    required this.target,
    required this.part,
    required this.headers,
    required this.homeCookies,
    required this.justChosen,
    required this.size,
    required this.there,
    required this.isStream,
    required this.wish,
    required this.rules,
    required this.place,
  });

  /// The recipe in the plain form [plain].
  factory Recipe.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    final id = from.read<String>('id');
    final target = from.read<String>('target');
    final part = from.read<String>('part');
    return Recipe._(
      id: id,
      added: from.maybeMoment('added') ?? (throw const NotReadable()),
      address: from.read('address'),
      site: from.read('site'),
      target: target,
      part: part,
      headers: from.texts('headers'),
      homeCookies: from.names('homeCookies'),
      justChosen: from.read('justChosen'),
      size: from.maybeCount('size'),
      there: from.maybeCount('there') ?? 0,
      isStream: from.maybe('isStream') ?? false,
      wish: switch (from.maybe<Object>('wish')) {
        null => const StreamWish(),
        final wish => StreamWish.fromPlain(wish),
      },
      rules: switch (from.maybe<Object>('rules')) {
        null => null,
        final rules => SiteRules.fromPlain(rules),
      },
      place:
          _placeOf(id: id, target: target, part: part) ??
          (throw const NotReadable()),
    );
  }

  /// The version this app writes, and the newest it can read.
  static const int version = 1;

  /// What stands in [bytes], the ones of a `recipe.json`.
  static FileRead<Recipe> read(Uint8List? bytes) =>
      readVersioned(bytes, version: version, read: Recipe.fromPlain);

  /// The place of [part], or null when one of the three can't be right.
  static PartPlace? _placeOf({
    required String id,
    required String target,
    required String part,
  }) {
    final place = partPlaceOf(part);
    if (place == null || place.id != id) return null;
    final within =
        p.isAbsolute(target) &&
        p.normalize(target) == target &&
        p.isWithin(place.folder, target);
    return within ? place : null;
  }

  /// The row's id. It names the folder of the two files and the part.
  final String id;

  /// When the download was added, to the millisecond: the oldest runs first.
  final DateTime added;

  /// The link's real address.
  final String address;

  /// What counts as the same site: the app decides.
  final String site;

  /// What is sent with each request for the [address].
  final Map<String, String> headers;

  /// The names of those cookies in the [headers] that come from the app's own
  /// browser: a bot check's, and also a person's sign-in. They go to the link's
  /// own site only. The others are the link's, and go wherever it leads.
  final Set<String> homeCookies;

  /// Whether the person has just chosen this link. It may then bring another
  /// film than the one that is there in part.
  final bool justChosen;

  /// Where the film goes to, without its ending: only the film itself tells
  /// which that is.
  final String target;

  /// Where the film grows.
  final String part;

  /// The film's size, when the app knows it already.
  final int? size;

  /// How many bytes from the film's first one lie at the [part]'s place already,
  /// synced: what another downloader has left. They count only while there is no
  /// journal at all, and are compared like all others before a byte is written
  /// behind them.
  final int there;

  /// Whether the link is known to be a stream. One that brings a film instead
  /// then brings something else than it did, unless it was [justChosen].
  final bool isStream;

  /// What to choose where the link offers a choice.
  final StreamWish wish;

  /// What counts for the addresses that a stream's list names, when an extension
  /// has said something about that.
  final SiteRules? rules;

  /// Where the [part] lies. The engine writes nowhere outside its folder, and
  /// never makes that folder: when it isn't there, a drive is gone.
  final PartPlace place;

  /// The same download, whose files lie where [today] says of each path: iOS
  /// gives an app another folder with an update.
  Recipe movedBy(String Function(String path) today) =>
      _with(target: today(target), part: today(part));

  /// The same download, whose link has turned out to be a stream. What another
  /// downloader has left of it is no part of one.
  Recipe get asStream => _with(isStream: true, there: 0);

  Recipe _with({String? target, String? part, bool? isStream, int? there}) =>
      Recipe(
        id: id,
        added: added,
        address: address,
        site: site,
        target: target ?? this.target,
        part: part ?? this.part,
        headers: headers,
        homeCookies: homeCookies,
        justChosen: justChosen,
        size: size,
        there: there ?? this.there,
        isStream: isStream ?? this.isStream,
        wish: wish,
        rules: rules,
      );

  /// What the [address] is known by where it must not stand itself: equal for
  /// equal addresses, and nothing can be read from it.
  String get linkMark => markOf([utf8.encode(address)]);

  /// The file's bytes.
  Uint8List toBytes() => versionedBytes(version, toPlain());

  @override
  Map<String, Object?> toPlain() => {
    'id': id,
    'added': added.millisecondsSinceEpoch,
    'address': address,
    'site': site,
    'headers': headers,
    // In one order, so that equal ones have one plain form.
    'homeCookies': homeCookies.toList()..sort(),
    'justChosen': justChosen,
    'target': target,
    'part': part,
    'size': ?size,
    if (there > 0) 'there': there,
    if (isStream) 'isStream': true,
    if (wish != const StreamWish()) 'wish': wish.toPlain(),
    'rules': ?rules?.toPlain(),
  };

  @override
  String toString() => 'Recipe($id)';
}
