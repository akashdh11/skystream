import 'dart:io';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:archive/archive.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:path/path.dart' as p;

import '../data/registry/addon_repository.dart';
import '../data/registry/addon_subtitle_service.dart';
import '../data/registry/addon_manifest.dart';
import '../../../common/accounts/service_check.dart';
import '../../../common/app_info/app_version.dart' show keptAppVersionProvider;
import '../../../core/network/dio_client_provider.dart';
import '../../../core/storage/app_temp_directory.dart';
import '../data/addon_subtitles_provider.dart';
import '../data/subtitle_providers.dart';
import '../domain/entity/subtitle_model.dart';
import '../domain/subtitle_archive.dart';
import '../domain/subtitle_frames.dart';
import '../domain/subtitle_source_fault.dart';
import '../../settings/settings.dart'
    show PlayerSettings, playerSettingsProvider;

part 'subtitle_search_provider.g.dart';

// Args + worker for the ZIP-extraction `compute()` call below. Kept at file
// scope because compute() requires a top-level / static target.
class _SubtitleZipArgs {
  final Uint8List bytes;
  final String tempDirPath;
  final int? season;
  final int? episode;
  final String? language;
  final double? frameRate;
  _SubtitleZipArgs(
    this.bytes,
    this.tempDirPath, {
    this.season,
    this.episode,
    this.language,
    this.frameRate,
  });
}

/// Writes out the file of the archive [pickSubtitleEntry] chooses - the
/// episode being watched from a season pack, and never the uploader's note -
/// or null when none will do. It throws an [EpisodeNotInArchive] where all are
/// for other episodes.
Future<String?> _extractSubtitleFromZip(_SubtitleZipArgs args) async {
  _refuseLargeLinks(args.bytes);
  final archive = ZipDecoder().decodeBytes(args.bytes);
  final files = [
    for (final file in archive)
      // It is never unpacked to more than the size it gives.
      if (file.isFile && file.size >= 0 && file.size <= _largestFile) file,
  ];
  var read = 0;
  final picked = pickSubtitleEntry(
    [for (final file in files) (name: file.name, size: file.size)],
    isInFrames: (name) {
      final file = files.firstWhere((file) => file.name == name);
      if (file.size > largestFramesFile) return false;
      // Each is unpacked to look at it.
      if ((read += file.size) > _mostToLookAt) return false;
      return isTimedInFrames(file.content);
    },
    season: args.season,
    episode: args.episode,
    language: args.language,
  );
  if (picked == null) return null;
  final file = files.firstWhere((file) => file.name == picked);
  final content = file.content;
  final timed = subRipOfFrames(content, frameRate: args.frameRate);
  final name = p.basename(file.name);
  final subFile = File(
    p.join(
      args.tempDirPath,
      "sub_${DateTime.now().millisecondsSinceEpoch}_"
      "${timed == null ? name : '$name.srt'}",
    ),
  );
  await subFile.writeAsBytes(timed ?? content);
  return subFile.path;
}

/// The decoder unpacks a link as it lists the archive [bytes], before anybody
/// could look at its size. A real one is a path.
void _refuseLargeLinks(Uint8List bytes) {
  final list = ZipDirectory()..read(InputMemoryStream(bytes));
  for (final entry in list.fileHeaders) {
    final isLink = (entry.externalFileAttributes >> 16) & 0xf000 == 0xa000;
    final size = entry.file?.uncompressedSize ?? 0;
    if (isLink && (size < 0 || size > 4096)) {
      throw ArchiveException('a link of $size bytes');
    }
  }
}

/// More than any subtitle file comes to, one with its own fonts included.
const int _largestFile = 20 * 1024 * 1024;

/// How much of an archive is unpacked to find a file timed in frames: more than
/// a season of them.
const int _mostToLookAt = 20 * 1024 * 1024;

typedef _SubtitleFile = ({Uint8List bytes, bool packed, double? frameRate});

