/// What a system's hub shows, as small rows (plan 6C, R1, R2, R10, R17): the
/// extensions that are installed, and the repositories with what they list.
library;

import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureRecord, ExtensionPluginRecord;

import '../catalog/catalog_fault.dart';
import '../stremio/stremio_manifest.dart' show StremioOffer;

/// The name a page gives the place and the stops of [of], a repository's
/// address or an extension's `ExtensionId.key`: the first 16 hex digits of
/// its hash. So no place, stop or log line holds an address, whatever key is
/// in one (R17).
String shelfTokenOf(String of) =>
    sha256.convert(utf8.encode(of)).toString().substring(0, 16);

/// The rows of one system's extensions, and of their failures, newest first, as
/// their stores give them.
typedef ShelfRows = ({
  List<ExtensionPluginRecord> plugins,
  List<ExtensionFailureRecord> failures,
});

/// The reader of one system's hub.
///
/// **It never decodes or sorts on the calling isolate.** Each stored list is
/// read on a worker, one after another, so two are never decoded at once, and
/// what a shelf made of one it keeps until that list changes.
abstract interface class ExtensionShelf {
  /// The shelf as it stands now, in steps, each a whole view: first what is
  /// installed, with [ShelfView.repositories] null while a list has to be read
  /// first; then everything. When nothing has to be read, there is one step. So
  /// there is before the lists of a system without installs were read once: they
  /// alone say what is on.
  /// With [last], what the page shows now, the first step has its repositories
  /// too, and says what [last] said as long as it isn't known anew, so that no
  /// step takes back what an earlier one gave.
  ///
  /// [rows] gives the extensions as they are now, for a caller that follows
  /// them and has them: each step asks it. Without it each step reads them.
  ///
  /// [goesOn] is asked before each list that has to be read, which waits for its
  /// answer: a no ends the stream there, without its last step. So a caller that
  /// nobody waits for lets a film have the device after one list and not after
  /// forty.
  ///
  /// The stream ends when it has told everything, and stops reading when its
  /// listener goes. It follows nothing: whoever listens reads again when a row
  /// changed, which costs no decoding but of the lists that changed.
  Stream<ShelfView> read({
    ShelfView? last,
    ShelfRows Function()? rows,
    Future<bool> Function()? goesOn,
  });
}

/// One step of an [ExtensionShelf]'s reading.
@immutable
final class ShelfView {
  const ShelfView({required this.installed, required this.repositories});

  /// What is installed, by name, whatever of it works. Nuvio has no installs:
  /// there it is the scrapers that are on and that this device can run, those
  /// left out beside another too (`NuvioRuntime.standingOf` says which). One that
  /// is off stands in its repository alone. Nor has Stremio any: there it is the
  /// add-ons that are on. Its page goes by [repositories], each an add-on with
  /// itself as the one item, in the order they are asked in.
  final List<ShelfInstalled> installed;

  /// The active repositories in the person's order, the collections among
  /// them; null while their lists are being read for the first time.
  final List<ShelfRepository>? repositories;

  @override
  String toString() =>
      'ShelfView(${installed.length} installed, '
      '${repositories?.length ?? 'unread'} repositories)';
}

/// `ShelfItem.searchText` of these.
String shelfSearchText({
  required String name,
  required String packageName,
  List<String> authors = const [],
  List<String> languages = const [],
  String? description,
}) => [
  name,
  authors.join(' '),
  languages.join(' '),
  packageName,
  description ?? '',
].join('\n').toLowerCase();

/// How the one who made an extension says that it works.
enum ShelfStatus { ok, down, slow, beta }

/// What else a list says of an extension that a person has to know (plan 6G,
/// R3). Only Nuvio's lists say any of it.
enum ShelfMark {
  /// It is off until the person switches it on. It keeps this once they did.
  offByDefault,

  /// It finds few links, as whoever made it says.
  limited,

  /// This device can't run it, whatever its switch says.
  notHere,
}

/// One extension, as a row or a detail shows it. Each of its texts is cut to
/// a fair length, on one line, and says nothing the app vouches for: a
/// stranger wrote it.
@immutable
final class ShelfItem {
  const ShelfItem({
    required this.id,
    required this.token,
    required this.name,
    required this.searchText,
    this.version,
    this.description,
    this.icon,
    this.authors = const [],
    this.languages = const [],
    this.types = const [],
    this.formats = const [],
    this.marks = const {},
    this.offers = const {},
    this.needsSetup = false,
    this.configurable = false,
    this.builtIn,
    this.bytes,
    this.status = ShelfStatus.ok,
    this.isNew = false,
  });

  final ExtensionId id;

  /// [shelfTokenOf] its id.
  final String token;
  final String name;

  /// The version its repository lists; for one that no list was read for, the
  /// one installed. Null for a system whose extensions have none.
  final String? version;
  final String? description;

  /// A picture's web address.
  final String? icon;
  final List<String> authors;

  /// As the list writes them: a code, mostly.
  final List<String> languages;
  final List<String> types;

  /// The containers its links have, as the list writes them; only Nuvio's lists
  /// name any.
  final List<String> formats;
  final Set<ShelfMark> marks;

  /// What a Stremio add-on gives; empty for any other extension.
  final Set<StremioOffer> offers;

  /// Whether it is a Stremio add-on that answers nothing before it is set up on
  /// its website (plan 6G, R10).
  final bool needsSetup;

