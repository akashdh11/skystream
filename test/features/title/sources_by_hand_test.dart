// Plan 4D (4D-R14; Task 4D-9): what a text typed for the search by hand means,
// and the titles it finds: an id at once, a name at TMDB, one question for a
// typed word and the last one's answer only.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/features/title/application/sources_by_hand.dart';

import 'support/by_hand_support.dart';
import 'support/sources_fakes.dart';

const _film = TmdbKind.movie, _show = TmdbKind.tv;

/// One open form over a film's panel, or over that of an episode.
final class _Form {
  _Form({bool ofEpisode = false, bool hasKey = true, LoadedTitle? title})
    : request = SourcesRequest(
        title: title ?? tmdbLoaded(kind: ofEpisode ? _show : _film),
        episode: ofEpisode ? tmdbEpisodesAt(1, 1, 1).first : null,
      ) {
    container = ProviderContainer(
      overrides: [
        sourcesCallsProvider.overrideWithValue(
          FakeSourcesCalls(hasTmdbKey: hasKey),
        ),
        tmdbClientProvider.overrideWithValue((tmdb..hasKey = hasKey).client()),
      ],
    );
    _held = container.listen(sourcesByHandProvider(request), (_, _) {});
  }

  final SourcesRequest request;
  final tmdb = TmdbNames();
  late final ProviderContainer container;
  late final ProviderSubscription<ByHandView> _held;

  ByHandView get view => _held.read();
  List<String> get ids => [for (final match in view.matches) match.id];

  void type(String text) =>
      container.read(sourcesByHandProvider(request).notifier).read(text);

  void close() => container.dispose();
}

/// Runs [body] over a form, on a clock of its own.
void _over(
  _Form Function() of,
  void Function(_Form form, FakeAsync async) body,
) => fakeAsync((async) {
  final form = of();
  body(form, async);
  form.close();
  async.flushMicrotasks();
  expect(async.pendingTimers, isEmpty);
});

