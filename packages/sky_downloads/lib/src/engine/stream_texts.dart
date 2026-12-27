import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../hls/hls_list.dart';
import '../hls/joiner.dart';
import '../hls/part_clock.dart';
import '../hls/text_joiner.dart';
import '../limits.dart';
import 'ahead_room.dart';
import 'answer.dart';
import 'asker.dart';
import 'part_fetch.dart';
import 'site_cookies.dart';
import 'stop_sign.dart';
import 'stream_lists.dart';

/// Makes one file of each subtitle track of a stream (plan 5D, R5).
///
/// A track comes in as many parts as its film, and its times count by the
/// film's clock, which begins anywhere and anew after each break. The file
/// counts from the film's beginning.
///
/// All tracks of a film go through the same one: it fetches two things at a
/// time, whatever is asked of it, and each beginning of the film once.
final class StreamTexts {
  /// [link] is the stream's own, with the rules for its lists, and [picture] the
  /// list whose parts are saved.
  StreamTexts(
    this._asker,
    this._link, {
    required this._picture,
    this._limits = const EngineLimits(),
    this.partsMost = 20,
    this.bytesMost = 5 * 1024 * 1024,
  });

  final Asker _asker;
  final SiteLink _link;
  final HlsMedia _picture;
  final EngineLimits _limits;

  /// How many parts a track may have that isn't wanted however long it is.
  final int partsMost;

  /// How large a file may be.
  final int bytesMost;

  final SiteCookies _cookies = SiteCookies();
  final StopSign _stop = StopSign();
  late final PartSource _source = PartSource(
    _asker,
    _link,
    cookies: _cookies,
    room: AheadRoom(() => bytesMost),
    isInCompany: () => true,
    onBytes: (_) {},
    limits: _limits,
  );

  int _atWork = 0;
  final Queue<Completer<void>> _waiting = Queue();
  final Map<int, Future<int?>> _clocks = {};

  /// The last files of which several parts are stretches: each can be as large as
  /// [bytesMost], and a list can name thousands.
  final Map<Uri, Future<Fetched<Uint8List>>> _files = {};

  /// When each stretch of the picture begins.
  late final List<Duration> _starts = () {
    final starts = <Duration>[];
    final all = startsOf(_picture);
    for (final (k, stretch) in stretchesOf(_picture).indexed) {
      if (stretch == starts.length) starts.add(all[k]);
    }
    return starts;
  }();

  /// The file of the track whose list is at [address]. One without a list, a
  /// single file, is fetched as it is.
  ///
  /// - [CameTooLarge]: it has more than [partsMost] parts and isn't wanted
  ///   [anyLength], or it is larger than any subtitle.
  /// - [CameDamaged]: it is no text, or nobody says anything in it.
  /// - [NotCame]: something of it isn't there now. With [canLack] a tenth of its
  ///   parts may be missing: the others are better than nothing.
  Future<Fetched<Uint8List>> read(
    Uri address, {
    bool anyLength = true,
    bool canLack = false,
  }) async {
    final Uint8List first;
    final Uri from;
    switch (await _inTurn(() => _whole(address))) {
      case WholeCame(:final bytes, from: final at):
        (first, from) = (bytes, at);
      case final WholeNot not:
        return _not(not);
      case WholeTooLong():
        return const CameTooLarge();
    }
    if (!StreamLists.beginsAsList(first)) return Came(first);
    final HlsMedia list;
    try {
      switch (StreamLists.listIn(_textOf(first), from, _link)) {
        case final HlsMedia parts:
          list = parts;
        case HlsMaster():
          return const CameDamaged();
      }
    } on HlsFault {
      return const CameDamaged();
    }
    final parts = list.parts;
    if (parts.length > partsMost && !anyLength) return const CameTooLarge();
    // With a header they are pictures or text in an mp4, which nobody here reads.
    if (parts.any(
      (part) => part.head != null || !(part.lock?.isOpenable ?? true),
    )) {
      return const CameDamaged();
    }

    var bytes = 0;
    var lacking = 0;
    NotHere? end;
    final mayLack = canLack ? parts.length ~/ 10 : 0;
    final texts = await Future.wait([
      for (final part in parts)
        _inTurn(() async {
          if (end != null) return null;
          if (_stop.isGiven) {
            end = const NotWanted();
            return null;
          }
          final NotHere not;
          switch (await _textAt(part)) {
            case Came(:final it)
                when parts.length == 1 || it.isEmpty || _isVtt(it):
              if ((bytes += it.length) > bytesMost) end = const CameTooLarge();
              return it;
            case Came():
              // A page in a part's place is as good as a refusal.
              not = const NotCame(Refused(status: 200, inCompany: true));
            case final NotHere it:
              not = it;
          }
          if (++lacking > mayLack) end = not;
          return null;
        }),
    ]);
    if (end case final end?) return end;
    if (texts case [final only?] when !_isVtt(only)) return Came(only);
    return _joined(list, stretchesOf(list, picture: _picture), texts);
  }

