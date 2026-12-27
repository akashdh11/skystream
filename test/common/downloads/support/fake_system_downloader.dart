import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart' show OrderWords;
import 'package:skystream/common/downloads/package_executor.dart';

/// iOS's own downloader as the package shows it, played on this Mac.
///
/// It really asks, and does what was read in the package's source and in Apple's
/// words: it goes on while nobody listens, and then nobody hears of the end. It
/// keeps a part only when the site gives ranges and a mark. To go on it sends the
/// old request, to where the link had led by then, and whatever the answer is,
/// the part is used up. Only another request can be put in its place.
final class FakeSystem {
  FakeSystem(this._temp);

  final Directory _temp;
  final HttpClient _client = HttpClient();
  final Map<String, FakeTask> tasks = {};
  final Map<String, FakePart> parts = {};

  /// All that was handed over, in order.
  final List<({SystemOrder order, bool withPart})> orders = [];

  bool failsToOpen = false;

  /// Whether it takes nothing that it should go on with.
  bool refusesParts = false;

  /// Whether it keeps a part in a way in which no other request can be put.
  bool keepsRequestsClosed = false;

  FakeSystemDownloader? _listener;
  int _files = 0;

  /// What the app sees of it. There is one at a time.
  FakeSystemDownloader connect() => _listener = FakeSystemDownloader._(this);

  /// The person has swiped the app away: all that runs is ended.
  Future<void> swipe() async {
    for (final task in [...tasks.values]) {
      await task.stop(keepsPart: true);
    }
  }

  void _tell(SystemNews news) => _listener?._tell(news);

  Future<void> close() async {
    for (final task in [...tasks.values]) {
      await task.stop(keepsPart: false);
    }
    _client.close(force: true);
  }
}

final class FakePart {
  FakePart(this.order, this.file, this.mark, {required this.at});

  /// The request that is sent again.
  final SystemOrder order;

  /// Where it is sent.
  final Uri at;
  final File file;
  final String mark;
}

final class FakeTask {
  FakeTask(this._system, this.order, this._part) {
    unawaited(_run());
  }

  final FakeSystem _system;

  /// What the app has handed over.
  final SystemOrder order;
  final FakePart? _part;
  final Completer<void> _stopped = Completer();
  final Completer<void> _over = Completer();
  bool _keepsPart = false;

  Future<void> stop({required bool keepsPart}) {
    _keepsPart = keepsPart;
    if (!_stopped.isCompleted) _stopped.complete();
    return _over.future;
  }

  Future<void> _run() async {
    SystemEnd end;
    try {
      end = await _fetch();
    } on Object {
      end = SystemFailed(order.id, order.number);
    }
    _system.tasks.remove(order.id);
    _system._tell(end);
    _over.complete();
  }

  Future<SystemEnd> _fetch() async {
    final SystemOrder(:id, :number) = order;
    final file =
        _part?.file ??
        File(p.join(_system._temp.path, 'system-${_system._files++}.tmp'));
    // What it asks for is the part's own request, whatever the order says.
    final sent = _part?.order ?? order;
    final from = _part == null ? 0 : await file.length();
    HttpClientResponse? answer;
    IOSink? sink;
    StreamSubscription<List<int>>? lines;
    try {
      var at = _part?.at ?? Uri.parse(sent.address);
      final request = await _system._client.getUrl(at);
      sent.headers.forEach(request.headers.set);
      if (_part case final part?) {
        request.headers
          ..set('Range', 'bytes=$from-')
          ..set('If-Range', part.mark);
      }
      final coming = request.close();
      await Future.any([coming, _stopped.future]);
      if (_stopped.isCompleted) {
        request.abort();
        coming.ignore();
        return _keepsPart && _part != null
            ? _pause(file, _part.mark, at)
            : SystemCancelled(id, number);
      }
      answer = await coming;
      for (final hop in answer.redirects) {
        at = at.resolveUri(hop.location);
      }
      final isFilm = answer.statusCode == 200 || answer.statusCode == 206;
      final goesOn = answer.statusCode == 206 && _part != null;
      if (!goesOn && await file.exists()) await file.delete();
      var bytes = goesOn ? from : 0;
      final length = answer.contentLength;
      final total = length < 0 ? null : bytes + length;
      sink = file.openWrite(mode: FileMode.append);
      final done = Completer<Object?>();
      lines = answer.listen(
        (some) {
          if (bytes == (goesOn ? from : 0)) _tell(SystemRuns(id, number));
          sink!.add(some);
          bytes += some.length;
          if (total != null) {
            _tell(SystemRuns(id, number, bytes: bytes, total: total));
          }
        },
        onError: (Object error) => done.complete(error),
        onDone: () => done.complete(null),
        cancelOnError: true,
      );
      final error = await Future.any([
        done.future,
        _stopped.future.then((_) => 'stopped'),
      ]);
      await lines.cancel();
      await sink.close();
      final mark = answer.headers.value('etag');
      final canGoOn =
          isFilm &&
          mark != null &&
          bytes > 0 &&
          (goesOn || answer.headers.value('accept-ranges') == 'bytes');
      if (_stopped.isCompleted) {
        if (!_keepsPart) {
          await file.delete();
          return SystemCancelled(id, number);
        }
        return canGoOn ? _pause(file, mark, at) : SystemFailed(id, number);
      }
      if (error != null) {
        if (canGoOn) _system.parts[id] = FakePart(sent, file, mark, at: at);
        return SystemFailed(id, number);
      }
      if (!isFilm) {
        await file.delete();
        return SystemFailed(id, number, status: answer.statusCode);
      }
      await Directory(p.dirname(order.file)).create(recursive: true);
      await file.rename(order.file);
      return SystemArrived(id, number);
    } on Object {
      await lines?.cancel();
      await sink?.close();
      return SystemFailed(id, number);
    }
  }

