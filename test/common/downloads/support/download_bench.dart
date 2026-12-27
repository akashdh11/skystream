// What the tests of the download manager share (plan 5B, Task 5B-8): a device
// with real files and a database in memory, a downloader played by hand, and
// one start of the app after another over both. Every title, address, cookie and
// token is made up.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/download_executor.dart';
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_manager.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/download_ticks.dart';
import 'package:skystream/common/downloads/free_space.dart';
import 'package:skystream/common/downloads/left_films.dart';
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/removal.dart';
import 'package:skystream/common/downloads/saved_copies.dart';
import 'package:skystream/common/downloads/side_files.dart';
import 'package:skystream/common/downloads/stream_subtitles.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/common/playback/player_line.dart';

import '../../../support/fake_download_executor.dart';
import 'saved_device.dart';

/// Goes along with every address, and must never be seen.
const kPlantedToken = 'made-up-0815';

/// A film's, and the site's own cookie.
const kPlantedCookie = 'login=made-up-4711';

MultimediaItem filmOf(int id) => MultimediaItem(
  title: 'Film $id',
  url: 'https://site.test/film/$id',
  posterUrl: '',
  contentType: MultimediaContentType.movie,
);

Episode episodeOf(int number, {String? name, DubStatus dub = DubStatus.none}) =>
    Episode(
      name: name ?? 'Episode $number',
      url: 'https://site.test/watch/$number',
      season: 1,
      episode: number,
      dubStatus: dub,
    );

MultimediaItem seriesOf(int id, {List<Episode>? episodes}) => MultimediaItem(
  title: 'Series $id',
  url: 'https://site.test/series/$id',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: episodes ?? [episodeOf(1), episodeOf(2)],
);

StreamResult linkTo(
  String name, {
  List<SubtitleFile>? subtitles,
  Map<String, String> headers = const {'Cookie': kPlantedCookie},
}) => StreamResult(
  url: 'https://cdn.site.test/$name.mkv?token=$kPlantedToken',
  source: '1080p',
  headers: headers,
  subtitles: subtitles,
);

/// The store of one start of the app: its writes end with the app, and are
/// counted.
class BenchStore extends DownloadRecordStore {
  BenchStore(super.db, this._kill);

  final KillSwitch _kill;

  /// Every write, by its name.
  final writes = <String>[];

  /// Fails every read while it is true, as a damaged database does.
  bool cannotRead = false;

  /// Fails every write while it is true, as on a full drive, and counts them.
  bool cannotWrite = false;
  int refused = 0;

  /// How long a write takes at least, by its name, as on a slow stick.
  final slowly = <String, Duration>{};

  Future<T> _write<T>(String name, Future<T> Function() action) =>
      _kill.step(name, () async {
        if (slowly[name] case final wait?) await Future<void>.delayed(wait);
        if (cannotWrite) {
          refused++;
          throw StateError('no write of $kPlantedToken');
        }
        writes.add(name);
        return action();
      });

  @override
  Future<DownloadRecord?> record(String taskId) => cannotRead
      ? Future.error(StateError('no read of $kPlantedToken'))
      : super.record(taskId);

  @override
  Future<void> save(DownloadRecord r) => _write('save', () => super.save(r));

  @override
  Future<void> setState(
    String taskId,
    DownloadPhase phase, {
    DownloadProblem? problem,
  }) => _write(
    'say ${phase.name}',
    () => super.setState(taskId, phase, problem: problem),
  );

  @override
  Future<void> finish(
    String taskId, {
    required DownloadFile file,
    required int atMs,
    required int bytes,
    DownloadLink? left,
  }) => _write(
    'say done',
    () =>
        super.finish(taskId, file: file, atMs: atMs, bytes: bytes, left: left),
  );

  @override
  Future<void> setSize(
    String taskId, {
    required int? totalBytes,
    required int? receivedBytes,
  }) => _write(
    'size',
    () => super.setSize(
      taskId,
      totalBytes: totalBytes,
      receivedBytes: receivedBytes,
    ),
  );

  @override
  Future<void> setLink(String taskId, DownloadLink? link) =>
      _write('link', () => super.setLink(taskId, link));

  @override
  Future<void> markRemoving(Iterable<String> taskIds) =>
      _write('mark', () => super.markRemoving(taskIds));

  @override
  Future<void> unmark(Iterable<String> taskIds) =>
      _write('unmark', () => super.unmark(taskIds));

