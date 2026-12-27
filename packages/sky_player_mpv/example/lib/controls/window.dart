import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../parts.dart';
import '../session.dart';
import '../typed.dart';
import 'ask.dart';

/// The engine's own window. It comes up by itself with the first picture.
class WindowControls extends StatefulWidget {
  const WindowControls(this.session, this.window, {super.key});
  final PlayerSession session;
  final EngineWindow window;

  @override
  State<WindowControls> createState() => _WindowControlsState();
}

class _WindowControlsState extends State<WindowControls> {
  /// x, y, width and height.
  final _frame = TextEditingController();
  final _title = TextEditingController();
  bool? _fullscreen;
  bool? _maximized;
  bool _staysOnTop = false;

  PlayerSession get _session => widget.session;

  @override
  void dispose() {
    _frame.dispose();
    _title.dispose();
    super.dispose();
  }

  void _place() => _session.orNote(() {
    final frame = switch (wordsOf(_frame.text).map(int.tryParse).toList()) {
      [] => null,
      [final x?, final y?, final width?, final height?] => WindowFrame(
        x: x,
        y: y,
        width: width,
        height: height,
      ),
      _ => throw const FormatException('The frame is x y width height.'),
    };
    final title = textOf(_title.text);
    final what = [
      if (frame != null) _words(frame),
      if (_fullscreen case final it?) 'fullscreen $it',
      if (_maximized case final it?) 'maximized $it',
      if (title != null) 'title $title',
    ];
    _ask(
      'place(${what.join(', ')})',
      (window) => window.place(
        frame: frame,
        fullscreen: _fullscreen,
        maximized: _maximized,
        title: title,
      ),
    );
  });

  void _ask(String what, Future<void> Function(EngineWindow window) ask) =>
      _session.call('window.$what', (engine) => ask(engine.window!));

  static String _words(WindowFrame it) =>
      '${it.width} × ${it.height} at ${it.x}, ${it.y}';

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    final on = _session.can(true);
    const asItIs = {'as it is': null, 'true': true, 'false': false};
    return Group('window', [
      Field('frame, for place', _frame, hint: 'x y width height'),
      Field('title, for place', _title),
      Choice<bool?>(
        null,
        label: 'fullscreen, for place',
        value: _fullscreen,
        of: asItIs,
        onChanged: (it) => setState(() => _fullscreen = it),
      ),
      Choice<bool?>(
        null,
        label: 'maximized, for place',
        value: _maximized,
        of: asItIs,
        onChanged: (it) => setState(() => _maximized = it),
      ),
      Controls([
        Press('window.place', label: 'place', onPressed: on ? _place : null),
        for (final (name, ask) in [
          ('show', (EngineWindow window) => window.show()),
          ('hide', (EngineWindow window) => window.hide()),
          ('focus', (EngineWindow window) => window.focus()),
          ('minimize', (EngineWindow window) => window.minimize()),
        ])
          Ask(
            _session,
            'window.$name()',
            (engine) => ask(engine.window!),
            label: name,
          ),
        Ask(
          _session,
          'window.frame()',
          (engine) => engine.window!.frame(),
          label: 'frame',
          answer: (frame) => frame == null ? 'not known' : _words(frame),
        ),
        // The button has to be down for it.
        Listener(
          onPointerDown: on
              ? (_) => _ask('beginDrag()', (window) => window.beginDrag())
              : null,
          child: Press(
            'window.beginDrag',
            label: 'beginDrag, press and move',
            onPressed: on ? () {} : null,
          ),
        ),
        Toggle(
          'window.setFullscreen',
          label: 'setFullscreen',
          value: window.isFullscreen,
          onChanged: on
              ? (it) => _ask(
                  'setFullscreen($it)',
                  (window) => window.setFullscreen(it),
                )
              : null,
        ),
        Toggle(
          'window.setMaximized',
          label: 'setMaximized',
          value: window.isMaximized,
          onChanged: on
              ? (it) => _ask(
                  'setMaximized($it)',
                  (window) => window.setMaximized(it),
                )
              : null,
        ),
        Toggle(
          'window.setStayOnTop',
          label: 'setStayOnTop',
          value: _staysOnTop,
          onChanged: on
              ? (it) {
                  setState(() => _staysOnTop = it);
                  _ask(
                    'setStayOnTop($it)',
                    (window) => window.setStayOnTop(it),
                  );
                }
              : null,
        ),
        Toggle(
          null,
          label: 'draw on the picture (nothing yet)',
          value: _session.draws,
          onChanged: _session.engine.osd != null && on ? _session.draw : null,
        ),
      ]),
    ]);
  }
}