/// What to write of a file that came without an archive: unpacked where it is
/// packed, and as SubRip where it is timed in frames.
List<int> _subtitleOf(_SubtitleFile file) {
  final bytes = file.packed
      ? const GZipDecoder().decodeBytes(file.bytes, maxOutputSize: _largestFile)
      : file.bytes;
  return subRipOfFrames(bytes, frameRate: file.frameRate) ?? bytes;
}

/// How the results currently in [SubtitleSearch]'s state were found.
///
/// The notifier walks a chain of passes and stops at the first one that
/// returns anything: exact id match -> title text -> season without episode.
/// A widget that `ref.watch`es the state and `ref.read`s
/// `SubtitleSearch.lastMode` in the same build sees a consistent pair, because
/// the mode is always assigned before the state write of the same pass.
enum SubtitleSearchMode {
  /// IMDb / TMDb id was sent (with season/episode when known).
  byId,

  /// No id was available; the title text was sent.
  byTitle,

  /// The id pass returned nothing; these are title-text matches.
  byTitleAfterIdMiss,

  /// The episode-scoped pass(es) returned nothing; these are for the whole
  /// season. The viewer has to pick the right episode's file by name.
  bySeasonAfterEpisodeMiss,
}

/// The (resolved) arguments of one `search()` call, used to skip a repeat of
/// a search that already completed.
typedef _SearchRequest = ({
  String query,
  String? imdbId,
  int? tmdbId,
  int? season,
  int? episode,
  bool? isFilm,
  String language,
});

/// The sources a subtitle search asks, in order: OpenSubtitles, SubDL and
/// SubSource as [settings] key them, then the Stremio add-ons that answer
/// subtitles - [installed]'s, and OpenSubtitles' keyless one (see
/// [AddonSubtitleService.sources]). Each under a name of its own: a
/// download is routed by its result's source.
List<SubtitleProvider> subtitleSources({
  required Dio dio,
  required PlayerSettings settings,
  required AddonSubtitleService addons,
  required List<ManagedAddon> installed,
  String? appVersion,
}) {
  final sources = <SubtitleProvider>[
    OpenSubtitlesProvider(
      dio,
      username: settings.osUsername,
      password: settings.osPassword,
      apiKey: settings.osApiKey,
      appVersion: appVersion,
    ),
    // Key only, unlike OpenSubtitles above: SubDL's search endpoint
    // authenticates with `api_key` and nothing else, and the account pair it
    // also stores exists to mint that key from the settings dialog. Passing
    // the pair here would change nothing.
    SubDLProvider(dio, apiKey: settings.subdlApiKey, appVersion: appVersion),
    SubSourceProvider(
      dio,
      apiKey: settings.subsourceApiKey,
      appVersion: appVersion,
    ),
  ];
  for (final addon in addons.sources(installed)) {
    final taken = {for (final source in sources) source.name};
    var name = addon.displayName;
    if (taken.contains(name)) name = '$name · Stremio';
    // Two add-ons of one name: the first is asked.
    if (taken.contains(name)) continue;
    sources.add(AddonSubtitlesProvider(addons, addon, name: name));
  }
  return sources;
}

