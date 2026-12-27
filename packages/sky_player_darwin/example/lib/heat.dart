import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// For `tool/acceptance/heat.sh`: plays HEAT_URL in a release build, and every
/// ten seconds prints how it stands. HEAT_DO is `play`, `pause` or `stop`: the
/// last two come eight seconds after the first picture. Nobody hears it, but the
/// sound is decoded.
void main() {
  final variables = Platform.environment;
  runApp(
    _Heat(
      uri: Uri.parse(variables['HEAT_URL'] ?? ''),
      then: variables['HEAT_DO'] ?? 'play',
    ),
  );
}

class _Heat extends StatefulWidget {
  const _Heat({required this.uri, required this.then});

  final Uri uri;
  final String then;

  @override
  State<_Heat> createState() => _HeatState();
}

class _HeatState extends State<_Heat> {
  final _engine = SkyPlayerPlatform.create();
  Timer? _report;

  @override
  void initState() {
    super.initState();
    unawaited(_play());
    _report = Timer.periodic(const Duration(seconds: 10), (_) => _tell());
  }

  Future<void> _play() async {
    final isLive = widget.uri.path.contains('live');
    await _engine.setVolume(0);
    await _engine.open(
      RemoteSource(
        uri: widget.uri,
        mediaType: inferMediaType(uri: widget.uri),
        isLiveHint: isLive ? true : null,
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
    );
    if (widget.then == 'play') return;
    await _engine.snapshots.firstWhere((it) => it.clock.playing);
    await Future<void>.delayed(const Duration(seconds: 8));
    // The last word that it has played.
    await _tell();
    await (widget.then == 'pause' ? _engine.pause() : _engine.stop());
  }

  Future<void> _tell() async {
    final now = _engine.current;
    final stats = await _engine.stats();
    final line = jsonEncode({
      'state': now.state.name,
      'plays': now.clock.playing,
      'place': now.clock.now.inSeconds,
      'route': now.route,
      'hardware': stats.hardwareVideo,
      'dropped': stats.droppedFrames,
      'seen':
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.hidden,
    });
    // It is what the script reads.
    // ignore: avoid_print
    print('HEAT $line');
  }

  @override
  void dispose() {
    _report?.cancel();
    unawaited(_engine.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF000000),
    child: _engine.buildSurface(context),
  );
}