  SystemEnd _pause(File file, String mark, Uri at) {
    _system.parts[order.id] = FakePart(
      _part?.order ?? order,
      file,
      mark,
      at: at,
    );
    return SystemPaused(order.id, order.number);
  }

  void _tell(SystemNews news) => _system._tell(news);
}

final class FakeSystemDownloader implements SystemDownloader {
  FakeSystemDownloader._(this._system);

  final FakeSystem _system;
  final StreamController<SystemNews> _news = StreamController.broadcast(
    sync: true,
  );

  void _tell(SystemNews news) {
    if (!_news.isClosed) _news.add(news);
  }

  /// Says something that the system has not done.
  void say(SystemNews news) => _tell(news);

  @override
  Stream<SystemNews> get news => _news.stream;

  bool get isClosed => _news.isClosed;

  @override
  Future<Map<String, int?>> open() async {
    if (_system.failsToOpen) throw StateError('made up');
    return {
      for (final MapEntry(key: id, value: task) in _system.tasks.entries)
        id: task.order.number,
    };
  }

  @override
  Future<bool> hand(
    SystemOrder order, {
    required bool withPart,
    bool leadsElsewhere = false,
  }) async {
    if (_system.tasks.containsKey(order.id)) {
      throw StateError('The system has one of that id.');
    }
    _system.orders.add((order: order, withPart: withPart));
    var part = _system.parts.remove(order.id);
    if (withPart && (part == null || _system.refusesParts)) return false;
    if (withPart && leadsElsewhere) {
      if (_system.keepsRequestsClosed) return false;
      final FakePart(:file, :mark) = part!;
      part = FakePart(order, file, mark, at: Uri.parse(order.address));
    }
    _system.tasks[order.id] = FakeTask(_system, order, withPart ? part : null);
    return true;
  }

  @override
  Future<KeptPart?> partOf(String id) async => switch (_system.parts[id]) {
    final part? => KeptPart(
      address: part.order.address,
      headers: part.order.headers,
      linkMark: part.order.linkMark,
      bytes: await part.file.length(),
    ),
    null => null,
  };

  @override
  Future<void> dropPart(String id) async => _system.parts.remove(id);

  @override
  Future<void> stop(String id, {required bool keepsPart}) async =>
      _system.tasks[id]?.stop(keepsPart: keepsPart);

  @override
  Future<void> close() async {
    if (_system._listener == this) _system._listener = null;
    await _news.close();
  }
}

/// iOS 26's own progress, as far as the executor uses it.
final class FakeProgress implements SystemProgress {
  final StreamController<String> cancels = StreamController.broadcast();

  /// The cancelled ones of which was told that they stand still.
  final List<String> paused = [];

  /// Called at each of them, in that moment.
  void Function(String id)? onPaused;

  /// What it shows, by id, and how those that it no longer shows have ended.
  final Map<String, ({OrderWords words, int bytes, int total})> shown = {};
  final Map<String, bool?> ended = {};

  @override
  Stream<SystemCancel> get cancelled =>
      cancels.stream.map((id) => (id: id, isPaused: () => _isPaused(id)));

  void _isPaused(String id) {
    paused.add(id);
    onPaused?.call(id);
  }

  /// Those that were shown anew.
  final List<String> anew = [];

  /// Whether the app wants to run on for a moment out of sight.
  bool isAwake = false;

  @override
  void show(
    String id,
    OrderWords words, {
    required int bytes,
    required int total,
    bool isAnew = false,
  }) {
    if (isAnew) anew.add(id);
    shown[id] = (words: words, bytes: bytes, total: total);
  }

  @override
  void keepAwake({required bool isOn}) => isAwake = isOn;

  @override
  void end(String id, OrderWords? words, {bool? isDone}) {
    shown.remove(id);
    ended[id] = isDone;
  }
}
