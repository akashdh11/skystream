import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        StreamQualityTier,
        StreamResult,
        closestFirst;
import 'package:sky_extensions/sky_extensions.dart'
    show HeightOrder, LinkFacts, sourceScore;
import 'package:skystream/common/device/screen_quality.dart'
    show DeviceQuality, deviceQualityProvider;
import 'package:skystream/core/utils/stream_quality_sorter.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

StreamResult sourceLabelled(String label, {String url = 'https://a/b.mkv'}) =>
    StreamResult(url: url, source: label, providerName: 'Plugin');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The label is composed, not authored: Nuvio and the add-on converter both
  // build `quality · size · language · N seeds`, so every number in it except
  // the resolution is a trap.
  group('quality detection', () {
    const cases = <String, String>{
      // Real resolutions, in the shapes plugins write them.
      '2160p · 18.4 GB · English · 42 seeds': '4K',
      '4K HDR · 18 GB': '4K',
      'Ultra HD': '4K',
      '3840x2160 · 18 GB': '4K',
      '1440p · 3.4 GB': '2K',
      '1080p · 2.1 GB · English · 1360 seeds': '1080p',
      '1920x1080 · 2 GB': '1080p',
      'Full HD': '1080p',
      'Full.HD': '1080p',
      'FHD · 2 GB': '1080p',
      '720p · 800 MB · 12 seeds': '720p',
      'HD': '720p',
      'Mid HD': '720p',
      'HD+': '720p',
      'Low HD': '480p',
      '480p': '480p',
      'SD · 400 MB': '480p',
      '576i': '480p',
      '360p': '360p',
      'Lowest': '360p',
      // A number beats a word: the label says both, and only one is measured.
      'HD 1080p': '1080p',
      // No resolution anywhere. Every one of these used to score a tier.
      '2.1 GB · English · 1360 seeds': 'Auto',
      '720 seeds · 1.2 GB': 'Auto',
      '4360 seeds': 'Auto',
      '👤 1080 · 4.2 GB': 'Auto',
      'Streamflow': 'Auto',
      'HDRowan': 'Auto',
      'SDR · 2.4 GB': 'Auto',
      'Server 2': 'Auto',
    };

    cases.forEach((label, badge) {
      test('"$label" reads as $badge', () {
        expect(qualityBadgeLabel(sourceLabelled(label)), badge);
      });
    });
  });

  group('sortStreamsByQuality', () {
    test('a seeder count does not promote a source above the preference', () {
      final streams = [
        sourceLabelled('2.1 GB · English · 1360 seeds', url: 'https://a/noise'),
        sourceLabelled('1080p · 2.4 GB · 8 seeds', url: 'https://a/fhd'),
      ];

      final sorted = sortStreamsByQuality(streams, QualityPreference.q360);

      expect(
        sorted.first.url,
        'https://a/fhd',
        reason: 'the 1080p source is the only one with a resolution at all',
      );
    });

    // Overshooting the preference is ranked last, but 1440p used to land
    // behind even that, as an unreadable label.
    test('1440p is a closer overshoot of a 1080p preference than 4K', () {
      final streams = [
        sourceLabelled('360p · 300 MB', url: 'https://a/360'),
        sourceLabelled('4K · 18 GB', url: 'https://a/4k'),
        sourceLabelled('1440p · 3.4 GB', url: 'https://a/1440'),
      ];

      final sorted = sortStreamsByQuality(streams, QualityPreference.q1080);

      expect(sorted.map((s) => s.url), [
        'https://a/360',
        'https://a/1440',
        'https://a/4k',
      ]);
    });

    test('Automatic begins with the lowest that covers the screen, then goes '
        'up, and only then down', () {
      final streams = [
        sourceLabelled('Server 2', url: 'https://a/unknown'),
        sourceLabelled('360p', url: 'https://a/360'),
        sourceLabelled('4K', url: 'https://a/4k'),
        sourceLabelled('Server 3', url: 'https://a/adaptive.m3u8'),
        sourceLabelled('720p', url: 'https://a/720'),
        sourceLabelled('1440p', url: 'https://a/1440'),
        sourceLabelled('1080p', url: 'https://a/1080'),
        sourceLabelled('1080p', url: 'https://a/1080-b'),
      ];
      for (final (covering, order) in [
        (
          StreamQualityTier.q4k,
          '4k adaptive.m3u8 1440 1080 1080-b 720 360 unknown',
        ),
        (
          StreamQualityTier.q1440,
          '1440 adaptive.m3u8 4k 1080 1080-b 720 360 unknown',
        ),
        (
          StreamQualityTier.q1080,
          '1080 1080-b adaptive.m3u8 1440 4k 720 360 unknown',
        ),
        (
          StreamQualityTier.q720,
          '720 adaptive.m3u8 1080 1080-b 1440 4k 360 unknown',
        ),
      ]) {
        expect(
          sortStreamsByQuality(
            streams,
            QualityPreference.automatic,
            covering: covering,
          ).map((stream) => stream.url.split('/').last).join(' '),
          order,
          reason: covering.name,
        );
      }

      String under(StreamQualityTier covering, StreamQualityTier? highest) =>
          sortStreamsByQuality(
            streams,
            QualityPreference.automatic,
            covering: covering,
            highest: highest,
          ).map((stream) => stream.url.split('/').last).join(' ');
      expect(
        under(StreamQualityTier.q1080, StreamQualityTier.q1080),
        '1080 1080-b adaptive.m3u8 720 360 unknown 1440 4k',
        reason: 'what the device plainly does not decode comes last',
      );
      expect(
        under(StreamQualityTier.q1440, StreamQualityTier.q1440),
        '1440 adaptive.m3u8 1080 1080-b 720 360 unknown 4k',
      );
      expect(
        under(StreamQualityTier.q1080, StreamQualityTier.q4k),
        under(StreamQualityTier.q1080, null),
      );
      expect(
        sortStreamsByQuality(
          streams,
          QualityPreference.q4k,
          highest: StreamQualityTier.q1080,
        ).first.url,
        'https://a/4k',
        reason: 'a choice stays a choice',
      );
    });
  });

  group('filterStreamsByQuality', () {
    test('a source whose only number is a seeder count is kept as auto', () {
      final streams = [
        sourceLabelled('1080p · 2.4 GB', url: 'https://a/fhd'),
        sourceLabelled('1.2 GB · 720 seeds', url: 'https://a/unknown'),
      ];

      final filtered = filterStreamsByQuality(
        streams,
        QualityPreference.q1080,
        QualityFilterMode.atOrAbove,
      );

      expect(filtered.map((s) => s.url), [
        'https://a/fhd',
        'https://a/unknown',
      ]);
    });

    // Somebody set the filter and never a quality: their line was 1080p, and
    // they'd be left with 4K alone if it went by the screen.
    test('under Automatic its line stays at 1080p', () {
      final streams = [
        for (final label in ['4K', '1080p', '720p'])
          sourceLabelled(label, url: 'https://a/$label'),
      ];
      List<String> kept(QualityFilterMode mode) => [
        for (final stream in filterStreamsByQuality(
          streams,
          QualityPreference.automatic,
          mode,
        ))
          stream.source,
      ];
      expect(kept(QualityFilterMode.atOrAbove), ['4K', '1080p']);
      expect(kept(QualityFilterMode.atOrBelow), ['1080p', '720p']);
      expect(kept(QualityFilterMode.any), ['4K', '1080p', '720p']);
    });
  });

  test('each preference stands for its height, Any and Automatic for none', () {
    expect(qualityPreferenceHeight(QualityPreference.any), isNull);
    expect(qualityPreferenceHeight(QualityPreference.automatic), isNull);
    expect(qualityPreferenceHeight(QualityPreference.q360), 360);
    expect(qualityPreferenceHeight(QualityPreference.q480), 480);
    expect(qualityPreferenceHeight(QualityPreference.q720), 720);
    expect(qualityPreferenceHeight(QualityPreference.q1080), 1080);
    expect(qualityPreferenceHeight(QualityPreference.q4k), 2160);
  });

  group('adaptive streams', () {
    StreamResult hls(
      String label, {
      String url = 'https://cdn.test/master.m3u8',
      int? quality,
    }) => StreamResult(
      url: url,
      source: label,
      providerName: 'Plugin',
      quality: quality,
    );

    test('an HLS link with no quality ranks with the preference, after the '
        'links labelled with it', () {
      final sorted = sortStreamsByQuality([
        sourceLabelled('Server 2'),
        hls('Server 1'),
        sourceLabelled('480p'),
        sourceLabelled('1080p'),
      ], QualityPreference.q1080);
      expect(
        [for (final s in sorted) s.source],
        ['1080p', 'Server 1', '480p', 'Server 2'],
      );
    });

    test('a stream that says Auto is adaptive, whatever its address and '
        'label say', () {
      final sorted = sortStreamsByQuality([
        sourceLabelled('720p'),
        hls('Server 360p', url: 'https://cdn.test/watch?id=7', quality: 0),
      ], QualityPreference.q1080);
      expect(sorted.first.url, 'https://cdn.test/watch?id=7');
    });

    test('the quality a plugin gives outranks its label', () {
      final sorted = sortStreamsByQuality([
        hls('Server 1080p', url: 'https://cdn.test/a.mp4', quality: 480),
        sourceLabelled('720p'),
      ], QualityPreference.q1080);
      expect([for (final s in sorted) s.source], ['720p', 'Server 1080p']);
      expect(qualityBadgeLabel(sorted.last), '480p');
    });

    test('an HLS link with a quality in its label ranks by it, as before', () {
      final sorted = sortStreamsByQuality([
        hls('Server · 480p'),
        sourceLabelled('720p'),
      ], QualityPreference.q1080);
      expect(sorted.first.source, '720p');
    });

    test('a proxied or inline playlist is HLS too', () {
      // MAGIC_PROXY carries the real address in its query; a magic_m3u8
      // playlist is served as /<id>.m3u8.
      final sorted = sortStreamsByQuality([
        sourceLabelled('Server 2'),
        hls(
          'A',
          url: 'http://127.0.0.1:4321/proxy?url=https%3A%2F%2Fcdn.test%2Fmaster.m3u8',
        ),
        hls('B', url: 'http://127.0.0.1:4321/5b1c.m3u8'),
      ], QualityPreference.q720);
      expect(sorted.last.source, 'Server 2');
    });

    test('the filter keeps an adaptive stream, and drops a quality the '
        'plugin gave below the preference', () {
      final kept = filterStreamsByQuality(
        [
          hls('Server 1'),
          hls('Server 2', url: 'https://cdn.test/a.mp4', quality: 480),
          sourceLabelled('1080p'),
        ],
        QualityPreference.q1080,
        QualityFilterMode.atOrAbove,
      );
      expect([for (final s in kept) s.source], ['Server 1', '1080p']);
    });
  });

  // Wired televisions and desktops are core targets, and connectivity_plus
  // never reports `wifi` for any of them.
  group('what the next episode is compared with', () {
    const finder = ExtensionId(ExtensionSystem.stremio, 'https://a/manifest');
    StreamResult watched(int? quality, {String label = 'A · 2160p'}) =>
        StreamResult(
          url: 'https://a/e1.mkv',
          source: label,
          quality: quality,
          providerName: 'Alpha',
          bingeGroup: 'alpha|release',
          finder: finder,
        );
    StreamResult here(
      StreamResult playing, {
      int? then,
      int? now,
      required bool metered,
      StreamQualityTier? covering,
    }) => playingOnThisNetwork(
      playing,
      askedThen: then,
      askedNow: now,
      metered: metered,
      covering: covering,
    );

    test('is on mobile data no higher than the setting for it, and is still '
        'the same source', () {
      final compared = here(
        watched(2160),
        then: 2160,
        now: 1080,
        metered: true,
      );
      expect(compared.quality, 1080);
      expect(compared.providerName, 'Alpha');
      expect(compared.finder, finder);
      expect(compared.bingeGroup, isNull, reason: 'the 4K release');
      expect(compared.source, isEmpty, reason: 'its label says 4K');

      // Whatever the setting was then: it is money.
      expect(
        here(watched(2160), then: 1080, now: 1080, metered: true).quality,
        1080,
      );
    });

    test('is on mobile data the link itself when that is no higher', () {
      for (final height in [480, 1072]) {
        final playing = watched(height);
        expect(
          here(playing, then: 2160, now: 1080, metered: true),
          same(playing),
        );
      }
      final high = watched(2160);
      expect(here(high, metered: true), same(high), reason: 'no preference');
    });

    test('is elsewhere as high as the setting asks, once that is another one '
        'than the link was opened under', () {
      expect(
        here(watched(480), then: 480, now: 1080, metered: false).quality,
        1080,
      );
    });

    test('is, with no preference elsewhere, one that leaves the list in its '
        'own order', () {
      final compared = here(watched(480), then: 480, metered: false);
      final ranked = [
        watched(1080),
        watched(null, label: 'Server 2'),
        watched(480),
      ];
      expect(closestFirst(ranked, playing: compared), ranked);
      expect(
        closestFirst([watched(2160)], playing: compared).single.quality,
        2160,
      );
    });

    test('is elsewhere the link itself while the setting is the same, or when '
        'that is the height it asks for', () {
      final picked = watched(720);
      expect(
        here(picked, then: 1080, now: 1080, metered: false),
        same(picked),
        reason: 'picked by hand',
      );
      expect(here(picked, metered: false), same(picked));
      final right = watched(1080);
      expect(here(right, then: 480, now: 1080, metered: false), same(right));
    });

    test('is, where the setting leaves it to the device, as high as covers the '
        'screen', () {
      StreamResult home(StreamResult playing, StreamQualityTier covering) =>
          here(playing, then: 480, metered: false, covering: covering);

      expect(home(watched(480), StreamQualityTier.q1080).quality, 1080);
      expect(home(watched(480), StreamQualityTier.q4k).quality, 2160);
      final right = watched(1080);
      expect(home(right, StreamQualityTier.q1080), same(right));
      final picked = watched(720);
      expect(
        here(picked, metered: false, covering: StreamQualityTier.q4k),
        same(picked),
        reason: 'it was picked under the same setting',
      );
    });

    test('is the link itself when that is adaptive or names no height, but as '
        'high as the setting on mobile data', () {
      for (final playing in [watched(0), watched(null, label: 'Server 2')]) {
        expect(
          here(playing, then: 1080, now: 480, metered: false),
          same(playing),
        );
        expect(
          here(playing, then: 1080, metered: true),
          same(playing),
          reason: 'no preference',
        );

        final compared = here(playing, then: 480, now: 480, metered: true);
        expect(compared.quality, 480);
        expect(compared.bingeGroup, playing.bingeGroup);
        expect(
          closestFirst([
            watched(2160),
            watched(480),
          ], playing: compared).map((link) => link.quality),
          [480, 2160],
        );
      }
    });
  });

  // Links of add-ons and TMDB titles have more than their height to go by. For
  // the height there is one rule, whoever a link is from.
  group('the order of the heights', () {
    const heights = [360, 480, 720, 1080, 1440, 2160];
    List<int> points(HeightOrder? order) => [
      for (final height in [...heights, null]) order!.pointsFor(height),
    ];

    test('is the one that a provider\'s links stand in', () {
      final links = [
        for (final height in heights)
          StreamResult(url: 'https://a/$height', source: '', quality: height),
      ];
      for (final preference in QualityPreference.values) {
        if (preference == QualityPreference.any) continue;
        for (final covering in StreamQualityTier.values.skip(1)) {
          for (final highest in [null, ...StreamQualityTier.values.skip(1)]) {
            final order = heightOrderOf(
              preference,
              covering: covering,
              highest: highest,
            )!;
            final sorted = [
              for (final link in sortStreamsByQuality(
                links,
                preference,
                covering: covering,
                highest: highest,
              ))
                order.pointsFor(link.quality),
            ];
            expect(
              sorted,
              [...sorted]..sort((a, b) => b.compareTo(a)),
              reason: '$preference, $covering, $highest',
            );
            expect(sorted.first, 140);
          }
        }
      }
    });

    test('is v2\'s on a 4K screen, and none without a preference', () {
      expect(
        points(
          heightOrderOf(
            QualityPreference.automatic,
            covering: StreamQualityTier.q4k,
          ),
        ),
        [0, 0, 45, 85, 110, 140, 0],
      );
      expect(heightOrderOf(QualityPreference.any), isNull);
    });

    group('asked for now', () {
      const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');
      void on(String network) => TestDefaultBinaryMessengerBinding
          .instance
          .defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => [network]);
      tearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      ProviderContainer container({
        PlayerSettings settings = const PlayerSettings(),
        Future<PlayerSettings>? later,
        DeviceQuality device = (
          covering: StreamQualityTier.q4k,
          highest: StreamQualityTier.q4k,
        ),
      }) => ProviderContainer.test(
        overrides: [
          playerSettingsProvider.overrideWithBuild((_, _) => later ?? settings),
          deviceQualityProvider.overrideWithValue(() async => device),
        ],
      );

      test('it goes by the screen and what is decoded on Wi-Fi, and by the '
          'setting on mobile data', () async {
        on('wifi');
        final tv = container();
        final order = tv.read(heightOrderProvider);
        expect(points(await order()), [0, 0, 45, 85, 110, 140, 0]);
        // The same television on a phone's connection.
        on('mobile');
        expect(points(await order()), [45, 85, 110, 140, -500, -500, 0]);
        on('wifi');
        final phone = container(
          device: (covering: StreamQualityTier.q1080, highest: null),
        );
        expect(points(await phone.read(heightOrderProvider)()), [
          0, 0, 45, 140, 110, 85, 0, //
        ]);
        final old = container(
          device: (
            covering: StreamQualityTier.q1080,
            highest: StreamQualityTier.q1080,
          ),
        );
        expect(points(await old.read(heightOrderProvider)()), [
          45, 85, 110, 140, -500, -500, 0, //
        ]);
      });

      test('a height that was chosen stands above the screen', () async {
        on('wifi');
        final order = container(
          settings: const PlayerSettings(wifiQuality: QualityPreference.q720),
        ).read(heightOrderProvider);
        expect(points(await order()), [85, 110, 140, 45, 0, 0, 0]);
      });

      group('the quality set for mobile data', () {
        const gb = 1024 * 1024 * 1024;
        const links = {
          'ready 4K': LinkFacts(
            isDirect: true,
            isCached: true,
            height: 2160,
            bytes: 15 * gb,
          ),
          '1440p': LinkFacts(isDirect: true, height: 1440, seeders: 60),
          'slow 1080p': LinkFacts(isDirect: false, height: 1080, seeders: 0),
          'slow 720p': LinkFacts(isDirect: false, height: 720, seeders: 0),
          'camera 360p': LinkFacts(isDirect: false, height: 360, isCam: true),
          'ready unknown': LinkFacts(isDirect: true, isCached: true),
          'slow unknown': LinkFacts(isDirect: false, seeders: 0),
        };
        const chosen = PlayerSettings(wifiQuality: QualityPreference.q1080);
        Future<List<String>> bestFirst(PlayerSettings settings) async {
          final heights = await container(settings: settings)
              .read(heightOrderProvider)();
          int points(String link) =>
              sourceScore(links[link]!, heights: heights);
          return [...links.keys]
            ..sort((a, b) => points(b).compareTo(points(a)));
        }

        test('is a limit: a link known to be higher is behind every other, '
            'ready or not', () async {
          on('mobile');
          expect(await bestFirst(chosen), [
            'slow 1080p',
            'ready unknown',
            'slow 720p',
            'slow unknown',
            'camera 360p',
            'ready 4K',
            '1440p',
          ]);
        });

        test('is none on Wi-Fi and by cable, nor is Automatic or Any on mobile '
            'data', () async {
          for (final network in ['wifi', 'ethernet']) {
            on(network);
            expect(await bestFirst(chosen), [
              'slow 1080p',
              'ready 4K',
              'ready unknown',
              'slow 720p',
              '1440p',
              'slow unknown',
              'camera 360p',
            ], reason: network);
          }
          for (final open in [
            QualityPreference.automatic,
            QualityPreference.any,
          ]) {
            on('wifi');
            final there = await bestFirst(PlayerSettings(wifiQuality: open));
            on('mobile');
            final here = await bestFirst(PlayerSettings(mobileQuality: open));
            expect(here, there, reason: '$open');
            expect(here.first, 'ready 4K', reason: '$open');
          }
        });

        test('leaves a link of unknown height where it stands on Wi-Fi among '
            'the links within the limit', () async {
          List<String> within(List<String> links) => [
            for (final link in links)
              if (link != 'ready 4K' && link != '1440p') link,
          ];
          on('wifi');
          final there = await bestFirst(chosen);
          on('mobile');
          final here = await bestFirst(chosen);
          expect(within(here), within(there));
          expect(within(here).indexOf('ready unknown'), 1);
        });
      });

      test('settings that don\'t come hold a list back for two seconds at '
          'most', () {
        fakeAsync((time) {
          HeightOrder? order;
          container(later: Completer<PlayerSettings>().future)
              .read(heightOrderProvider)()
              .then((it) => order = it);
          time.elapse(const Duration(milliseconds: 1999));
          expect(order, isNull);
          time.elapse(const Duration(milliseconds: 1));
          expect(points(order), [0, 0, 45, 140, 110, 85, 0]);
        });
      });
    });
  });

  group('isOnMeteredNetwork', () {
    const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');

    void answerWith(List<String> results) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => call.method == 'check' ? results : null,
          );
    }

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('ethernet, wifi, a vpn tunnel and no link are unmetered', () async {
      for (final results in const [
        ['ethernet'],
        ['wifi'],
        ['vpn'],
        ['other'],
        ['none'],
      ]) {
        answerWith(results);
        expect(await isOnMeteredNetwork(), isFalse, reason: '$results');
      }
    });

    test('cellular is metered, including under a vpn', () async {
      for (final results in const [
        ['mobile'],
        ['mobile', 'vpn'],
      ]) {
        answerWith(results);
        expect(await isOnMeteredNetwork(), isTrue, reason: '$results');
      }
    });

    test('an unanswerable platform is assumed metered', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      expect(await isOnMeteredNetwork(), isTrue);
    });

    test(
      "the preference in force is mobile data's on a metered link",
      () async {
        const settings = PlayerSettings(
          wifiQuality: QualityPreference.q1080,
          mobileQuality: QualityPreference.q480,
        );
        answerWith(const ['mobile']);
        expect(
          await qualityPreferenceInForce(settings),
          QualityPreference.q480,
        );
        answerWith(const ['ethernet']);
        expect(
          await qualityPreferenceInForce(settings),
          QualityPreference.q1080,
        );
      },
    );
  });
}
