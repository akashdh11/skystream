// Plan 2I (Task 2I-4; Rulings 2I-6, 2I-20 and 2I-23, I1 and I5): the one
// mapping of a Stremio play, which 2J's sources panel and the player's
// registry both use. Its results name a subtitle by the player's language
// table, and its stream that plays first goes through debrid: a torrent is
// copied into the debrid link, as v2's sheet copied it, and anything else,
// or any failure, gives the stream as it is. A stream that is no torrent is
// given back before anything is read, and the first resolve after a launch
// waits for the credentials' read, which a store that fails ends at once.
//
// Every address is synthetic, every key made up, and no debrid service is
// asked: its settings and its service are fakes, or the real settings over a
// store whose reads fail.
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show SecureStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        ExtensionTimedOut,
        StremioStream,
        StremioSubtitle,
        stremioStreamResults;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/extensions/stremio_play.dart';
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;

import '../../support/same_stream_results.dart' show expectSameStreamResults;

const _addon = ExtensionId(
  ExtensionSystem.stremio,
  'https://torrents.test/manifest.json',
);

const _configured = DebridConfig(
  provider: DebridProvider.realDebrid,
  apiKey: 'made-up-key',
);

const _off = DebridConfig();

const DebridProgress _sending = (
  step: DebridStep.sending,
  service: DebridProvider.realDebrid,
  percent: null,
);

const _link = DebridLink(
  url: 'https://cdn.debrid.test/dl/Film.2024.2160p.WEB.mkv',
  filename: 'Film.2024.2160p.WEB.mkv',
  sizeBytes: 4123456789,
);

/// A torrent with every field v2's copy kept, and the torrent's own besides.
StremioStream _torrent() => StremioStream(
  addon: _addon,
  addonName: 'Torrents',
  manifestId: 'test.torrents',
  infoHash: '0123456789abcdef0123456789abcdef01234567',
  fileIdx: 2,
  name: 'Torrents\n2160p',
  title: 'Film 2024 2160p WEB\n👤 42',
  description: 'Film.2024.2160p.WEB.x265',
  sources: const ['tracker:udp://tracker.test:1337/announce'],
  proxyHeaders: const {'Referer': 'https://torrents.test/'},
  bingeGroup: 'torrents-2160p',
  videoSize: 4000000000,
  filename: 'Film.2024.2160p.WEB.x265.mkv',
  subtitles: const [
    StremioSubtitle(id: 's1', url: 'https://subs.test/en.srt', lang: 'eng'),
  ],
);

/// The settings, as their build gives [config].
final class _Settings extends DebridSettings {
  _Settings(this._config);

  final Future<DebridConfig> Function() _config;

  @override
  Future<DebridConfig> build() => _config();
}

/// A debrid service that answers each resolve with [_answer], and notes what
/// it was asked.
final class _Service extends Fake implements DebridService {
  _Service(this._answer);

  final Future<DebridLink?> Function() _answer;

  final asked = <({String magnet, String? preferredFilename})>[];

  /// The scopes of the asks that can be stopped, and which of these were for an
  /// episode.
  final scopes = <CallScope>[];
  final episodes = <bool>[];

  @override
  Future<DebridAnswer> unrestrict(
    String magnet, {
    String? fileName,
    bool isEpisode = false,
    required CallScope scope,
    void Function(DebridProgress progress)? onStep,
  }) async {
    asked.add((magnet: magnet, preferredFilename: fileName));
    scopes.add(scope);
    episodes.add(isEpisode);
    onStep?.call(_sending);
    final link = await _answer();
    if (scope.isCancelled) return const DebridCancelled();
    return link == null ? const DebridNothing() : DebridDirect(link);
  }

  @override
  Future<DebridLink?> resolveMagnet(
    String magnet, {
    String? preferredFilename,
  }) {
    asked.add((magnet: magnet, preferredFilename: preferredFilename));
    return _answer();
  }
}

/// A secure store whose every read fails, as a locked keyring's does.
final class _LockedStore implements SecureStore {
  @override
  Future<String?> read(String key) async => throw StateError('locked');

  @override
  Future<void> write(String key, String value) async =>
      throw StateError('locked');

  @override
  Future<void> delete(String key) async => throw StateError('locked');
}

