/// Where Discord's app listens on a computer, and the way there.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:skystream/app/discord/discord_line.dart';
import 'package:skystream/app/discord/windows_pipe.dart';

/// Every place on this computer where a Discord may listen, the likeliest first. A
/// second one that runs beside the first, as its test version does, has the next
/// number.
List<String> discordPlaces({
  required bool isWindows,
  required bool isMac,
  required Map<String, String> environment,
}) {
  if (isWindows) {
    return [for (var i = 0; i < _most; i++) '\\\\.\\pipe\\discord-ipc-$i'];
  }
  // Both are the person's own folders, which nobody else on the computer can
  // write in. In `/tmp`, where Discord goes without them, anybody could pretend to
  // be Discord, so that isn't looked at; nor is anything in a folder that is like it,
  // where anybody could make Flatpak's folder too.
  final own = environment[isMac ? 'TMPDIR' : 'XDG_RUNTIME_DIR'];
  if (own == null || !own.startsWith('/')) return const [];
  if (_isOthersToo(FileStat.statSync(own))) return const [];
  final folder = own.endsWith('/') ? own : '$own/';
  return [
    for (final within in isMac ? const [''] : _linuxFolders)
      for (var i = 0; i < _most; i++) '$folder${within}discord-ipc-$i',
  ];
}

const int _most = 10;

/// Whether others than its owner can write in [folder] (`chmod`'s `go+w`).
bool _isOthersToo(FileStat folder) => folder.mode & 0x12 != 0;

/// Its own packages' folder, then Flatpak's and Snap's.
const List<String> _linuxFolders = [
  '',
  'app/com.discordapp.Discord/',
  'snap.discord/',
  'app/com.discordapp.DiscordCanary/',
  'snap.discord-canary/',
];

/// The way to what listens at [place], or null when nothing does.
Future<DiscordPipe?> discordPipeAt(String place) async =>
    Platform.isWindows ? WindowsPipe.open(place) : SocketPipe.open(place);

/// A line to the first Discord that answers at one of [places], or null, also once
/// it [isWanted] no more.
Future<DiscordLine?> openDiscordLine(
  String appId, {
  required List<String> places,
  bool Function() isWanted = _always,
  Future<DiscordPipe?> Function(String place) pipeAt = discordPipeAt,
}) async {
  for (final place in places) {
    if (!isWanted()) return null;
    final pipe = await pipeAt(place);
    if (pipe == null) continue;
    if (!isWanted()) {
      pipe.close();
      return null;
    }
    if (await DiscordLine.open(pipe, appId) case final line?) return line;
  }
  return null;
}

bool _always() => true;

/// Discord's socket on macOS and Linux.
final class SocketPipe implements DiscordPipe {
  SocketPipe._(this._socket) {
    // A write that fails is told here, and the reading ends as well.
    _socket.done.ignore();
  }

  /// The way to what listens at [path], or null when nothing does, or when others
  /// can write in its folder too, as when the app was started with `/tmp` for its
  /// own: anybody could listen there.
  static Future<SocketPipe?> open(String path) async {
    try {
      if (_isOthersToo(await File(path).parent.stat())) return null;
      return SocketPipe._(
        await Socket.connect(
          InternetAddress(path, type: InternetAddressType.unix),
          0,
          timeout: const Duration(seconds: 2),
        ),
      );
    } on Object {
      return null;
    }
  }

  final Socket _socket;
  bool _isClosed = false;

  @override
  Stream<List<int>> get said => _socket;

  @override
  void send(Uint8List frame) {
    if (!_isClosed) _socket.add(frame);
  }

  @override
  void close() {
    if (_isClosed) return;
    _isClosed = true;
    _socket
        .flush()
        .timeout(const Duration(seconds: 1))
        .whenComplete(_socket.destroy)
        .ignore();
  }
}
