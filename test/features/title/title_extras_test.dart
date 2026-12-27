// What a title brings beside its episodes, as its page lists it (plan 4C, Task
// 4C-4): its cast, its trailers with YouTube's stills, and what is like it. How
// they look is title_extras_view_test.dart's. Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/domain/title_extras.dart';

import 'support/sources_fakes.dart';

const _id = 'dQw4w9WgXcQ';

MultimediaItem _item(
  String title,
  String url, {
  MultimediaContentType type = MultimediaContentType.movie,
}) => MultimediaItem(
  title: title,
  url: url,
  posterUrl: 'https://img.test/$title.jpg',
  contentType: type,
);

LoadedTitle _like(List<MultimediaItem>? sent) {
  final film = skyLoaded(sub: 'films');
  return LoadedTitle(film.item.copyWith(recommendations: sent), film.origin);
}

void main() {
  test('an address of the web is http or https and has a host', () {
    for (final (sent, isOne) in [
      ('https://films.test/trailer', true),
      ('http://films.test', true),
      (' HTTPS://films.test/a ', true),
      ('javascript:alert(1)', false),
      ('file:///etc/hosts', false),
      ('intent://films.test#Intent;end', false),
      ('films.test/trailer', false),
      ('https://', false),
      ('https://[films', false),
      ('  ', false),
      (null, false),
    ]) {
      expect(webAddressOf(sent) != null, isOne, reason: '$sent');
    }
  });

  test('YouTube is told by its address, in each form it has', () {
    for (final address in [
      'https://www.youtube.com/watch?v=$_id',
      'http://youtube.com/watch?feature=share&v=$_id&t=10',
      'https://m.youtube.com/watch/?v=$_id',
      'https://youtu.be/$_id',
      ' https://YOUTU.BE/$_id?si=x ',
      'https://www.youtube.com/embed/$_id?autoplay=1',
      'https://www.youtube-nocookie.com/embed/$_id',
      'https://youtube.com/shorts/$_id/',
      'https://someone:word@www.youtube.com/watch?v=$_id',
    ]) {
      expect(youTubeIdOf(address), _id, reason: address);
    }
    expect(youTubeStillOf(_id), 'https://i.ytimg.com/vi/$_id/mqdefault.jpg');
  });

  test('and nothing else is YouTube', () {
    for (final address in [
      'https://notyoutube.com/watch?v=$_id',
      'https://youtube.com.films.test/watch?v=$_id',
      'https://youtube.com@films.test/watch?v=$_id',
      'https://films.test/https://youtu.be/$_id',
      'https://www.youtube.com/@channel',
      'https://www.youtube.com/watch?list=$_id',
      'https://www.youtube.com/watch?v=short',
      'https://www.youtube.com/watch?v=../../evil..',
      'https://www.youtube.com/watch?v=%FF%FE',
      'https://www.youtube.com/embed/%FF',
      'https://www.youtube.com/embed/',
      'https://youtu.be',
      'javascript:https://youtu.be/$_id',
      'file:///youtu.be/$_id',
      '',
    ]) {
      expect(youTubeIdOf(address), isNull, reason: address);
    }
  });

  test(
    'a trailer without a web address is left out, and only a YouTube one has '
    'a still, which has nothing else of its address',
    () {
      expect(trailersOf(null), isEmpty);
      expect(
        trailersOf([
          Trailer(url: 'https://someone:word@youtu.be/$_id?si=made-up'),
          Trailer(url: ''),
          Trailer(url: 'javascript:alert(1)'),
          Trailer(url: 'file:///sdcard/a.mp4'),
          Trailer(url: ' https://films.test/a.mp4 ', raw: true),
          // One that is here already, under another address and under its own.
          Trailer(url: 'https://www.youtube.com/watch?v=$_id'),
          Trailer(url: 'https://films.test/a.mp4'),
        ]),
        [
          const ShownTrailer(
            'https://someone:word@youtu.be/$_id?si=made-up',
            still: 'https://i.ytimg.com/vi/$_id/mqdefault.jpg',
          ),
          const ShownTrailer('https://films.test/a.mp4'),
        ],
      );
    },
  );

  test('the cast in its order: no blank names, CloudStream\'s roles in the '
      "person's words, any other as sent, pictures from the web alone", () {
    final cast = castOf([
      Actor(name: ' Mara Sol ', role: 'Main', roleIsEnum: true),
      Actor(name: '  ', role: 'Main'),
      // The same word, which the extension itself wrote.
      Actor(name: 'Dev Kapoor', role: 'Main', image: 'file:///a.jpg'),
      Actor(name: 'Rhea Ng', role: 'Cameo', roleIsEnum: true),
      Actor(name: 'Mara Sol', role: ' ', image: ' https://img.test/m.jpg '),
      Actor(
        name: 'Ren',
        voiceActor: Actor(name: 'Aoi'),
      ),
      Actor(
        name: 'Theo',
        voiceActor: Actor(name: ' '),
      ),
    ], roleOf: (role) => role == 'Main' ? 'मुख्य' : null);
    expect(cast, const [
      CastPerson('Mara Sol', role: 'मुख्य'),
      CastPerson('Dev Kapoor', role: 'Main'),
      CastPerson('Rhea Ng', role: 'Cameo'),
      CastPerson('Mara Sol', picture: 'https://img.test/m.jpg'),
      CastPerson('Ren', voice: 'Aoi'),
      CastPerson('Theo'),
    ]);
    expect(castOf(null, roleOf: (_) => null), isEmpty);
  });

  test('what is like it: each address once, never the title itself, none '
      'without a name or an address, of any type, and opened with the title\'s '
      'own provider', () {
    final title = _like([
      _item('Itself', 'https://site.test/title/dune'),
      _item('One', 'https://site.test/1'),
      _item('One again', 'https://site.test/1'),
      _item(' ', 'https://site.test/2'),
      _item('Nowhere', ' '),
      _item('Two', 'https://site.test/3', type: MultimediaContentType.anime),
    ]);
    final (:target, view: _) = targetOf(title);
    final similar = similarTitlesOf(title, target);
    expect([for (final item in similar) item.title], ['One', 'Two']);
    expect(
      similar.first.target,
      const ProviderTitle(
        skyPlugin,
        'https://site.test/1',
        provider: 'films',
        name: 'One',
      ),
    );
    expect(similar.last.type, MultimediaContentType.anime);
  });

  test('the title itself is also left out by the address its page was opened '
      'with', () {
    final title = _like([
      _item('Itself', 'https://site.test/old'),
      _item('One', 'https://site.test/1'),
    ]);
    expect(
      similarTitlesOf(
        title,
        const ProviderTitle(skyPlugin, 'https://site.test/old'),
      ).map((item) => item.title),
      ['One'],
    );
  });

  test('twenty at most, counted after what is left out', () {
    final title = _like([
      for (var i = 0; i < 60; i++) ...[
        _item('Title $i', 'https://site.test/$i'),
        _item('', 'https://site.test/blank/$i'),
      ],
    ]);
    final similar = similarTitlesOf(title, targetOf(title).target);
    expect(similar, hasLength(20));
    expect(similar.last.title, 'Title 19');
  });

  test('a title that no provider sent has none', () {
    final film = stremioLoaded();
    final title = LoadedTitle(
      film.item.copyWith(
        recommendations: [_item('One', 'https://site.test/1')],
      ),
      film.origin,
    );
    expect(similarTitlesOf(title, targetOf(title).target), isEmpty);
    expect(similarTitlesOf(_like(null), targetOf(_like(null)).target), isEmpty);
  });
}
