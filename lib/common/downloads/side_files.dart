/// The subtitles that a link brings, saved beside its film (plan 5B, R16).
library;

import 'dart:async';
import 'dart:convert' show latin1;
import 'dart:io';
import 'dart:isolate' show Isolate;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show immutable, listEquals, mapEquals, visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show SubtitleFile;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadRoot, DownloadSideFile, RunInWorker;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:skystream/common/downloads/download_places.dart'
    show DownloadName, foldedName, isPathFree, kDownloadsFolder;
import 'package:skystream/common/downloads/saved_files.dart'
    show folderAboveSkystream;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

/// How many of a link's subtitles are saved.
const int kMostSubtitles = 20;

/// How large a subtitle file may be. A script with a lot of styling has a few
/// megabytes; what has more is something else.
const int kLargestSubtitle = 5 * 1024 * 1024;

/// The forms that players read, named as their endings.
enum SubtitleForm { srt, vtt, ass }

/// The form of the subtitle file [bytes], by its text, or null when it is
/// something else: a web page, a playlist, an archive.
SubtitleForm? subtitleFormOf(List<int> bytes) {
  final text = _headOf(bytes);
  if (text.startsWith('WEBVTT')) return SubtitleForm.vtt;
  if (_script.hasMatch(text)) return SubtitleForm.ass;
  if (text.startsWith('<') || text.startsWith('#EXTM3U')) return null;
  return _times.hasMatch(text) ? SubtitleForm.srt : null;
}

/// The first section of a SubStation Alpha script, with comments above it.
final RegExp _script = RegExp(
  r'^(?:;[^\n]*\n|\s)*\[(?:script info|v4\+? styles|events)\]',
  caseSensitive: false,
);

/// `00:01:02,500 --> 00:01:04,000`, as in SubRip.
final RegExp _times = RegExp(
  r'\d{1,2}:\d{2}:\d{2}[,.]\d{1,3}\s*-->\s*\d{1,2}:\d{2}:\d{2}',
);

/// The beginning of [bytes] as text. Only its plain letters have to be right,
/// which are the same in every code page.
String _headOf(List<int> bytes) {
  final head = Uint8List.fromList(bytes.take(16 * 1024).toList());
  String wide(Endian endian) {
    final data = ByteData.sublistView(head);
    return String.fromCharCodes([
      for (var i = 2; i + 1 < head.length; i += 2) data.getUint16(i, endian),
    ]);
  }

  final text = switch (head) {
    [0xFF, 0xFE, ...] => wide(Endian.little),
    [0xFE, 0xFF, ...] => wide(Endian.big),
    [0xEF, 0xBB, 0xBF, ...] => latin1.decode(Uint8List.sublistView(head, 3)),
    _ => latin1.decode(head),
  };
  return text.trimLeft();
}

/// A subtitle that a download still waits for. The row keeps it with its link.
///
/// Its address and its headers can hold a token, so no text of this class shows
/// them.
@immutable
final class WantedSubtitle {
  const WantedSubtitle({
    required this.url,
    required this.label,
    this.lang,
    this.headers,
    this.file,
    this.hasFailed = false,
    this.isList = false,
  });

  /// The one that [toJson] made [json] of, or null when it isn't one.
  static WantedSubtitle? fromJson(Object? json) {
    if (json case {'url': final String url, 'label': final String label}) {
      return WantedSubtitle(
        url: url,
        label: label,
        lang: switch (json['lang']) {
          final String lang => lang,
          _ => null,
        },
        headers: switch (json['headers']) {
          final Map<String, Object?> headers => {
            for (final MapEntry(key: name, :value) in headers.entries)
              if (value is String) name: value,
          },
          _ => null,
        },
        file: switch ((json['path'], json['root'])) {
          (final String path, null) => DownloadFile(path),
          (final String path, final String name)
              when DownloadRoot.values.any((root) => root.name == name) =>
            DownloadFile(path, root: DownloadRoot.values.byName(name)),
          _ => null,
        },
        hasFailed: json['failed'] == true,
        isList: json['list'] == true,
      );
    }
    return null;
  }

  final String url;

  /// Its name in the player's list.
  final String label;

  /// Its language as the link says it, or null when that says nothing.
  final String? lang;