void main() {
  test('what is typed is an id, an address or a name', () {
    for (final (text, id, kind, isIdAlone) in [
      ('603', '603', null, false),
      (' tmdb:603 ', '603', null, true),
      ('TMDB: 603', '603', null, true),
      ('tmdb/603', '603', null, true),
      ('https://www.themoviedb.org/movie/603-the-matrix', '603', _film, true),
      ('themoviedb.org/tv/1399', '1399', _show, true),
      (
        'https://www.themoviedb.org/tv/1399/season/1?language=en',
        '1399',
        _show,
        true,
      ),
      ('tt0133093', 'tt0133093', null, true),
      ('TT0133093', 'tt0133093', null, true),
      ('https://www.imdb.com/title/tt0133093/?ref_=x', 'tt0133093', null, true),
      ('https://m.imdb.com/de/title/tt0133093', 'tt0133093', null, true),
      ('Low Orbit', null, null, false),
      ('2001: A Space Odyssey', null, null, false),
      ('tt', null, null, false),
      ('0', null, null, false),
      ('tmdb:', null, null, false),
      ('1234567890123', null, null, false),
      ('https://example.invalid/movie/603', null, null, false),
      ('नीला आसमान', null, null, false),
      ('مدار منخفض', null, null, false),
      ('', null, null, false),
    ]) {
      final said = ByHandText.read(text);
      expect(
        (said.id, said.kind, said.isIdAlone),
        (id, kind, isIdAlone),
        reason: text,
      );
    }
  });

  test('ten letters are one question, 300 ms after the last', () {
    _over(_Form.new, (form, async) {
      form.tmdb.found['Low Orbits'] = [(_film, 7, 'Low Orbits', 2019)];
      for (var letters = 1; letters <= 10; letters++) {
        form.type('Low Orbits'.substring(0, letters));
        async.elapse(const Duration(milliseconds: 120));
      }
      expect(form.view.isAsking, isTrue);
      expect(form.view.first, isNull);
      async.elapse(const Duration(milliseconds: 179));
      expect(form.tmdb.asked, isEmpty);
      async.elapse(const Duration(milliseconds: 1));
      expect(form.tmdb.asked, ['Low Orbits']);
      expect(
        form.view,
        const ByHandView(
          matches: [NuvioAim(id: '7', title: 'Low Orbits', year: 2019)],
        ),
      );
    });
  });

  test('only the answer to the last question is shown, and the one before '
      'ends', () {
    _over(_Form.new, (form, async) {
      final late = form.tmdb.held['Low'] = Completer();
      form.tmdb.found['Low'] = [(_film, 1, 'Low', null)];
      form.tmdb.found['High'] = [(_film, 2, 'High', null)];
      form.type('Low');
      async.elapse(SourcesByHand.pause);
      form.type('High');
      async.flushMicrotasks();
      expect(form.tmdb.ended, 1);
      async.elapse(SourcesByHand.pause);
      expect(form.ids, ['2']);
      late.complete();
      async.flushMicrotasks();
      expect(form.ids, ['2']);
    });
  });

  test('the titles are of the kind that is played, six at the most, in '
      "TMDB's order", () {
    for (final ofEpisode in [false, true]) {
      _over(() => _Form(ofEpisode: ofEpisode), (form, async) {
        form.tmdb.found['Orbit'] = [
          for (var id = 1; id <= 20; id++)
            (id.isEven ? _show : _film, id, 'Orbit $id', null),
        ];
        form.type('Orbit');
        async.elapse(SourcesByHand.pause);
        expect(form.ids, [
          for (var at = 0; at < 6; at++) '${2 * at + (ofEpisode ? 2 : 1)}',
        ]);
      });
    }
  });

  test('a year at the end is no part of the name, unless it is', () {
    _over(_Form.new, (form, async) {
      form.tmdb.found['Low Orbit'] = [
        (_film, 1, 'Low Orbit', 1998),
        (_film, 2, 'Low Orbit', 2019),
      ];
      form.tmdb.found['Death Race 2000'] = [
        (_film, 3, 'Death Race 2000', 1975),
      ];
      for (final text in [
        'Low Orbit 2019',
        'Low Orbit (2019)',
        'Low Orbit, 2019',
      ]) {
        form.type(text);
        async.elapse(SourcesByHand.pause);
        expect(form.ids, ['2', '1'], reason: text);
      }
      form.type('Death Race 2000');
      async.elapse(SourcesByHand.pause);
      expect(form.ids, ['3']);
      expect(form.tmdb.asked.last, 'Death Race 2000');
    });
  });

  test('a number is looked up as a name, and is an id after that', () {
    _over(_Form.new, (form, async) {
      form.tmdb.found['1917'] = [(_film, 530915, '1917', 2019)];
      form.type('1917');
      async.elapse(SourcesByHand.pause);
      expect(form.ids, ['530915', '1917']);
    });
  });

  test('what can be nothing but an id asks nobody', () {
    _over(_Form.new, (form, async) {
      for (final text in [
        'tmdb:603',
        'tt0133093',
        'themoviedb.org/movie/603',
      ]) {
        form.type(text);
        expect(form.view.first, isNotNull, reason: text);
        expect(form.view.note, isNull, reason: text);
      }
      async.elapse(const Duration(seconds: 1));
      expect(form.tmdb.asked, isEmpty);
    });
  });

  test('an address of the other kind is refused', () {
    _over(_Form.new, (form, _) {
      form.type('https://www.themoviedb.org/tv/1399');
      expect(form.view, const ByHandView(note: ByHandNote.otherKind));
    });
    _over(() => _Form(ofEpisode: true), (form, _) {
      form.type('https://www.themoviedb.org/movie/603');
      expect(form.view, const ByHandView(note: ByHandNote.otherKind));
      form.type('https://www.themoviedb.org/tv/1399');
      expect(form.ids, ['1399']);
    });
  });

  test('a show with one episode so far may be a series or a film', () {
    LoadedTitle show(StremioVideo only) =>
        stremioLoaded(type: 'series', videos: [only]);
    final first = show(
      const StremioVideo(id: 'one', title: 'One', season: 1, episode: 1),
    );
    _over(() => _Form(title: first), (form, async) {
      String asked() {
        final aim = form.view.first!;
        final request = aim.requestFor(first.item.episodes!.single);
        return '${request.type} ${request.normalizedId} ${request.season}';
      }

      form.type('https://www.themoviedb.org/movie/603');
      expect(asked(), 'movie 603 null');
      form.type('https://www.themoviedb.org/tv/1399');
      expect(asked(), 'tv 1399 1');
      // An id alone is what the page's own request asks for.
      form.type('tmdb:1399');
      expect(asked(), 'tv 1399 1');
      form.tmdb.found['Low'] = [
        (_film, 7, 'Low', 2019),
        (_show, 7, 'Low', 2020),
      ];
      form.type('Low');
      async.elapse(SourcesByHand.pause);
      expect(
        [for (final aim in form.view.matches) (aim.id, aim.kind)],
        [('7', _film), ('7', _show)],
      );
    });
    // One without a number can only be asked for as a film.
    final pilot = show(const StremioVideo(id: 'pilot', title: 'Pilot'));
    _over(() => _Form(title: pilot), (form, _) {
      form.type('https://www.themoviedb.org/movie/603');
      expect(form.ids, ['603']);
    });
  });

  test("without a TMDB key an id of TMDB's is all that works", () {
    _over(() => _Form(hasKey: false), (form, async) {
      form.type('Low Orbit');
      expect(form.view, const ByHandView(note: ByHandNote.needsKey));
      form.type('603');
      expect(form.ids, ['603']);
      form.type('tmdb:603');
      expect(form.view, const ByHandView(matches: [NuvioAim(id: '603')]));
      form.type('tt0133093');
      expect(form.view, const ByHandView(note: ByHandNote.imdbNeedsKey));
      async.elapse(const Duration(seconds: 1));
      expect(form.tmdb.asked, isEmpty);
    });
  });

  test('nothing found, nobody reached, and nothing typed', () {
    _over(_Form.new, (form, async) {
      form.type('Nobody knows this');
      async.elapse(SourcesByHand.pause);
      expect(form.view, const ByHandView(note: ByHandNote.noMatch));
      form.tmdb.isDown = true;
      form.type('603');
      async.elapse(const Duration(minutes: 1));
      expect(form.view.note, ByHandNote.failed);
      expect(form.ids, ['603'], reason: 'the id works all the same');
      form.type('  ');
      expect(form.view, const ByHandView());
    });
  });

  test('a form that closes ends its question, and hears no answer', () {
    fakeAsync((async) {
      final form = _Form();
      form.tmdb.held['Low'] = Completer();
      form.type('Low');
      async.elapse(SourcesByHand.pause);
      form.close();
      async.flushMicrotasks();
      expect(form.tmdb.ended, 1);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('no text that was typed is in what a log could show', () {
    expect('${const NuvioAim(id: '603', title: 'Low Orbit')}', 'NuvioAim(603)');
  });

  test('the scrapers are asked for the film, or for the episode', () {
    const aim = NuvioAim(id: '603');
    final film = aim.requestFor(null);
    expect((film.type, film.normalizedId, film.season), ('movie', '603', null));
    final episode = aim.requestFor(tmdbEpisodesAt(1, 2, 3).last);
    expect(
      (episode.type, episode.normalizedId, episode.season, episode.episode),
      ('tv', '603', 2, 3),
    );
  });
}
