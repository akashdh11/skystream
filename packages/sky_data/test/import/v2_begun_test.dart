import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

import '../support/v2_downloads.dart';

// What the import has kept of one of v2's downloads that isn't done, for
// whoever goes on with it (plan 5B, R19).

void main() {
  final film = v2FilmPath('Sample Film');

  V2Begun? of(Object? v2, {String id = 'a'}) =>
      V2Begun.of(id, DownloadLink({'v2': v2}), androidFolders());

  test('it has the address, the headers, the place, the time and the part', () {
    final begun = of({
      'task': v2Task('a', path: film, started: 7000),
      'part': '/cache/${v2Part(1)}',
      'size': 300,
    })!;
    expect(begun.taskId, 'a');
    expect(begun.address, 'https://films.example/a');
    expect(begun.headers, {'Cookie': 'made-up=a'});
    expect((begun.path, begun.startedAtMs), (film, 7000));
    expect(begun.isInParts, isFalse);
    expect((begun.part, begun.size), ('/cache/${v2Part(1)}', 300));
    expect('$begun', 'V2Begun(a)');
  });

  test('what nobody knew is null, and one in several parts says so', () {
    final begun = of({
      'task': v2Task(
        'a',
        path: film,
        parts: 4,
        more: {'headers': null, 'creationTime': null},
      ),
      'size': 0,
    })!;
    expect((begun.part, begun.size), (null, null));
    expect(begun.headers, isEmpty);
    expect(begun.startedAtMs, 0);
    expect(begun.isInParts, isTrue);
  });

  test('without a task of its own there is none', () {
    expect(of(null), isNull);
    expect(of({'task': 7}), isNull);
    expect(of({'task': v2Task('another', path: film)}), isNull);
    expect(
      V2Begun.of(
        'a',
        DownloadLink(const {'address': 'https://films.example/a'}),
        androidFolders(),
      ),
      isNull,
    );
  });
}