  /// What it is asked for with, when it has headers of its own. Else it goes with
  /// those of the film's link.
  final Map<String, String>? headers;

  /// Where it goes, once that is known. After a kill in the middle it goes there
  /// again, so none is left lying about.
  final DownloadFile? file;

  /// Whether it couldn't be had once. The second time it is left out.
  final bool hasFailed;

  /// Whether it is a track of the stream's own (`StreamTracks`): a list is at
  /// [url], and its parts become the file.
  final bool isList;

  WantedSubtitle _with({DownloadFile? file, bool? hasFailed}) => WantedSubtitle(
    url: url,
    label: label,
    lang: lang,
    headers: headers,
    file: file ?? this.file,
    hasFailed: hasFailed ?? this.hasFailed,
    isList: isList,
  );

  Map<String, Object?> toJson() => {
    'url': url,
    'label': label,
    'lang': ?lang,
    'headers': ?headers,
    'path': ?file?.path,
    'root': ?file?.root?.name,
    if (hasFailed) 'failed': true,
    if (isList) 'list': true,
  };

  @override
  bool operator ==(Object other) =>
      other is WantedSubtitle &&
      other.url == url &&
      other.label == label &&
      other.lang == lang &&
      mapEquals(other.headers, headers) &&
      other.file == file &&
      other.hasFailed == hasFailed &&
      other.isList == isList;

  @override
  int get hashCode =>
      Object.hash(url, label, lang, headers?.length, file, hasFailed);

  @override
  String toString() => 'WantedSubtitle($label, $lang, hasFailed: $hasFailed)';
}

/// Those of [offered] that are saved: each address once, [kMostSubtitles] at
/// most, those in [appLanguage] (a code such as `hi`) first, then the English
/// ones. [languageName] names the language of a code or a label.
List<WantedSubtitle> subtitlesToSave(
  List<SubtitleFile>? offered, {
  required String appLanguage,
  required String? Function(String tag) languageName,
}) {
  final own = languageName(appLanguage);
  final english = languageName('en');
  final seen = <String>{};
  final ranked = <(int, WantedSubtitle)>[];
  for (final SubtitleFile(:url, :label, :lang) in offered ?? const []) {
    final (:address, :headers) = _sourceOf(url);
    if (address == null || !seen.add('$address')) continue;
    final name = languageName(lang ?? '') ?? languageName(label);
    final rank = name == null
        ? 2
        : name == own
        ? 0
        : name == english
        ? 1
        : 2;
    ranked.add((
      rank,
      WantedSubtitle(
        url: '$address',
        label: label,
        lang: lang,
        headers: headers,
      ),
    ));
  }
  return [
    for (final rank in [0, 1, 2])
      for (final (own, subtitle) in ranked)
        if (own == rank) subtitle,
  ].take(kMostSubtitles).toList();
}

/// Where [url] leads, null unless that is a web address, and the headers it has
/// of its own. An address of our own proxy ends with this start of the app: the
/// one behind it counts, and so do the headers that the proxy would send.
({Uri? address, Map<String, String>? headers}) _sourceOf(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return (address: null, headers: null);
  final behind = LocalProxyService.unwrap(uri);
  final real = behind?.url ?? uri;
  final isWeb = real.isScheme('http') || real.isScheme('https');
  return (
    address: isWeb && real.host.isNotEmpty ? real : null,
    headers: behind?.headers,
  );
}

/// Says that the subtitle [wanted] is about to be written as [file], and answers
/// whether to go on: not when the download has gone meanwhile.
///
/// The row lists the file from then on, so that whatever is there goes with the
/// download, also after a kill in the middle.
typedef NoteSideFile = Future<bool> Function(
  WantedSubtitle wanted,
  DownloadSideFile file,
);

/// Where the side file at [path] grows: it gets its name when it is whole, so no
/// player meets half of one. After a kill it can be left, and goes with the side
/// file.
String partOfSideFile(String path) => '$path.part';

/// Fetches subtitles and puts them beside their film.
class SideFiles {
  SideFiles({
    required this._dio,
    required this._languageName,
    this._documents,
    this.limit = const Duration(seconds: 20),
    @visibleForTesting this._runInWorker = Isolate.run,
    @visibleForTesting this._isFree = isPathFree,
  });