@riverpod
class SubtitleSearch extends _$SubtitleSearch {
  /// Test seam: when non-null, used instead of the three real providers.
  ///
  /// A generated notifier cannot take constructor arguments, so this is a
  /// static. Set it in `setUp`, clear it in `tearDown`.
  @visibleForTesting
  static List<SubtitleProvider>? debugProviders;

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// How the current results were found. Assigned before every `state`
  /// write, so reading it next to a watched state is always consistent.
  ///
  /// riverpod_lint would have this go through `state`. That is the right
  /// default, but it is not free here: the mode is metadata about the search
  /// that produced the current results, not part of them, and folding it into
  /// the state class would rebuild every watcher whenever only the mode
  /// changed. The invariant above is what keeps the pair consistent.
  ///
  /// Hence the ignore above this comment, where the diagnostic starts. An
  /// analyzer plugin's diagnostics are filtered only by an ignore that names
  /// the plugin: `riverpod_lint/avoid_public_notifier_properties`.
  SubtitleSearchMode lastMode = SubtitleSearchMode.byTitle;

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// The sources that couldn't be asked in this search, each once, in the order
  /// they said so. Assigned before the `state` write that goes with it, as
  /// [lastMode] is, and for the same reason no part of the state.
  List<SubtitleSourceFault> lastFaults = const [];

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// Those of [lastFaults] that came when there had been results for longer than
  /// [_settles]. A person reads those by then, or is about to press one, and what
  /// is said of the fault must not push them away. Assigned as [lastFaults] is.
  List<SubtitleSourceFault> lateFaults = const [];

  static const Duration _settles = Duration(seconds: 1);

  late List<SubtitleProvider> _providers;
  CancelToken? _cancelToken;
  int _activeSearchId = 0;

  /// The request whose passes all ran to completion most recently *and found
  /// something*. Repeating it while the state is data is a no-op: the sheet
  /// auto-searches on open, and OpenSubtitles rate-limits per key.
  ///
  /// An outcome of nothing is deliberately never latched here, nor one with a
  /// source that couldn't be asked ([lastFaults]): a dead Wi-Fi link comes
  /// back, and a key is mended. The sheet's search button is the only retry
  /// affordance there is - no pull-to-refresh, and no keyboard on a television
  /// - so latching such an outcome made that button a no-op for the rest of
  /// the sheet's life, exactly when it was needed.
  _SearchRequest? _lastCompleted;

  @override
  FutureOr<List<OnlineSubtitle>?> build() {
    ref.onDispose(() {
      _cancelToken?.cancel();
    });

    // Watch settings to update providers if they change
    ref.listen(playerSettingsProvider, (previous, next) {
      if (next.hasValue) {
        _initializeProviders();
      }
    });
    // And the add-ons, which are sources too: one installed, enabled or
    // loaded from storage after this was built.
    ref.listen(addonRepositoryProvider, (_, _) => _initializeProviders());
    // And the app's version, which the services are told.
    ref.listen(keptAppVersionProvider, (_, _) => _initializeProviders());

    _initializeProviders();
    return null;
  }

  void _initializeProviders() {
    final seam = debugProviders;
    if (seam != null) {
      _providers = List.unmodifiable(seam);
      return;
    }

    _providers = subtitleSources(
      dio: ref.read(dioClientProvider),
      settings:
          ref.read(playerSettingsProvider).asData?.value ??
          const PlayerSettings(),
      addons: ref.read(addonSubtitleServiceProvider),
      installed: ref.read(addonRepositoryProvider).enabled,
      appVersion: ref.read(keptAppVersionProvider).value,
    );
  }

