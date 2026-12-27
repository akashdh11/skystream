// What the player asks over a film, and when: which of its questions goes
// first, in which words, and what a press leads to.
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/playback_progress.dart';
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const _length = Duration(minutes: 50);
final _l10n = lookupAppLocalizations(const Locale('en'));
final _series = MultimediaItem(title: 'Hollow Peak', url: 'u', posterUrl: '');
final _third = Episode(name: 'Whiteout', url: 'e3', season: 1, episode: 3);
final _fourth = Episode(
  name: 'The Hollow',
  url: 'e4',
  season: 1,
  episode: 4,
  runtime: 48,
  rating: 8.14,
  description: ' They go down. ',
  posterUrl: 'https://a.test/4.jpg',
);
final _intro = SkipSegment(startTime: 60, endTime: 160, type: SkipType.intro);
final _outro = SkipSegment(
  startTime: 2700,
  endTime: 2800,
  type: SkipType.outro,
);

PlayerViewState _view({
  PlayerStage stage = PlayerStage.playing,
  bool pictureUp = true,
  bool inPip = false,
  bool pipBeside = false,
  bool isLive = false,
  bool signInWanted = false,
  Episode? upNext,
  int upNextPasses = 0,
  EndedKind? ended,
  ResumePoint? resumeHint,
  ResumePoint? otherPlace,
  String? torrentFileLabel,
  Episode? episode,
  List<SkipSegment>? skipSegments,
}) => PlayerViewState(
  item: _series,
  capabilities: PlayerCapabilities.resolve(
    platform: TargetPlatform.android,
    form: PlayerFormFactor.phone,
    obeysOrientationRequests: true,
  ),
  stage: stage,
  pictureUp: pictureUp,
  inPip: inPip,
  pipBeside: pipBeside,
  isLive: isLive,
  signInWanted: signInWanted,
  upNext: upNext,
  upNextPasses: upNextPasses,
  ended: ended,
  resumeHint: resumeHint,
  otherPlace: otherPlace,
  torrentFileLabel: torrentFileLabel,
  episode: episode ?? _third,
  skipSegments: skipSegments ?? [_intro, _outro],
);

PlaybackValue _at(int seconds, {bool seekable = true}) => PlaybackValue(
  position: Duration(seconds: seconds),
  duration: _length,
  seekable: seekable,
);

PlayerPrompt? _of(
  PlayerViewState view, {
  int at = 0,
  bool seekable = true,
  Episode? next,
  bool covered = false,
  bool playsNext = true,
}) => PlayerPrompt.of(
  view,
  _at(at, seekable: seekable),
  l10n: _l10n,
  next: next,
  covered: covered,
  playsNext: playsNext,
);

