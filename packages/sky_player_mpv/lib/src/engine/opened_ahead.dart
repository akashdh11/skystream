import 'dart:math' as math;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_event.dart';

/// A film that our mpv opens beside the one that plays, so that it can go on with
/// it at once. It has options, connections and a [name] in the log of its own
/// there: nothing of it reaches the film that plays.
final class OpenedAhead {
  OpenedAhead(this.name, {required this.reads});

  final String name;

  /// What it was opened with: `MpvOpenPlan.reads`.
  final String reads;

  /// The property that only an mpv has that can do this.
  static const option = 'option-info/open-ahead/name';

  /// How much of it is read, of a film that is to have [budget]: enough to begin
  /// with, and to last until its server sends the rest.
  static BufferBudget budgetOf(BufferBudget budget) => budget.copyWith(
    maxBytes: math.min(budget.maxBytes ~/ 4, _mostBytes),
    maxBuffer: _mostTime < budget.maxBuffer ? _mostTime : budget.maxBuffer,
    backBuffer: Duration.zero,
  );

  static const _mostBytes = 32 << 20;
  static const _mostTime = Duration(seconds: 10);

  /// Whose line this is: that of a film that was opened ahead, or null.
  static String? nameIn(MpvLogMessage line) =>
      _named.firstMatch(line.prefix)?[1];

  /// [line] as the film that plays would have written it.
  static MpvLogMessage unnamed(MpvLogMessage line) => MpvLogMessage(
    prefix: line.prefix.replaceFirst(_named, ''),
    level: line.level,
    text: line.text,
  );

  static final _named = RegExp(r'^(ahead\d+)/');
}
