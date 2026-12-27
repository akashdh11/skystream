/// Pins of every member of the storage adapters that the player and the kept
/// code use, so a refactor under them cannot change what they see.
///
/// Most pins are compile-time. `_pin<T>(x)` is `T value = x;` in one line: the
/// file stops compiling when `x` is renamed, loses a parameter, changes a type
/// or stops being an instance member. A test that gathers the pins of a class
/// then checks them against the class's public members, read from its source,
/// so a member added without a pin, or a pin left for a member that went, fails
/// as a test and not as a silence.
///
/// Constructing an adapter opens nothing: the player's tests build them over a
/// [NoStorage].
library;

import 'dart:async';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/core/storage/storage_service.dart';
import 'package:skystream/features/library/presentation/history_provider.dart'
    as history_provider;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../support/no_storage.dart';
import 'contract/player_settings_contract.dart'
    show playerSettingsSettersWithCases;
import 'contract/support.dart' show describePlayerSettings;

/// [value] as a [T]: the type argument is the assertion.
T _pin<T>(T value) => value;

/// The public instance members of class [className] in the source at [path]:
/// its methods, getters, setters and fields.
Set<String> _publicMembers(String path, String className) {
  final unit = parseString(
    content: File(path).readAsStringSync(),
    path: path,
    throwIfDiagnostics: false,
  ).unit;
  final members = _Members(className);
  unit.accept(members);
  expect(members.found, isTrue, reason: 'class $className in $path');
  return members.names;
}

class _Members extends RecursiveAstVisitor<void> {
  _Members(this.className);

  final String className;
  final Set<String> names = <String>{};
  bool found = false;
  bool _inside = false;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    if (node.namePart.typeName.lexeme != className) return;
    found = true;
    _inside = true;
    super.visitClassDeclaration(node);
    _inside = false;
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final name = node.name.lexeme;
    if (_inside && !node.isStatic && !name.startsWith('_')) names.add(name);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (!_inside || node.isStatic) return;
    for (final variable in node.fields.variables) {
      final name = variable.name.lexeme;
      if (!name.startsWith('_')) names.add(name);
    }
  }
}

/// That [pins] is exactly the public members of [className] in [path].
void _expectPinsCover(
  Map<String, Object?> pins,
  String path,
  String className,
) {
  expect(
    pins.keys,
    unorderedEquals(_publicMembers(path, className)),
    reason: 'one pin for each public member of $className, and none more',
  );
}

const String _historyRepositoryPath =
    'lib/core/storage/history_repository.dart';
const String _episodeWatchPath =
    'lib/core/storage/episode_watch_repository.dart';
const String _historyProviderPath =
    'lib/features/library/presentation/history_provider.dart';