  @override
  Future<void> removeAll(
    Iterable<String> taskIds, {
    bool onlyMarked = false,
    bool filesStay = false,
  }) => _write(
    'remove rows',
    () =>
        super.removeAll(taskIds, onlyMarked: onlyMarked, filesStay: filesStay),
  );
}

/// The sites of a device whose bot checks a test plays.
class BenchSites extends DownloadSites {
  /// The cookies that each host's check has given.
  final cookies = <String, Map<String, String>>{};

  /// The hosts that were solved, and what the solver earns there: null when it
  /// doesn't get past.
  final solved = <String>[];
  Future<Map<String, String>?> Function(String host) onSolve = (_) async =>
      null;

  @override
  Future<void> ready() async {}

  @override
  String siteOf(Uri address) => address.host.split('.').skip(1).join('.');

  @override
  Map<String, String> cookiesFor(Uri address) =>
      cookies[address.host] ?? const {};

  @override
  Map<String, String> headersFor(SavedLink link) => {
    ...link.headers,
    if (cookiesFor(link.address) case final cookies when cookies.isNotEmpty)
      'Cookie': [
        ?link.headers['Cookie'],
        for (final MapEntry(key: name, :value) in cookies.entries)
          '$name=$value',
      ].join('; '),
    'User-Agent': 'made up',
  };

  @override
  bool isHome(Uri film, Uri other) => siteOf(film) == siteOf(other);

  @override
  Future<bool> solve(Uri address) async {
    solved.add(address.host);
    final earned = await onSolve(address.host);
    if (earned == null) return false;
    cookies[address.host] = earned;
    return true;
  }
}

/// A folder that answers as a test says, and is there otherwise.
class BenchFolder extends DownloadFolder {
  BenchFolder() : super(leave: const NoStorageLeave());

  FolderAnswer answer = FolderAnswer.ready;
  final asked = <String>[];

  /// The question that each of [asked] came with.
  final questions = <LeaveQuestion?>[];

  @override
  Future<FolderAnswer> prepare(
    String folder, {
    required bool isUsual,
    LeaveQuestion? question,
  }) async {
    asked.add(folder);
    questions.add(question);
    if (answer == FolderAnswer.ready) {
      Directory(p.join(folder, 'Skystream')).createSync(recursive: true);
    }
    return answer;
  }
}

class BenchSpace extends FreeSpace {
  int? free;
  int? largestFile;

  @override
  Future<DriveRoom> at(String folder) async =>
      (free: free, largestFile: largestFile);
}

/// Subtitles that a test plays: what is asked for, and what is missing after.
class BenchSubtitles extends SideFiles {
  BenchSubtitles() : super(dio: Dio(), languageName: (_) => null);

  final asked = <List<String>>[];

  /// What is still missing of [wanted]. At first nothing: each is noted.
  Future<List<WantedSubtitle>> Function(
    List<WantedSubtitle> wanted,
    String beside,
    NoteSideFile note,
  )
  onFetch = (wanted, beside, note) async {
    for (final subtitle in wanted) {
      await note(
        subtitle,
        DownloadSideFile(
          file: DownloadFile('$beside.${subtitle.lang}.srt'),
          label: subtitle.label,
          lang: subtitle.lang,
        ),
      );
    }
    return const [];
  };

  @override
  Future<List<WantedSubtitle>> fetch(
    List<WantedSubtitle> wanted, {
    required String beside,
    required NoteSideFile note,
    Map<String, String>? headers,
    bool Function(Uri address)? isHome,
    List<DownloadSideFile> others = const [],
    Future<Uint8List?> Function(WantedSubtitle wanted)? readTrack,
    CancelToken? cancel,
  }) {
    asked.add([for (final subtitle in wanted) subtitle.label]);
    readers.add(readTrack);
    return onFetch(wanted, beside, note);
  }

  /// What could read a stream's own at each [fetch].
  final readers = <Future<Uint8List?> Function(WantedSubtitle wanted)?>[];
}

/// The subtitles that a stream's list names, as a test says. Until then nobody
/// can read any list.
class BenchStreamSubtitles implements StreamSubtitles, StreamTracks {
  /// Whether the lists can be read.
  bool isThere = false;

  @override
  List<WantedSubtitle> wanted = const [];

  /// The addresses whose lists were read, each with the text that came along.
  final opened = <(String, String?)>[];
  int closed = 0;

