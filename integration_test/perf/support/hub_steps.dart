/// What the extension hub's suite walks through, and where its hold ends (plan
/// 6C, §9): 40 repositories with 1,200 extensions, one of each repository
/// installed.
///
/// It knows nothing of the perf harness, so a host test walks the same way
/// (`test/features/extensions/presentation/hub_hold_test.dart`) and pins the end.
library;

import 'package:sky_extensions/sky_extensions.dart' show ShelfView;

import '../../../test/features/extensions/domain/support/hub_shelf.dart';

const int hubRepositories = 40;
const int _each = 30;

String _repository(int at) => 'repository-${'$at'.padLeft(2, '0')}';

/// The stop of "All installed", the first of the hub's rows. The repositories
/// come after it: something is installed from each, so they are all in use.
const String hubFirstStop = 'settings-skystream.installed.open';

/// What the extension [at] of all is called.
String hubExtension(int at) => 'extension-${'$at'.padLeft(4, '0')}';

/// The stop of the extension [at] of the installed ones, in what [hubQuery]
/// finds.
String hubInstalledStop(int at) =>
    'settings-skystream.${extensionToken(hubExtension(at * _each))}.open';

/// The query that finds every extension, and no repository.
const String hubQuery = 'extension';

/// How often Down repeats from the first of those, which makes one move more, and
/// the stop it ends on: the installed ones come first, and then the others.
const int hubRepeats = 200;
final String hubHoldEnd = () {
  final others = [
    for (var i = 0; i < hubRepositories * _each; i++)
      if (i % _each != 0) i,
  ];
  final at = others[hubRepeats + 1 - hubRepositories];
  final key = listedKey(_repository(at ~/ _each), hubExtension(at));
  return 'settings-skystream.$key.open';
}();

/// The shelf, with its lists when [isRead]. What is said of a list's age stays as
/// it is for a day.
ShelfView hubShelf({required bool isRead}) {
  final checkedAt = DateTime.now().subtract(const Duration(days: 3, hours: 1));
  return shelfOf(
    installed: [
      for (var i = 0; i < hubRepositories; i++)
        installedOf(hubExtension(i * _each), from: _repository(i)),
    ],
    repositories: isRead
        ? [
            for (var i = 0; i < hubRepositories; i++)
              repositoryOf(
                _repository(i),
                checkedAt: checkedAt,
                items: [
                  for (var j = 0; j < _each; j++)
                    itemOf(
                      hubExtension(i * _each + j),
                      authors: const ['Mira'],
                      languages: const ['en'],
                      description: 'What this one of the $_each brings.',
                    ),
                ],
              ),
          ]
        : null,
  );
}
