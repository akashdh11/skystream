import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'dash_channel.dart';
import 'real_evening.dart';

// A channel in parts on a real mpv with our patch, in real time.
void main() {
  group('on a real mpv, a channel in parts', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_channel');
      await makeFilms(films.path);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// The newest six parts of two seconds each. Four in the middle can be an
    /// advertisement, on a clock of its own.
    String listAt(double second, {bool hasAd = true}) {
      final newest = second ~/ 2 + 6;
      final first = newest - 5;
      const from = 16;
      const to = 20;
      final cuts = [if (hasAd) from, if (hasAd) to];
      final gone = cuts.where((cut) => cut < first).length;
      return [
        '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
        '#EXT-X-MEDIA-SEQUENCE:$first\n#EXT-X-DISCONTINUITY-SEQUENCE:$gone',
        for (var i = first; i <= newest; i++) ...[
          if (cuts.contains(i)) '#EXT-X-DISCONTINUITY',
          '#EXTINF:2.0,',
          hasAd && i >= from && i < to ? 'hls/${i - from}.ts' : 'later/$i.ts',
        ],
        '',
      ].join('\n');
    }

    Future<void> watch({
      required String Function(double second) list,
      required int seconds,
    }) async {
      final it = await evening(films);
      final time = Stopwatch()..start();
      it.server.writes['/live.m3u8'] = () =>
          list(time.elapsedMilliseconds / 1000);
      await it.open('/live.m3u8', isLive: true);
      await it.until('it plays', () => it.engine.current.clock.playing);
      // This opens it again.
      await it.engine.seekToLiveEdge();
      await it.until(
        'it goes on',
        () => time.elapsed.inSeconds > seconds || it.isOver,
        atMost: seconds + 5,
      );
      await it.until('it plays', () => it.engine.current.clock.playing);
      expect(it.isOver, isFalse, reason: '$it');
      expect(it.told.every((it) => it.recoverable), isTrue, reason: '$it');
    }

    test(
      'is not over behind an advertisement',
      timeout: inRealTime,
      () => watch(list: listAt, seconds: 42),
    );

    test(
      'is not over when its list is a web page for ten seconds',
      timeout: inRealTime,
      () => watch(
        list: (second) => second > 8 && second < 18
            ? '<html>Sign in</html>'
            : listAt(second, hasAd: false),
        seconds: 30,
      ),
    );

    test('goes to its edge through what is loaded', () async {
      final it = await evening(films);
      final time = Stopwatch()..start();
      // Its newest twenty parts.
      it.server.writes['/live.m3u8'] = () {
        final newest = time.elapsedMilliseconds ~/ 2000 + 20;
        return [
          '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2',
          '#EXT-X-MEDIA-SEQUENCE:${newest - 19}',
          for (var i = newest - 19; i <= newest; i++)
            '#EXTINF:2.0,\nlater/$i.ts',
          '',
        ].join('\n');
      };
      await it.open('/live.m3u8', isLive: true);
      await it.until('it plays', () => it.engine.current.clock.playing);
      await Future<void>.delayed(const Duration(seconds: 17));
      await it.engine.seekTo(
        it.engine.current.clock.now - const Duration(seconds: 12),
      );
      await it.until('it plays there', () => it.engine.current.clock.playing);
      expect(it.engine.current.atLiveEdge, isFalse, reason: '$it');
      await Future<void>.delayed(const Duration(seconds: 1));

      it.server.asked.clear();
      final before = it.position;
      final wait = Stopwatch()..start();
      await it.engine.seekToLiveEdge();
      await it.until('it plays', () => it.engine.current.clock.playing);
      expect(wait.elapsedMilliseconds, lessThan(1000), reason: '$it');
      expect(it.position, greaterThan(before + 8));
      expect(it.engine.current.atLiveEdge, isTrue);
      final parts = [...it.server.asked.where((path) => path.endsWith('.ts'))];
      expect(parts.length, lessThan(2), reason: '$parts');
      final place = it.position;
      await Future<void>.delayed(const Duration(seconds: 8));
      expect(it.position, closeTo(place + 8, 1));
      expect(it.told, isEmpty, reason: '$it');
    });

    // mpv counts its time from zero again then.
    test('takes a seek right behind the way to its edge', () async {
      final it = await evening(films);
      final time = Stopwatch()..start();
      it.server.writes['/live.m3u8'] = () =>
          listAt(time.elapsedMilliseconds / 1000, hasAd: false);
      await it.open('/live.m3u8', isLive: true);
      await it.until('it plays', () => it.engine.current.clock.playing);
      await Future<void>.delayed(const Duration(seconds: 12));
      final before = it.position;
      it.engine.seekToLiveEdge().ignore();
      it.engine.seekTo(it.engine.current.clock.now).ignore();
      await it.until('it plays there', () {
        final now = it.engine.current;
        return now.state == PlaybackState.ready && now.clock.playing;
      }, atMost: 5);
      // It can begin with the part before that place.
      expect(it.position, inInclusiveRange(before - 3, before + 8));
      final place = it.position;
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(it.position, closeTo(place + 3, 1));
      expect(it.told, isEmpty, reason: '$it');
    });

    // Opened again it would begin at its first part, hours ago.
    test('that has ended by now is over', timeout: inRealTime, () async {
      for (var round = 0; round < 3; round++) {
        await Future.wait([
          for (var i = 0; i < 5; i++)
            () async {
              final it = await evening(films);
              final time = Stopwatch()..start();
              var hasEnded = false;
              it.server.writes['/live.m3u8'] = () {
                final newest = hasEnded
                    ? 55
                    : time.elapsedMilliseconds ~/ 2000 + 6;
                final first = hasEnded ? 0 : newest - 5;
                return [
                  '#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:2',
                  '#EXT-X-MEDIA-SEQUENCE:$first',
                  '#EXT-X-MAP:URI="mp4/init.mp4"',
                  for (var i = first; i <= newest; i++)
                    '#EXTINF:2.0,\nmp4/$i.m4s',
                  if (hasEnded) '#EXT-X-ENDLIST',
                  '',
                ].join('\n');
              };
              await it.open('/live.m3u8', isLive: true);
              await it.until('it plays', () => it.engine.current.clock.playing);
              await Future<void>.delayed(Duration(milliseconds: 1200 + 37 * i));
              hasEnded = true;
              await it.engine.seekToLiveEdge();
              await it.until('it is over', () => it.isOver, atMost: 8);
              expect(it.engine.current.state, PlaybackState.ended);
              expect(it.told, isEmpty, reason: '$it');
              await it.end();
            }(),
        ]);
      }
    });
  });

  // With our FFmpeg (ffmpeg-dash-live-start.patch).
  group('on a real mpv, a live DASH channel', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_dash');
      await Future.wait([
        DashChannel.make(films.path, 'even'),
        DashChannel.make(films.path, 'short', video: 2, audio: 2),
        DashChannel.make(films.path, 'uneven', video: 2, audio: 5),
        DashChannel.make(films.path, 'sounds', video: 2, second: 2),
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// Opens a channel, and answers when it plays.
    Future<(Evening, DashChannel)> open(
      String folder,
      Names names, {
      Names? subtitles,
      bool picksSubtitles = true,
      Duration? start,
      bool? isLive = true,
      int? delay,
      int window = 24,
      int ahead = 0,
      int before = 41,
      bool Function(Kind kind, int part)? loses,
    }) async {
      final it = await evening(films);
      final channel = DashChannel(
        it.server,
        folder,
        names: names,
        subtitles: subtitles,
        delay: delay,
        window: window,
        ahead: ahead,
        before: before,
      );
      if (loses != null) channel.loses = loses;
      await it.open(
        '/$folder/live.mpd',
        start: start,
        isLive: isLive,
        preferences: TrackPreferences(
          subtitleLanguages: [if (subtitles != null && picksSubtitles) 'en'],
        ),
      );
      await it.until(
        '${names.name} plays',
        () => it.engine.current.clock.playing,
        atMost: 20,
      );
      return (it, channel);
    }

    /// The sound begins with the picture, or up to [later] seconds after it when
    /// its parts are so different. It never begins before it: there would be sound
    /// without a picture after a leap.
    void together(DashChannel channel, {double later = 0.5}) {
      final picture = channel.began[Kind.video]!.at;
      expect(
        channel.began[Kind.audio]!.at,
        inInclusiveRange(picture - 0.5, picture + later),
      );
    }

    /// Plays on for [seconds]: nothing stands, and nothing is left out.
    Future<void> playsOn(Evening it, DashChannel channel, int seconds) async {
      final before = it.position;
      it.states.clear();
      await Future<void>.delayed(Duration(seconds: seconds));
      final reason =
          '${channel.names.name}, ${channel.asked}, '
          '${channel.lacking}, $it';
      expect(it.position, closeTo(before + seconds, 1), reason: reason);
      expect(it.states, everyElement(PlaybackState.ready), reason: reason);
      expect(it.told, isEmpty, reason: reason);
      expect(channel.lacking, isEmpty, reason: reason);
      expect(await it.offSync(), lessThan(0.2), reason: reason);
      for (final asked in channel.asked.values) {
        expect(asked, [
          for (var i = 0; i < asked.length; i++) asked.first + i,
        ], reason: reason);
      }
    }

    test(
      'begins three parts before its end, however they are named',
      timeout: inRealTime,
      () => Future.wait([
        for (final folder in ['even', 'short'])
          for (final names in Names.values)
            () async {
              final (it, channel) = await open(folder, names);
              final three = folder == 'even' ? 12 : 6;
              // One more when the third of the sound begins a moment before the
              // picture's, or when the last has only just ended.
              expect(
                channel.began[Kind.video]!.beforeEnd,
                inInclusiveRange(three - 0.1, three * 4 / 3 + 0.1),
              );
              together(channel);
              await playsOn(it, channel, 20);
            }(),
      ]),
    );

    // The app names zero for all that nobody has called a channel.
    test('and also where it is to begin at zero', () async {
      final (it, channel) = await open(
        'short',
        Names.values.first,
        start: Duration.zero,
        isLive: null,
      );
      expect(channel.began[Kind.video]!.beforeEnd, inInclusiveRange(5.9, 8.1));
      together(channel);
      await it.until('it is live', () => it.engine.current.isLive, atMost: 3);
      await playsOn(it, channel, 5);
    });

    test(
      'begins where its manifest says, and never nearer to the end',
      timeout: inRealTime,
      () => Future.wait([
        for (final names in Names.values)
          for (final (delay, from) in [(17, 20), (4, 12)])
            () async {
              final (it, channel) = await open('even', names, delay: delay);
              // With the whole part that is played then. By the clock the end is
              // up to one part further, or the last one doesn't count yet.
              final off = names == Names.clock ? 4.1 : 0.1;
              expect(
                channel.began[Kind.video]!.beforeEnd,
                inInclusiveRange(from - off, from + off),
              );
              together(channel);
              await playsOn(it, channel, 12);
            }(),
      ]),
    );

    test(
      'begins with sound and picture together, whatever their parts are',
      timeout: inRealTime,
      () => Future.wait([
        for (final names in Names.values)
          () async {
            final (it, channel) = await open('uneven', names);
            expect(
              channel.began[Kind.audio]!.beforeEnd,
              inInclusiveRange(14.9, 20.1),
            );
            together(channel, later: 2);
            await playsOn(it, channel, 20);
          }(),
      ]),
    );

    // By the clock a player asks for parts that the server doesn't have yet.
    test(
      'plays although the clock is ahead of the server\'s',
      timeout: inRealTime,
      () => Future.wait([
        for (final folder in ['even', 'short'])
          for (final ahead in [3, 8, 60])
            () async {
              final what = '$folder, $ahead s ahead';
              final (it, channel) = await open(
                folder,
                Names.clock,
                ahead: ahead,
              );
              together(channel);
              final before = it.position;
              await Future<void>.delayed(const Duration(seconds: 25));
              final reason = '$what: ${channel.given}, ${channel.lacking}, $it';
              // The first part can be there and the next one late: it may stand
              // once, before it has something in hand.
              expect(it.stoodFor, lessThan(1.5), reason: reason);
              expect(
                it.position,
                closeTo(before + 25 - it.stoodFor, 1),
                reason: reason,
              );
              expect(it.told, isEmpty, reason: reason);
              expect(
                channel.lacking.length,
                lessThan(ahead > 8 ? 11 : 8),
                reason: reason,
              );
            }(),
      ]),
    );

    test(
      'waits for an encoder that stands still, and goes on where it was',
      timeout: inRealTime,
      () => Future.wait([
        for (final folder in ['even', 'short'])
          for (final names in Names.values)
            () async {
              final what = '$folder, ${names.name}';
              final (it, channel) = await open(folder, names);
              await Future<void>.delayed(const Duration(seconds: 3));
              channel.standStill(15);
              await Future<void>.delayed(const Duration(seconds: 17));
              await it.until(
                '$what plays again',
                () => it.engine.current.clock.playing,
                atMost: 15,
              );
              final before = it.position;
              await Future<void>.delayed(const Duration(seconds: 10));
              final reason = '$what: ${channel.given}, ${channel.lacking}, $it';
              expect(it.told, isEmpty, reason: reason);
              expect(
                it.position,
                inInclusiveRange(before + 8, before + 12),
                reason: reason,
              );
              expect(channel.skipped(Kind.video), isEmpty, reason: reason);
              expect(channel.skipped(Kind.audio), isEmpty, reason: reason);
              // Each part a few times, and none of those that are far off.
              expect(channel.lacking.length, lessThan(40), reason: reason);
            }(),
      ]),
    );

    // One that counts its parts, as ffmpeg's does: it is behind the clock then.
    test(
      'goes on where it was when an encoder stood still and stays behind',
      timeout: inRealTime,
      () => Future.wait([
        for (final folder in ['even', 'short'])
          () async {
            final (it, channel) = await open(folder, Names.clock);
            await Future<void>.delayed(const Duration(seconds: 3));
            channel.standStill(15, staysBehind: true);
            await Future<void>.delayed(const Duration(seconds: 17));
            await it.until(
              '$folder plays again',
              () => it.engine.current.clock.playing,
              atMost: 10,
            );
            final before = it.position;
            await Future<void>.delayed(const Duration(seconds: 20));
            final reason = '$folder: ${channel.given}, ${channel.lacking}, $it';
            expect(it.told, isEmpty, reason: reason);
            // It has nothing in hand, and may stand once more for a moment.
            expect(
              it.position,
              inInclusiveRange(before + 16, before + 21),
              reason: reason,
            );
            expect(channel.skipped(Kind.video), isEmpty, reason: reason);
            expect(channel.skipped(Kind.audio), isEmpty, reason: reason);
          }(),
      ]),
    );

    // The packager lost it, or the encoder began anew and numbers by the clock.
    test(
      'leaps over parts that never come, with sound and picture together',
      timeout: inRealTime,
      () => Future.wait([
        for (final folder in ['even', 'short'])
          for (final (kinds, many) in [
            ([Kind.video], 1),
            ([Kind.audio], 1),
            ([Kind.video, Kind.audio], 1),
            if (folder == 'short') ([Kind.video, Kind.audio], 3),
          ])
            () async {
              final what = '$folder, $many of $kinds';
              final (it, channel) = await open(folder, Names.clock);
              await Future<void>.delayed(const Duration(seconds: 3));
              final first = channel.given[Kind.video]!.last + 2;
              channel.loses = (kind, part) =>
                  kinds.contains(kind) && part >= first && part < first + many;
              final before = it.position;
              await Future<void>.delayed(const Duration(seconds: 25));
              final reason = '$what: ${channel.given}, ${channel.lacking}, $it';
              final length = folder == 'even' ? 4 : 2;
              final lost = [for (var i = 0; i < many; i++) first + i];
              expect(it.told, isEmpty, reason: reason);
              // The picture is read first, and may have what the sound lacks.
              final hasPicture = !kinds.contains(Kind.video);
              expect(
                channel.skipped(Kind.video),
                hasPicture ? anyOf(isEmpty, lost) : lost,
                reason: reason,
              );
              expect(channel.skipped(Kind.audio), lost, reason: reason);
              expect(channel.lacking.length, lessThan(12), reason: reason);
              expect(it.engine.current.clock.playing, isTrue, reason: reason);
              // More than it has in hand: it stands until the next is there. mpv
              // begins anew behind five seconds, and its clock from zero.
              if (many > 1) return;
              expect(it.stoodFor, lessThan(1.5), reason: reason);
              expect(
                it.position,
                inInclusiveRange(before + 23, before + 26 + length),
                reason: reason,
              );
              // Behind a hole in the sound alone the picture goes through it, and
              // mpv makes that good little by little.
              for (var i = 0; i < 45 && await it.offSync() > 0.2; i++) {
                await Future<void>.delayed(const Duration(seconds: 1));
              }
              expect(await it.offSync(), lessThan(0.2), reason: '$what: $it');
            }(),
      ]),
    );

    // The film stands all the same: mpv waits for the sound until its queue is
    // full of pictures.
    test(
      'reads on in its picture when its sound ends for good',
      timeout: inRealTime,
      () async {
        final (it, channel) = await open('short', Names.clock);
        await Future<void>.delayed(const Duration(seconds: 3));
        final last = channel.given[Kind.audio]!.last;
        channel.loses = (kind, part) => kind == Kind.audio && part > last;
        await Future<void>.delayed(const Duration(seconds: 40));
        final asked = channel.asked[Kind.audio]!.length;
        final before = channel.given[Kind.video]!.length;
        await Future<void>.delayed(const Duration(seconds: 10));
        final reason = '${channel.given}, ${channel.lacking}, $it';
        expect(channel.asked[Kind.audio], hasLength(asked), reason: reason);
        final pictures = channel.given[Kind.video]!.skip(before);
        expect(pictures, hasLength(inInclusiveRange(4, 6)), reason: reason);
        expect(pictures.last - pictures.first, pictures.length - 1);
        // The engine tells of the refusals while it stands.
        expect(it.told.every((it) => it.recoverable), isTrue, reason: reason);
      },
    );

    test(
      'plays although the clock is slower than what its server keeps',
      timeout: inRealTime,
      () => Future.wait([
        for (final folder in ['even', 'short'])
          () async {
            final (it, channel) = await open(
              folder,
              Names.clock,
              window: 30,
              ahead: -60,
              before: 101,
            );
            together(channel);
            final before = it.position;
            await Future<void>.delayed(const Duration(seconds: 20));
            final reason = '$folder: ${channel.given}, ${channel.lacking}, $it';
            expect(it.position, closeTo(before + 20, 1), reason: reason);
            expect(it.stoodFor, lessThan(1.5), reason: reason);
            expect(it.told, isEmpty, reason: reason);
            expect(channel.skipped(Kind.video), isEmpty, reason: reason);
            expect(channel.skipped(Kind.audio), isEmpty, reason: reason);
          }(),
      ]),
    );

    // Sound and picture come from the same server, one part after the other.
    test(
      'stands for no subtitles, whether they come, end, or never come',
      timeout: inRealTime,
      () => Future.wait([
        for (final names in [Names.clock, Names.list])
          for (final comes in ['all', 'some', if (names == Names.clock) 'none'])
            () async {
              final what = 'subtitles by ${names.name}, $comes come';
              final (it, channel) = await open(
                'short',
                Names.clock,
                subtitles: names,
                loses: (kind, _) => comes == 'none' && kind == Kind.text,
              );
              final text = it.engine.tracks.where(
                (track) => track.ref.type == TrackType.text && track.selected,
              );
              expect(text, hasLength(comes == 'none' ? 0 : 1), reason: what);
              await Future<void>.delayed(const Duration(seconds: 3));
              if (comes == 'some') {
                channel.loses = (kind, _) => kind == Kind.text;
              }
              final before = it.position;
              it.states.clear();
              await Future<void>.delayed(const Duration(seconds: 25));
              final reason = '$what: ${channel.given}, ${channel.lacking}, $it';
              expect(it.position, closeTo(before + 25, 1), reason: reason);
              expect(
                it.states,
                everyElement(PlaybackState.ready),
                reason: reason,
              );
              expect(it.told, isEmpty, reason: reason);
              expect(channel.skipped(Kind.video), isEmpty, reason: reason);
              expect(channel.skipped(Kind.audio), isEmpty, reason: reason);
              if (comes == 'none') return;
              expect(channel.given[Kind.text], isNotEmpty, reason: reason);
              if (names == Names.clock && comes == 'all') {
                expect(channel.skipped(Kind.text), isEmpty, reason: reason);
                final shown = await it.client.getProperty('sub-text');
                expect(shown, startsWith('Line '), reason: reason);
              }
            }(),
      ]),
    );

    // mpv empties its queue for a seek, and FFmpeg has none in a live stream.
    test(
      'shows subtitles that are switched on in the middle, without a leap',
      timeout: inRealTime,
      () => Future.wait([
        // In a long window the parts since the beginning are all there still.
        for (final (folder, window, after) in [
          ('even', 24, 3),
          ('short', 24, 3),
          ('short', 120, 9),
        ])
          () async {
            final (it, channel) = await open(
              folder,
              Names.clock,
              subtitles: Names.clock,
              picksSubtitles: false,
              window: window,
            );
            await Future<void>.delayed(Duration(seconds: after));
            final text = it.engine.tracks.firstWhere(
              (track) => track.ref.type == TrackType.text,
            );
            expect(text.selected, isFalse);
            final before = it.position;
            final picture = channel.given[Kind.video]!.last;
            final had = channel.given[Kind.text]!.length;
            await it.engine.selectTrack(text.ref);
            await Future<void>.delayed(const Duration(seconds: 15));
            final reason =
                '$folder, $window s: ${channel.given}, '
                '${channel.lacking}, $it';
            final first = channel.given[Kind.text]!.skip(had).firstOrNull;
            expect(first, greaterThanOrEqualTo(picture), reason: reason);
            expect(it.position, closeTo(before + 15, 1), reason: reason);
            expect(it.stoodFor, lessThan(1), reason: reason);
            expect(it.leaps, isEmpty, reason: reason);
            expect(it.told, isEmpty, reason: reason);
            final shown = await it.client.getProperty('sub-text');
            expect(shown, startsWith('Line '), reason: reason);
          }(),
      ]),
    );

    // By the clock the numbers of the two have nothing to do with each other.
    test(
      'switches to a sound with parts of another length, and back',
      timeout: inRealTime,
      () async {
        final (it, channel) = await open('sounds', Names.clock);
        final sounds = [
          for (final track in it.engine.tracks)
            if (track.ref.type == TrackType.audio) track,
        ];
        expect(sounds, hasLength(2));
        await Future<void>.delayed(const Duration(seconds: 3));
        final before = it.position;
        for (final (kind, sound) in [
          (Kind.second, sounds.last),
          (Kind.audio, sounds.first),
        ]) {
          final picture = channel.begin(
            Kind.video,
            channel.given[Kind.video]!.last,
          );
          final had = channel.given[kind]!.length;
          await it.engine.selectTrack(sound.ref);
          await Future<void>.delayed(const Duration(seconds: 8));
          final reason =
              '${kind.name}: ${channel.given}, ${channel.lacking}, $it';
          final first = channel.given[kind]!.skip(had).firstOrNull;
          expect(first, isNotNull, reason: reason);
          // The part that is heard with that picture, or with the next one.
          expect(
            channel.begin(kind, first!),
            inInclusiveRange(picture - 4, picture + 2.1),
            reason: reason,
          );
          expect(await it.offSync(), lessThan(0.2), reason: reason);
        }
        final reason = '${channel.given}, ${channel.lacking}, $it';
        expect(it.position, closeTo(before + 16, 1), reason: reason);
        expect(it.stoodFor, lessThan(1), reason: reason);
        expect(it.told, isEmpty, reason: reason);
        expect(channel.skipped(Kind.video), isEmpty, reason: reason);
        expect(channel.lacking, isEmpty, reason: reason);
      },
    );

    test(
      'goes on with what it has when its manifest lacks a sound for a while',
      timeout: inRealTime,
      () => Future.wait([
        for (final names in [Names.list, Names.timeline])
          () async {
            final (it, channel) = await open('sounds', names);
            await Future<void>.delayed(const Duration(seconds: 3));
            final before = it.position;
            final asked = it.server.asked.length;
            channel.lacksSecond = true;
            await Future<void>.delayed(const Duration(seconds: 6));
            channel.lacksSecond = false;
            final requests = it.server.asked.length - asked;
            await Future<void>.delayed(const Duration(seconds: 10));
            final reason =
                '${names.name}, $requests requests: ${channel.given}, '
                '${channel.lacking}, $it';
            expect(it.position, closeTo(before + 16, 1), reason: reason);
            expect(it.stoodFor, lessThan(1), reason: reason);
            expect(it.told, isEmpty, reason: reason);
            expect(channel.skipped(Kind.video), isEmpty, reason: reason);
            expect(channel.skipped(Kind.audio), isEmpty, reason: reason);
            expect(requests, lessThan(20), reason: reason);
          }(),
      ]),
    );

    test(
      'is over soon after its last part when its manifest says so',
      timeout: inRealTime,
      () => Future.wait([
        for (final names in [Names.list, Names.timeline])
          () async {
            final (it, channel) = await open('short', names);
            await Future<void>.delayed(const Duration(seconds: 3));
            channel.end();
            final asked = it.server.asked.length;
            // It is three or four parts of two seconds behind the end.
            await it.until(
              '${names.name} is over',
              () => it.isOver,
              atMost: 13,
            );
            final requests = it.server.asked.length - asked;
            final reason =
                '${names.name}, $requests requests: ${channel.given}, '
                '${channel.lacking}, $it';
            expect(it.engine.current.state, PlaybackState.ended);
            expect(it.told, isEmpty, reason: reason);
            expect(channel.lacking, isEmpty, reason: reason);
            expect(requests, lessThan(20), reason: reason);
          }(),
      ]),
    );

    test(
      'goes back in what it has kept when it is over',
      timeout: inRealTime,
      () => Future.wait([
        for (final names in Names.values)
          () async {
            final (it, channel) = await open('short', names);
            await Future<void>.delayed(const Duration(seconds: 10));
            channel.end();
            await Future<void>.delayed(const Duration(seconds: 2));
            for (final back in [5, 60]) {
              final place = it.position - back;
              await it.engine.seekTo(
                Duration(milliseconds: (place * 1000).round()),
              );
              await Future<void>.delayed(const Duration(seconds: 2));
              final reason = '${names.name}, $back s back to $place: $it';
              final now = it.engine.current;
              expect(now.state, PlaybackState.ready, reason: reason);
              expect(now.clock.playing, isTrue, reason: reason);
              // The oldest it has kept is a few seconds behind its beginning.
              final least = place < 0 ? 1 : place + 1;
              expect(
                it.position,
                inInclusiveRange(least, least + 6),
                reason: reason,
              );
              expect(it.told, isEmpty, reason: reason);
            }
          }(),
      ]),
    );

    test(
      'a manifest with a delay and a past without end opens and closes soon',
      timeout: inRealTime,
      () async {
        for (final timeline in [false, true]) {
          final it = await evening(films, status: 404, refuses: (_) => true);
          it.server.writes['/old/live.mpd'] = () => _endless(timeline);
          await it.open('/old/live.mpd', isLive: true);
          await Future<void>.delayed(const Duration(seconds: 1));
          final clock = Stopwatch()..start();
          await it.end();
          expect(
            clock.elapsedMilliseconds,
            lessThan(1500),
            reason: '${timeline ? 'timeline' : 'clock'}: ${it.log}',
          );
        }
      },
    );

    // Nothing here can go down to a smaller quality, so it has to stand.
    test(
      'over a line too slow for it leaps with sound and picture together',
      timeout: inRealTime,
      () => Future.wait([
        for (final (folder, names) in [
          ('even', Names.timeline),
          ('even', Names.list),
          ('uneven', Names.timeline),
        ])
          () async {
            final (it, channel) = await open(folder, names);
            it.server.rate = 2000000;
            // A list is only fetched anew when it is played to its end.
            final seconds = names == Names.list ? 100 : 60;
            await Future<void>.delayed(Duration(seconds: seconds));
            it.server.rate = null;
            await it.until(
              '$folder, ${names.name} plays again',
              () => it.engine.current.clock.playing,
            );
            // mpv begins anew behind a leap of the sound, may lose the pictures
            // up to the next part by it, and makes that good little by little.
            for (var i = 0; i < 45 && await it.offSync() > 0.2; i++) {
              await Future<void>.delayed(const Duration(seconds: 1));
            }
            final reason =
                '$folder, ${names.name}: ${channel.asked}, '
                '${channel.landed}, $it';
            expect(it.isOver, isFalse, reason: reason);
            expect(await it.offSync(), lessThan(0.2), reason: reason);
            final pictures = channel.leaps(Kind.video);
            final sounds = channel.leaps(Kind.audio);
            expect(pictures, isNotEmpty, reason: reason);
            if (folder == 'uneven') return;
            // Three parts before the end again, not to the oldest there is.
            expect(
              channel.landed[Kind.video],
              everyElement(inInclusiveRange(11.9, 16.1)),
              reason: reason,
            );
            expect(sounds, hasLength(pictures.length), reason: reason);
            for (final (i, picture) in pictures.indexed) {
              expect(sounds[i], closeTo(picture, 0.5), reason: reason);
            }
          }(),
      ]),
    );
  });
}

/// A channel since 1970, with parts of a second, that wants to be followed from
/// its beginning.
String _endless(bool timeline) {
  final how = timeline
      ? '<SegmentTemplate timescale="1" startNumber="1" initialization="i.mp4" '
            r'media="$Number$.m4s"><SegmentTimeline>'
            '<S t="0" d="1" r="399999"/></SegmentTimeline></SegmentTemplate>'
      : '<SegmentTemplate timescale="1" duration="1" startNumber="1" '
            r'initialization="i.mp4" media="$Number$.m4s"/>';
  return '<?xml version="1.0"?>\n'
      '<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="dynamic" '
      'profiles="urn:mpeg:dash:profile:isoff-live:2011" '
      'availabilityStartTime="1970-01-01T00:00:00Z" '
      'minimumUpdatePeriod="PT2S" minBufferTime="PT2S" '
      'suggestedPresentationDelay="PT4000000000S">'
      '<Period id="0" start="PT0S"><AdaptationSet contentType="video" '
      'mimeType="video/mp4"><Representation id="v" bandwidth="3000000" '
      'codecs="avc1.42c015" width="480" height="270">'
      '$how</Representation></AdaptationSet></Period></MPD>';
}