  final Dio _dio;
  final String? Function(String tag) _languageName;

  /// The app's own Documents folder, on iOS alone (`DownloadFile.at`).
  final String? _documents;

  /// How long one may take, from the question to its last byte.
  final Duration limit;

  final RunInWorker _runInWorker;

  /// Runs in the worker, so it is a top-level or static function.
  final bool Function(String path) _isFree;

  /// Saves each of [wanted] beside the film at [beside], a full path without an
  /// ending, and answers which are still missing. It never throws.
  ///
  /// - They are asked for with [headers], those of the film's link. [isHome]
  ///   says whether an address is of the film's own site and as safe as the
  ///   film's: no other one gets what signs in there ([_signsIn]), and without
  ///   it none does. That is the player's rule (`headersBeside`).
  /// - Their names are `<film>.<language>.<ending>`, so that other players find
  ///   them too. [others] are the side files that the row lists already.
  /// - One that can't be had is still missing the first time, and left out the
  ///   second. What is no subtitle, or too large, is left out at once.
  /// - The film's folder is made when it isn't there yet, as before a download
  ///   has begun, but only below a `Skystream` that is.
  /// - A file is there whole or not at all ([partOfSideFile]), and never in the
  ///   place of one that somebody else has put there.
  /// - A stream's own track ([WantedSubtitle.isList]) is what [readTrack] gives,
  ///   nothing where that is null, and still missing where it throws, or where
  ///   nobody can read it.
  /// - With [cancel] it ends as soon as nothing is being written any more, and
  ///   what isn't there is still missing.
  Future<List<WantedSubtitle>> fetch(
    List<WantedSubtitle> wanted, {
    required String beside,
    required NoteSideFile note,
    Map<String, String>? headers,
    bool Function(Uri address)? isHome,
    List<DownloadSideFile> others = const [],
    Future<Uint8List?> Function(WantedSubtitle wanted)? readTrack,
    CancelToken? cancel,
  }) async {
    final stop = cancel ?? CancelToken();
    final missing = List<WantedSubtitle?>.filled(wanted.length, null);
    final names = _Names({
      for (final other in others)
        if (other.file.fullPath(documents: _documents) case final path?)
          foldedName(path),
    });
    var next = 0;
    Future<void> work() async {
      while (next < wanted.length) {
        final at = next++;
        missing[at] = stop.isCancelled
            ? wanted[at]
            : await _save(
                wanted[at],
                beside: beside,
                note: note,
                headers: _headersFor(wanted[at], headers, isHome),
                readTrack: readTrack,
                names: names,
                stop: stop,
              );
      }
    }

    await Future.wait([for (var i = 0; i < _atOnce; i++) work()]);
    return [...missing.nonNulls];
  }

  static const int _atOnce = 3;

  /// Saves [wanted], and answers what is still missing of it, or null when it is
  /// there or left out.
  Future<WantedSubtitle?> _save(
    WantedSubtitle wanted, {
    required String beside,
    required NoteSideFile note,
    required Map<String, String> headers,
    required Future<Uint8List?> Function(WantedSubtitle wanted)? readTrack,
    required _Names names,
    required CancelToken stop,
  }) async {
    var here = wanted;
    try {
      if (wanted.isList && readTrack == null) return await _failed(here);
      final bytes = wanted.isList
          ? await readTrack!(wanted)
          : await _bytesOf(wanted, headers, stop);
      final form = bytes == null ? null : subtitleFormOf(bytes);
      if (bytes == null || form == null) return await _leftOut(wanted);

      final path = await names.turn(
        () => _placeOf(wanted, beside, bytes, form, names),
      );
      if (path == null) return await _failed(here);
      final file = DownloadFile.at(path, documents: _documents);
      here = here._with(file: file);
      if (stop.isCancelled) return here;
      final goesOn = await note(
        here,
        DownloadSideFile(file: file, label: wanted.label, lang: wanted.lang),
      );
      if (!goesOn) stop.cancel();
      if (stop.isCancelled) return here;
      return await _writeInWorker(path, bytes) ? null : await _failed(here);
    } on Object {
      // No text of it: it would show the address or the title.
      return stop.isCancelled ? here : _failed(here);
    }
  }

