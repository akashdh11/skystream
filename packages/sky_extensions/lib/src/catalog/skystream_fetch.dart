part of 'skystream_catalog.dart';

/// An add's listings would take the system past
/// [kCatalogSystemListingsMaxBytes]: the add, a collection's with the
/// repositories it lists, writes nothing (Ruling 2H-79 (d)). It is no
/// [CatalogError], so a collection's add does not take it for one listed
/// repository's failure, which leaves that repository out; the add makes it
/// [CatalogTooLarge].
final class _OverTotal implements Exception {
  const _OverTotal();
}

/// SkyStream's fetch side: v2's address rules, a short link followed, and
/// a repository's or collection's listing as a check fetches it, its
/// manifest, then each plugin list it names, within the listing's bounds
/// (Ruling 2H-76), and the system's bounds on what it brings (Ruling
/// 2H-79). Each fetch runs through the steps its caller gives: a pass's,
/// each a step of its own, or a person's add's. None holds the catalog's lock
/// (plan 6C-3).
extension _SkyStreamFetch on SkyStreamCatalog {
  /// The listing at [stored], a stored or listed address, as a check fetches
  /// it: the address resolved by v2's rules ([resolved], when the caller has
  /// it), through the GitHub proxy, its manifest fetched, conditional on
  /// [stored]'s etag when its listing reads, and, for a repository, each
  /// plugin list it names, each conditional on its own stored etag. Each
  /// fetch, a short link's follow, the manifest or a list, runs through
  /// [steps].
  ///
  /// [declared] is told the ids the manifest gives the repository, as soon as
  /// it is read, whatever comes of its lists.
  ///
  /// The listing notes where [stored] led, if elsewhere
  /// ([SkyStreamListing.leadsTo]). An etag is of what was fetched there: it isn't
  /// sent for a row that doesn't say so, an older build's, or that says another.
  ///
  /// [leadsTo] is told the address its manifest is fetched from, as the rules
  /// and a short link give it, before the GitHub proxy.
  ///
  /// [files] is given each file as it is fetched, for a person's add to look
  /// whose they are (plan 6C-R4).
  ///
  /// A plugin list that fails, or answers no list, keeps its stored plugins
  /// and etag; when every list fails, the listing fails with the first
  /// list's error. A list of strange entries alone counts as failed too, but
  /// beside one whose stored plugins are kept: without those, that none of its
  /// plugins can be read is the listing's error. Four bounds hold for the
  /// listing as a whole:
  /// - a collection listing more than [kCatalogMaxRepositoriesPerCollection]
  ///   repositories, each address counted once, is [CatalogNotARepository],
  ///   whether its manifest was fetched or answered 304, so none of them is
  ///   fetched (Ruling 2H-79 (c));
  /// - a repository naming more than [kCatalogMaxListsPerRepository] lists
  ///   is [CatalogNotARepository], before any list is fetched (Ruling
  ///   2H-76);
  /// - what its build holds counts toward [kCatalogListingFetchMaxBytes] as
  ///   each answer arrives: the manifest, then each list, by its body when it
  ///   was fetched, or by the length of its stored plugins when it is kept
  ///   (304, or its fetch failed). A stored list that is replaced counts
  ///   nothing. Once past it, it is [CatalogTooLarge] with that limit, at
  ///   once: no later list is fetched, and nothing is built (Rulings 2H-76,
  ///   2H-78, 2H-79 and 2H-83);
  /// - a listing it builds, a repository's or a collection's, is at most
  ///   [kCatalogListingFetchMaxBytes] long, as `_Fetched` checks it.
  ///
  /// A manifest is decoded here only to read what it says. The bytes
  /// fetched are what its listing's build is handed, to decode and encode on
  /// its worker. The stored listing's text is read by the build, and only
  /// when it keeps something of it.
  ///
  /// A fetch's source is an id of the address fetched. It throws the
  /// fetcher's [CatalogError]s, [CatalogNotARepository] for a manifest v2
  /// refuses or a listing that cannot be built, and [CatalogUnexpected],
  /// named by the label of the address fetched, for any other throw (Ruling
  /// 2H-38); a cancel goes on, untyped.
  Future<_Fetched> _fetchListing(
    String stored, {
    _Repo? row,
    String? resolved,
    required CallPriority priority,
    required CallScope scope,
    required _Steps steps,
    void Function(Set<String> ids)? declared,
    void Function(String address)? leadsTo,
    AddedFiles? files,
  }) async {
    var label = skyStreamLabelOf(stored);
    try {
      final address =
          resolved ??
          (await _resolve(
            skyStreamAddressOf(stored),
            stored,
            priority: priority,
            scope: scope,
            steps: steps,
          )).url;
      leadsTo?.call(address);
      final elsewhere = switch (removedKeyOf(address)) {
        final key when key != removedKeyOf(stored) => key,
        _ => null,
      };
      final fetchAt = skyStreamFetchAddress(
        address,
        githubProxy: _githubProxy(),
      );
      final source = SkyStreamCatalog._webSource(fetchAt, typed: true);
      label = source.label;
      final listing = row?.listing;
      final answer = await steps(
        () => _fetcher.fetch(
          Uri.tryParse(fetchAt) ?? Uri(),
          source: source,
          maxBytes: kCatalogListingMaxBytes,
          priority: priority,
          scope: scope,
          // A 304 stands for what is stored only when what is stored reads.
          etag:
              listing != null &&
                  listing.hasManifest &&
                  listing.leadsTo == elsewhere
              ? row!.row.etag
              : null,
          typed: true,
        ),
      );
      // The manifest as fetched; null when it answered 304.
      final Uint8List? manifest;
      final String name;
      final Set<String> declaredIds;
      final String recordedId;
      final List<String> pluginLists;
      final List<String> repos;
      final String? etag;
      switch (answer) {
        case CatalogUnchanged():
          manifest = null;
          name = listing!.name ?? '';
          declaredIds = listing.declaredIds;
          recordedId = listing.recordedId;
          pluginLists = listing.pluginLists;
          repos = listing.repos;
          etag = null;
        case final CatalogFetched fetched:
          files?.document = fetched.body;
          final read = await readSkyStreamManifest(
            fetched.body,
            storedAddress: stored,
          );
          final said = read.manifest;
          if (said == null) {
            throw CatalogNotARepository(
              system: SkyStreamCatalog._sky,
              subject: source.label,
              cause: read.refusal,
              code: read.code,
            );
          }
          manifest = fetched.body;
          name = said.name;
          declaredIds = said.declaredIds;
          recordedId = said.recordedId;
          pluginLists = said.pluginLists;
          repos = said.repos;
          etag = fetched.etag;
      }
      declared?.call(declaredIds);
      if (repos.toSet().length > kCatalogMaxRepositoriesPerCollection) {
        throw CatalogNotARepository(
          system: SkyStreamCatalog._sky,
          subject: source.label,
          cause:
              'it lists more than $kCatalogMaxRepositoriesPerCollection '
              'repositories',
          code: CatalogFaultCode.tooMany,
          number: kCatalogMaxRepositoriesPerCollection,
        );
      }
      if (repos.isNotEmpty) {
        if (manifest == null) {
          // Unchanged: the listing stored, which the check leaves as it is.
          return _Fetched.kept(
            label: source.label,
            name: name,
            declaredIds: declaredIds,
            recordedId: recordedId,
            repos: repos,
            length: row!.listingLength,
            etag: etag,
            leadsTo: elsewhere,
          );
        }
        final built = await buildSkyStreamCollectionListing(
          manifest,
          leadsTo: elsewhere,
        );
        if (built.refusal case final refusal?) {
          throw CatalogNotARepository(
            system: SkyStreamCatalog._sky,
            subject: source.label,
            cause: refusal,
            code: built.code,
          );
        }
        return _Fetched(
          label: source.label,
          name: name,
          declaredIds: declaredIds,
          recordedId: recordedId,
          repos: repos,
          listing: built.listing,
          etag: etag,
          leadsTo: elsewhere,
        );
      }
      if (pluginLists.length > kCatalogMaxListsPerRepository) {
        throw CatalogNotARepository(
          system: SkyStreamCatalog._sky,
          subject: source.label,
          cause:
              'it names more than $kCatalogMaxListsPerRepository plugin '
              'lists',
          code: CatalogFaultCode.tooMany,
          number: kCatalogMaxListsPerRepository,
        );
      }
      CatalogTooLarge tooLarge() => CatalogTooLarge(
        system: SkyStreamCatalog._sky,
        subject: source.label,
        limitBytes: kCatalogListingFetchMaxBytes,
      );
      // What the build will hold, as each answer says (Rulings 2H-78, 2H-79
      // and 2H-83); the build counts it again, from the texts themselves.
      var held = manifest?.length ?? listing!.manifestLength;
      final answers = <SkyStreamListAnswer>[];
      final labels = <String>[];
      final errors = <CatalogError?>[];
      for (final listUrl in pluginLists) {
        final storedList = listing?.lists
            .where((list) => list.url == listUrl)
            .firstOrNull;
        final listAt = skyStreamFetchAddress(
          listUrl,
          githubProxy: _githubProxy(),
        );
        labels.add(skyStreamHostLabelOf(listAt));
        try {
          final listSource = SkyStreamCatalog._webSource(listAt);
          final got = await steps(
            () => _fetcher.fetch(
              Uri.tryParse(listAt) ?? Uri(),
              source: listSource,
              maxBytes: kCatalogListingMaxBytes,
              priority: priority,
              scope: scope,
              etag: storedList?.etag,
            ),
          );
          if (got case CatalogFetched(:final body)) files?.lists.add(body);
          answers.add(switch (got) {
            CatalogUnchanged() => SkyStreamListKept(listUrl),
            final CatalogFetched list => SkyStreamListFetched(
              listUrl,
              body: list.body,
              etag: list.etag,
            ),
          });
          errors.add(null);
        } on CatalogError catch (error) {
          answers.add(SkyStreamListKept(listUrl));
          errors.add(error);
        }
        held += switch (answers.last) {
          SkyStreamListFetched(:final body) => body.length,
          SkyStreamListKept() => storedList?.length ?? 0,
        };
        if (held > kCatalogListingFetchMaxBytes) throw tooLarge();
      }
      final built = await buildSkyStreamListing(
        manifest: manifest,
        stored: () async => row == null ? null : await _storedOf(row),
        lists: answers,
        leadsTo: elsewhere,
      );
      if (built.tooLarge) throw tooLarge();
      if (built.refusal case final refusal?) {
        throw CatalogNotARepository(
          system: SkyStreamCatalog._sky,
          subject: source.label,
          cause: refusal,
          code: built.code,
        );
      }
      CatalogError? noneRead;
      for (final (index, refusal) in built.refusals.indexed) {
        final code = built.codes[index];
        if (refusal == null && code == null) continue;
        final error = errors[index] ??= CatalogNotARepository(
          system: SkyStreamCatalog._sky,
          subject: labels[index],
          cause: refusal ?? kCatalogNoneRead,
          code: code,
        );
        if (refusal == null) noneRead ??= error;
      }
      if (errors.every((error) => error != null) &&
          (noneRead == null ||
              built.lists.every((list) => list.entries.isEmpty))) {
        throw noneRead ?? errors.first!;
      }
      return _Fetched(
        label: source.label,
        name: name,
        declaredIds: declaredIds,
        recordedId: recordedId,
        repos: const [],
        listing: built.listing,
        etag: etag,
        lists: built.lists,
        leadsTo: elsewhere,
      );
    } on ExtensionCancelled {
      rethrow;
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(
        system: SkyStreamCatalog._sky,
        subject: label,
        cause: error,
      );
    }
  }

