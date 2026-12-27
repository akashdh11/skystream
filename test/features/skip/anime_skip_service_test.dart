// The parts of an anime that can be skipped, as AnimeSkip has them: an episode's by
// its number, and a film's, which stands there in several ways. The service keeps its
// answers for the whole run, so each case here has an id of its own.
import 'package:dio/dio.dart' show Dio;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/features/skip/data/anime_skip_service.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

var _lastId = 0;

void main() {
  late ScriptedAdapter network;
  late AnimeSkipService service;
  late int id;

  setUp(() {
    network = ScriptedAdapter();
    service = AnimeSkipService(Dio()..httpClientAdapter = network);
    id = ++_lastId;
  });

  void answers(String name, List<Object?> list) => network.enqueue(
    ScriptedAnswer.json({
      'data': {name: list},
    }),
  );

  /// The shows found for [id], each with that one, or with [ids].
  void shows(List<String> names, {List<String>? ids}) =>
      answers('findShowsByExternalId', [
        for (final (index, name) in names.indexed)
          {
            'id': 'show $name',
            'name': name,
            'externalLinks': [
              {'service': 'myanimelist.net', 'serviceId': '$id'},
              {'service': 'anilist.co', 'serviceId': ids?[index] ?? '$id'},
            ],
          },
      ]);

  /// Its entries by their numbers, each with a length of 6000 seconds, or of
  /// [length].
  void entries(List<String?> numbers, {num length = 6000.5}) =>
      answers('findEpisodesByShowId', [
        for (final number in numbers)
          {'id': 'entry $number', 'number': number, 'baseDuration': length},
      ]);

  void marks(List<(num, String)> marks) =>
      answers('findTimestampsByEpisodeId', [
        for (final (at, type) in marks)
          {
            'at': at,
            'type': {'name': type},
          },
      ]);

  /// The ids that were asked by, in turn.
  List<String> asked() => [
    for (final call in network.calls)
      RegExp(r'Id: "([^"]*)"').firstMatch('${call.data}')!.group(1)!,
  ];

  List<(double, double, SkipType)> partsOf(List<SkipSegment> found) => [
    for (final part in found) (part.startTime, part.endTime, part.type),
  ];

  Future<List<(double, double, SkipType)>> film([
    String title = 'Frost Lantern',
    int? duration,
  ]) async => partsOf(
    await service.getFilmSkipSegments(
      anilistId: id,
      title: title,
      duration: duration,
    ),
  );

  Future<List<(double, double, SkipType)>> episode(
    int number, [
    String title = 'Frost Lantern',
  ]) async => partsOf(
    await service.getSkipSegments(
      anilistId: id,
      title: title,
      season: 1,
      episode: number,
    ),
  );

  const credits = [(5400.0, 6000.0, SkipType.outro)];

  group("a film's marks are", () {
    test("those of the entry without a number, and the last part goes on to "
        "the film's end", () async {
      shows(['Frost Lantern: The Film']);
      entries(['1', null, '2']);
      marks([(5400, 'Credits'), (90, 'Canon'), (0, 'Intro')]);
      expect(await film(), [(0.0, 90.0, SkipType.intro), ...credits]);
      expect(asked(), ['$id', 'show Frost Lantern: The Film', 'entry null']);
      expect(await film(), hasLength(2));
      expect(network.calls, hasLength(3), reason: 'they are kept');
    });

    test('those of its one number where nothing else has any', () async {
      shows(['Frost Lantern']);
      entries([null, '1']);
      marks(const []);
      marks([(5400, 'Credits')]);
      expect(await film(), credits);
      expect(asked().skip(2), ['entry null', 'entry 1']);
    });

    test('none where it was cut into episodes', () async {
      shows(['Frost Lantern']);
      entries(['1', '2']);
      expect(await film(), isEmpty);
      expect(network.calls, hasLength(2));
    });

    test('those of the show of its name where several have its id', () async {
      shows(['Harbour of Ice', 'Frost Lantern']);
      entries(['1']);
      marks([(5400, 'Credits')]);
      expect(await film(), credits);
      expect(asked()[1], 'show Frost Lantern');
    });

    test('none where none of several has its name', () async {
      shows(['Harbour of Ice', 'Hollow Peak']);
      expect(await film(), isEmpty);
      expect(network.calls, hasLength(1));
    });

    test('none where only another title\'s id has its own in it', () async {
      shows(['Harbour of Ice'], ids: ['${id}8']);
      expect(await film(), isEmpty);
      expect(network.calls, hasLength(1));
    });

    test('none where nobody marked the end of its only part, which would take '
        'the film away', () async {
      for (final type in ['Intro', 'New Intro', 'Preview', 'Recap']) {
        id = ++_lastId;
        shows(['Frost Lantern']);
        entries([null]);
        marks([(258, type)]);
        expect(await film(), isEmpty, reason: type);
      }
      // The next mark is the credits', a film later.
      id = ++_lastId;
      shows(['Frost Lantern']);
      entries([null]);
      marks([(8, 'Intro'), (5400, 'Credits')]);
      expect(await film(), credits);
      // A preview behind the credits is their end.
      id = ++_lastId;
      shows(['Frost Lantern']);
      entries([null]);
      marks([(5400, 'Credits'), (5900, 'Preview')]);
      expect(await film(), [
        (5400.0, 5900.0, SkipType.outro),
        (5900.0, 6000.0, SkipType.recap),
      ]);
      // What is marked as credits near the beginning is none.
      id = ++_lastId;
      shows(['Frost Lantern']);
      entries([null]);
      marks([(120, 'Credits')]);
      expect(await film(), isEmpty);
    });

    test(
      'of the credits 85 seconds where nobody knows how long it is',
      () async {
        shows(['Frost Lantern']);
        entries([null], length: 0);
        marks([(5400, 'Credits')]);
        expect(await film(), [(5400.0, 5485.0, SkipType.outro)]);
      },
    );

    test('none of another number where its own entry has marks, but nothing '
        'to skip', () async {
      shows(['Frost Lantern']);
      entries([null, '1']);
      marks([(0, 'Canon')]);
      expect(await film(), isEmpty);
      expect(network.calls, hasLength(3));
    });

    test('none of an entry that is of another length', () async {
      shows(['Frost Lantern']);
      entries([null, '1'], length: 868);
      expect(await film('Frost Lantern', 7020), isEmpty);
      expect(network.calls, hasLength(2));
      id = ++_lastId;
      shows(['Frost Lantern']);
      entries([null]);
      marks([(5400, 'Credits')]);
      expect(await film('Frost Lantern', 6300), credits);
    });

    test('none where nobody knows it, or the answer is no answer', () async {
      shows(const []);
      expect(await film(), isEmpty);
      id = ++_lastId;
      network.enqueue(
        ScriptedAnswer.json({
          'errors': [
            {'message': 'Row not found'},
          ],
          'data': null,
        }),
      );
      expect(await film(), isEmpty);
      id = ++_lastId;
      network.enqueue(ScriptedAnswer.json(const {}, status: 500));
      expect(await film(), isEmpty);
    });
  });

  group("an episode's marks are", () {
    test('those of its number, and the last part lasts 85 seconds', () async {
      shows(['Frost Lantern']);
      entries([null, '1', '2']);
      marks([
        (0, 'Recap'),
        (60, 'New Intro'),
        (150, 'Canon'),
        (1300, 'Mixed Credits'),
      ]);
      expect(await episode(2), [
        (0.0, 60.0, SkipType.recap),
        (60.0, 150.0, SkipType.intro),
        (1300.0, 1385.0, SkipType.outro),
      ]);
      expect(asked().last, 'entry 2');
    });

    test('of the show of its name where several have its id, else of the '
        'first', () async {
      shows(['Harbour of Ice', 'Frost Lantern']);
      entries(const []);
      expect(await episode(1), isEmpty);
      expect(asked().last, 'show Frost Lantern');
      id = ++_lastId;
      shows(['Harbour of Ice', 'Hollow Peak']);
      entries(const []);
      expect(await episode(1), isEmpty);
      expect(asked().last, 'show Harbour of Ice');
    });

    test("not of a show that only has the id in its own, as One Piece's 21 "
        'is in 21700', () async {
      shows(['Harbour of Ice', 'Frost Lantern: Two'], ids: ['${id}700', '$id']);
      entries(const []);
      expect(await episode(1), isEmpty);
      expect(asked().last, 'show Frost Lantern: Two');
    });

    test('not those of the film with the same id', () async {
      shows(['Frost Lantern']);
      entries([null]);
      marks([(5400, 'Credits')]);
      expect(await film(), credits);
      shows(['Frost Lantern']);
      entries([null]);
      expect(await episode(1), isEmpty);
      expect(network.calls, hasLength(5), reason: 'no marks were asked for');
    });
  });
}
