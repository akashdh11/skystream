// What the Audio tab shows, as values, and the steps of a delay.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/presentation/view_models/player_audio.dart';
import 'package:skystream/features/player/presentation/view_models/player_delay.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

TrackInfo _track(String id, String label) =>
    TrackInfo(ref: TrackRef(TrackType.audio, id), label: label);

PanelContent<AudioAsk> _content(AudioFacts facts, {bool television = false}) =>
    audioContent(facts, television: television, l10n: _l10n);

const _ms = Duration(milliseconds: 1);

void main() {
  test('the tick is where the engine says, and nowhere while it says '
      'nothing', () {
    final tracks = [
      const TrackInfo(ref: TrackRef.off(TrackType.audio), label: 'Disable'),
      _track('a', 'English'),
      _track('b', 'Hindi'),
    ];
    PanelContent<AudioAsk> on(String? active) =>
        _content(AudioFacts(tracks: tracks, active: active));
    expect(
      [for (final row in on(null).rows) row.id],
      ['track.English', 'track.Hindi'],
    );
    expect([for (final row in on('b').rows) row.isChosen], [false, true]);
    expect([for (final row in on(null).rows) row.isChosen], [false, false]);
    expect(on('b').rows.last.does, PickAudio(tracks[2]));
  });

  test('a track that is made again under another id keeps its row', () {
    List<String> ids(String first) => [
      for (final row in _content(
        AudioFacts(
          tracks: [
            _track('$first.1', 'English'),
            _track('$first.2', 'English'),
            _track('$first.3', 'Hindi'),
          ],
        ),
      ).rows)
        row.id,
    ];
    expect(ids('a'), ids('b'));
    expect(ids('a').toSet(), hasLength(3));
  });

  test('being read, unread and empty', () {
    final reading = _content(const AudioFacts(tracks: null));
    expect(reading.sections.single.blank, const PanelBlank.reading());
    expect(reading.rows, isEmpty);

    final failed = _content(const AudioFacts(tracks: null, failed: true));
    expect(failed.sections.single.blank!.failed, isTrue);
    expect(failed.rows.single.does, isA<ReadAudioAgain>());

    final none = _content(const AudioFacts(tracks: []));
    expect(none.sections.single.blank!.text, 'No audio tracks reported');
    expect(none.rows.single.does, isA<ReadAudioAgain>());

    final some = _content(AudioFacts(tracks: [_track('1', 'English')]));
    expect(some.sections.single.blank, isNull);
    expect(some.rows, hasLength(1), reason: 'no Retry');
  });

  test('a delay only where the engine has one, and its page only on a TV', () {
    const facts = AudioFacts(tracks: [], delay: Duration.zero);
    expect(_content(const AudioFacts(tracks: [])).sections, hasLength(1));
    final row = _content(facts).rows.last as PanelStepper<AudioAsk>;
    expect((row.id, row.does, row.canReset), (audioDelayRow, null, false));
    expect(row.line, 'Remembered for this title');
    expect(
      _content(facts, television: true).rows.last.does,
      isA<OpenAudioDelay>(),
    );
  });

  test("a TV's page has the way back to none, off while there is none", () {
    Object? reset(Duration delay) =>
        audioDelayContent(delay, _l10n).rows.last.does;
    expect(reset(_ms * 300), isA<ResetAudioDelay>());
    expect(reset(Duration.zero), isNull);
  });

  group('A delay', () {
    test('goes by 0.1 s, held by 0.5 s, and no further than a minute', () {
      for (final (from, step, held, to) in [
        (0, PanelStep.more, false, 100),
        (0, PanelStep.less, false, -100),
        (-300, PanelStep.more, true, 200),
        (59900, PanelStep.more, true, 60000),
        (-60000, PanelStep.less, false, -60000),
        (1500, PanelStep.reset, false, 0),
      ]) {
        expect(
          delayAfter(_ms * from, step, held: held),
          _ms * to,
          reason: '$from, ${step.name}, held: $held',
        );
      }
    });

    test('ends where the engine does, and shows what is heard of a longer '
        'one', () {
      const most = Duration(seconds: 2);
      PanelStepper<AudioAsk> at(int ms) =>
          delayStepper(_ms * ms, id: 'delay', title: 'Audio delay', most: most);
      expect((at(1900).value, at(1900).more), ('+1.9 s', '+2.0 s'));
      expect((at(2000).less, at(2000).more), ('+1.9 s', null));
      final kept = at(-30000);
      expect((kept.value, kept.less, kept.more), ('−2.0 s', null, '−1.9 s'));
      expect(kept.canReset, isTrue);
      expect(delayAfter(_ms * 30000, PanelStep.less, most: most), _ms * 1900);
      expect(
        delayAfter(_ms * 1800, PanelStep.more, held: true, most: most),
        most,
      );
      expect(
        delayInForce(_ms * 90000, most: const Duration(minutes: 5)),
        _ms * 60000,
        reason: 'a minute is enough where the engine has more',
      );
    });

    test('is written with its sign, in ms under a second', () {
      expect(
        [
          for (final ms in [0, 100, -900, 1000, -1500, 59900])
            delayText(_ms * ms),
        ],
        ['0 ms', '+100 ms', '−900 ms', '+1.0 s', '−1.5 s', '+59.9 s'],
      );
    });

    test('says what a step comes to, and nothing past its ends', () {
      PanelStepper<AudioAsk> at(int ms) =>
          delayStepper(_ms * ms, id: 'delay', title: 'Audio delay');
      expect((at(0).less, at(0).more), ('−100 ms', '+100 ms'));
      expect((at(60000).less, at(60000).more), ('+59.9 s', null));
      expect((at(-60000).less, at(-60000).more), (null, '−59.9 s'));
    });
  });
}
