// Plan 7B, Task 1: what an extension says of itself that keeps the app from
// opening Home with it. Every name is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/adult_types.dart';

void main() {
  test(
    'a type is adult by its whole word, in any case, alone or in a list',
    () {
      for (final types in <Object?>[
        'NSFW',
        ' nsfw ',
        '18+',
        ['Movie', 'NSFW'],
        ['Adult'],
        [
          ['Hentai'],
        ],
        'Movie, NSFW',
        'Movie|Anime/ adult ;Live',
        ['Movie, 18+'],
      ]) {
        expect(isAdultType(types), isTrue, reason: '$types');
      }
      for (final types in <Object?>[
        null,
        3,
        '',
        'Movie',
        'Adult Swim',
        'Movie, Adult Swim',
        ',;/|',
        ['Movie', 'Anime', null, 18],
        {'types': 'NSFW'},
      ]) {
        expect(isAdultType(types), isFalse, reason: '$types');
      }
    },
  );

  test("a SkyStream manifest says it in any of its three lists", () {
    for (final key in ['categories', 'tvTypes', 'types']) {
      expect(
        saysAdult({
          'packageName': 'dev.example.one',
          key: ['Movies', 'NSFW'],
        }),
        isTrue,
        reason: key,
      );
    }
    expect(
      saysAdult({
        'packageName': 'dev.example.one',
        'categories': ['Movies'],
        'tvTypes': ['Adult'],
      }),
      isTrue,
      reason: 'a list the kinds are not read from',
    );
  });

  test("CloudStream's details say it for the extension, or for one of its "
      'providers', () {
    expect(
      saysAdult({
        'tvTypes': ['NSFW'],
        'providers': <Object?>[],
      }),
      isTrue,
    );
    expect(
      saysAdult({
        'tvTypes': ['Movie'],
        'providers': [
          {
            'name': 'One',
            'types': ['Movie'],
          },
          {
            'name': 'Two',
            'types': ['NSFW'],
          },
        ],
      }),
      isTrue,
    );
  });

  test('a flag says it with a yes, and only so', () {
    for (final key in ['isAdult', 'adult', 'NSFW', 'isNsfw']) {
      expect(saysAdult({key: true}), isTrue, reason: key);
      expect(
        saysAdult({
          'behaviorHints': {key: true},
        }),
        isTrue,
        reason: '$key, deeper',
      );
      for (final no in [false, null, 0, 1, 'false', 'no', <Object?>[]]) {
        expect(saysAdult({key: no}), isFalse, reason: '$key: $no');
      }
    }
    expect(saysAdult({'isSeries': true, 'adultless': true}), isFalse);
  });

  test('the word anywhere else is no type, and any shape is read', () {
    for (final said in <Object?>[
      {
        'name': 'NSFW',
        'description': 'Not adult',
        'tvTypes': ['Movie'],
      },
      {'types': 7, 'categories': null},
      {
        3: ['NSFW'],
      },
      'NSFW',
      ['NSFW'],
      null,
    ]) {
      expect(saysAdult(said), isFalse, reason: '$said');
    }
  });
}