  /// Takes [fetched]'s listing into [total], the system's stored listings as
  /// they are now, in place of the one its row holds, of length [stored] (0
  /// for an add): a pass's check, or an address a collection newly lists,
  /// about to be written. One that would grow the system past
  /// [kCatalogSystemListingsMaxBytes] is [CatalogTooLarge] with that limit,
  /// named by its label, and the total is left as it was: the check fails,
  /// keeping the stored listing, and the pass goes on (Rulings 2H-79 (d) and
  /// 2H-80).
  void _admit(CatalogListingsTotal total, int stored, _Fetched fetched) {
    if (!total.admit(stored, fetched.length)) {
      throw CatalogTooLarge.noRoom(
        system: SkyStreamCatalog._sky,
        subject: fetched.label,
        limitBytes: kCatalogSystemListingsMaxBytes,
      );
    }
  }

  /// v2's address rules: where [rules], the rules' reading of [text], is
  /// fetched, with the short link a code answered at. A short link on a
  /// shortener is followed one hop. Each lookup runs through [steps].
  Future<({String url, String? shortLink})> _resolve(
    SkyStreamAddress rules,
    String text, {
    required CallPriority priority,
    required CallScope scope,
    required _Steps steps,
  }) async {
    switch (rules) {
      case SkyStreamRefusedAddress(:final why, :final code):
        throw CatalogNotARepository(
          system: SkyStreamCatalog._sky,
          subject: skyStreamLabelOf(text),
          cause: why,
          code: code,
        );
      case SkyStreamCodeAddress(:final shortLinks):
        final found = await _shortcodes.find(
          shortLinks,
          priority: priority,
          scope: scope,
          each: (lookup) => steps(lookup),
        );
        return (url: found.url, shortLink: found.shortLink);
      case SkyStreamDirectAddress(:final url):
        final link = Uri.tryParse(url);
        if (link == null || !skyStreamShorteners.contains(link.host)) {
          return (url: url, shortLink: null);
        }
        final found = await _shortcodes.find(
          [link.replace(scheme: 'https').toString()],
          priority: priority,
          scope: scope,
          each: (lookup) => steps(lookup),
        );
        return (url: found.url, shortLink: null);
    }
  }
}