  @override
  Future<StreamTracks?> open(
    SavedLink link, {
    required CancelToken cancel,
    String? text,
  }) async {
    opened.add((link.address.path, text));
    return isThere ? this : null;
  }

  @override
  Future<Uint8List?> read(WantedSubtitle wanted) async => null;

  @override
  Future<void> close() async => closed++;
}

class BenchCheck implements LinkCheck {
  Future<LinkAnswer> Function(StreamResult link, {required bool inCompany})
  onAsk = (_, {required inCompany}) async => const LinkAnswer();

  /// How much room each question has named.
  final rooms = <int?>[];

  /// What each question was to choose by, where the download had chosen before.
  final wishes = <StreamWish?>[];

  /// Whether each question was a quiet one.
  final areQuiet = <bool>[];

  @override
  Future<LinkAnswer> ask(
    StreamResult link, {
    required bool inCompany,
    int? room,
    StreamWish? wish,
    bool quietly = false,
    required CallScope scope,
  }) {
    rooms.add(room);
    wishes.add(wish);
    areQuiet.add(quietly);
    return onAsk(link, inCompany: inCompany);
  }
}

/// The links that a test finds for downloads: none, until it says so.
class BenchFinder implements LinkFinder {
  FutureOr<LinkSearch> Function(WantedLink wanted, CallScope scope) onFind = (
    _,
    _,
  ) => const NoLinkFound();

  /// Every search, in order.
  final asked = <WantedLink>[];
  final scopes = <CallScope>[];

  @override
  Future<LinkSearch> find(
    WantedLink wanted, {
    required bool Function(StreamResult link) isInCompany,
    required CallScope scope,
  }) async {
    asked.add(wanted);
    scopes.add(scope);
    return onFind(wanted, scope);
  }
}

/// One start of the app: its manager, over the device and the downloader of the
/// [DownloadBench].
class AppRun {
  AppRun(
    DownloadBench bench,
    this.kill, {
    bool goesOnByItself = true,
    bool isForPaused = false,
  }) : store = BenchStore(bench.device.db, kill),
       maker = bench.world.handle(kill: kill, isForPaused: isForPaused) {
    final device = bench.device;
    removal = SavedRemoval(
      store: store,
      folders: device.files.folders,
      v2Tasks: V2Tasks(
        importIsDone: () => true,
        support: () => device.root,
        end: (id) async {
          bench.endedOfV2.add(id);
          return true;
        },
      ),
    );
    manager = DownloadManager(
      store: store,
      maker: bench.hasMaker ? bench.engine?.call(kill) ?? maker : null,
      files: device.files,
      copies: SavedCopies(store: store, files: device.files),
      removal: removal,
      places: bench.places ?? DownloadPlaces(),
      folder: bench.ownFolder ?? bench.folder,
      newFolder: () async =>
          newDownloadFolder(await device.folders(), isAndroid: false),
      dropChosen: () async => device.chosen = null,
      space: bench.space,
      sites: bench.sites,
      check: bench.check,
      choice: () async => bench.choice,
      finder: bench.finder,
      searchPauses: bench.searchPauses,
      sideFiles: () async => bench.subtitles,
      streamSubtitles: bench.tracks,
      subtitlesOf: (offered) => subtitlesToSave(
        offered,
        appLanguage: 'en',
        languageName: (_) => null,
      ),
      ticks: ticks,
      left: bench.left?.call(store),
      wordsFor: bench.wordsFor,
      onStarted: () => bench.begun++,
      line: bench.line,
      goesOnByItself: goesOnByItself,
      now: () => bench.now,
      limit: const Duration(seconds: 20),
      matchesAgain: const [Duration(milliseconds: 20)],
      engineAgain: bench.engineAgain,
    );
  }

  final KillSwitch kill;
  final BenchStore store;
  final FakeExecutorMaker maker;
  final DownloadTicks ticks = DownloadTicks();
  late final SavedRemoval removal;
  late final DownloadManager manager;
}

/// Make one inside a test, or in its `setUp`: it goes when the test ends.
class DownloadBench {
  /// With a [device] of its own when the test needs another database.
  DownloadBench({SavedDevice? device}) : device = device ?? SavedDevice() {
    // A download never makes it: only whoever starts one does.
    Directory(p.join(this.device.usual, 'Skystream')).createSync();
    // So that a file that a test writes later is never older than its download.
    addTearDown(() async {
      for (final run in _runs) {
        await run.manager.close();
      }
    });
  }

