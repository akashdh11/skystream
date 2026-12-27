import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/features/player/application/torrent_question.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';

import '../../../core/services/fake_torr_server.dart';

const _pack =
    'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10&dn=Show';

/// A torrent of [count] videos, whose names say no episode.
List<Map<String, Object?>> _videos(int count) => [
  for (var i = 0; i < count; i++)
    {
      if (i > 0) 'id': i,
      'path': 'Show/Part ${String.fromCharCode(65 + i)}.mkv',
      'length': 700,
    },
];

Episode _episode(int number) => Episode(
  name: 'E$number',
  url: 'nimbus:$number',
  season: 1,
  episode: number,
);

void main() {
  late FakeTorrServer server;
  late TorrentService torrents;
  late TorrentQuestion question;

  /// How many files each question put before the viewer.
  late List<int> asked;

  setUp(() {
    server = FakeTorrServer()..files = _videos(10);
    torrents = TorrentService.forTesting(server);
    asked = [];
    question = TorrentQuestion();
    question.addListener(() {
      if (question.value.isNotEmpty) asked.add(question.value.length);
    });
  });

  /// Opens [link] as the player does. It [keeps] the answer unless that is
  /// something else than what it asked for.
  Future<String?> open({
    String link = _pack,
    Episode? episode,
    bool keeps = true,
  }) => http.runWithClient(
    () => torrents.getStreamUrl(
      link,
      choose: (videos) async {
        final file = await question.ask(
          [for (final video in videos) TorrentFile.of(video)],
          link: link,
          episode: episode,
        );
        if (file != null && keeps) {
          question.keep(file, link: link, episode: episode);
        }
        return file?.index;
      },
    ),
    () => server.client,
  );

  Future<void> untilAsked() async {
    for (var i = 0; i < 1000 && question.value.isEmpty; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(question.value, isNotEmpty, reason: '${server.log}');
  }

  test('ten videos ask once, and the one picked plays', () async {
    final url = open();
    await untilAsked();
    question.answer(3);
    expect(await url, endsWith('&index=3&play'));
    expect(question.value, isEmpty, reason: 'there is nothing left to ask');

    // Opened again, after a stall for example.
    expect(await open(), endsWith('&index=3&play'));
    expect(asked, [10]);
  });

  test('an answer that the player does not keep is asked for again', () async {
    final url = open(keeps: false);
    await untilAsked();
    question.answer(3);
    await url;
    unawaited(open());
    await untilAsked();
    expect(asked, [10, 10]);
    question.leave();
  });

  test('the first video can be picked', () async {
    final url = open();
    await untilAsked();
    question.answer(0);
    expect(await url, endsWith('&index=0&play'));
  });

  test('the next episode of the pack is asked about anew', () async {
    final first = open(episode: _episode(1));
    await untilAsked();
    question.answer(3);
    await first;

    final second = open(episode: _episode(2));
    await untilAsked();
    question.answer(4);
    expect(await second, endsWith('&index=4&play'));
    expect(asked, [10, 10]);
  });

  test('one video, a file named after the episode and a link with a file '
      'number ask nothing', () async {
    expect(await open(link: '$_pack&so=5'), endsWith('&index=5&play'));

    server.files = _videos(1);
    expect(await open(), endsWith('&index=0&play'));

    server.files = const [
      {'path': 'Show/S01E01.mkv', 'length': 700},
      {'id': 1, 'path': 'Show/S01E02.mkv', 'length': 700},
    ];
    expect(await open(episode: _episode(2)), endsWith('&index=1&play'));
    expect(asked, isEmpty);
  });

  test('leaving ends the wait, and the next open asks again', () async {
    final url = open();
    await untilAsked();
    question.leave();
    expect(await url, isNull);
    expect(question.value, isEmpty);

    final again = open();
    await untilAsked();
    question.answer(1);
    expect(await again, endsWith('&index=1&play'));
  });

  test('closing the player ends the wait', () async {
    final url = open();
    await untilAsked();
    question.dispose();
    expect(await url, isNull);
  });

  test('a closed player asks nothing more', () async {
    question.dispose();
    final files = [
      for (var i = 0; i < 2; i++) TorrentFile(index: i, name: 'Part $i.mkv'),
    ];
    expect(await question.ask(files, link: 'a'), isNull);
  });

  test('a file kept for an episode is not asked about', () async {
    const file = TorrentFile(index: 4, name: 'Part 5.mkv');
    question.keep(file, link: _pack, episode: _episode(2));
    expect(await open(episode: _episode(2)), endsWith('&index=4&play'));
    expect(asked, isEmpty);

    // Another episode of the pack is another question.
    final url = open(episode: _episode(3));
    await untilAsked();
    question.answer(5);
    expect(await url, endsWith('&index=5&play'));
  });

  test('another question ends the one before', () async {
    final files = [
      for (var i = 0; i < 2; i++) TorrentFile(index: i, name: 'Part $i.mkv'),
    ];
    final first = question.ask(files, link: 'a');
    final second = question.ask(files, link: 'b');
    expect(await first, isNull);
    question.answer(1);
    expect((await second)?.index, 1);
  });

  test(
    "a number that isn't there, and an answer to nothing, do nothing",
    () async {
      question.answer(3);
      final url = open();
      await untilAsked();
      question.answer(99);
      expect(question.value, hasLength(10));
      question.answer(2);
      expect(await url, endsWith('&index=2&play'));
    },
  );
}