void main() {
  group('one at a time', () {
    test('the end goes before the next episode, and that before a skip', () {
      final all = _view(upNext: _fourth, ended: EndedKind.finished);
      expect(_of(all, at: 2750, next: _fourth), isA<EndedPrompt>());
      expect(
        _of(_view(upNext: _fourth), at: 2750, next: _fourth),
        isA<UpNextPrompt>(),
      );
      expect(_of(_view(), at: 2750, next: _fourth), isA<SkipPrompt>());
      expect(_of(_view(), at: 1000, next: _fourth), isNull);
    });

    test('the sign-in of the Wi-Fi goes before all but the end', () {
      final waits = _view(signInWanted: true, upNext: _fourth);
      expect(
        _of(waits, at: 2750, next: _fourth),
        SignInPrompt(_l10n.wifiSignInOpen),
      );
      expect(
        _of(_view(signInWanted: true, isLive: true), seekable: false),
        isA<SignInPrompt>(),
        reason: 'a channel waits for it too',
      );
      expect(_of(waits, covered: true), isNull);
      expect(
        _of(_view(signInWanted: true, ended: EndedKind.finished)),
        isA<EndedPrompt>(),
      );
    });

    test('the page beside a small window asks as any other', () {
      final beside = _view(upNext: _fourth, inPip: true, pipBeside: true);
      expect(_of(beside, at: 70, next: _fourth), isNotNull);
      const from = ResumePoint(
        position: Duration(minutes: 31),
        total: Duration(minutes: 90),
      );
      expect(
        PlaceHint.of(
          _view(resumeHint: from, inPip: true, pipBeside: true),
          l10n: _l10n,
        ),
        isNotNull,
      );
    });

    test('nothing is asked of somebody who can\'t answer', () {
      for (final view in [
        _view(upNext: _fourth, ended: EndedKind.finished, inPip: true),
        _view(upNext: _fourth, ended: EndedKind.finished, pictureUp: false),
        for (final stage in PlayerStage.values)
          if (stage != PlayerStage.playing)
            _view(upNext: _fourth, stage: stage),
      ]) {
        expect(_of(view, at: 70, next: _fourth), isNull, reason: '$view');
      }
      for (final view in [
        _view(),
        _view(upNext: _fourth),
        _view(ended: EndedKind.finished),
      ]) {
        expect(_of(view, at: 70, covered: true), isNull);
        expect(_of(view, at: 70), isNotNull);
      }
    });
  });

  group('the end', () {
    test('of a series, or of a film', () {
      expect(
        _of(_view(ended: EndedKind.finished), next: _fourth),
        const EndedPrompt(said: "You've finished Hollow Peak"),
      );
    });

    test('of an episode whose next one was declined', () {
      expect(
        _of(_view(ended: EndedKind.declinedNext), next: _fourth),
        const EndedPrompt(
          above: 'Hollow Peak',
          said: "You've finished Whiteout",
          next: 'Next S1 E4',
        ),
      );
    });

    test('in Arabic a title keeps its own direction in the sentence', () {
      const title = 'What If...?';
      final l10n = lookupAppLocalizations(const Locale('ar'));
      final prompt = PlayerPrompt.of(
        _view(ended: EndedKind.finished, torrentFileLabel: title),
        _at(70),
        l10n: l10n,
        next: null,
      );
      expect(
        prompt,
        EndedPrompt(
          above: 'Hollow Peak',
          said: l10n.playerFinished('\u2068$title\u2069'),
        ),
      );
    });

    test('a next one that is gone by then leaves the series finished', () {
      expect(
        _of(_view(ended: EndedKind.declinedNext)),
        const EndedPrompt(said: "You've finished Hollow Peak"),
      );
    });

    test('of the last episode listed, of a series that goes on', () {
      expect(
        _of(_view(ended: EndedKind.episodeFinished)),
        const EndedPrompt(
          above: 'Hollow Peak',
          said: "You've finished Whiteout",
        ),
      );
    });

    test('of a file picked out of a torrent, by that file\'s name', () {
      expect(
        _of(_view(ended: EndedKind.finished, torrentFileLabel: 'Making of')),
        const EndedPrompt(
          above: 'Hollow Peak',
          said: "You've finished Making of",
        ),
      );
    });
  });

  group('the next episode', () {
    test('with all that is known of it', () {
      expect(
        _of(_view(upNext: _fourth)),
        const UpNextPrompt(
          title: 'The Hollow',
          number: 'S1 E4',
          length: '48 min',
          rating: '8.1',
          about: 'They go down.',
          still: 'https://a.test/4.jpg',
        ),
      );
    });

    test('says how many filler episodes it passes', () {
      UpNextPrompt card(int passes) =>
          _of(_view(upNext: _fourth, upNextPasses: passes))! as UpNextPrompt;
      expect(card(0).passes, isNull);
      expect(card(1).passes, 'Skips 1 filler episode');
      expect(card(4).passes, 'Skips 4 filler episodes');
      expect(card(4), isNot(card(0)), reason: 'it is drawn anew');
      expect(card(4).spoken(_l10n), contains('Skips 4 filler episodes'));
    });

    test('with nothing but its number, which is said once', () {
      final bare = Episode(
        name: ' ',
        url: 'e4',
        season: 1,
        episode: 4,
        runtime: 0,
        rating: 0,
        description: '',
        posterUrl: ' ',
      );
      expect(_of(_view(upNext: bare)), const UpNextPrompt(title: 'S1 E4'));
      expect(
        _of(
          _view(
            upNext: Episode(name: '', url: 'e4', episode: 4),
          ),
        ),
        UpNextPrompt(title: _l10n.playerEpisodeNumber(4)),
      );
    });

    test('without a number that is only the place in the list', () {
      Episode placed(String name) => Episode(
        name: name,
        url: 'e4',
        season: 1,
        episode: 4,
        numberIsPlace: true,
      );
      expect(
        _of(_view(upNext: placed('The Hollow'))),
        const UpNextPrompt(title: 'The Hollow'),
      );
      // Where there is no name, it is all there is.
      expect(
        _of(_view(upNext: placed(''))),
        const UpNextPrompt(title: 'S1 E4'),
      );
    });

    test('doesn\'t start by itself for a viewer who has switched that off', () {
      PlayerPrompt? card({required bool playsNext}) =>
          _of(_view(upNext: _fourth), playsNext: playsNext);
      expect((card(playsNext: true)! as UpNextPrompt).counts, isTrue);
      expect((card(playsNext: false)! as UpNextPrompt).counts, isFalse);
    });
  });

  group('the answers', () {
    const next = UpNextPrompt(title: 'The Hollow', number: 'S1 E4');
    const over = EndedPrompt(said: "You've finished Hollow Peak");
    const declined = EndedPrompt(said: '', next: 'Next S1 E4');
    List<String> labels(PlayerPrompt prompt) => [
      for (final answer in prompt.answers) prompt.label(answer, _l10n),
    ];

    test('each say what they do, in the order they are read', () {
      expect(labels(next), [_l10n.playNow, 'Cancel']);
      expect(labels(over), ['Close', _l10n.startOver]);
      expect(labels(declined), ['Next S1 E4', 'Close', _l10n.startOver]);
      expect(_of(_view(skipSegments: [_intro]), at: 70)!.answers, isEmpty);
    });

    test('take the focus where nothing else needs the keys', () {
      for (final device in DeviceClass.values) {
        final tv = device == DeviceClass.tv;
        expect(next.takesFocus(device), tv, reason: '$device');
        expect(over.takesFocus(device), isTrue, reason: '$device');
      }
    });

    test('are for the same card while only more is known of it', () {
      const more = UpNextPrompt(
        title: 'The Hollow',
        number: 'S1 E4',
        length: '48 min',
      );
      const other = UpNextPrompt(title: 'The Way Down', number: 'S1 E5');
      expect(more.goesOnFrom(next), isTrue);
      expect(other.goesOnFrom(next), isFalse);
      expect(next.goesOnFrom(null), isFalse);
      expect(next.goesOnFrom(over), isFalse);
      expect(over.goesOnFrom(over), isTrue);
    });
  });

  group('a part to skip', () {
    SkipPrompt? skip(int at, {Episode? next, List<SkipSegment>? parts}) => _of(
      _view(skipSegments: parts),
      at: at,
      next: next,
    ) as SkipPrompt?;

    test('says which, and goes to its end', () {
      for (final (type, label) in [
        (SkipType.intro, _l10n.skipIntro),
        (SkipType.recap, _l10n.skipRecap),
        (SkipType.outro, _l10n.skipOutro),
        (SkipType.unknown, _l10n.skipOutro),
      ]) {
        final prompt = skip(
          100,
          parts: [SkipSegment(startTime: 90, endTime: 120.5, type: type)],
        )!;
        expect(prompt.said, label);
        expect(prompt.to, const Duration(milliseconds: 120500));
        expect(prompt.advances, isFalse);
      }
    });

    test('of a film in the making only once its end is there', () {
      PlayerPrompt? at(Duration? to) => PlayerPrompt.of(
        _view(skipSegments: [_intro]),
        PlaybackValue(
          position: const Duration(seconds: 70),
          seekable: true,
          stretch: to == null ? null : (from: Duration.zero, to: to),
        ),
        l10n: _l10n,
        next: null,
        covered: false,
        playsNext: true,
      );
      // Where nobody says what there is, it is worth a try.
      expect(at(null), isA<SkipPrompt>());
      expect(at(const Duration(seconds: 159)), isNull);
      expect(
        (at(const Duration(seconds: 160))! as SkipPrompt).to,
        const Duration(seconds: 160),
      );
    });

    test('is the same from its start to its end', () {
      expect(skip(59), isNull);
      expect({
        for (final at in const [60, 61, 65, 110, 155, 159]) skip(at)!,
      }, hasLength(1));
      expect(skip(160), isNull);
    });

    test('the credits lead to the next episode, where there is one', () {
      final prompt = skip(2750, next: _fourth)!;
      expect(prompt.said, 'Next episode');
      expect(prompt.advances, isTrue);
      // Beyond 95 % of the episode, so that it counts as watched.
      expect(prompt.to, const Duration(seconds: 2850));
    });

    test('credits that end beyond that line aren\'t cut short', () {
      final late = SkipSegment(
        startTime: 2700,
        endTime: 2990,
        type: SkipType.outro,
      );
      expect(
        skip(2750, next: _fourth, parts: [late])!.to,
        const Duration(seconds: 2990),
      );
    });

    test('the intro of an episode with a next one is still an intro', () {
      expect(skip(70, next: _fourth)!.advances, isFalse);
    });

    test('is not offered where the seek can\'t land', () {
      expect(_of(_view(), at: 70, seekable: false), isNull);
      expect(_of(_view(isLive: true), at: 70), isNull);
    });
  });

  group('starting over', () {
    const from = ResumePoint(
      position: Duration(minutes: 31, seconds: 4),
      total: _length,
    );

    test('says where the film goes on', () {
      expect(
        PlaceHint.of(_view(resumeHint: from), l10n: _l10n),
        const StartOverHint('Paused at 31:04'),
      );
      expect(PlaceHint.of(_view(), l10n: _l10n), isNull);
    });

    test('gives way to where another device was', () {
      const there = ResumePoint(
        position: Duration(minutes: 41, seconds: 12),
        total: _length,
      );
      for (final here in [null, from]) {
        final hint = PlaceHint.of(
          _view(resumeHint: here, otherPlace: there),
          l10n: _l10n,
        );
        expect(hint, isA<GoOnHint>());
        expect(hint!.said, 'Go on from 41:12');
        expect(
          (hint as GoOnHint).does,
          'Go on from 41:12, where you stopped on another device',
        );
      }
    });

    test('stands beside another question, but not over the end', () {
      final view = _view(resumeHint: from);
      expect(_of(view, at: 70), isA<SkipPrompt>());
      expect(PlaceHint.of(view, l10n: _l10n), isNotNull);
      expect(
        PlaceHint.of(
          _view(resumeHint: from, ended: EndedKind.finished),
          l10n: _l10n,
        ),
        isNull,
      );
    });

    test('isn\'t offered to somebody who can\'t answer', () {
      expect(
        PlaceHint.of(_view(resumeHint: from), l10n: _l10n, covered: true),
        isNull,
      );
      expect(
        PlaceHint.of(_view(resumeHint: from, inPip: true), l10n: _l10n),
        isNull,
      );
      expect(
        PlaceHint.of(_view(resumeHint: from, pictureUp: false), l10n: _l10n),
        isNull,
      );
    });
  });
}
