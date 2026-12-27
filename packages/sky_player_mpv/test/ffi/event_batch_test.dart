import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/event_batch.dart';
import 'package:sky_player_mpv/src/ffi/event_decoder.dart';
import 'package:sky_player_mpv/src/ffi/structs.dart';

void main() {
  const properties = ['paused-for-cache', 'cache-buffering-state'];
  const questions = ['paused-for-cache?', 'cache-buffering-state?'];

  /// What the app was told and mpv was asked since the last look.
  late List<String> log;

  /// The questions mpv takes.
  late Set<int> taken;
  late EventBatch batch;

  String brief(Object message) => switch (message) {
    MpvPropertyChange(:final name, :final value) => '$name=$value',
    MpvReply(:final id) => 'answer $id',
    _ => '${message.runtimeType}',
  };

  setUp(() {
    log = [];
    taken = {0, 1};
    batch = EventBatch((message) => log.add(brief(message)), (index) {
      log.add('${properties[index]}?');
      return taken.contains(index);
    });
  });

  void expectLog(List<String> expected, {String? reason}) {
    expect(log, expected, reason: reason);
    log.clear();
  }

  void change(String name, Object? value) =>
      batch.add(MpvEventId.propertyChange, MpvPropertyChange(name, value));

  void seek() => batch.add(MpvEventId.seek, const MpvSeek());

  /// mpv's answers to the two questions, as they are when nothing stalls.
  void answers({Object? paused = false, Object? buffering = 100}) => batch
    ..answered(MpvPropertyChange(properties[0], paused))
    ..answered(MpvPropertyChange(properties[1], buffering));

  /// The batch comes to rest: mpv is asked, answers, and is asked once more.
  void answerAll({Object? paused = false, Object? buffering = 100}) {
    batch.end();
    answers(paused: paused, buffering: buffering);
    batch.end();
    answers(paused: paused, buffering: buffering);
    batch.end();
  }

  test('mpv is asked for what it resets without a word', () {
    expect(EventBatch.properties, properties);
  });

  test('a change and a log line end their batch without a question', () {
    change('pause', true);
    batch.add(
      MpvEventId.logMessage,
      const MpvLogMessage(prefix: 'curl', level: 'error', text: 'HTTP 403'),
    );
    expectLog(['pause=true', 'MpvLogMessage']);
    batch.end();
    expectLog(['MpvSettled']);
    // One closes it. Nothing has come since.
    batch.end();
    expectLog([]);
  });

  test('the answer to a read needs no question', () {
    batch
      ..add(
        MpvEventId.getPropertyReply,
        const MpvReply(id: 7, error: MpvError.success, value: 1.5),
      )
      ..end();
    expectLog(['answer 7', 'MpvSettled']);
  });

  test('behind a playback event, a write and a command mpv is asked first', () {
    const done = MpvReply(id: 7, error: MpvError.success);
    const over = MpvEndFile(entryId: 1, reason: MpvEndFileReason.eof);
    for (final (id, message) in <(int, Object)>[
      (MpvEventId.startFile, const MpvStartFile(1)),
      (MpvEventId.fileLoaded, const MpvFileLoaded()),
      (MpvEventId.seek, const MpvSeek()),
      (MpvEventId.playbackRestart, const MpvPlaybackRestart()),
      (MpvEventId.endFile, over),
      (MpvEventId.setPropertyReply, done),
      (MpvEventId.commandReply, done),
    ]) {
      final reason = brief(message);
      batch
        ..add(id, message)
        ..end();
      expectLog([reason, ...questions], reason: reason);
      // Until the last answer is there, what comes is told and closes nothing.
      change('core-idle', id);
      batch.end();
      expectLog(['core-idle=$id'], reason: reason);
      batch
        ..answered(MpvPropertyChange(properties[0], false))
        ..end();
      expectLog([], reason: reason);
      batch.answered(MpvPropertyChange(properties[1], 100));
      expectLog([], reason: reason);
      // Once more: mpv may have held a change back behind the first answers.
      batch.end();
      expectLog(questions, reason: reason);
      change('hwdec-current', id);
      answers();
      batch.end();
      expectLog(['hwdec-current=$id', 'MpvSettled'], reason: reason);
      batch.end();
      expectLog([], reason: reason);
    }
  });

  test('what comes before the last answer is asked about twice as well', () {
    batch
      ..add(MpvEventId.commandReply, const MpvReply(id: 1, error: 0))
      ..end();
    expectLog(['answer 1', ...questions]);
    answers();
    batch.end();
    expectLog(questions);
    seek();
    batch.end();
    expectLog(['MpvSeek']);
    for (var round = 0; round < 2; round++) {
      answers();
      batch.end();
      expectLog(questions);
    }
    answers();
    batch.end();
    expectLog(['MpvSettled']);
  });

  test('a change between the two questions is asked about twice as well', () {
    seek();
    batch.end();
    expectLog(['MpvSeek', ...questions]);
    answers();
    // One question is still to come, and this would need two behind it.
    seek();
    for (var round = 0; round < 2; round++) {
      batch.end();
      expectLog([if (round == 0) 'MpvSeek', ...questions]);
      answers();
    }
    batch.end();
    expectLog(['MpvSettled']);
  });

  test('a new picture or sound changes something too', () {
    for (final id in [MpvEventId.videoReconfig, MpvEventId.audioReconfig]) {
      batch
        ..add(id, null)
        ..end();
      expectLog(questions);
      change('track-list', id);
      answers();
      batch.end();
      expectLog(['track-list=$id', ...questions]);
      answers();
      batch.end();
      expectLog(['MpvSettled']);
      // The app has no use for the event itself.
      batch.add(id, null);
      answerAll();
      expectLog([...questions, ...questions]);
    }
  });

  test('a value that mpv changed without a word is told, and only once', () {
    change('paused-for-cache', true);
    change('cache-buffering-state', 40);
    batch.end();
    expectLog([
      'paused-for-cache=true',
      'cache-buffering-state=40',
      'MpvSettled',
    ]);

    seek();
    answerAll();
    expectLog([
      'MpvSeek',
      ...questions,
      'paused-for-cache=false',
      'cache-buffering-state=100',
      ...questions,
      'MpvSettled',
    ]);
    // mpv's own word, which comes later and may come alone.
    change('paused-for-cache', false);
    batch.end();
    expectLog([]);
    change('cache-buffering-state', 100);
    batch.end();
    expectLog([]);

    // Without a film it has no value.
    change('paused-for-cache', null);
    batch.end();
    expectLog(['paused-for-cache=null', 'MpvSettled']);
  });

  test('the first word on a property is told, also that it has no value', () {
    change('paused-for-cache', null);
    expectLog(['paused-for-cache=null']);
    change('paused-for-cache', null);
    expectLog([]);
  });

  test('a value the app was told already is not told again', () {
    change('paused-for-cache', false);
    change('cache-buffering-state', 100);
    seek();
    answerAll();
    expectLog([
      'paused-for-cache=false',
      'cache-buffering-state=100',
      'MpvSeek',
      ...questions,
      ...questions,
      'MpvSettled',
    ]);
  });

  test('a value the app did not ask for is not told', () {
    change('cache-buffering-state', 40);
    seek();
    answerAll(paused: true, buffering: 60);
    expectLog([
      'cache-buffering-state=40',
      'MpvSeek',
      ...questions,
      'cache-buffering-state=60',
      ...questions,
      'MpvSettled',
    ]);
    // The first word of mpv's own is told, whatever the answer was.
    change('paused-for-cache', true);
    expectLog(['paused-for-cache=true']);
  });

  test('an answer that could not be read ends the wait all the same', () {
    change('paused-for-cache', true);
    seek();
    batch.end();
    log.clear();
    batch
      ..answered(null)
      ..answered(null)
      ..end();
    expectLog(questions);
    batch
      ..answered(null)
      ..answered(null)
      ..end();
    expectLog(['MpvSettled']);
  });

  test('a question mpv does not take is not waited for', () {
    taken = {1};
    seek();
    batch.end();
    expectLog(['MpvSeek', ...questions]);
    batch
      ..answered(MpvPropertyChange(properties[1], 100))
      ..end();
    expectLog(questions);
    batch
      ..answered(MpvPropertyChange(properties[1], 100))
      ..end();
    expectLog(['MpvSettled']);

    // Nor is mpv asked again when it takes none of them.
    taken = {};
    seek();
    batch.end();
    expectLog(['MpvSeek', ...questions, 'MpvSettled']);
    change('pause', true);
    batch.end();
    expectLog(['pause=true', 'MpvSettled']);
  });

  test('events the app has no use for make no batch', () {
    // mpv is idle.
    batch
      ..add(11, null)
      ..end();
    expectLog([]);
  });
}