  /// [subtitle] after a failure: still missing the first time.
  Future<WantedSubtitle?> _failed(WantedSubtitle subtitle) async {
    if (!subtitle.hasFailed) return subtitle._with(hasFailed: true);
    return _leftOut(subtitle);
  }

  /// Gives [subtitle] up, with what a kill or a full drive has left of it.
  Future<WantedSubtitle?> _leftOut(WantedSubtitle subtitle) async {
    if (subtitle.file?.fullPath(documents: _documents) case final path?) {
      await _runInWorker(() => _drop(partOfSideFile(path)))
          .timeout(limit, onTimeout: () {});
    }
    return null;
  }

  /// Writes [bytes] as [path], and answers whether they are there. A method of its
  /// own, since a closure takes along what others beside it use, and the worker
  /// can't have the client.
  Future<bool> _writeInWorker(String path, Uint8List bytes) =>
      _runInWorker(() => _write(path, bytes))
          .timeout(limit, onTimeout: () => false);

  static bool _write(String path, Uint8List bytes) {
    final part = File(partOfSideFile(path));
    try {
      final folder = part.parent;
      final films = p.join(folderAboveSkystream(path), kDownloadsFolder);
      if (!folder.existsSync() &&
          p.isWithin(films, folder.path) &&
          Directory(films).existsSync()) {
        folder.createSync(recursive: true);
      }
      part
        ..writeAsBytesSync(bytes, flush: true)
        ..renameSync(path);
      return true;
    } on FileSystemException {
      _drop(part.path);
      return false;
    }
  }

  static void _drop(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException {
      // There was nothing.
    }
  }

  /// What the site gives for [wanted], or null when that is too large for a
  /// subtitle.
  ///
  /// Redirects are followed here, since dart:io hands every header but Cookie
  /// and Authorization on, a service's own token too. Once they lead to another
  /// site, what signs in stays behind and isn't taken up again.
  Future<Uint8List?> _bytesOf(
    WantedSubtitle wanted,
    Map<String, String> headers,
    CancelToken stop,
  ) async {
    // One token for each request: a file that is too large ends alone, and an
    // answer that only leads on isn't read.
    var own = CancelToken();
    unawaited(stop.whenCancel.then((_) => own.cancel()));
    final bytes = BytesBuilder(copy: false);
    var isTooLarge = false;
    Future<void> read() async {
      var at = Uri.parse(wanted.url);
      var goAlong = headers;
      for (var left = _hopsMost; ; left--) {
        final answer = await _dio.getUri<ResponseBody>(
          at,
          cancelToken: own,
          options: Options(
            headers: goAlong,
            responseType: ResponseType.stream,
            followRedirects: false,
            validateStatus: (status) =>
                status != null &&
                (status >= 200 && status < 300 || _hops.contains(status)),
            extra: const {SkyNetExtra.noCoalesce: true},
          ),
        );
        if (!_hops.contains(answer.statusCode)) {
          await for (final piece in answer.data!.stream) {
            bytes.add(piece);
            if (bytes.length > kLargestSubtitle) {
              isTooLarge = true;
              return;
            }
          }
          return;
        }
        final next = answer.headers.value(HttpHeaders.locationHeader);
        final to = next == null ? null : at.resolve(next);
        final isWeb =
            to != null && (to.isScheme('http') || to.isScheme('https'));
        if (!isWeb || left == 0) throw const _LeadsNowhere();
        if (!_isSameSite(at, to)) {
          goAlong = {
            for (final MapEntry(key: name, :value) in goAlong.entries)
              if (!_signsIn.hasMatch(name)) name: value,
          };
        }
        at = to;
        own.cancel();
        own = CancelToken();
        if (stop.isCancelled) own.cancel();
      }
    }

    try {
      await read().timeout(limit);
    } finally {
      own.cancel();
    }
    return isTooLarge ? null : bytes.takeBytes();
  }

  /// The most redirects that are followed to a subtitle.
  static const int _hopsMost = 5;

  static const Set<int> _hops = {301, 302, 303, 307, 308};

