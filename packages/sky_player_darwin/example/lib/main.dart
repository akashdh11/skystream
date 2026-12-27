import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// The address to play: `--dart-define=URL=http://127.0.0.1:8080/film.mp4`.
const _url = String.fromEnvironment('URL');

void main() => runApp(const ExampleApp());

/// Plays [_url]. A tap pauses it and plays on.
class ExampleApp extends StatefulWidget {
  const ExampleApp({super.key});

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  final _engine = SkyPlayerPlatform.create();

  @override
  void initState() {
    super.initState();
    if (_url.isEmpty) return;
    final uri = Uri.parse(_url);
    unawaited(
      _engine.open(
        RemoteSource(
          uri: uri,
          mediaType: inferMediaType(uri: uri),
        ),
        budget: const BufferBudget(
          maxBytes: 64 << 20,
          minBuffer: Duration(seconds: 15),
          maxBuffer: Duration(seconds: 50),
          startBuffer: Duration(seconds: 1),
          afterRebuffer: Duration(seconds: 3),
          backBuffer: Duration(seconds: 10),
          diskCacheBytes: 0,
        ),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_engine.dispose());
    super.dispose();
  }

  void _playOrPause() =>
      unawaited(_engine.current.paused ? _engine.play() : _engine.pause());

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _playOrPause,
    child: ColoredBox(
      color: const Color(0xFF000000),
      child: _engine.buildSurface(context),
    ),
  );
}
