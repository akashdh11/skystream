import 'dart:async';

import '../client/mpv_client.dart';
import '../client/mpv_event.dart';
import '../engine/host_info.dart';
import '../engine/mpv_options.dart' show mpvLogLevel;
import '../ffi/ffi_mpv_client.dart';
import '../ffi/library_locator.dart';
import '../sky_player_mpv.dart';

/// An mpv whose own log a round keeps: what its player and its demuxer do, with
/// each change of a track and each seek. The lines come out as they are written,
/// each behind `MPV `, so that a round that breaks off has them too. They name no
/// address.
///
/// The engine hears what it always does.
final class MpvWithLog implements MpvClient {
  /// Keeps the log of [_mpv], which has to be asked for the level `v`. The engine
  /// hears [heard] of it, one of mpv's levels, and what is worse. Each line goes
  /// to [say] too.
  MpvWithLog(this._mpv, {required String heard, this.say = _print})
    : _heard = _levels.take(_levels.indexOf(heard) + 1).toSet() {
    _mpv.events.listen(_keep);
  }

  /// From now on each engine gets a real mpv like this one, set up as
  /// [SkyPlayerMpv.config] says, and [onStart] is told of it.
  static void keep({void Function(MpvWithLog mpv)? onStart}) {
    final config = SkyPlayerMpv.config;
    SkyPlayerMpv.config = config.copyWith(
      clientFactory: (options) async {
        final mpv = MpvWithLog(
          await FfiMpvClient.start(
            planLibmpv(config, config.host ?? MpvHostInfo.current()),
            options: options,
            logLevel: 'v',
          ),
          heard: mpvLogLevel(config.logLevel),
        );
        onStart?.call(mpv);
        return mpv;
      },
    );
  }

  static const _levels = ['fatal', 'error', 'warn', 'info', 'v'];
  static const _parts = {'cplayer', 'demux', 'lavf', 'mkv', 'ffmpeg/demuxer'};
  static final _address = RegExp(r'\w+://\S+');

  // The round's report is what a test prints.
  // ignore: avoid_print
  static void _print(String line) => print(line);

  final MpvClient _mpv;
  final Set<String> _heard;
  final void Function(String line) say;

  /// The log so far.
  final lines = <String>[];

  String? _last;
  final _clock = Stopwatch()..start();

  void _keep(MpvEvent event) {
    if (event case MpvLogMessage(:final prefix, :final level, :final text)
        when _parts.contains(prefix)) {
      // mpv says some things with each picture.
      if (text == _last) return;
      _last = text;
      final said = text.replaceAll(_address, '(address)');
      final short = said.length > 300 ? '${said.substring(0, 300)}…' : said;
      final line = '${_clock.elapsedMilliseconds} $level $prefix: $short';
      lines.add(line);
      say('MPV $line');
    }
  }

  @override
  Stream<MpvEvent> get events => _mpv.events.where(
    (event) => event is! MpvLogMessage || _heard.contains(event.level),
  );

  @override
  String get clientName => _mpv.clientName;

  @override
  Map<String, int> get refusedOptions => _mpv.refusedOptions;

  @override
  bool get isAlive => _mpv.isAlive;

  @override
  Future<Object?> command(List<Object?> command) => _mpv.command(command);

  @override
  Future<Object?> commandNamed(String name, Map<String, Object?> args) =>
      _mpv.commandNamed(name, args);

  @override
  Future<void> setProperty(String name, Object value) =>
      _mpv.setProperty(name, value);

  @override
  Future<Object?> getProperty(String name) => _mpv.getProperty(name);

  @override
  void observeProperty(String name) => _mpv.observeProperty(name);

  @override
  Future<void> destroy() => _mpv.destroy();
}