  /// Whether [to] is the site of [from], or the same over TLS.
  static bool _isSameSite(Uri from, Uri to) =>
      from.host == to.host &&
      (from.scheme == to.scheme && from.port == to.port ||
          from.isScheme('http') && from.port == 80 && to.port == 443);

  /// A path beside the film at [beside] for the [bytes] of [wanted], one that
  /// nothing is at and nobody else gets. Null when there is none, or the drive
  /// says nothing.
  ///
  /// The one it had before is the first, also with these very bytes in it: then
  /// it was written, and a kill came before anybody noted that. Anything else
  /// there is somebody else's.
  Future<String?> _placeOf(
    WantedSubtitle wanted,
    String beside,
    Uint8List bytes,
    SubtitleForm form,
    _Names names,
  ) async {
    final before = wanted.file?.fullPath(documents: _documents);
    final language = _languageOf(wanted);
    final isFree = _isFree;
    final taken = names.taken;
    final path = await _runInWorker(() {
      if (before != null &&
          before.endsWith('.${form.name}') &&
          (isFree(before) || _holds(before, bytes))) {
        return before;
      }
      // 200 bytes are the film's, and a system takes 255 for the whole name.
      final tag = language.isEmpty
          ? 'subtitle'
          : DownloadName.safe(language, room: 170);
      for (var i = 1; i <= kMostSubtitles * 2; i++) {
        final path = '$beside.$tag${i == 1 ? '' : '.$i'}.${form.name}';
        if (!taken.contains(foldedName(path)) && isFree(path)) return path;
      }
      return null;
    }).timeout(limit, onTimeout: () => null);
    if (path != null) names.taken.add(foldedName(path));
    return path;
  }

  /// Whether [bytes] are what is in the file at [path].
  static bool _holds(String path, Uint8List bytes) {
    try {
      final file = File(path);
      return file.lengthSync() == bytes.length &&
          listEquals(file.readAsBytesSync(), bytes);
    } on FileSystemException {
      return false;
    }
  }

  /// What a file's name says of the language of [subtitle], or '' when nothing
  /// is known.
  String _languageOf(WantedSubtitle subtitle) {
    final WantedSubtitle(:lang, :label) = subtitle;
    if (lang != null && _code.hasMatch(lang)) return lang.toLowerCase();
    return (_languageName(lang ?? '') ?? _languageName(label) ?? label).trim();
  }

  /// `en`, `eng`, `pt-BR`.
  static final RegExp _code = RegExp(r'^[a-zA-Z]{2,3}(?:-[a-zA-Z0-9]{2,8})*$');

  /// The names of the headers that sign in: Cookie, Authorization, and what
  /// media servers and other services have in their place, such as
  /// `X-Emby-Token`. The player's list (`stream_resolver.dart`), which nothing
  /// here may import.
  static final RegExp _signsIn = RegExp(
    r'^cookie$|token|auth|session|secret|password|credential|jwt|api[-_]?key',
    caseSensitive: false,
  );

  /// [headers] as they go to the address of [wanted]. Headers of its own were
  /// given for that very address, so all of them go.
  static Map<String, String> _headersFor(
    WantedSubtitle wanted,
    Map<String, String>? headers,
    bool Function(Uri address)? isHome,
  ) {
    final own = wanted.headers;
    final goesHome =
        own != null || (isHome?.call(Uri.parse(wanted.url)) ?? false);
    return {
      for (final MapEntry(key: name, :value)
          in (own ?? headers ?? const {}).entries)
        if (switch (name.toLowerCase()) {
          // The film's own.
          'range' || 'host' || 'accept-encoding' || 'content-length' => false,
          final low => goesHome || !_signsIn.hasMatch(low),
        })
          name: value,
    };
  }
}

/// A redirect that ends nowhere a subtitle can be. It says nothing of where.
class _LeadsNowhere implements Exception {
  const _LeadsNowhere();
}

/// The names that are given out, one after the other.
class _Names {
  _Names(this.taken);

  /// Full paths by their [foldedName].
  final Set<String> taken;

  Future<void> _last = Future.value();

  Future<T> turn<T>(Future<T> Function() work) {
    final mine = _last.then((_) => work());
    _last = mine.then((_) {}, onError: (Object _) {});
    return mine;
  }
}