  /// Ends all that is on its way, for good.
  Future<void> leave() async {
    _stop.give();
    await _source.leave();
  }

  Future<Fetched<Uint8List>> _joined(
    HlsMedia list,
    List<int> stretches,
    List<Uint8List?> texts,
  ) async {
    final stretchOf = [
      for (final stretch in stretches)
        stretch < _starts.length ? stretch : _starts.length - 1,
    ];
    final spoken = {
      for (final (k, text) in texts.indexed)
        if (text != null && _hasLines(text)) stretchOf[k],
    };
    final clocks = Map.fromIterables(
      spoken,
      await Future.wait([for (final stretch in spoken) _clockAt(stretch)]),
    );
    if (_stop.isGiven) return const NotWanted();
    final starts = startsOf(list);
    try {
      final text = joinTexts([
        for (final (k, text) in texts.indexed)
          TextPart(
            text == null ? '' : _textOf(text),
            at: starts[k],
            time: list.parts[k].time,
            stretch: stretchOf[k],
            stretchAt: _starts[stretchOf[k]],
            clock: clocks[stretchOf[k]],
          ),
      ]);
      if (text == null) return const CameDamaged();
      return Came(utf8.encode(text));
    } on FormatException {
      // One part in another form.
      return const CameDamaged();
    }
  }

  /// What the picture's clock says where its [stretch] begins.
  Future<int?> _clockAt(int stretch) => _clocks[stretch] ??= _inTurn(() async {
    final first = stretchesOf(_picture).indexOf(stretch);
    return switch (await _source.beginning(_picture.parts[first])) {
      Came(:final it) => clockOf(it),
      NotHere() => null,
    };
  });

  /// What is in [part], unlocked.
  Future<Fetched<Uint8List>> _textAt(HlsPart part) async {
    final range = part.range;
    // Many parts are stretches of one small file.
    final Fetched<Uint8List> file;
    if (range == null) {
      file = await _fileAt(part.address);
    } else {
      if (!_files.containsKey(part.address) && _files.length == _filesMost) {
        unawaited(_files.remove(_files.keys.first));
      }
      file = await (_files[part.address] ??= _fileAt(part.address));
    }
    switch (file) {
      case final NotHere not:
        unawaited(_files.remove(part.address));
        return not;
      case Came(:final it):
        final Uint8List own;
        if (range == null) {
          own = it;
        } else {
          final to = range.from + range.length;
          if (to > it.length) return const CameDamaged();
          // A copy: a view would keep all of the file.
          own = it.sublist(range.from, to);
        }
        return own.isEmpty ? Came(own) : _source.opened(own, part.lock);
    }
  }

  Future<Fetched<Uint8List>> _fileAt(Uri address) async =>
      switch (await _whole(address)) {
        WholeCame(:final bytes) => Came(bytes),
        // Many a site sends nothing at all where nobody speaks.
        WholeNot(
          verdict: TryAgain(why: TryAgainReason.notUnderstood, status: 200),
        ) =>
          Came(Uint8List(0)),
        final WholeNot not => _not(not),
        WholeTooLong() => const CameTooLarge(),
      };

  /// All that is at [address]. A line that is cut is tried again.
  Future<SiteWhole> _whole(Uri address) async {
    for (var tries = 1; ; tries++) {
      final whole = await _stop.during(
        (stopped) => _asker.whole(
          _link.at(address),
          most: bytesMost,
          inCompany: true,
          cookies: _cookies,
          stopped: stopped,
        ),
      );
      final isCut = switch (whole) {
        WholeNot(
          verdict: TryAgain(
            why: TryAgainReason.cut || TryAgainReason.unreachable,
          ),
        ) =>
          true,
        _ => false,
      };
      if (!isCut || tries == _tries || _stop.isGiven) return whole;
      await _stop.rest(_limits.cutPause);
    }
  }

  NotHere _not(WholeNot not) => _stop.isGiven
      ? const NotWanted()
      : NotCame(not.verdict, isHeldBack: not.isHeldBack);

  /// Does [work] when fewer than two others are being done.
  Future<T> _inTurn<T>(Future<T> Function() work) async {
    if (_atWork == _atOnce) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _atWork++;
    }
    try {
      return await work();
    } finally {
      if (_waiting.isEmpty) {
        _atWork--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }

  static bool _isVtt(Uint8List bytes) =>
      _textOf(bytes).trimLeft().replaceFirst('\ufeff', '').startsWith('WEBVTT');

  static bool _hasLines(Uint8List bytes) => _textOf(bytes).contains('-->');

  static String _textOf(Uint8List bytes) =>
      utf8.decode(bytes, allowMalformed: true);

  static const int _atOnce = 2;
  static const int _filesMost = 4;
  static const int _tries = 3;
}
