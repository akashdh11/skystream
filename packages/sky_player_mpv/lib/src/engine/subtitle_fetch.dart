import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'request_headers.dart';

/// One subtitle that isn't inside the media, on its way here.
///
/// mpv can't fetch it: it would send its host the headers of the film.
final class SubtitleFetch {
  /// Starts at once. After [limit] in all it is given up. A server that is busy
  /// or hangs up is asked again after each of [waits].
  SubtitleFetch(
    ExternalSubtitle subtitle, {
    Duration limit = const Duration(seconds: 15),
    this._waits = const [Duration(seconds: 1), Duration(seconds: 3)],
  }) {
    _timer = Timer(limit, () => _end(_held));
    unawaited(_fetch(subtitle).then(_end));
  }

  final List<Duration> _waits;
  late final Timer _timer;
  final _client = HttpClient();
  final _result = Completer<FetchedSubtitle?>();

  /// What is here already, and does without the rest of it.
  FetchedSubtitle? _held;

  /// The subtitle, or null when it couldn't be had or was called off. It never
  /// fails, and says nothing of why: an error's words may hold the address.
  Future<FetchedSubtitle?> get result => _result.future;

  /// Calls it off. Does nothing once it is there.
  void cancel() => _end(null);

  void _end(FetchedSubtitle? subtitle) {
    _timer.cancel();
    _client.close(force: true);
    if (!_result.isCompleted) _result.complete(subtitle);
  }

