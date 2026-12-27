import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('a failure carries its kind and HTTP status', () {
    const f = Failed(
      kind: FailureKind.expired,
      message: 'HTTP 403',
      httpStatus: 403,
    );
    expect(f.recoverable, isFalse);
    expect(f.httpStatus, 403);
    expect(f.toString(), contains('expired'));
  });

  test('events can be switched over exhaustively', () {
    String name(PlayerEvent e) => switch (e) {
      Failed() => 'failed',
      Ended() => 'ended',
      TracksChanged() => 'tracks',
      VideoSizeChanged() => 'size',
      CuesChanged() => 'cues',
      DecoderSelected() => 'decoder',
      SoundMissing() => 'no sound',
      PipChanged() => 'pip',
      RemoteCommand() => 'remote',
      CapabilitiesChanged() => 'caps',
    };
    expect(name(const Ended()), 'ended');
    expect(name(const CuesChanged([])), 'cues');
  });

  test('events compare by content', () {
    // Not const, so two equal events are two objects.
    List<TextCue> cues(String text) => [
      TextCue([CueSpan(text)]),
    ];
    expect(CuesChanged(cues('Hi')), CuesChanged(cues('Hi')));
    expect(
      CuesChanged(cues('Hi'), secondaryCues: cues('Hola')),
      isNot(CuesChanged(cues('Hi'))),
    );
    expect(const PipChanged(true), isNot(const PipChanged(false)));
    expect(const Ended(), isNot(const PipChanged(true)));
  });

  test('three events are about the player, the others about what is open', () {
    const aboutThePlayer = [
      PipChanged(true),
      RemoteCommand(RemoteAction.next),
      CapabilitiesChanged(EngineCapabilities(name: 'x')),
    ];
    const aboutTheSource = [
      Failed(kind: FailureKind.source, message: ''),
      Ended(),
      TracksChanged([]),
      VideoSizeChanged(1, 1),
      CuesChanged([]),
      DecoderSelected(type: TrackType.video, name: 'x', hardware: true),
      SoundMissing(),
    ];
    expect(aboutThePlayer.where((event) => event.isAboutSource), isEmpty);
    expect(aboutTheSource.every((event) => event.isAboutSource), isTrue);
  });

  test('a cue has its text without the styling', () {
    const cue = TextCue([
      CueSpan('Hello '),
      CueSpan('there', italic: true),
      CueSpan('\nfriend', bold: true),
    ]);
    expect(cue.text, 'Hello there\nfriend');
    expect(cue.placement, CuePlacement.bottom);
  });

  test('a remote command is for the app until the engine says otherwise', () {
    const next = RemoteCommand(RemoteAction.next);
    expect(next.handled, isFalse);
    expect(next.position, isNull);
    expect(next, isNot(const RemoteCommand(RemoteAction.next, handled: true)));
  });
}
