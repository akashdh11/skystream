part of 'cloudstream_catalog.dart';

/// CloudStream's fetch side: a repository's listing as a check fetches it,
/// its document, then each plugin list it names, within the listing's
/// bounds (Ruling 2H-76), and the system's bound on what it brings (Ruling
/// 2H-79 (d)). Each fetch runs through the steps its caller
/// gives: a pass's, each a step of its own, or an add's, as they are. None
/// holds the catalog's lock (plan 6C-3).
extension _CloudStreamFetch on CloudStreamCatalog {
  /// Takes [fetched]'s listing into [total], the system's stored listings as
  /// they are at the commit, in place of the one its row holds, of length
  /// [stored] (0 for a new row): an add, a plugin's add, or a pass's check.
  /// One that would grow the system past [kCatalogSystemListingsMaxBytes] is
  /// [CatalogTooLarge] with that limit, named by its label, and the total is
  /// left as it was: an add writes nothing, and a pass's check fails,
  /// keeping the stored listing, while the pass goes on (Rulings 2H-79 (d)
  /// and 2H-80).
  void _admit(CatalogListingsTotal total, int stored, _Fetched fetched) {
    if (!total.admit(stored, fetched.length)) {
      throw CatalogTooLarge.noRoom(
        system: CloudStreamCatalog._cs,
        subject: fetched.label,
        limitBytes: kCatalogSystemListingsMaxBytes,
      );
    }
  }

