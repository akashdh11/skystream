// How the player draws what it has just said, before either window draws it.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/said_look.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

List<SaidLook> _look(
  PlayerSaid said, {
  int maxVolume = 200,
  bool bars = false,
}) => SaidLook.of(
  said,
  l10n: lookupAppLocalizations(const Locale('en')),
  seekBar: SeekBarModel(
    value: const PlaybackValue(
      position: Duration(minutes: 30),
      duration: Duration(hours: 1),
    ),
    facts: const SeekFacts(device: DeviceClass.phone),
  ),
  maxVolume: maxVolume,
  bars: bars,
);

void main() {
  test('a seek by steps is a disc on the side the film goes to', () {
    expect(_look(const SaidSeek(Duration(seconds: 20))), const [
      SaidDisc('Forward 20 seconds', forward: true, text: '20s'),
    ]);
    expect(_look(const SaidSeek(Duration(seconds: -10))), const [
      SaidDisc('Rewind 10 seconds', forward: false, text: '10s'),
    ]);
  });

  test('a finger that goes sideways has a pill, unless the seek bar shows '
      'it', () {
    const swipe = SaidSwipe(Duration(minutes: -15), 0.25);
    expect(_look(swipe), const [
      SaidPill(Icons.fast_rewind_outlined, '−900s (15:00)'),
    ]);
    expect(_look(swipe, bars: true), isEmpty);
  });

  test('the volume fills a line up to its top, with the boost apart', () {
    expect(_look(const SaidVolume(130)), const [
      SaidRail(
        'Volume: 130%',
        left: true,
        level: 0.65,
        boostFrom: 0.5,
        glyph: Icons.volume_up_outlined,
        text: '130%',
      ),
    ]);
    final [rail as SaidRail, pill] = _look(
      const SaidVolume(100, held: true),
      maxVolume: 100,
    );
    expect((rail.level, rail.boostFrom), (1, 1));
    expect(pill, isA<SaidPill>());
  });
}