const String _playerSettingsPath =
    'lib/features/settings/presentation/player_settings_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('history_repository.dart', () {
    test('HistoryItem keeps its constructor, its ten fields and fromMap', () {
      final item = HistoryItem(
        item: MultimediaItem(title: 'Title', url: 'u', posterUrl: ''),
        position: 1,
        duration: 4,
        timestamp: 9,
      );
      final pins = <String, Object?>{
        'item': _pin<MultimediaItem>(item.item),
        'position': _pin<int>(item.position),
        'duration': _pin<int>(item.duration),
        'lastStreamUrl': _pin<String?>(item.lastStreamUrl),
        'lastEpisodeUrl': _pin<String?>(item.lastEpisodeUrl),
        'season': _pin<int?>(item.season),
        'episode': _pin<int?>(item.episode),
        'episodeTitle': _pin<String?>(item.episodeTitle),
        'episodePosterUrl': _pin<String?>(item.episodePosterUrl),
        'timestamp': _pin<int>(item.timestamp),
        'progress': _pin<double>(item.progress),
      };
      _expectPinsCover(pins, _historyRepositoryPath, 'HistoryItem');
      expect(pins, hasLength(11));

      final constructor =
          _pin<
            HistoryItem Function({
              required MultimediaItem item,
              required int position,
              required int duration,
              String? lastStreamUrl,
              String? lastEpisodeUrl,
              int? season,
              int? episode,
              String? episodeTitle,
              String? episodePosterUrl,
              required int timestamp,
            })
          >(HistoryItem.new);
      final fromMap = _pin<HistoryItem Function(Map<String, dynamic>)>(
        HistoryItem.fromMap,
      );
      expect([constructor, fromMap], hasLength(2));
      // history_provider.dart re-exports it: the same class, by either name.
      final viaProvider = _pin<List<history_provider.HistoryItem>>([item]);
      expect(viaProvider.single, same(item));
    });

    test('HistoryItem.fromMap reads a row as v2 stores it', () {
      final item = HistoryItem.fromMap({
        'title': 'Show',
        'url': 'https://series.example.test/show/1',
        'posterUrl': 'https://img.example.test/p.jpg',
        'bannerUrl': 'https://img.example.test/b.jpg',
        'description': 'A description.',
        'contentType': 'anime',
        'provider': 'Sample Source A',
        'tmdbId': 9,
        'imdbId': 'tt0000009',
        'source': 'addon',
        'addonUrl': 'https://addon.example.test/manifest.json',
        'addonType': 'series',
        'position': 5000,
        'duration': 20000,
        'lastStreamUrl': 'https://cdn.example.test/s.m3u8',
        'lastEpisodeUrl': 'https://series.example.test/show/1/watch/2',
        'season': 2,
        'episode': 3,
        'episodeTitle': 'Episode 3',
        'episodePosterUrl': 'https://img.example.test/e3.jpg',
        'timestamp': 1700000000000,
      });
      expect(item.item.title, 'Show');
      expect(item.item.url, 'https://series.example.test/show/1');
      expect(item.item.posterUrl, 'https://img.example.test/p.jpg');
      expect(item.item.bannerUrl, 'https://img.example.test/b.jpg');
      expect(item.item.description, 'A description.');
      expect(item.item.contentType, MultimediaContentType.anime);
      expect(item.item.provider, 'Sample Source A');
      expect(item.item.tmdbId, 9);
      expect(item.item.imdbId, 'tt0000009');
      expect(item.item.source, 'addon');
      expect(item.item.addonUrl, 'https://addon.example.test/manifest.json');
      expect(item.item.addonType, 'series');
      expect(item.position, 5000);
      expect(item.duration, 20000);
      expect(item.progress, 0.25);
      expect(item.lastStreamUrl, 'https://cdn.example.test/s.m3u8');
      expect(item.lastEpisodeUrl, 'https://series.example.test/show/1/watch/2');
      expect(item.season, 2);
      expect(item.episode, 3);
      expect(item.episodeTitle, 'Episode 3');
      expect(item.episodePosterUrl, 'https://img.example.test/e3.jpg');
      expect(item.timestamp, 1700000000000);
    });

    test('HistoryItem.fromMap fills what a row lacks', () {
      final bare = HistoryItem.fromMap(<String, dynamic>{});
      expect(bare.item.title, '');
      expect(bare.item.url, '');
      expect(bare.item.posterUrl, '');
      expect(bare.item.contentType, MultimediaContentType.movie);
      expect(bare.position, 0);
      expect(bare.duration, 0);
      expect(bare.progress, 0, reason: 'no duration, no progress');
      expect(bare.timestamp, 0);
      expect(bare.season, isNull);
      expect(bare.lastEpisodeUrl, isNull);

      // `type` is read before `contentType`, which a library row uses.
      expect(
        HistoryItem.fromMap({'type': 'series', 'contentType': 'anime'})
            .item
            .contentType,
        MultimediaContentType.series,
      );
      expect(
        HistoryItem.fromMap({'contentType': 'livestream'}).item.contentType,
        MultimediaContentType.livestream,
      );
    });

    test('HistoryRepository keeps its constructor and its nine methods', () {
      final repository = HistoryRepository(NoStorage());
      final pins = <String, Object?>{
        'saveProgress':
            _pin<
              Future<void> Function(
                MultimediaItem,
                int,
                int, {
                String? lastStreamUrl,
                String? lastEpisodeUrl,
                int? season,
                int? episode,
                String? episodeTitle,
                String? episodePosterUrl,
              })
            >(repository.saveProgress),
        'removeFromHistory': _pin<Future<void> Function(String)>(
          repository.removeFromHistory,
        ),
        'keepTracks': _pin<Future<void> Function(String, ChosenTracks)>(
          repository.keepTracks,
        ),
        'tracksOf': _pin<ChosenTracks? Function(String)>(repository.tracksOf),
        'getWatchHistory': _pin<List<HistoryItem> Function()>(
          repository.getWatchHistory,
        ),
        'placeOf':
            _pin<
              ({int positionMs, int durationMs, int updatedAtMs})? Function(
                MultimediaItem, [
                Episode?,
              ])
            >(repository.placeOf),
        'placeOfEpisode':
            _pin<
              ({int positionMs, int durationMs, int updatedAtMs})? Function(
                String,
                Episode,
              )
            >(repository.placeOfEpisode),
        'isEnded': _pin<bool Function(String)>(repository.isEnded),
        'getLastStreamUrl': _pin<String? Function(String)>(
          repository.getLastStreamUrl,
        ),
      };
      _expectPinsCover(pins, _historyRepositoryPath, 'HistoryRepository');
      expect(pins, hasLength(9));

      final constructor = _pin<HistoryRepository Function(StorageService)>(
        HistoryRepository.new,
      );
      final provider = _pin<ProviderListenable<HistoryRepository>>(
        historyRepositoryProvider,
      );
      expect([constructor, provider], hasLength(2));
    });
  });

  group('episode_watch_repository.dart', () {
    test('EpisodeWatchRepository keeps its constructor and three methods', () {
      final history = HistoryRepository(NoStorage());
      final repository = EpisodeWatchRepository(NoStorage(), history, () {});
      final pins = <String, Object?>{
        'getExplicitState': _pin<bool? Function(String, Episode)>(
          repository.getExplicitState,
        ),
        'isWatched': _pin<bool Function(String, Episode)>(repository.isWatched),
        'setWatched': _pin<Future<void> Function(String, Episode, bool)>(
          repository.setWatched,
        ),
      };
      _expectPinsCover(pins, _episodeWatchPath, 'EpisodeWatchRepository');
      expect(pins, hasLength(3));

      final constructor =
          _pin<
            EpisodeWatchRepository Function(
              StorageService,
              HistoryRepository,
              void Function(),
            )
          >(EpisodeWatchRepository.new);
      final provider = _pin<Provider<EpisodeWatchRepository>>(
        episodeWatchRepositoryProvider,
      );
      expect([constructor, provider], hasLength(2));
    });

    test('the revision provider and EpisodeWatchRevision.bump', () {
      final revision = EpisodeWatchRevision();
      final pins = <String, Object?>{
        'build': _pin<int Function()>(revision.build),
        'bump': _pin<void Function()>(revision.bump),
      };
      _expectPinsCover(pins, _episodeWatchPath, 'EpisodeWatchRevision');

      final provider = _pin<NotifierProvider<EpisodeWatchRevision, int>>(
        episodeWatchRevisionProvider,
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(provider), 0);
      container.read(provider.notifier).bump();
      expect(container.read(provider), 1);
    });
  });

  group('history_provider.dart', () {
    test('WatchHistory keeps its members and its provider', () {
      final watch = history_provider.WatchHistory();
      final pins = <String, Object?>{
        'build': _pin<List<history_provider.HistoryItem> Function()>(
          watch.build,
        ),
        'refresh': _pin<void Function()>(watch.refresh),
        'removeFromHistory': _pin<Future<void> Function(String)>(
          watch.removeFromHistory,
        ),
        'keepTracks': _pin<Future<void> Function(String, ChosenTracks)>(
          watch.keepTracks,
        ),
        'saveProgress':
            _pin<
              Future<void> Function(
                MultimediaItem,
                int,
                int, {
                String? lastStreamUrl,
                String? lastEpisodeUrl,
                int? season,
                int? episode,
                String? episodeTitle,
                String? episodePosterUrl,
              })
            >(watch.saveProgress),
      };
      _expectPinsCover(pins, _historyProviderPath, 'WatchHistory');
      expect(pins, hasLength(5));

      final state = _pin<ProviderListenable<List<HistoryItem>>>(
        history_provider.watchHistoryProvider,
      );
      final notifier = _pin<ProviderListenable<history_provider.WatchHistory>>(
        history_provider.watchHistoryProvider.notifier,
      );
      final constructor = _pin<history_provider.WatchHistory Function()>(
        history_provider.WatchHistory.new,
      );
      expect([state, notifier, constructor], hasLength(3));
    });
  });

  group('player_settings_provider.dart', () {
    test('the enums keep their values, in order, under their names', () {
      // The names are what is stored, so a rename resets a viewer's setting.
      expect(PlayerGesture.values.map((e) => e.name), [
        'brightness',
        'volume',
        'none',
      ]);
      expect(QualityPreference.values.map((e) => e.name), [
        'any',
        'q360',
        'q480',
        'q720',
        'q1080',
        'q4k',
        'automatic',
      ]);
      expect(QualityFilterMode.values.map((e) => e.name), [
        'any',
        'atOrAbove',
        'atOrBelow',
      ]);
      expect(SubtitleDefault.values.map((e) => e.name), ['auto', 'off']);
      expect(SubtitleOutline.values.map((e) => e.name), [
        'none',
        'thin',
        'normal',
        'thick',
      ]);
      expect(SubtitleFont.values.map((e) => e.name), [
        'standard',
        'serif',
        'monospace',
      ]);
    });

    test('the constants keep their values', () {
      expect(
        _pin<QualityPreference>(kDefaultWifiQuality),
        QualityPreference.automatic,
      );
      expect(_pin<List<double>>(kSubtitleRaises), [0.0, 0.05, 0.1, 0.15, 0.2]);
      expect(_pin<List<double>>(kSubtitleTextOpacities), [
        1.0,
        0.75,
        0.5,
        0.25,
      ]);
    });

    test('PlayerSettings keeps its fields, copyWith and its defaults', () {
      const settings = PlayerSettings();
      final pins = <String, Object?>{
        'leftGesture': _pin<PlayerGesture>(settings.leftGesture),
        'rightGesture': _pin<PlayerGesture>(settings.rightGesture),
        'doubleTapEnabled': _pin<bool>(settings.doubleTapEnabled),
        'swipeSeekEnabled': _pin<bool>(settings.swipeSeekEnabled),
        'seekDuration': _pin<int>(settings.seekDuration),
        'defaultResizeMode': _pin<String>(settings.defaultResizeMode),
        'subtitleSize': _pin<double>(settings.subtitleSize),
        'subtitleColor': _pin<int>(settings.subtitleColor),
        'subtitleBackgroundColor': _pin<int>(settings.subtitleBackgroundColor),
        'subtitleBackgroundOpacity': _pin<double>(
          settings.subtitleBackgroundOpacity,
        ),
        'subtitleOutline': _pin<SubtitleOutline>(settings.subtitleOutline),
        'subtitleRaise': _pin<double>(settings.subtitleRaise),
        'subtitleBold': _pin<bool>(settings.subtitleBold),
        'subtitleFont': _pin<SubtitleFont>(settings.subtitleFont),
        'subtitleTextOpacity': _pin<double>(settings.subtitleTextOpacity),
        'subtitleEncoding': _pin<String>(settings.subtitleEncoding),
        'subtitleDefault': _pin<SubtitleDefault>(settings.subtitleDefault),
        'preferredAudioLanguage': _pin<String>(settings.preferredAudioLanguage),
        'preferredPlayer': _pin<String?>(settings.preferredPlayer),
        'wifiQuality': _pin<QualityPreference>(settings.wifiQuality),
        'mobileQuality': _pin<QualityPreference>(settings.mobileQuality),
        'qualityFilterMode': _pin<QualityFilterMode>(
          settings.qualityFilterMode,
        ),
        'bufferOverrideMb': _pin<int?>(settings.bufferOverrideMb),
        'maxVolumePercent': _pin<int>(settings.maxVolumePercent),
        'showRemainingTime': _pin<bool>(settings.showRemainingTime),
        'showVolume': _pin<bool>(settings.showVolume),
        'showPip': _pin<bool>(settings.showPip),
        'showResize': _pin<bool>(settings.showResize),
        'showRotate': _pin<bool>(settings.showRotate),
        'showPlaybackSpeed': _pin<bool>(settings.showPlaybackSpeed),
        'showEpisodes': _pin<bool>(settings.showEpisodes),
        'osUsername': _pin<String>(settings.osUsername),
        'osPassword': _pin<String>(settings.osPassword),
        'osApiKey': _pin<String>(settings.osApiKey),
        'subdlEmail': _pin<String>(settings.subdlEmail),
        'subdlPassword': _pin<String>(settings.subdlPassword),
        'subdlApiKey': _pin<String>(settings.subdlApiKey),
        'subsourceApiKey': _pin<String>(settings.subsourceApiKey),
        'hasOpenSubtitlesKey': _pin<bool>(settings.hasOpenSubtitlesKey),
        'copyWith':
            _pin<
              PlayerSettings Function({
                PlayerGesture? leftGesture,
                PlayerGesture? rightGesture,
                bool? doubleTapEnabled,
                bool? swipeSeekEnabled,
                int? seekDuration,
                String? defaultResizeMode,
                double? subtitleSize,
                int? subtitleColor,
                int? subtitleBackgroundColor,
                double? subtitleBackgroundOpacity,
                SubtitleOutline? subtitleOutline,
                double? subtitleRaise,
                bool? subtitleBold,
                SubtitleFont? subtitleFont,
                double? subtitleTextOpacity,
                String? subtitleEncoding,
                SubtitleDefault? subtitleDefault,
                String? preferredAudioLanguage,
                String? preferredPlayer,
                bool clearPreferredPlayer,
                QualityPreference? wifiQuality,
                QualityPreference? mobileQuality,
                QualityFilterMode? qualityFilterMode,
                int? bufferOverrideMb,
                bool clearBufferOverride,
                int? maxVolumePercent,
                bool? showRemainingTime,
                bool? showVolume,
                bool? showPip,
                bool? showResize,
                bool? showRotate,
                bool? showPlaybackSpeed,
                bool? showEpisodes,
                String? osUsername,
                String? osPassword,
                String? osApiKey,
                String? subdlEmail,
                String? subdlPassword,
                String? subdlApiKey,
                String? subsourceApiKey,
              })
            >(settings.copyWith),
      };
      _expectPinsCover(pins, _playerSettingsPath, 'PlayerSettings');
      expect(pins, hasLength(40));

      expect(describePlayerSettings(settings), {
        'leftGesture': PlayerGesture.brightness,
        'rightGesture': PlayerGesture.volume,
        'doubleTapEnabled': true,
        'swipeSeekEnabled': true,
        'seekDuration': 10,
        'defaultResizeMode': 'Fit',
        'subtitleSize': 22.0,
        'subtitleColor': 0xFFFFFFFF,
        'subtitleBackgroundColor': 0x00000000,
        'subtitleBackgroundOpacity': 0.75,
        'subtitleOutline': SubtitleOutline.none,
        'subtitleRaise': 0.0,
        'subtitleBold': false,
        'subtitleFont': SubtitleFont.standard,
        'subtitleTextOpacity': 1.0,
        'subtitleEncoding': '',
        'subtitleDefault': SubtitleDefault.auto,
        'preferredAudioLanguage': '',
        'preferredPlayer': null,
        'wifiQuality': QualityPreference.automatic,
        'mobileQuality': QualityPreference.q1080,
        'qualityFilterMode': QualityFilterMode.any,
        'bufferOverrideMb': null,
        'maxVolumePercent': 200,
        'showRemainingTime': false,
        'showVolume': true,
        'showPip': true,
        'showResize': true,
        'showRotate': true,
        'showPlaybackSpeed': true,
        'showEpisodes': true,
        'osUsername': '',
        'osPassword': '',
        'osApiKey': '',
        'subdlEmail': '',
        'subdlPassword': '',
        'subdlApiKey': '',
        'subsourceApiKey': '',
      });
    });

    test('the PlayerSettings constructor takes every field by name', () {
      const full = PlayerSettings(
        leftGesture: PlayerGesture.none,
        rightGesture: PlayerGesture.brightness,
        doubleTapEnabled: false,
        swipeSeekEnabled: false,
        seekDuration: 30,
        defaultResizeMode: 'Zoom',
        subtitleSize: 40.0,
        subtitleColor: 0xFF000001,
        subtitleBackgroundColor: 0xFF000002,
        subtitleBackgroundOpacity: 0.25,
        subtitleOutline: SubtitleOutline.thick,
        subtitleRaise: 0.2,
        subtitleBold: true,
        subtitleFont: SubtitleFont.monospace,
        subtitleTextOpacity: 0.5,
        subtitleEncoding: 'Windows-1252',
        subtitleDefault: SubtitleDefault.off,
        preferredAudioLanguage: 'fr',
        preferredPlayer: 'sample-player',
        wifiQuality: QualityPreference.q4k,
        mobileQuality: QualityPreference.q360,
        qualityFilterMode: QualityFilterMode.atOrBelow,
        bufferOverrideMb: 128,
        maxVolumePercent: 100,
        showRemainingTime: true,
        showVolume: false,
        showPip: false,
        showResize: false,
        showRotate: false,
        showPlaybackSpeed: false,
        showEpisodes: false,
        osUsername: 'os-user',
        osPassword: 'os-password',
        osApiKey: 'os-key',
        subdlEmail: 'subdl@example.test',
        subdlPassword: 'subdl-password',
        subdlApiKey: 'subdl-key',
        subsourceApiKey: 'subsource-key',
      );
      final described = describePlayerSettings(full);
      expect(described, hasLength(38));
      final defaults = describePlayerSettings(const PlayerSettings());
      for (final MapEntry(:key, :value) in described.entries) {
        expect(value, isNot(defaults[key]), reason: '$key is set');
      }
      expect(
        full.hasOpenSubtitlesKey,
        isTrue,
        reason: 'it has a key of its own',
      );
    });

    test('copyWith changes only what it is given, and can clear the two '
        'nullable fields', () {
      const base = PlayerSettings(
        preferredPlayer: 'sample-player',
        bufferOverrideMb: 256,
        osUsername: 'user',
      );
      final changed = base.copyWith(subtitleSize: 30, showPip: false);
      expect(describePlayerSettings(changed), {
        ...describePlayerSettings(base),
        'subtitleSize': 30.0,
        'showPip': false,
      });

      expect(base.copyWith().preferredPlayer, 'sample-player');
      expect(base.copyWith(preferredPlayer: 'other').preferredPlayer, 'other');
      expect(base.copyWith(clearPreferredPlayer: true).preferredPlayer, isNull);
      expect(base.copyWith().bufferOverrideMb, 256);
      expect(base.copyWith(clearBufferOverride: true).bufferOverrideMb, isNull);
    });

    test(
      'PlayerSettingsNotifier keeps build, every setter and the verifiers',
      () {
        final notifier = PlayerSettingsNotifier();
        final pins = <String, Object?>{
          'build': _pin<FutureOr<PlayerSettings> Function()>(notifier.build),
          'findOpenSubtitlesPassword': _pin<Future<void> Function()>(
            notifier.findOpenSubtitlesPassword,
          ),
          'setLeftGesture': _pin<Future<void> Function(PlayerGesture)>(
            notifier.setLeftGesture,
          ),
          'setRightGesture': _pin<Future<void> Function(PlayerGesture)>(
            notifier.setRightGesture,
          ),
          'setDoubleTapEnabled': _pin<Future<void> Function(bool)>(
            notifier.setDoubleTapEnabled,
          ),
          'setSwipeSeekEnabled': _pin<Future<void> Function(bool)>(
            notifier.setSwipeSeekEnabled,
          ),
          'setSeekDuration': _pin<Future<void> Function(int)>(
            notifier.setSeekDuration,
          ),
          'setDefaultResizeMode': _pin<Future<void> Function(String)>(
            notifier.setDefaultResizeMode,
          ),
          'setSubtitleDefault': _pin<Future<void> Function(SubtitleDefault)>(
            notifier.setSubtitleDefault,
          ),
          'setPreferredAudioLanguage': _pin<Future<void> Function(String)>(
            notifier.setPreferredAudioLanguage,
          ),
          'setBufferOverrideMb': _pin<Future<void> Function(int?)>(
            notifier.setBufferOverrideMb,
          ),
          'setMaxVolumePercent': _pin<Future<void> Function(int)>(
            notifier.setMaxVolumePercent,
          ),
          'setShowVolume': _pin<Future<void> Function(bool)>(
            notifier.setShowVolume,
          ),
          'setShowPip': _pin<Future<void> Function(bool)>(notifier.setShowPip),
          'setShowResize': _pin<Future<void> Function(bool)>(
            notifier.setShowResize,
          ),
          'setShowRotate': _pin<Future<void> Function(bool)>(
            notifier.setShowRotate,
          ),
          'setShowPlaybackSpeed': _pin<Future<void> Function(bool)>(
            notifier.setShowPlaybackSpeed,
          ),
          'setShowEpisodes': _pin<Future<void> Function(bool)>(
            notifier.setShowEpisodes,
          ),
          'setSubtitleSettings':
              _pin<Future<void> Function(double, int, int, [double?])>(
                notifier.setSubtitleSettings,
              ),
          'setSubtitleSize': _pin<Future<void> Function(double)>(
            notifier.setSubtitleSize,
          ),
          'setSubtitleColor': _pin<Future<void> Function(int)>(
            notifier.setSubtitleColor,
          ),
          'setSubtitleBackground': _pin<Future<void> Function(int, double)>(
            notifier.setSubtitleBackground,
          ),
          'setSubtitleOutline': _pin<Future<void> Function(SubtitleOutline)>(
            notifier.setSubtitleOutline,
          ),
          'setSubtitleRaise': _pin<Future<void> Function(double)>(
            notifier.setSubtitleRaise,
          ),
          'setSubtitleBold': _pin<Future<void> Function(bool)>(
            notifier.setSubtitleBold,
          ),
          'setSubtitleFont': _pin<Future<void> Function(SubtitleFont)>(
            notifier.setSubtitleFont,
          ),
          'setSubtitleTextOpacity': _pin<Future<void> Function(double)>(
            notifier.setSubtitleTextOpacity,
          ),
          'setSubtitleEncoding': _pin<Future<void> Function(String)>(
            notifier.setSubtitleEncoding,
          ),
          'setPreferredPlayer': _pin<Future<void> Function(String?)>(
            notifier.setPreferredPlayer,
          ),
          'setSubtitleBackgroundOpacity': _pin<Future<void> Function(double)>(
            notifier.setSubtitleBackgroundOpacity,
          ),
          'resetSubtitleSettings': _pin<Future<void> Function()>(
            notifier.resetSubtitleSettings,
          ),
          'setWifiQuality': _pin<Future<void> Function(QualityPreference)>(
            notifier.setWifiQuality,
          ),
          'setMobileQuality': _pin<Future<void> Function(QualityPreference)>(
            notifier.setMobileQuality,
          ),
          'setQualityFilterMode':
              _pin<Future<void> Function(QualityFilterMode)>(
                notifier.setQualityFilterMode,
              ),
          'setShowRemainingTime': _pin<Future<void> Function(bool)>(
            notifier.setShowRemainingTime,
          ),
          'setOpenSubtitlesCredentials':
              _pin<Future<void> Function(String, String, [String?])>(
                notifier.setOpenSubtitlesCredentials,
              ),
          'setSubDlAuth':
              _pin<
                Future<void> Function({
                  required String apiKey,
                  String? email,
                  String? pass,
                })
              >(notifier.setSubDlAuth),
          'setSubDlApiKey': _pin<Future<void> Function(String)>(
            notifier.setSubDlApiKey,
          ),
          'setSubSourceApiKey': _pin<Future<void> Function(String)>(
            notifier.setSubSourceApiKey,
          ),
          'clearCredentials': _pin<Future<void> Function()>(
            notifier.clearCredentials,
          ),
        };
        _expectPinsCover(pins, _playerSettingsPath, 'PlayerSettingsNotifier');
        expect(pins, hasLength(40));
        // The pins name every member the class has, so they name its setters:
        // everything but `build` and the look for a password, which changes no setting
        // (test/common/data/locked_key_ring_test.dart). Each setter has a case in the contract that checks the
        // key and the value it writes, and every case is of a setter.
        expect(playerSettingsSettersWithCases(), {
          for (final name in pins.keys)
            if (name != 'build' && name != 'findOpenSubtitlesPassword') name,
        }, reason: 'one case in the contract for each setter, and none more');

        final state = _pin<ProviderListenable<AsyncValue<PlayerSettings>>>(
          playerSettingsProvider,
        );
        final notifierProvider =
            _pin<ProviderListenable<PlayerSettingsNotifier>>(
              playerSettingsProvider.notifier,
            );
        final future = _pin<ProviderListenable<Future<PlayerSettings>>>(
          playerSettingsProvider.future,
        );
        final constructor = _pin<PlayerSettingsNotifier Function()>(
          PlayerSettingsNotifier.new,
        );
        expect([state, notifierProvider, future, constructor], hasLength(4));
      },
    );
  });
}