  /// The listing of the repository at [stored], as a check fetches it, v2's
  /// `_fetchRepository`: its document, then, for a map, each plugin list it
  /// names in turn; each fetch through [steps], at https
  /// ([cloudStreamFetchAddress]).
  ///
  /// With [conditional], the document is fetched on [row]'s etag when its
  /// stored listing reads and names its lists, and each list on its own
  /// stored etag. A 304 on the document stands for what is stored: a bare
  /// list's listing, or a map's lists, each checked again. A plugin list
  /// that fails in any way (unreachable, a web page, no JSON, no list) keeps
  /// the plugins and the etag [row]'s listing holds for it; when no list
  /// reads, the listing fails with the first list's error. A list of strange
  /// entries alone doesn't read either, but beside one whose stored plugins are
  /// kept: without those, that none of its plugins can be read is the listing's
  /// error.
  ///
  /// Three bounds hold for the listing as a whole:
  /// - a repository naming more than [kCatalogMaxListsPerRepository] lists
  ///   is [CatalogNotARepository], before any list is fetched (Ruling
  ///   2H-76);
  /// - what goes into a map's build counts toward
  ///   [kCatalogListingFetchMaxBytes] as each answer arrives: the document, by
  ///   the bytes fetched, or, when it answered 304, by the stored name,
  ///   description and icon; then each list, by its body when it was fetched,
  ///   or by the length of its stored plugins when it is kept (304, or its
  ///   fetch failed). Stored plugins that are replaced count nothing. Once
  ///   past it, it is [CatalogTooLarge] with that limit, at once: no later
  ///   list is fetched, and nothing is built (Rulings 2H-76, 2H-78, 2H-79 and
  ///   2H-83). The build counts it again, with the plugins it keeps that name
  ///   no list;
  /// - a listing it builds, a map's or a bare list's, is at most
  ///   [kCatalogListingFetchMaxBytes] long, as `_Fetched` checks it.
  ///
  /// The stored listing's text is read by the build, and only when it keeps
  /// something of it.
  ///
  /// [files] is given each file as it is fetched, for a person's add to look
  /// whose they are (plan 6C-R4).
  ///
  /// A fetch's source is an id of the address fetched. It throws the
  /// fetcher's [CatalogError]s, [CatalogNotARepository] for a document that
  /// is no repository (a web page among them, refused before it is decoded),
  /// and [CatalogUnexpected], named by the label of the address fetched, for
  /// any other throw (Ruling 2H-38); a cancel goes on, untyped.
  Future<_Fetched> _fetchListing(
    String stored, {
    _Repo? row,
    required bool conditional,
    required CallPriority priority,
    required CallScope scope,
    required _Steps steps,
    AddedFiles? files,
  }) async {
    var label = cloudStreamLabelOf(stored);
    CatalogTooLarge tooLarge() => CatalogTooLarge(
      system: CloudStreamCatalog._cs,
      subject: label,
      limitBytes: kCatalogListingFetchMaxBytes,
    );
    try {
      final address = cloudStreamFetchAddress(stored);
      final source = CloudStreamCatalog._webSource(address, typed: true);
      label = source.label;
      final listing = row?.listing;
      final etags = conditional ? listing?.listEtags : null;
      final answer = await steps(
        () => _fetcher.fetch(
          Uri.parse(address),
          source: source,
          maxBytes: kCatalogListingMaxBytes,
          priority: priority,
          scope: scope,
          // A 304 stands for what is stored only when what is stored names
          // its lists.
          etag: etags == null ? null : row!.row.etag,
          typed: true,
        ),
      );
      final String name;
      final String? description;
      final String? iconUrl;
      final List<String> lists;
      final String? etag;
      // What goes into the build, as each answer says (Rulings 2H-78, 2H-79
      // and 2H-83): the document first.
      var held = 0;
      switch (answer) {
        case CatalogUnchanged():
          name = listing!.name ?? Uri.parse(address).host;
          if (etags!.isEmpty) {
            // A bare list, unchanged: the listing stored, which the check
            // leaves as it is.
            return _Fetched.kept(
              label: source.label,
              name: name,
              length: row!.listingLength,
              entries: listing.entries,
              etag: null,
            );
          }
          description = listing.description;
          iconUrl = listing.iconUrl;
          lists = etags.keys.toList();
          etag = null;
          held =
              name.length + (description?.length ?? 0) + (iconUrl?.length ?? 0);
        case final CatalogFetched fetched:
          files?.document = fetched.body;
          held = fetched.body.length;
          final document = await readCloudStreamDocument(
            fetched.body,
            url: stored,
            at: Uri.parse(address),
          );
          if (document.refusal case final refusal?) {
            throw CatalogNotARepository(
              system: CloudStreamCatalog._cs,
              subject: source.label,
              cause: refusal,
              code: document.code,
            );
          }
          if (document.built case final built?) {
            if (built.tooLarge) throw tooLarge();
            if (built.codes.firstOrNull case final code?) {
              throw CatalogNotARepository(
                system: CloudStreamCatalog._cs,
                subject: source.label,
                cause: kCatalogNoneRead,
                code: code,
              );
            }
            return _Fetched(
              label: source.label,
              name: document.name,
              listing: built.listing,
              entries: built.entries,
              etag: fetched.etag,
            );
          }
          name = document.name;
          description = document.description;
          iconUrl = document.iconUrl;
          lists = document.pluginLists;
          etag = fetched.etag;
      }
      if (lists.length > kCatalogMaxListsPerRepository) {
        throw CatalogNotARepository(
          system: CloudStreamCatalog._cs,
          subject: source.label,
          cause:
              'it names more than $kCatalogMaxListsPerRepository plugin '
              'lists',
          code: CatalogFaultCode.tooMany,
          number: kCatalogMaxListsPerRepository,
        );
      }
      final counted = held;
      final answers = <CloudStreamListAnswer>[];
      final labels = <String>[];
      final errors = <CatalogError?>[];
      for (final list in lists) {
        final listAt = cloudStreamFetchAddress(list);
        labels.add(cloudStreamLabelOf(listAt));
        try {
          final listSource = CloudStreamCatalog._webSource(listAt);
          final got = await steps(
            () => _fetcher.fetch(
              Uri.parse(listAt),
              source: listSource,
              maxBytes: kCatalogListingMaxBytes,
              priority: priority,
              scope: scope,
              etag: etags?[list],
            ),
          );
          if (got case CatalogFetched(:final body)) files?.lists.add(body);
          answers.add(switch (got) {
            CatalogUnchanged() => CloudStreamListKept(list),
            final CatalogFetched fetched => CloudStreamListFetched(
              list,
              body: fetched.body,
              etag: fetched.etag,
            ),
          });
          errors.add(null);
        } on CatalogError catch (error) {
          answers.add(CloudStreamListKept(list));
          errors.add(error);
        }
        held += switch (answers.last) {
          CloudStreamListFetched(:final body) => body.length,
          CloudStreamListKept() => listing?.listLengths[list] ?? 0,
        };
        if (held > kCatalogListingFetchMaxBytes) throw tooLarge();
      }
      final built = await buildCloudStreamListing(
        url: stored,
        name: name,
        description: description,
        iconUrl: iconUrl,
        stored: () async => row == null ? null : await _storedOf(row),
        lists: answers,
        counted: counted,
      );
      if (built.tooLarge) throw tooLarge();
      if (built.refusal case final refusal?) {
        throw CatalogNotARepository(
          system: CloudStreamCatalog._cs,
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
          system: CloudStreamCatalog._cs,
          subject: labels[index],
          cause: refusal ?? kCatalogNoneRead,
          code: code,
        );
        if (refusal == null) noneRead ??= error;
      }
      if (errors.every((error) => error != null) &&
          (noneRead == null || built.entries.isEmpty)) {
        throw noneRead ?? errors.first!;
      }
      return _Fetched(
        label: source.label,
        name: name,
        listing: built.listing,
        entries: built.entries,
        etag: etag,
      );
    } on ExtensionCancelled {
      rethrow;
    } on CatalogError {
      rethrow;
    } on Object catch (error) {
      throw CatalogUnexpected(
        system: CloudStreamCatalog._cs,
        subject: label,
        cause: error,
      );
    }
  }
}
