import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../view_models/startup_places.dart';

/// The parts of the view before the first picture at their [places]: the title,
/// the words and the buttons, one under the other, and the list.
///
/// In a low window, or with large letters, the buttons keep their height, a list
/// from below gives of its own, the title gives way, and the words scroll in what is
/// left. Where even that is too much, the buttons scroll too: the first of them and
/// a row of the list are what a person needs.
class StartupLayout extends StatelessWidget {
  const StartupLayout({
    super.key,
    required this.places,
    required this.title,
    required this.words,
    required this.line,
    this.actions,
    this.list,
  });

  final StartupPlaces places;

  /// What plays, in no more than the room it is given, which can be none.
  final Widget title;
  final Widget words;

  /// How high a line of the [words] is. That much of them shows in any window.
  final double line;
  final Widget? actions;
  final Widget? list;

  @override
  Widget build(BuildContext context) => CustomMultiChildLayout(
    delegate: _Shares(places, line: math.max(_Shares._line, line)),
    children: [
      LayoutId(id: _Part.title, child: title),
      LayoutId(id: _Part.words, child: _scrolling(words)),
      if (actions case final actions?)
        LayoutId(id: _Part.actions, child: _scrolling(actions)),
      if (list case final list?) LayoutId(id: _Part.list, child: list),
    ],
  );

  static Widget _scrolling(Widget child) => SingleChildScrollView(
    primary: false,
    // A click beside the words is for what is behind them.
    hitTestBehavior: HitTestBehavior.deferToChild,
    child: child,
  );
}

enum _Part { title, words, actions, list }

final class _Shares extends MultiChildLayoutDelegate {
  _Shares(this.places, {required this.line});

  final StartupPlaces places;

  /// What the words keep in any case.
  final double line;

  /// The least of [line]: with letters of the normal size, and a little round them.
  static const _line = 40.0;

  @override
  void performLayout(Size size) {
    final StartupPlaces(words: room, :middle, :fromBelow) = places;
    final list = places.list;
    // How much a list that lies below can give of its own.
    final spare = list != null && fromBelow
        ? list.height - places.leastList
        : 0.0;
    Size lay(_Part part, double high) => hasChild(part)
        ? layoutChild(
            part,
            BoxConstraints(maxWidth: room.width, maxHeight: math.max(0, high)),
          )
        : Size.zero;

    final most = room.height + spare;
    final actions = lay(_Part.actions, most - line);
    final words = lay(_Part.words, most - actions.height);
    final need = words.height + actions.height;
    final taken = math.min(spare, math.max(0.0, need - room.height));
    final foot = room.bottom + taken;
    final title = lay(_Part.title, foot - room.top - need);

    final high = title.height + need;
    var top = math.max(
      room.top,
      math.min((middle ?? (room.top + foot) / 2) - high / 2, foot - high),
    );
    void place(_Part part, Size its) {
      if (!hasChild(part)) return;
      positionChild(part, Offset(room.center.dx - its.width / 2, top));
      top += its.height;
    }

    place(_Part.title, title);
    place(_Part.words, words);
    place(_Part.actions, actions);
    if (list == null || !hasChild(_Part.list)) return;
    layoutChild(
      _Part.list,
      BoxConstraints.tight(Size(list.width, list.height - taken)),
    );
    positionChild(_Part.list, Offset(list.left, list.top + taken));
  }

  @override
  bool shouldRelayout(_Shares old) => old.places != places || old.line != line;
}
