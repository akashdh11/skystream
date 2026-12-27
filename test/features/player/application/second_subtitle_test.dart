// The subtitle beside the one that is on, which no engine reports.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/second_subtitle.dart';

TrackInfo _track(String id, {bool on = false}) => TrackInfo(
  ref: TrackRef(TrackType.text, id),
  label: 'Subtitle $id',
  selected: on,
);

void main() {
  late FakePlayerEngine engine;
  late PlaybackNotifier playback;
  late SecondSubtitle second;

  Future<void> open() => engine.open(
    RemoteSource(
      uri: Uri.parse('https://a.test/film'),
      mediaType: MediaType.progressive,
    ),
    budget: BufferBudget.test,
  );

  setUp(() async {
    engine = FakePlayerEngine();
    playback = PlaybackNotifier(engine);
    second = SecondSubtitle(playback);
    addTearDown(playback.dispose);
    addTearDown(second.dispose);
    await open();
    engine
      ..becomeReady(duration: const Duration(hours: 2))
      ..setTracks([_track('1', on: true), _track('2'), _track('3')]);
    await pumpEventQueue();
  });

  Iterable<String> asked() =>
      engine.calls.where((call) => call.startsWith('secondary:'));

  test('is remembered, and told to the engine', () async {
    var told = 0;
    second.addListener(() => told++);
    await second.pick(_track('2'));
    expect(second.value, _track('2'));
    await second.pick(null);
    expect(second.value, isNull);
    expect(asked(), ['secondary:2', 'secondary:none']);
    expect(told, 2);
  });

  test('ends with what plays', () async {
    await second.pick(_track('2'));
    await open();
    await pumpEventQueue();
    expect(second.value, isNull);
  });

  test('ends when it becomes the first, not when another does', () async {
    await second.pick(_track('2'));
    engine.setTracks([_track('1'), _track('2'), _track('3', on: true)]);
    await pumpEventQueue();
    expect(second.value, _track('2'));
    engine.setTracks([_track('1'), _track('2', on: true), _track('3')]);
    await pumpEventQueue();
    expect(second.value, isNull);
  });

  test('one that the engine refuses leaves the one before', () async {
    final engine = _Refusing();
    final playback = PlaybackNotifier(engine);
    final second = SecondSubtitle(playback);
    addTearDown(playback.dispose);
    addTearDown(second.dispose);
    await second.pick(_track('2'));
    engine.refuses = true;
    await expectLater(second.pick(_track('3')), throwsA(isA<Exception>()));
    expect(second.value, _track('2'));
    // As the port says it where an engine can't show two.
    engine.how = UnsupportedError('no second subtitle');
    await expectLater(
      second.pick(_track('3')),
      throwsA(isA<UnsupportedError>()),
    );
    expect(second.value, _track('2'));
  });

  test('is there where the engine can show two', () {
    expect(second.isOffered, isTrue);
    engine.changeCapabilities(const EngineCapabilities(name: 'plain'));
    expect(second.isOffered, isFalse);
  });
}

/// An engine that says nothing, and has lost its tracks once it [refuses].
class _Refusing extends Fake implements PlayerEngine {
  bool refuses = false;
  Object how = Exception('no such track');

  @override
  Stream<PlayerSnapshot> get snapshots => const Stream.empty();

  @override
  Stream<PlayerEvent> get events => const Stream.empty();

  @override
  Future<void> selectSecondarySubtitle(TrackRef? track) async {
    if (refuses) throw how;
  }

  @override
  Future<void> dispose() async {}
}