  final SavedDevice device;
  final FakeExecutorWorld world = FakeExecutorWorld();
  final BenchSites sites = BenchSites();

  /// What the player and the downloads tell each other.
  final PlayerLine line = PlayerLine();
  final BenchFolder folder = BenchFolder();
  final BenchSpace space = BenchSpace();
  final BenchSubtitles subtitles = BenchSubtitles();
  final BenchStreamSubtitles tracks = BenchStreamSubtitles();
  final BenchCheck check = BenchCheck();
  final BenchFinder finder = BenchFinder();

  /// Which of a stream's sizes and languages the person wants now.
  StreamWish choice = const StreamWish(atMost: 1080);

  /// How long the app waits before it looks for a link once more.
  List<Duration> searchPauses = const [Duration(milliseconds: 20)];

  /// How long the app waits after no engine has come.
  Duration engineAgain = const Duration(minutes: 1);
  final endedOfV2 = <String>[];
  bool hasMaker = true;

  /// Makes the maker of a real downloader for each start of the app, in place of
  /// the one that the test plays.
  ExecutorMaker Function(KillSwitch kill)? engine;

  /// Where downloads find their places, when the test plays the disk.
  DownloadPlaces? places;

  /// A folder that is really tried, in place of [folder].
  DownloadFolder? ownFolder;

  /// Makes what each start of the app knows of v2's unfinished ones.
  LeftFilms Function(DownloadRecordStore store)? left;

  /// What the executor is to call a download, where it shows one itself.
  OrderWords Function(DownloadRecord record)? wordsFor;

  /// How many that a person has started have begun.
  int begun = 0;
  final _runs = <AppRun>[];

  /// The clock of the app. The disk has its own, which is the real one.
  DateTime now = DateTime.now();

  /// Reads the database whatever the app does.
  late final DownloadRecordStore store = device.store;

  /// Starts the app. The one before, if any, is as good as killed only when the
  /// test says so by its [KillSwitch].
  AppRun open({
    KillSwitch? kill,
    bool goesOnByItself = true,
    bool isForPaused = false,
  }) {
    final run = AppRun(
      this,
      kill ?? KillSwitch(),
      goesOnByItself: goesOnByItself,
      isForPaused: isForPaused,
    );
    _runs.add(run);
    return run;
  }

  /// Where a download goes that is called [name], without an ending.
  String target(String name) => p.join(device.usual, 'Skystream', name, name);

  /// A row, as an earlier run of the app has left it.
  Future<DownloadRecord> row(
    String taskId, {
    MultimediaItem? item,
    Episode? episode,
    DownloadPhase phase = DownloadPhase.running,
    DownloadProblem? problem,
    int? bytes = 5,
    int? total = 10,
    DownloadFile? file,
    DownloadLink? link,
    bool hasLink = true,
    int age = 0,
    List<DownloadSideFile> sideFiles = const [],
  }) async {
    final title = item ?? filmOf(1);
    final isDone = phase == DownloadPhase.done;
    final record = DownloadRecord.of(
      taskId: taskId,
      item: title,
      episode: episode,
      createdAtMs: now.millisecondsSinceEpoch - 60000 - age * 1000,
      phase: phase,
      problem: problem,
      file: file ?? DownloadFile(target(taskId)),
      totalBytes: total,
      receivedBytes: isDone ? total : bytes,
      finishedAtMs: isDone ? now.millisecondsSinceEpoch - 1000 : null,
      sideFiles: sideFiles,
      link:
          link ??
          (isDone || !hasLink
              ? null
              : SavedLink.of(linkTo(taskId), siteOf: sites.siteOf)!.toLink()),
    );
    await store.save(record);
    return record;
  }

  /// Lets the film of [taskId] be there as [target] says, with its ending, and
  /// gives its path.
  String film(String taskId, {int bytes = 10, String? at}) {
    final path = '${at ?? target(taskId)}.mkv';
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(bytes, 1));
    return path;
  }

  Future<DownloadPhase?> phaseOf(String taskId) async =>
      (await store.record(taskId))?.phase;

  Future<List<DownloadRow>> rows() => store.watchList().first;
}

/// Waits until [isSo], which is asked again and again, for twenty seconds at
/// most.
Future<void> until(FutureOr<bool> Function() isSo, {String reason = ''}) async {
  final over = DateTime.now().add(const Duration(seconds: 20));
  while (!await isSo()) {
    if (DateTime.now().isAfter(over)) fail('It never came: $reason');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}
