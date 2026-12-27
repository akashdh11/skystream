import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'session.dart';
import 'two_windows.dart';
import 'what_it_can_be_told.dart';
import 'what_it_says.dart';
import 'what_to_play.dart';

/// Every method of the player's port, by hand.
class ExampleApp extends StatefulWidget {
  const ExampleApp(this.create, {this.window, super.key});

  /// Makes an engine.
  final PlayerEngineFactory create;

  /// The window this is drawn in, where the player has one of its own.
  final AppWindow? window;

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  PlayerSession? _session;
  Object? _error;

  @override
  void initState() {
    super.initState();
    try {
      _session = PlayerSession(widget.create, appWindow: widget.window);
    } on Object catch (error) {
      _error = error;
    }
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'sky_player_mpv example',
    debugShowCheckedModeBanner: false,
    theme: _theme,
    home: Scaffold(
      body: DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 12),
        child: switch (_session) {
          final session? => PlayerScreen(session),
          null => Center(child: SelectableText('There is no engine: $_error')),
        },
      ),
    ),
  );
}

const _smallButton = ButtonStyle(
  textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
  padding: WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  ),
  minimumSize: WidgetStatePropertyAll(Size(0, 30)),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

final _theme = ThemeData(
  visualDensity: VisualDensity.compact,
  outlinedButtonTheme: const OutlinedButtonThemeData(style: _smallButton),
  filledButtonTheme: const FilledButtonThemeData(style: _smallButton),
  sliderTheme: SliderThemeData(overlayShape: SliderComponentShape.noOverlay),
);

/// What to play, what the engine says, and what it can be told. Each part
/// scrolls by itself, and they scroll sideways in a window too narrow for them.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen(this.session, {super.key});
  final PlayerSession session;

  static const _minWidth = 800.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, window) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: window.maxWidth < _minWidth ? _minWidth : window.maxWidth,
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 240, child: WhatToPlay(session)),
              const VerticalDivider(width: 1),
              Expanded(child: WhatItSays(session)),
              const VerticalDivider(width: 1),
              SizedBox(
                width: 310,
                child: WhatItCanBeTold(
                  session,
                  key: ValueKey(session.engineNumber),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
