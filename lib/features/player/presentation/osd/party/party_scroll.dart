import 'dart:math' as math;

import '../../../../../common/playback/window_party.dart' show PartySaid;
import '../panel/panel_pen.dart' show PanelBlock;
import 'party_stop.dart';

/// A page of the party's panel that is read from the top, and scrolls where it is
/// higher than its place. All of it is in dp.
final class PartyScroll {
  double _from = 0;
  PartyStop? _wish;

  void by(double dp) {
    _from += dp;
    _wish = null;
  }

  /// Brings [stop] into view, with a little of what is beside it.
  void show(PartyStop stop) => _wish = stop;

  /// Where the page [blocks] begins in a place [room] high, with [margin] over and
  /// under it.
  double lay(
    List<(PartyStop?, PanelBlock)> blocks, {
    required double room,
    required double margin,
  }) {
    const beside = 16.0;
    var y = margin;
    for (final (stop, block) in blocks) {
      if (stop != null && stop == _wish) {
        _from = math.max(_from, y + block.height + beside - room);
        _from = math.min(_from, y - beside);
      }
      y += block.height;
    }
    _wish = null;
    return -(_from = _from.clamp(0, math.max(0, y + margin - room)));
  }
}

/// What was written, which stays at the newest until somebody scrolls up. What
/// comes then goes under it, and nothing moves under their eyes.
final class ChatScroll {
  /// How far the newest is below its place.
  double _up = 0;
  int? _newest;

  void by(double dp) => _up = math.max(0, _up - dp);

  void toNewest() => _up = 0;

  /// Those of [chats] that show in a place [room] high, each with where it begins.
  /// [blockOf] is asked for no more than it takes.
  List<(PanelBlock, double)> lay(
    List<PartySaid> chats, {
    required double room,
    required double margin,
    required PanelBlock Function(int index) blockOf,
  }) {
    final blocks = <int, PanelBlock>{};
    PanelBlock at(int index) => blocks[index] ??= blockOf(index);
    if (_newest case final newest? when _up > 0) {
      for (var i = chats.length - 1; i >= 0 && chats[i].number > newest; i--) {
        _up += at(i).height;
      }
    }
    _newest = chats.lastOrNull?.number;
    final shown = <(PanelBlock, double)>[];
    var y = room - margin + _up;
    for (var i = chats.length - 1; i >= 0 && y > 0; i--) {
      final block = at(i);
      y -= block.height;
      if (y < room) shown.add((block, y));
    }
    // Above the oldest there is nothing to scroll to.
    final over = math.min(_up, y - margin);
    if (over <= 0) return shown;
    _up -= over;
    return lay(chats, room: room, margin: margin, blockOf: at);
  }
}
