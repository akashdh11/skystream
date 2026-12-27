// The shelf the hub's tests build by hand: extensions, repositories and faults
// that say only what a test is about. Everything in it is made up, and every
// host ends in `.test`.
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_filter.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';

ExtensionId idOf(String name) => ExtensionId(ExtensionSystem.skystream, name);

/// The token a repository called [name] has.
String tokenOf(String name) => shelfTokenOf(addressOf(name));

/// Its address, with what a private one can hold: nothing of it may show.
String addressOf(String name) => 'https://$name.test/k3y7q2m9x/repo.json';

/// The token of the extension [name].
String extensionToken(String name) => shelfTokenOf(idOf(name).key);

/// The key of the row of [extension] as [repository] lists it.
String listedKey(String repository, String extension) =>
    '${tokenOf(repository)}-${extensionToken(extension)}';

ShelfItem itemOf(
  String id, {
  String? name,
  String? version = '1',
  bool isNew = false,
  List<String> authors = const [],
  List<String> languages = const [],
  List<String> types = const [],
  String? description,
  ShelfStatus status = ShelfStatus.ok,
}) => ShelfItem(
  id: idOf(id),
  token: extensionToken(id),
  name: name ?? id,
  version: version,
  isNew: isNew,
  authors: [...authors],
  languages: [...languages],
  types: [...types],
  description: description,
  status: status,
  searchText: shelfSearchText(
    name: name ?? id,
    packageName: id,
    authors: authors,
    languages: languages,
    description: description,
  ),
);

/// An installed extension, from [from]'s list unless [own] is false.
ShelfInstalled installedOf(
  String id, {
  String? name,
  String version = '1',
  String? listed,
  bool enabled = true,
  bool filesMissing = false,
  String? from,
  bool own = true,
  bool listedNowhere = false,
  String? offered,
  ShelfFailure? failure,
  List<String> authors = const [],
}) => ShelfInstalled(
  item: itemOf(
    id,
    name: name,
    version: listed ?? offered ?? version,
    authors: authors,
  ),
  version: version,
  enabled: enabled,
  filesMissing: filesMissing,
  repository: from == null ? null : tokenOf(from),
  fromOwn: from != null && own,
  listedNowhere: listedNowhere,
  offered: offered,
  failure: failure,
);

ShelfRepository repositoryOf(
  String name, {
  List<ShelfItem>? items = const [],
  String? title,
  bool named = true,
  String? url,
  String? host,
  String kind = ExtensionRepository.repositoryKind,
  bool enabled = true,
  DateTime? checkedAt,
  CatalogFault? fault,
  String? from,
  int? follows,
  String? description,
  bool isComing = false,
}) => ShelfRepository(
  token: tokenOf(name),
  url: url ?? addressOf(name),
  kind: kind,
  position: 0,
  enabled: enabled,
  name: named ? title ?? name : null,
  host: host ?? '$name.test',
  checkedAt: checkedAt,
  fault: fault,
  from: from,
  items: items,
  follows: follows,
  description: description,
  isComing: isComing,
);

ShelfRepository collectionOf(
  String name, {
  int? follows = 5,
  DateTime? checkedAt,
}) => repositoryOf(
  name,
  kind: ExtensionRepository.collectionKind,
  items: null,
  follows: follows,
  checkedAt: checkedAt,
);

ShelfView shelfOf({
  List<ShelfInstalled> installed = const [],
  List<ShelfRepository>? repositories = const [],
}) => ShelfView(installed: installed, repositories: repositories);

CatalogFault faultOf(CatalogFaultCode code, {String? host, int? number}) =>
    CatalogFault(
      kind: CatalogErrorKind.unexpected,
      code: code,
      host: host,
      number: number,
    );

ShelfFailure failureOf(
  String kind,
  CatalogFaultCode code, {
  int attempts = 1,
  String? host,
  String? words,
}) => ShelfFailure(
  kind: kind,
  fault: faultOf(code, host: host),
  attempts: attempts,
  words: words,
);

Map<String, HubCheck> checksOf(
  String host,
  HostCheckState state, {
  Set<String> met = const {},
  bool canUpdate = false,
}) => {
  host: HubCheck(
    host: host,
    state: state,
    canUpdate: canUpdate,
    extensions: {for (final id in met) idOf(id)},
  ),
};

/// The hub's page, as far as these functions go: it keeps what it was given
/// last, and takes the next step from there.
final class HubSteps {
  HubRows? rows;

  HubRows step(
    ShelfView? shelf, {
    HubFacts facts = const HubFacts(),
    bool visitEnds = false,
    bool isOpened = false,
    HubFound? found,
  }) => rows = hubRowsOf(
    system: HubSystem.skystream,
    shelf: shelf,
    facts: facts,
    last: rows,
    visitEnds: visitEnds,
    isOpened: isOpened,
    found: found,
  );
}

HubRows rowsOf(
  ShelfView? shelf, {
  HubFacts facts = const HubFacts(),
  HubFound? found,
}) => HubSteps().step(shelf, facts: facts, found: found);

/// The page of all that is installed, step by step.
final class InstalledSteps {
  HubRepositoryPage? page;

  /// The rows of [page].
  HubRows get rows => page!.rows;

  HubRows step(
    ShelfView? shelf, {
    HubFacts facts = const HubFacts(),
    bool visitEnds = false,
    HubFilter filter = HubFilter.none,
    ({String query, Set<String> ids})? found,
  }) => (page = hubInstalledOf(
    system: HubSystem.skystream,
    shelf: shelf,
    facts: facts,
    last: visitEnds ? null : page,
    found: found == null
        ? null
        : (query: found.query, ids: {for (final id in found.ids) idOf(id)}),
    filter: filter,
  )).rows;
}

/// What stands on the page of all that is installed as it is opened.
HubRows installedRowsOf(
  ShelfView? shelf, {
  HubFacts facts = const HubFacts(),
}) => InstalledSteps().step(shelf, facts: facts);

extension HubRowsRead on HubRows {
  /// The keys of [kind]'s rows, in their order; empty when it isn't shown.
  List<String> keys(HubSectionKind kind) => [
    for (final row in section(kind)?.rows ?? const <HubRow>[]) row.key,
  ];

  /// The names of [kind]'s extensions, in their order.
  List<String> names(HubSectionKind kind) => [
    for (final row in section(kind)?.rows ?? const <HubRow>[])
      (row as HubExtensionRow).item.name,
  ];

  /// The one row of the installed extension [id].
  HubExtensionRow extension(String id) => [
    for (final section in sections)
      for (final row in section.rows)
        if (row.key == extensionToken(id)) row as HubExtensionRow,
  ].single;

  HubExtensionRow listed(String repository, String id) => [
    for (final row in section(HubSectionKind.listed)?.rows ?? const <HubRow>[])
      if (row.key == listedKey(repository, id)) row as HubExtensionRow,
  ].single;

  HubRepositoryRow repository(String name) => [
    for (final section in sections)
      for (final row in section.rows)
        if (row.key == tokenOf(name)) row as HubRepositoryRow,
  ].single;
}
