import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FocusStop, NfContext, NfTags, reduceMotionOf, showNfTvPanel;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';

/// The stop of the text in its panel.
const String titleTextStop = 'title-text';

/// How many lines a press of Up or Down goes on by.
const int _step = 3;

/// Opens all of [text], what a title is about, in a TV's panel headed by its
/// [name], with its [tags] under it (plan 4B, Task 4B-8). It is one stop, which
/// has the focus at once: Up and Down scroll it, and held they go on. At either
/// end nothing happens. Back closes it.
Future<void> openTitleText(
  BuildContext context, {
  required String? name,
  required String text,
  required List<String> tags,
}) => showNfTvPanel<void>(
  context,
  title: name == null ? null : inOwnDirection(context, name),
  scrollable: false,
  builder: (_) => _WholeText(text: text, tags: tags),
);

class _WholeText extends StatefulWidget {
  const _WholeText({required this.text, required this.tags});

  final String text;
  final List<String> tags;

  @override
  State<_WholeText> createState() => _WholeTextState();
}

class _WholeTextState extends State<_WholeText> {
  final _node = FocusNode(debugLabel: titleTextStop);
  final _scroll = ScrollController();

  /// Where the glide that is under way ends: a press goes on from there.
  double? _goal;

  @override
  void dispose() {
    _node.dispose();
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final way = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    if (way == 0 || event is KeyUpEvent) return KeyEventResult.ignored;
    final position = _scroll.position;
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      context.nf.typography.body,
    );
    final goal = ((_goal ?? position.pixels) + way * _step * line).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (goal == position.pixels) return KeyEventResult.handled;
    if (reduceMotionOf(context)) {
      position.jumpTo(goal);
      return KeyEventResult.handled;
    }
    _goal = goal;
    unawaited(
      position
          .animateTo(
            goal,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          )
          .whenComplete(() {
            if (_goal == goal) _goal = null;
          }),
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    return FocusStop(
      id: titleTextStop,
      focusNode: _node,
      child: Focus(
        focusNode: _node,
        autofocus: true,
        onKeyEvent: _onKey,
        child: RawScrollbar(
          controller: _scroll,
          thumbVisibility: true,
          thickness: 3,
          radius: const Radius.circular(2),
          thumbColor: tokens.colors.text2,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: EdgeInsetsDirectional.only(
              end: spacing.s16,
              bottom: spacing.s16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s16,
              children: [
                Text(
                  linesInOwnDirection(context, widget.text),
                  style: tokens.typography.body.copyWith(
                    color: tokens.colors.text2,
                  ),
                ),
                if (widget.tags.isNotEmpty) NfTags(widget.tags),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
