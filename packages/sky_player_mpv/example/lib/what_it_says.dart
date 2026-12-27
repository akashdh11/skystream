import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'log_view.dart';
import 'parts.dart';
import 'session.dart';
import 'words.dart';

/// The state of the engine, why a film doesn't play, and the log.
class WhatItSays extends StatelessWidget {
  const WhatItSays(this.session, {super.key});
  final PlayerSession session;

  @override
  Widget build(BuildContext context) {
    final engine = session.engine;
    final colors = Theme.of(context).colorScheme;
    return ScrollingColumn([
      // In the tree from the first `open` on, as the port wants it (rule 5). It
      // is an empty box where the engine has a window of its own.
      SizedBox(
        height: engine.window == null ? 180 : 0,
        child: engine.buildSurface(context),
      ),
      if (session.failure case final failure?)
        Container(
          color: colors.errorContainer,
          padding: const EdgeInsets.all(8),
          child: SelectableText(
            failure,
            style: TextStyle(color: colors.onErrorContainer),
          ),
        ),
      Moving(
        isMoving: session.isMoving,
        builder: (_) => Column(
          children: [
            for (final (name, value) in session.state()) Fact(name, value),
          ],
        ),
      ),
      ExpansionTile(
        title: const Text('capabilities', style: TextStyle(fontSize: 12)),
        dense: true,
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [SelectableText(describeCapabilities(engine.capabilities))],
      ),
      Row(
        children: [
          const Expanded(child: Text('ms since open, the newest first')),
          Press(
            null,
            label: 'copy all',
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: session.report())),
          ),
        ],
      ),
      LogView(session.log),
    ]);
  }
}

/// A line of the state.
class Fact extends StatelessWidget {
  const Fact(this.name, this.value, {super.key});
  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 100,
        child: Text(name, style: TextStyle(color: Theme.of(context).hintColor)),
      ),
      Expanded(
        child: Text(
          value,
          // Digits of one width, so that a running clock stands still.
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ),
    ],
  );
}