  Future<FetchedSubtitle?> _fetch(ExternalSubtitle subtitle) async {
    try {
      final uri = subtitle.uri;
      return switch (uri.scheme) {
        'http' || 'https' => await _load(uri, subtitle.headers),
        // On Windows it can be on another computer, such as the viewer's NAS. A
        // stranger's link to one must not get here: the app sees to that.
        'file' => await _read(uri),
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }

  /// A VobSub is two files of one name, whichever of them is asked for: its
  /// pictures (`.sub`), and the index to them (`.idx`). A `.sub` can also be a
  /// MicroDVD file, which is one.
  Future<FetchedSubtitle?> _read(Uri uri) async {
    final file = File.fromUri(uri);
    final ending = _endingOf(uri);
    final bytes = await _take(file.openRead());
    if (ending == '.idx' && _isIndex(bytes)) {
      return _together(await _beside(file, '.sub'), bytes);
    }
    final subtitle = _subtitleOf(bytes, ending);
    if (subtitle == null || ending != '.sub') return subtitle;
    return _together(subtitle.bytes, await _beside(file, '.idx'));
  }

  /// What the file of the same name with [ending] holds, or null when there is
  /// none.
  Future<Uint8List?> _beside(File one, String ending) async {
    final name = p.withoutExtension(one.path);
    for (final each in [ending, ending.toUpperCase()]) {
      final file = File('$name$each');
      if (await file.exists()) return _take(file.openRead());
    }
    return null;
  }

  /// Those [pictures] with the [index] to them: how large they are, their colours
  /// and their times. Without a good one they come alone. Null without any.
  static FetchedSubtitle? _together(Uint8List? pictures, Uint8List? index) {
    final subtitle = _subtitleOf(pictures, '.sub');
    return subtitle == null || !_isIndex(index)
        ? subtitle
        : FetchedSubtitle.vobSub(subtitle.bytes, index!);
  }

  static bool _isIndex(Uint8List? bytes) =>
      bytes != null &&
      latin1.decode(bytes.take(64).toList()).startsWith(_vobSub) &&
      !_leadsElsewhere(bytes);

  static final _vobSub = RegExp('(?:\xEF\xBB\xBF)?# VobSub index file, v');

  /// From the net the two files of a VobSub come one after the other. What the
  /// first of them is, its bytes say.
  Future<FetchedSubtitle?> _load(Uri uri, Map<String, String> headers) async {
    final hops = [uri];
    final bytes = await _getAtLast(hops, headers);
    final ending = _endingOf(uri) ?? _endingOf(hops.last);
    if (_isIndex(bytes)) {
      final pictures = _besideHops(hops, from: '.idx', to: '.sub');
      if (pictures != null) {
        return _together(await _getAtLast(pictures, headers), bytes);
      }
    }
    final subtitle = _subtitleOf(bytes, ending);
    if (subtitle == null || !_isProgramStream(subtitle.bytes)) return subtitle;
    final index = _besideHops(hops, from: '.sub', to: '.idx');
    if (index == null) return subtitle;
    // They show without it, too: nobody waits for it longer than for them.
    _held = subtitle;
    try {
      return _together(subtitle.bytes, await _get(index, headers));
    } catch (_) {
      return subtitle;
    }
  }

  /// The way to the file of the same name as the one that [hops] led to, with
  /// another ending: at the address that was asked for, or at the last one where
  /// only that has a name. Null when none has.
  static List<Uri>? _besideHops(
    List<Uri> hops, {
    required String from,
    required String to,
  }) {
    if (_besideOf(hops.first, from: from, to: to) case final one?) return [one];
    final one = _besideOf(hops.last, from: from, to: to);
    return one == null ? null : [...hops.take(hops.length - 1), one];
  }

  /// All else in [address] stays as it is written.
  static Uri? _besideOf(
    Uri address, {
    required String from,
    required String to,
  }) {
    if (_endingOf(address) != from) return null;
    final text = '$address';
    final end = text.indexOf(RegExp('[?#]'));
    final path = end < 0 ? text : text.substring(0, end);
    final name = path.length - from.length;
    // The ending's own letters may be escaped.
    if (path.substring(name).toLowerCase() != from) return null;
    final isUpper = path.endsWith(from.toUpperCase());
    return Uri.tryParse(
      path.substring(0, name) +
          (isUpper ? to.toUpperCase() : to) +
          text.substring(path.length),
    );
  }

  /// Whether it is an MPEG program stream, as the pictures of a VobSub are.
  static bool _isProgramStream(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0 &&
      bytes[1] == 0 &&
      bytes[2] == 1 &&
      bytes[3] == 0xBA;

  /// The film outlives such a server, and nobody would ask for its subtitle
  /// again.
  Future<Uint8List?> _getAtLast(
    List<Uri> hops,
    Map<String, String> headers,
  ) async {
    final asked = [...hops];
    for (final wait in _waits) {
      try {
        return await _get(hops, headers);
      } on SocketException {
        // Asked again below, as after the next one.
      } on HttpException {
        // So is a server that is busy.
      }
      await Future<void>.delayed(wait);
      if (_result.isCompleted) return null;
      hops
        ..clear()
        ..addAll(asked);
    }
    return _get(hops, headers);
  }

  /// What the last of [hops] has. Where it leads on, that joins them.
  Future<Uint8List?> _get(List<Uri> hops, Map<String, String> headers) async {
    while (true) {
      final response = await _ask(hops, headers);
      final next = _redirectOf(response, hops.last);
      if (next == null) {
        if (_isBusy(response.statusCode)) {
          await response.listen(null).cancel();
          throw const HttpException('The server is busy');
        }
        if (response.statusCode ~/ 100 != 2) return null;
        if (response.contentLength > _mostBytes) return null;
        return _take(response);
      }
      // What comes with it goes unread, however long it is.
      await response.listen(null).cancel();
      if (hops.length > _mostRedirects) return null;
      hops.add(next);
    }
  }

  static bool _isBusy(int status) =>
      const {408, 425, 429, 500, 502, 503, 504}.contains(status);

  /// Asks the last of [hops]. The client would lead on by a rule of its own. It
  /// refuses every address but http and https.
  Future<HttpClientResponse> _ask(
    List<Uri> hops,
    Map<String, String> headers,
  ) async {
    final request = await _client.getUrl(hops.last);
    request.followRedirects = false;
    headersForHop(hops, headers).forEach(request.headers.set);
    return request.close();
  }

  /// Where [response] sends whoever asked [from], or null when it is no
  /// redirect.
  static Uri? _redirectOf(HttpClientResponse response, Uri from) {
    if (!response.isRedirect) return null;
    final address = response.headers.value('location');
    // dart:io makes a letter of each byte. Escaped, they are as they came.
    return address == null
        ? null
        : from.resolve(
            address.replaceAllMapped(
              RegExp('[\x80-\xff]'),
              (byte) => '%${byte[0]!.codeUnitAt(0).toRadixString(16)}',
            ),
          );
  }

  /// All of [content], or null when it is too much. Counted here, for a server
  /// may say nothing of the length, or pack it.
  static Future<Uint8List?> _take(Stream<List<int>> content) async {
    final bytes = BytesBuilder(copy: false);
    await for (final part in content) {
      bytes.add(part);
      if (bytes.length > _mostBytes) return null;
    }
    return bytes.takeBytes();
  }

  static FetchedSubtitle? _subtitleOf(Uint8List? bytes, String? ending) =>
      bytes == null || _leadsElsewhere(bytes)
      ? null
      : FetchedSubtitle(bytes, ending: ending ?? '');

  /// Whether mpv would take [bytes] for a text that leads elsewhere: a
  /// playlist, a cue sheet, SDP, DASH, its own EDL or FFmpeg's. It would go
  /// there with the headers of the film, or open files of this computer: it
  /// trusts what lies on the disk.
  static bool _leadsElsewhere(Uint8List bytes) {
    final text = latin1.decode(bytes);
    return _list.hasMatch(text) ||
        _sdp.hasMatch(text) ||
        _dash.every((word) => word.hasMatch(text));
  }

  /// What a list begins with, behind a BOM and blanks (C2 A0 is one). A cue
  /// sheet is made of commands only, so any may come first. mpv looks for one
  /// in the first 512 bytes, and skipping more blanks could take seconds.
  static final _list = RegExp(
    r'^(?:\xEF\xBB\xBF)?[\s\xC2]{0,512}'
    r'(?:#EXTM3U|# mpv EDL|ffconcat version 1\.0|'
    r'(?:CATALOG|CDTEXTFILE|FILE|FLAGS|INDEX|ISRC|MCN|MESSAGE|PERFORMER|'
    r'POSTGAP|PREGAP|REM|SONGWRITER|TITLE|TRACK)[\s\xC2])',
    caseSensitive: false,
  );

  /// The address in an SDP. mpv would send packets there. This finds it five
  /// times as fast as a search for the text.
  static final _sdp = RegExp('c=IN IP');

  /// FFmpeg takes for DASH what has both, wherever they are. The first alone
  /// turns up by chance in a large image subtitle.
  static final _dash = [
    RegExp('<MPD', caseSensitive: false),
    RegExp('dash:profile|3GPP:PSS:profile:DASH1', caseSensitive: false),
  ];

  static const _mostBytes = 10 * 1024 * 1024;
  static const _mostRedirects = 10;

  static String? _endingOf(Uri address) {
    final ending = p.url.extension(address.path).toLowerCase();
    return _endings.contains(ending) ? ending : null;
  }

  /// Those mpv takes for a subtitle's (`sub-auto-exts`).
  static const _endings = {
    ...{'.ass', '.idx', '.lrc', '.mks', '.pgs', '.rt', '.sbv', '.scc', '.smi'},
    ...{'.srt', '.srv3', '.ssa', '.sub', '.sup', '.utf', '.utf-8', '.utf8'},
    ...{'.vtt', '.ytt'},
  };
}

/// A subtitle as its source has it, undecoded.
@immutable
final class FetchedSubtitle {
  const FetchedSubtitle(this.bytes, {this.ending = ''}) : _index = null;

  /// A VobSub, which is two files: its pictures, and the [index] to them.
  const FetchedSubtitle.vobSub(this.bytes, Uint8List index)
    : ending = '.sub',
      _index = index;

  final Uint8List bytes;
  final Uint8List? _index;

  /// The one of its name, such as `.srt`, or empty when mpv doesn't know it.
  final String ending;

  /// Gives [use] the path of a file with the subtitle in it. The file is gone
  /// when [use] is through: once mpv has answered it needs only what it has
  /// read, or an image subtitle's file that it holds open.
  ///
  /// The name is another each time, and says nothing of where the subtitle came
  /// from. Fails when there is no room for it, or as [use] does.
  Future<T> withFile<T>(Future<T> Function(String path) use) async {
    unawaited(deleteLeftovers());
    // Only this user can look into it.
    final folder = await Directory.systemTemp.createTemp(_prefix);
    try {
      final path = p.join(folder.path, p.basename(folder.path));
      final file = File('$path$ending');
      await file.writeAsBytes(bytes);
      final index = _index;
      if (index == null) return await use(file.path);
      // This is the one to open, and leads to the other by its name.
      final first = File('$path.idx');
      await first.writeAsBytes(index);
      return await use(first.path);
    } finally {
      await _delete(folder);
    }
  }
}

const _prefix = 'sky_player_mpv_';

/// Deletes the files a crash has left behind. One that is still wanted is
/// younger than ten minutes, whichever player it belongs to.
@visibleForTesting
Future<void> deleteLeftovers() async {
  final old = DateTime.now().subtract(const Duration(minutes: 10));
  try {
    final all = Directory.systemTemp.list(followLinks: false);
    await for (final folder in all) {
      if (folder is! Directory) continue;
      if (!p.basename(folder.path).startsWith(_prefix)) continue;
      if ((await folder.stat()).modified.isBefore(old)) await _delete(folder);
    }
  } on FileSystemException {
    // The next one tries again.
  }
}

Future<void> _delete(Directory folder) async {
  try {
    await folder.delete(recursive: true);
  } on FileSystemException {
    // On Windows the folder of an open file can stay, until the next cleaning.
  }
}