/// A container whose settings build [config] and whose service is
/// [service], disposed after the test.
ProviderContainer _container(
  Future<DebridConfig> Function() config,
  _Service service,
) {
  final container = ProviderContainer(
    overrides: [
      debridSettingsProvider.overrideWith(() => _Settings(config)),
      debridServiceProvider.overrideWithValue(service),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('stremioPlayResults names a subtitle by the table it is given and '
      "keeps stremioStreamResults' order", () {
    final direct = StremioStream(
      addon: _addon,
      addonName: 'Torrents',
      url: 'https://cdn.test/film.m3u8',
      name: 'Torrents\n1080p',
      subtitles: const [
        StremioSubtitle(id: 'a', url: 'https://subs.test/a.srt', lang: 'eng'),
        StremioSubtitle(id: 'b', url: 'https://subs.test/b.srt', lang: 'pob'),
        StremioSubtitle(id: 'c', url: 'https://subs.test/c.srt', lang: 'zz'),
      ],
    );
    final torrent = _torrent();
    final other = StremioStream(
      addon: _addon,
      addonName: 'Torrents',
      url: 'https://cdn.test/film-720p.mp4',
      name: 'Torrents\n720p',
    );
    final streams = [direct, torrent, other];

    final results = stremioPlayResults(
      streams,
      selected: torrent,
      languageName: languageNameOf,
    );

    expect(results.map((result) => result.url), [
      torrent.magnetUri,
      direct.url,
      other.url,
    ]);
    final expected = stremioStreamResults(
      streams,
      selected: torrent,
      languageName: languageNameOf,
    );
    expectSameStreamResults(results, expected);
    expect(results[1].subtitles!.map((subtitle) => subtitle.label), [
      'English',
      'Portuguese (Brazil)',
      'Zz',
    ]);
    // Without the table, a code is only capitalised.
    expect(stremioStreamResults([direct]).single.subtitles!.first.label, 'Eng');
  });

  test('viaDebrid copies a torrent into the debrid link: v2\'s fields kept, '
      'infoHash dropped, so it is direct', () async {
    final torrent = _torrent();
    final service = _Service(() async => _link);
    final container = _container(() async => _configured, service);

    final played = await viaDebrid(container.read, torrent);

    expect(service.asked, [
      (magnet: torrent.magnetUri!, preferredFilename: torrent.filename),
    ]);
    expect(played.url, _link.url);
    expect(played.infoHash, isNull);
    expect(played.fileIdx, isNull);
    expect(played.isTorrent, isFalse);
    expect(played.isDirect, isTrue);
    expect(played.addon, torrent.addon);
    expect(played.addonName, torrent.addonName);
    expect(played.manifestId, torrent.manifestId);
    expect(played.name, torrent.name);
    expect(played.title, torrent.title);
    expect(played.description, torrent.description);
    expect(played.bingeGroup, torrent.bingeGroup);
    // So the player's link still says its release, for Next.
    expect(stremioStreamResults([played]).single.bingeGroup, 'torrents-2160p');
    expect(played.subtitles, torrent.subtitles);
    expect(played.videoSize, _link.sizeBytes);
    expect(played.filename, _link.filename);
    // And what debrid was asked for, not what it answered, for the player to
    // ask again.
    final madeFrom = (magnet: torrent.magnetUri!, filename: torrent.filename);
    expect(played.madeFrom, madeFrom);
    expect(stremioStreamResults([played]).single.madeFrom, madeFrom);
    // What only a torrent or its add-on's host uses stays behind, as v2's
    // copy left it.
    expect(played.sources, isEmpty);
    expect(played.proxyHeaders, isNull);

    // A link that names neither keeps the stream's size and file name.
    final bare = await viaDebrid(
      _container(
        () async => _configured,
        _Service(
          () async => const DebridLink(url: 'https://cdn.debrid.test/x'),
        ),
      ).read,
      torrent,
    );
    expect(bare.url, 'https://cdn.debrid.test/x');
    expect(bare.videoSize, torrent.videoSize);
    expect(bare.filename, torrent.filename);
  });

  test('a stream that is no torrent comes back as it is before anything is '
      'read', () async {
    var reads = 0;
    T read<T>(ProviderListenable<T> provider) {
      reads++;
      throw StateError('a stream that is no torrent reads nothing');
    }

    final direct = StremioStream(
      addon: _addon,
      addonName: 'Torrents',
      url: 'https://cdn.test/film.m3u8',
    );
    final youTube = StremioStream(
      addon: _addon,
      addonName: 'Trailers',
      ytId: 'aBcDeFgHiJk',
    );

    expect(await viaDebrid(read, direct), same(direct));
    expect(await viaDebrid(read, youTube), same(youTube));
    expect(reads, 0);
  });

  test(
    'debrid off, a failure, or no link each give the stream as it is',
    () async {
      final torrent = _torrent();

      final unasked = _Service(() async => _link);
      final off = _container(() async => _off, unasked);
      expect(await viaDebrid(off.read, torrent), same(torrent));
      expect(unasked.asked, isEmpty, reason: 'debrid is off');

      for (final failure in <Object>[
        const FormatException('no answer that can be read'),
        const ExtensionTimedOut(_addon, Duration(seconds: 20)),
        StateError('a bug'),
      ]) {
        final failing = _container(
          () async => _configured,
          _Service(() async => throw failure),
        );
        expect(
          await viaDebrid(failing.read, torrent),
          same(torrent),
          reason: '${failure.runtimeType}',
        );
      }

      final uncached = _Service(() async => null);
      final none = _container(() async => _configured, uncached);
      expect(await viaDebrid(none.read, torrent), same(torrent));
      expect(uncached.asked, hasLength(1));
    },
  );

  test('with a scope debrid can be stopped, and says its steps: the same '
      'copy, or the stream as it is', () async {
    final torrent = _torrent();
    final scope = CallScope();
    final steps = <DebridProgress>[];
    final service = _Service(() async => _link);
    // The service reads the settings itself, so that a stop ends that too.
    final container = _container(
      () => throw StateError('not read here'),
      service,
    );

    final played = await viaDebrid(
      container.read,
      torrent,
      scope: scope,
      isEpisode: true,
      onStep: steps.add,
    );

    expect(played.url, _link.url);
    expect(service.episodes, [true]);
    expect(played.bingeGroup, torrent.bingeGroup);
    expect(service.asked, [
      (magnet: torrent.magnetUri!, preferredFilename: torrent.filename),
    ]);
    expect(service.scopes.single, same(scope));
    expect(played.madeFrom, (
      magnet: torrent.magnetUri!,
      filename: torrent.filename,
    ));
    expect(steps, [_sending]);

    final none = _container(
      () async => _configured,
      _Service(() async => null),
    );
    expect(
      await viaDebrid(none.read, torrent, scope: CallScope()),
      same(torrent),
    );

    final stopped = CallScope();
    final late = _container(
      () async => _configured,
      _Service(() async {
        stopped.cancel();
        return _link;
      }),
    );
    expect(
      await viaDebrid(late.read, torrent, scope: stopped),
      same(torrent),
      reason: 'whoever stopped plays nothing, not a link that came late',
    );
  });

  test('a debrid link that ran out is asked for by what it was made from: the '
      'link there is now, or none', () async {
    const made = (magnet: 'magnet:?xt=urn:btih:abc', filename: 'Film.mkv');
    final scope = CallScope();
    final service = _Service(() async => _link);
    // The service reads the settings itself, so it has none once debrid is off.
    final container = _container(
      () => throw StateError('not read here'),
      service,
    );
    expect(
      await debridLinkAgain(container.read, made, scope: scope),
      _link.url,
    );
    expect(service.asked, [
      (magnet: made.magnet, preferredFilename: made.filename),
    ]);
    expect(service.scopes.single, same(scope));

    final none = _container(
      () async => _configured,
      _Service(() async => null),
    );
    expect(await debridLinkAgain(none.read, made, scope: CallScope()), isNull);
  });

  // 2I-6's concern 1: a debrid answer can name a link that is empty
  // (`"download": ""`), which debrid's parse lets through. A copy at it would
  // have no address, which the one mapping maps to no source.
  test(
    'an empty or blank debrid link is no link: the stream as it is',
    () async {
      final torrent = _torrent();
      for (final url in ['', '   ']) {
        final service = _Service(
          () async => DebridLink(url: url, filename: 'Film.2024.2160p.WEB.mkv'),
        );
        final container = _container(() async => _configured, service);
        expect(
          await viaDebrid(container.read, torrent),
          same(torrent),
          reason: 'the link "$url"',
        );
        expect(service.asked, hasLength(1), reason: 'the link "$url"');
      }
    },
  );

  test("the first resolve after a launch waits for the credentials' read", () {
    fakeAsync((time) {
      final torrent = _torrent();
      final service = _Service(() async => _link);
      final container = ProviderContainer(
        overrides: [
          debridSettingsProvider.overrideWith(
            () => _Settings(
              () =>
                  Future.delayed(const Duration(seconds: 1), () => _configured),
            ),
          ),
          debridServiceProvider.overrideWithValue(service),
        ],
      );
      StremioStream? played;
      viaDebrid(container.read, torrent).then((value) => played = value);

      time.flushMicrotasks();
      expect(played, isNull, reason: 'the credentials are still being read');
      expect(service.asked, isEmpty);

      time.elapse(const Duration(seconds: 1));
      expect(service.asked, hasLength(1));
      expect(played?.url, _link.url);
      container.dispose();
    });
  });

  test('a store that throws gives the stream as it is, at once', () {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    fakeAsync((time) {
      final torrent = _torrent();
      final service = _Service(() async => _link);
      final container = ProviderContainer(
        overrides: [
          secureStoreProvider.overrideWithValue(_LockedStore()),
          debridServiceProvider.overrideWithValue(service),
        ],
      );
      StremioStream? played;
      viaDebrid(container.read, torrent).then((value) => played = value);

      time.flushMicrotasks();
      expect(played, same(torrent));
      expect(time.elapsed, Duration.zero);
      expect(service.asked, isEmpty);
      container.dispose();
    });
  });
}