  /// Searches every provider and publishes results as they arrive.
  ///
  /// When every provider comes back empty the notifier falls back on its own,
  /// so the caller sends the most specific request it has and reads
  /// [lastMode] to learn what actually matched:
  ///
  /// 1. ids present -> [SubtitleSearchMode.byId]; miss and [query] non-empty
  ///    -> retry without ids as [SubtitleSearchMode.byTitleAfterIdMiss];
  /// 2. still empty with both [season] and [episode] -> retry without the
  ///    episode as [SubtitleSearchMode.bySeasonAfterEpisodeMiss];
  /// 3. still empty -> `AsyncData([])`.
  ///
  /// Never more than three passes. A source that couldn't be asked in one of
  /// them is in [lastFaults], and isn't asked again in the next ones: a link
  /// that is down would be waited for three times, and a service that asks for
  /// a pause wouldn't get it. One that answered, and couldn't be read, is asked
  /// again: the next question is another one.
  ///
  /// A call that repeats the last request that found something, while the state
  /// is data, is a no-op (see [_lastCompleted]); a search that came back empty
  /// is always retryable.
  Future<void> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
  }) async {
    final String resolvedLanguage =
        language ?? ref.read(subtitleLanguageProvider);
    final _SearchRequest request = (
      query: query,
      imdbId: imdbId,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      isFilm: isFilm,
      language: resolvedLanguage,
    );
    if (state is AsyncData && request == _lastCompleted) {
      if (kDebugMode) {
        debugPrint(
          "[SubtitleSearch] Skipping repeat of completed search for: $query",
        );
      }
      return;
    }
    _lastCompleted = null;

    final hasId = imdbId != null || tmdbId != null;
    _runPass(
      origin: request,
      faults: const [],
      pass: 1,
      mode: hasId ? SubtitleSearchMode.byId : SubtitleSearchMode.byTitle,
      query: query,
      imdbId: imdbId,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      language: resolvedLanguage,
    );
  }

  /// The pass that follows an empty [mode] pass, or null when the chain ends.
  static SubtitleSearchMode? _nextMode({
    required SubtitleSearchMode mode,
    required String query,
    required int? season,
    required int? episode,
  }) {
    if (mode == SubtitleSearchMode.byId && query.trim().isNotEmpty) {
      return SubtitleSearchMode.byTitleAfterIdMiss;
    }
    if (mode != SubtitleSearchMode.bySeasonAfterEpisodeMiss &&
        season != null &&
        episode != null) {
      return SubtitleSearchMode.bySeasonAfterEpisodeMiss;
    }
    return null;
  }

  void _runPass({
    required _SearchRequest origin,
    required List<SubtitleSourceFault> faults,
    required int pass,
    required SubtitleSearchMode mode,
    required String query,
    required String? imdbId,
    required int? tmdbId,
    required int? season,
    required int? episode,
    required String language,
  }) {
    // 1. Cancel previous search (or the previous pass of this one)
    _cancelToken?.cancel();
    final cancelToken = CancelToken();
    _cancelToken = cancelToken;

    // 2. Increment search ID to ignore late results from previous calls
    final searchId = ++_activeSearchId;

    if (kDebugMode) {
      debugPrint(
        "[SubtitleSearch] Starting search #$searchId pass $pass ($mode) "
        "for: $query (IMDB: $imdbId, TMDB: $tmdbId, S$season E$episode)",
      );
    }
    // Mode first, state second: a build that watches the state and reads the
    // mode must never see the new state with the previous pass's mode.
    lastMode = mode;
    lastFaults = faults;
    lateFaults = const [];
    state = const AsyncLoading();

    final silent = {for (final fault in faults) fault.source};
    final providers = [
      for (final provider in _providers)
        if (!silent.contains(provider.name)) provider,
    ];
    if (providers.isEmpty) {
      // Not latched (see [_lastCompleted]): nothing was searched.
      state = const AsyncData([]);
      return;
    }

    final List<OnlineSubtitle> allResults = [];
    DateTime? shown;
    int completedProviders = 0;

    for (final provider in providers) {
      unawaited(
        provider
            .search(
              query: query,
              imdbId: imdbId,
              tmdbId: tmdbId,
              season: season,
              episode: episode,
              isFilm: origin.isFilm,
              language: language,
              cancelToken: cancelToken,
            )
            .then((results) {
              if (!ref.mounted || searchId != _activeSearchId) return;

              if (results.isNotEmpty) {
                allResults.addAll(results);
                shown ??= clock.now();
                state = AsyncData(List.from(allResults));
              }
            })
            .catchError((Object e) {
              if (!ref.mounted || searchId != _activeSearchId) return;
              if (e is! SubtitleSourceFault) {
                // Its words may hold an address, and an address a key.
                if (kDebugMode) {
                  debugPrint(
                    "${provider.name} search failed: ${e.runtimeType}",
                  );
                }
                return;
              }
              lastFaults = List.unmodifiable([...lastFaults, e]);
              if (shown case final at?
                  when clock.now().difference(at) > _settles) {
                lateFaults = List.unmodifiable([...lateFaults, e]);
              }
              // The rows that are there already get the news of it.
              if (allResults.isNotEmpty) {
                state = AsyncData(List.from(allResults));
              }
            })
            .whenComplete(() {
              if (!ref.mounted || searchId != _activeSearchId) return;

              completedProviders++;
              if (completedProviders != providers.length) return;

              if (allResults.isNotEmpty) {
                if (lastFaults.isEmpty) _lastCompleted = origin;
                return;
              }

              // Nobody found anything: widen, or give up. Whoever couldn't be
              // asked isn't asked again.
              final silent = [
                for (final fault in lastFaults)
                  if (!fault.hasAnswered) fault,
              ];
              final names = {for (final fault in silent) fault.source};
              final next = _providers.every((one) => names.contains(one.name))
                  ? null
                  : _nextMode(
                      mode: mode,
                      query: query,
                      season: season,
                      episode: episode,
                    );
              if (next == null) {
                // Not latched (see [_lastCompleted]): the next press of the
                // sheet's search button has to reach the network.
                state = const AsyncData([]);
                return;
              }
              final dropIds = next == SubtitleSearchMode.byTitleAfterIdMiss;
              final dropEpisode =
                  next == SubtitleSearchMode.bySeasonAfterEpisodeMiss;
              _runPass(
                origin: origin,
                faults: silent,
                pass: pass + 1,
                mode: next,
                query: query,
                imdbId: dropIds ? null : imdbId,
                tmdbId: dropIds ? null : tmdbId,
                season: season,
                episode: dropEpisode ? null : episode,
                language: language,
              );
            }),
      );
    }
  }

  /// Downloads [subtitle] and writes it to a local file, returning its path.
  ///
  /// [season] and [episode] - the episode being watched - choose the file
  /// out of a season pack; see [pickSubtitleEntry]. [frameRate] is the film's,
  /// for a file that counts its pictures: see [subRipOfFrames].
  ///
  /// It answers null when the file can't be had, and throws a
  /// [SubtitleSourceFault] when the source said why it gives none, and when it
  /// gave one that can't be read: that one stays so at a second try.
  Future<String?> downloadAndPrepare(
    OnlineSubtitle subtitle, {
    int? season,
    int? episode,
    double? frameRate,
  }) async {
    final dio = ref.read(dioClientProvider);
    final provider = _providers.firstWhere((p) => p.name == subtitle.source);

    String? url = subtitle.downloadUrl;
    if (url.isEmpty) {
      if (kDebugMode) {
        print(
          "[SubtitleDownload] No direct URL for '${subtitle.name}' from ${subtitle.source}. Fetching download URL...",
        );
      }
      url = await provider.getDownloadUrl(subtitle) ?? "";
    }

    if (url.isEmpty) {
      if (kDebugMode) {
        print(
          "[SubtitleDownload] ❌ Failed: No download URL could be resolved for '${subtitle.name}' from ${subtitle.source}",
        );
      }
      return null;
    }

    // Without the address: SubDL's holds the key.
    if (kDebugMode) {
      print("[SubtitleDownload] Downloading from ${subtitle.source}");
    }
    final unreadable = SubtitleSourceFault(
      subtitle.source,
      const ServiceNotChecked(ServiceSilence.unreadable),
    );

    try {
      final tempDir = await appTempDirectory();
      final savePath = p.join(
        tempDir.path,
        "temp_sub_${DateTime.now().millisecondsSinceEpoch}",
      );

      // Use provider-specific headers for the download request
      final downloadHeaders = provider.getDownloadHeaders(subtitle);

      final response = await dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: downloadHeaders,
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      if (response.data == null || response.data!.isEmpty) {
        if (kDebugMode) {
          print(
            "[SubtitleDownload] ❌ Failed: Empty response body from ${subtitle.source} (HTTP ${response.statusCode})",
          );
        }
        return null;
      }

      final List<int> bytes = response.data!;

      if (kDebugMode) {
        print(
          "[SubtitleDownload] Received ${bytes.length} bytes from ${subtitle.source}",
        );
      }

      // Detect archive format by magic bytes
      if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
        // ZIP archive (most common for SubDL and SubSource).
        // Decode + extract on a worker isolate so the player UI doesn't
        // freeze while the user is actively watching (audit B12).
        if (kDebugMode) {
          debugPrint("[SubtitleDownload] Detected ZIP archive, extracting...");
        }
        final extractedPath = await compute(
          _extractSubtitleFromZip,
          _SubtitleZipArgs(
            Uint8List.fromList(bytes),
            tempDir.path,
            season: season,
            episode: episode,
            language: subtitle.language,
            frameRate: frameRate,
          ),
        );
        if (extractedPath != null) {
          if (kDebugMode) {
            debugPrint("[SubtitleDownload] ✅ Extracted: $extractedPath");
          }
          return extractedPath;
        }
        if (kDebugMode) {
          debugPrint("[SubtitleDownload] ❌ ZIP had no subtitle file.");
        }
        throw unreadable;
      } else if (bytes.length > 2 && bytes[0] == 0x1F && bytes[1] == 0x8B) {
        // GZIP compressed file — also offloaded to worker isolate.
        if (kDebugMode) {
          debugPrint("[SubtitleDownload] Detected GZIP, decompressing...");
        }
        final decompressed = await compute(_subtitleOf, (
          bytes: Uint8List.fromList(bytes),
          packed: true,
          frameRate: frameRate,
        ));
        final subFile = File("$savePath.srt");
        await subFile.writeAsBytes(decompressed);
        return subFile.path;
      } else if (bytes.length > 4 &&
          bytes[0] == 0x52 &&
          bytes[1] == 0x61 &&
          bytes[2] == 0x72 &&
          bytes[3] == 0x21) {
        // RAR archive - not supported
        if (kDebugMode) {
          print(
            "[SubtitleDownload] ❌ RAR archive detected but not supported. Source: ${subtitle.source}",
          );
        }
        throw unreadable;
      } else {
        // Raw subtitle file (typical for OpenSubtitles CDN links)
        final subFile = File("$savePath.srt");
        await subFile.writeAsBytes(
          isTimedInFrames(bytes)
              ? await compute(_subtitleOf, (
                  bytes: Uint8List.fromList(bytes),
                  packed: false,
                  frameRate: frameRate,
                ))
              : bytes,
        );
        if (kDebugMode) print("[SubtitleDownload] ✅ Saved raw subtitle file");
        return subFile.path;
      }
    } on DioException catch (e) {
      final fault = SubtitleSourceFault(
        subtitle.source,
        serviceCheckOf(e, refusal: provider.fileRefusal),
      );
      if (kDebugMode) {
        print("[SubtitleDownload] ❌ HTTP ${e.response?.statusCode}: $fault");
      }
      if (fault.needsPerson) throw fault;
      return null;
    } on SubtitleSourceFault {
      rethrow;
    } on EpisodeNotInArchive {
      if (kDebugMode) {
        print("[SubtitleDownload] ❌ The ZIP has other episodes only.");
      }
      throw SubtitleSourceFault.withoutEpisode(subtitle.source);
    } on ArchiveException {
      if (kDebugMode) {
        print("[SubtitleDownload] ❌ The packed file is broken or too large.");
      }
      throw unreadable;
    } catch (e, stack) {
      if (kDebugMode) {
        print(
          "[SubtitleDownload] ❌ Unexpected ${e.runtimeType} from "
          "${subtitle.source}\n$stack",
        );
      }
      return null;
    }
  }
}

@riverpod
class SubtitleLanguage extends _$SubtitleLanguage {
  @override
  String build() => 'en';

  void set(String lang) => state = lang;
}