  /// Whether it is a Stremio add-on that has a page of its own to set it up on,
  /// as its manifest says.
  final bool configurable;

  /// Which of the app's two own Stremio add-ons it is, by the id of that one
  /// (`StremioBuiltIns`), a copy at another address too; null for any other.
  final ExtensionId? builtIn;

  /// The size of its download.
  final int? bytes;
  final ShelfStatus status;

  /// Whether a check found it and the person hasn't seen it: listed, not
  /// installed, not seen. A Nuvio scraper is so whatever its switch says, but
  /// not one that this device can't run.
  final bool isNew;

  /// Everything the search looks at, in lower case, a line each and the most
  /// telling first: name, authors, languages, package id, description. So the
  /// place of a hit says how good it is.
  final String searchText;

  /// This, marked new or not.
  ShelfItem withNew(bool isNew) => isNew == this.isNew
      ? this
      : ShelfItem(
          id: id,
          token: token,
          name: name,
          searchText: searchText,
          version: version,
          description: description,
          icon: icon,
          authors: authors,
          languages: languages,
          types: types,
          formats: formats,
          marks: marks,
          offers: offers,
          needsSetup: needsSetup,
          configurable: configurable,
          builtIn: builtIn,
          bytes: bytes,
          status: status,
          isNew: isNew,
        );

  @override
  String toString() => 'ShelfItem($token)';
}

/// One active repository, or one collection of them.
@immutable
final class ShelfRepository {
  const ShelfRepository({
    required this.token,
    required this.url,
    required this.kind,
    required this.position,
    required this.enabled,
    this.name,
    this.description,
    this.host,
    this.checkedAt,
    this.fault,
    this.from,
    this.items,
    this.follows,
    this.isComing = false,
  });

  /// [shelfTokenOf] its address.
  final String token;

  /// Its address as stored, for the catalog's calls. **It can hold a key:** no
  /// text a person or a log sees is made of it; [host] is for that.
  final String url;

  /// `ExtensionRepository.repositoryKind`, `collectionKind` or `addonKind`.
  final String kind;

  /// What it calls itself; null before its list was read.
  final String? name;
  final String? description;

  /// The host of its address, without what looks like a key (`publicHostOf`);
  /// null when none reads.
  final String? host;
  final int position;

  /// Its switch.
  final bool enabled;

  /// When it was last checked, whatever came of it.
  final DateTime? checkedAt;

  /// Why its last check failed; null when it didn't. [items] is then what the
  /// check before it brought.
  final CatalogFault? fault;

  /// The name of the collection that lists it, or its host when it has none.
  final String? from;

  /// What it lists, by name; null as long as its list was never read, and for
  /// a collection.
  final List<ShelfItem>? items;

  /// How many repositories a collection lists; null for a repository, and for
  /// a collection whose list was never read.
  final int? follows;

  /// Whether its list was read.
  bool get isRead => items != null || follows != null;

  /// Whether its list was fetched, and the shelf is only reading it now: the next
  /// view has it. Without it a list that isn't read is one that nobody has
  /// fetched, or that can't be read.
  final bool isComing;

  @override
  String toString() => 'ShelfRepository($token)';
}

/// The last thing that went wrong with an installed extension.
@immutable
final class ShelfFailure {
  const ShelfFailure({
    required this.kind,
    required this.fault,
    required this.attempts,
    this.words,
  });

  /// What failed, one of `ExtensionFailureKinds`, or the kind of a failed
  /// call.
  final String kind;
  final CatalogFault fault;

  /// The extension's own words, where it said why it doesn't load: a
  /// stranger's, on one line and cut as the shelf's other texts.
  final String? words;

  /// How often in a row.
  final int attempts;

  @override
  bool operator ==(Object other) =>
      other is ShelfFailure &&
      other.kind == kind &&
      other.fault == fault &&
      other.words == words &&
      other.attempts == attempts;

  @override
  int get hashCode => Object.hash(kind, fault, words, attempts);

  @override
  String toString() => 'ShelfFailure($kind, $fault, $attempts)';
}

/// One installed extension.
@immutable
final class ShelfInstalled {
  const ShelfInstalled({
    required this.item,
    required this.version,
    required this.enabled,
    this.filesMissing = false,
    this.repository,
    this.fromOwn = false,
    this.listedNowhere = false,
    this.offered,
    this.failure,
  });

  /// What is known of it: from its repository's list, else from what its
  /// install left. Its name is always the installed one's.
  final ShelfItem item;

  /// The version installed.
  final String version;

  /// Its switch.
  final bool enabled;

  /// Whether its files are gone. It is not run, searched or offered then, and
  /// it comes back by itself once a check or a Retry got them.
  final bool filesMissing;

  /// The token of the repository that lists it, its own before any other;
  /// null while none is known to.
  final String? repository;

  /// Whether [repository] is the one it came from. Another one may list a
  /// stranger's extension under the same name: nothing is fetched from there
  /// unless the person asked for it by that repository's name.
  final bool fromOwn;

  /// Whether no repository lists it. It is said first once the list of every
  /// active repository has been read, and then until one that lists it was
  /// found. While [repository] is null and this is false, it isn't known yet.
  final bool listedNowhere;

  /// The newer version its own repository lists, whose next check brings it.
  final String? offered;

  /// Its newest failure.
  final ShelfFailure? failure;

  @override
  String toString() => 'ShelfInstalled(${item.token})';
}
