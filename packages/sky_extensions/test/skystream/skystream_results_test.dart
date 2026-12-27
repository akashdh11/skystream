// What a SkyStream call's value becomes (plan 2D-12): v2's unwrapping (facts
// §3.6). The parsers are pure, so these run them here; on the pool they run in
// the worker (skystream_provider_test.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/src/skystream/skystream_results.dart';

void main() {
  group("v2's unwrapping", () {
    test('a string is decoded as JSON, and one that is no JSON is kept', () {
      expect(
        (parseSkyStreamSearch('[{"title":"a","url":"u"}]')! as List).single,
        isA<MultimediaItem>().having((i) => i.title, 'title', 'a'),
      );
      expect(parseSkyStreamSearch('not json'), isEmpty);
    });

    test('a map is an envelope: success gives its data; anything else is the '
        "plugin's error, with v2's defaults", () {
      expect(
        parseSkyStreamSearch({
          'success': true,
          'data': [
            {'title': 'a'},
          ],
        }),
        hasLength(1),
      );
      for (final (envelope, message) in [
        ({'success': false, 'message': 'down'}, 'down'),
        (
          {'success': false, 'errorCode': 'E'},
          'An unexpected plugin error occurred',
        ),
        ({'data': <Object?>[]}, 'An unexpected plugin error occurred'),
      ]) {
        expect(
          parseSkyStreamSearch(envelope),
          isA<SkyStreamPluginError>().having(
            (e) => e.message,
            'message',
            message,
          ),
          reason: '$envelope',
        );
      }
    });

    test('a success, code or message of the wrong type fails the parse, as '
        "v2's casts did", () {
      for (final envelope in [
        {'success': 'true', 'data': <Object?>[]},
        {'success': false, 'errorCode': 404},
        {'success': false, 'message': 5},
      ]) {
        expect(
          () => parseSkyStreamSearch(envelope),
          throwsA(isA<TypeError>()),
          reason: '$envelope',
        );
      }
    });

    test('each parse here is counted, in this isolate alone', () {
      final before = debugSkyStreamParses;
      parseSkyStreamHome({'success': true, 'data': <String, Object?>{}});
      parseSkyStreamSettings(null);
      expect(debugSkyStreamParses, before + 2);
    });
  });

  group('load', () {
    test('an item that names no address waits for the one asked for; one that '
        'does, and a TMDB-shaped one, do not', () {
      final asked =
          parseSkyStreamLoad({
                'success': true,
                'data': {'title': 'A', 'url': ''},
              })!
              as SkyStreamLoaded;
      expect(asked.needsUrl, isTrue);
      expect(asked.item.title, 'A');
      final own =
          parseSkyStreamLoad({
                'success': true,
                'data': {'title': 'B', 'url': 'https://site.test/b'},
              })!
              as SkyStreamLoaded;
      expect(own.needsUrl, isFalse);
      expect(own.item.url, 'https://site.test/b');
      // v2 set the address, which MultimediaItem.fromTmdbJson never reads.
      final tmdb =
          parseSkyStreamLoad({
                'success': true,
                'data': {
                  'title': 'C',
                  'media_type': 'movie',
                  'vote_average': 7.5,
                },
              })!
              as SkyStreamLoaded;
      expect(tmdb.needsUrl, isFalse);
      expect(tmdb.item.url, '');
    });
  });
}
