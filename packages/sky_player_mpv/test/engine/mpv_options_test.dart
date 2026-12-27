import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/engine/mpv_cache_plan.dart';
import 'package:sky_player_mpv/src/engine/mpv_options.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const windows = MpvHostInfo(
  platform: MpvPlatform.windows,
  programFolder: r'C:\app',
);
const x11 = MpvHostInfo(
  platform: MpvPlatform.linux,
  programFolder: '/opt/app',
  environment: {'DISPLAY': ':0'},
);

/// Most Wayland desktops run an X server too.
const wayland = MpvHostInfo(
  platform: MpvPlatform.linux,
  programFolder: '/opt/app',
  environment: {'WAYLAND_DISPLAY': 'wayland-0', 'DISPLAY': ':0'},
);
const mac = MpvHostInfo(platform: MpvPlatform.macos, programFolder: '/app');

/// The options that [expected] names. It says nothing about the others.
void expectOptions(Map<String, String> options, Map<String, String> expected) =>
    expect({for (final name in expected.keys) name: ?options[name]}, expected);

void main() {
  group('at the start', () {
    Map<String, String> options([MpvHostInfo host = x11]) =>
        startupOptions(const MpvEngineConfig(), host);

    test("start-up options keep mpv away from the user's config", () {
      expectOptions(options(), {
        'config': 'no',
        'load-scripts': 'no',
        'osc': 'no',
        'ytdl': 'no',
        'load-stats-overlay': 'no',
        'load-console': 'no',
        'load-commands': 'no',
        'load-auto-profiles': 'no',
        'load-select': 'no',
        'load-context-menu': 'no',
        'load-positioning': 'no',
        'terminal': 'no',
        'save-position-on-quit': 'no',
        'resume-playback': 'no',
        'autoload-files': 'no',
        'audio-file-auto': 'no',
        'sub-auto': 'no',
        'cover-art-auto': 'no',
        'audio-display': 'no',
      });
    });

    test('mpv lives on without a film and stands still at its end', () {
      expectOptions(options(), {
        'idle': 'yes',
        'keep-open': 'yes',
        'keep-open-pause': 'no',
        'stop-screensaver': 'yes',
      });
    });

    test('an address that is a playlist hands its headers on', () {
      expectOptions(options(), {'playlist-inherit-options': 'yes'});
    });

    test('every quality of a stream is a track', () {
      expectOptions(options(), {'flatten-editions': 'yes'});
    });

    test('the window opens, moves and changes only when the engine says', () {
      expectOptions(options(), {
        'force-window': 'no',
        'auto-window-resize': 'no',
        'keepaspect-window': 'no',
        'hidpi-window-scale': 'no',
        'drag-and-drop': 'no',
        'input-builtin-dragging': 'no',
        'taskbar-progress': 'no',
        'cursor-autohide': '1000',
      });
    });

    test('the title bar options differ by system', () {
      Map<String, String> bar(
        MpvHostInfo host, {
        MpvTitleBar titleBar = MpvTitleBar.none,
      }) {
        final all = startupOptions(MpvEngineConfig(titleBar: titleBar), host);
        return {
          for (final name in ['title-bar', 'border']) name: ?all[name],
        };
      }

      expect(bar(windows), {'title-bar': 'no'});
      expect(bar(wayland), {'border': 'no'});
      expect(bar(x11), isEmpty, reason: 'without it nobody can resize it');
      expect(bar(mac), isEmpty);
      // A program that a Linux shell on Windows started can have the variable.
      final fromLinuxShell = MpvHostInfo(
        platform: MpvPlatform.windows,
        programFolder: windows.programFolder,
        environment: wayland.environment,
      );
      expect(bar(fromLinuxShell), {'title-bar': 'no'});
      for (final host in [windows, wayland, x11, mac]) {
        expect(bar(host, titleBar: MpvTitleBar.system), isEmpty);
      }
    });

    test('only an mpv with Wayland is told how wide its edges are', () {
      expectOptions(options(wayland), {'wayland-edge-pixels-pointer': '8'});
      expect(options(windows), isNot(contains('wayland-edge-pixels-pointer')));
      expect(options(mac), isNot(contains('wayland-edge-pixels-pointer')));
    });

    test("the desktop knows the window by the app's id", () {
      const config = MpvEngineConfig(appId: 'org.example.player');
      expectOptions(startupOptions(config, wayland), {
        'wayland-app-id': 'org.example.player',
        'x11-name': 'org.example.player',
      });
    });

    test("the sound mixer shows the app's name, not its id", () {
      const config = MpvEngineConfig(
        appId: 'org.example.player',
        appName: 'Example Player',
      );
      expectOptions(startupOptions(config, windows), {
        'audio-client-name': 'Example Player',
      });
    });

    test('a finger on Windows presses as soon as it lies down', () {
      expectOptions(options(windows), {'native-touch': 'yes'});
      for (final host in [wayland, x11, mac]) {
        expect(options(host), isNot(contains('native-touch')));
      }
    });

    test('every key comes to the engine, and mpv acts on none', () {
      expectOptions(options(), {
        'input-default-bindings': 'no',
        'input-builtin-bindings': 'no',
        'input-vo-keyboard': 'yes',
        'input-cursor': 'yes',
        'input-media-keys': 'no',
        'input-ar-delay': '400',
        'input-ar-rate': '15',
        'input-doubleclick-time': '300',
        'input-key-fifo-size': '64',
        'input-ime': 'no',
        'native-keyrepeat': 'no',
      });
    });

    test('only on Windows are the media controls those of mpv', () {
      expectOptions(options(windows), {'media-controls': 'yes'});
      expectOptions(options(x11), {'media-controls': 'no'});
      expectOptions(options(wayland), {'media-controls': 'no'});
      expectOptions(options(mac), {'media-controls': 'no'});
    });

    test('mpv draws nothing of its own, and our text as it is', () {
      expectOptions(options(), {
        'osd-level': '0',
        'osd-bar': 'no',
        'osd-on-seek': 'no',
        'osd-font': 'Instrument Sans',
        'osd-outline-size': '0',
        'osd-shadow-offset': '0',
        'osd-margin-x': '0',
        'osd-margin-y': '0',
        'osd-bold': 'no',
      });
    });

    test("the fonts are the config's, else the package's", () {
      Map<String, String> fonts({String? own, String? packaged}) {
        final all = startupOptions(
          MpvEngineConfig(fontsDir: own),
          x11,
          fontsDir: packaged,
        );
        return {
          for (final name in ['osd-fonts-dir', 'sub-fonts-dir'])
            name: ?all[name],
        };
      }

      expect(fonts(packaged: '/app/fonts'), {
        'osd-fonts-dir': '/app/fonts',
        'sub-fonts-dir': '/app/fonts',
      });
      expect(fonts(own: '/own', packaged: '/app/fonts'), {
        'osd-fonts-dir': '/own',
        'sub-fonts-dir': '/own',
      });
      expect(fonts(), isEmpty);
    });

    test('there is a picture without a graphics driver too', () {
      expectOptions(options(), {
        'vo': 'gpu-next,gpu',
        'gpu-sw': 'yes',
        'gpu-api': 'auto',
        'gpu-context': 'auto',
      });
    });

    test('mpv finds the best picture for the screen by itself', () {
      expectOptions(options(), {
        'video-sync': 'display-resample',
        'interpolation': 'no',
        'target-colorspace-hint': 'auto',
        'gamut-mapping-mode': 'auto',
        'hdr-compute-peak': 'auto',
        'target-peak': 'auto',
        'dither-depth': 'auto',
        'image-subs-hdr-peak': 'sdr',
      });
    });

    test('shaders go into the cache folder, without one mpv keeps none', () {
      const config = MpvEngineConfig(cacheDir: '/cache/player');
      expectOptions(startupOptions(config, x11), {
        'gpu-shader-cache-dir': '/cache/player/shaders',
      });
      expect(options(), isNot(contains('gpu-shader-cache-dir')));
    });

    test('the volume goes up to twice that of the film', () {
      expectOptions(options(), {
        'audio-fallback-to-null': 'yes',
        'volume': '100',
        'volume-max': '200',
      });
    });

    test('mpv guesses no subtitle from the system or the sound', () {
      expectOptions(options(), {
        'subs-match-os-language': 'no',
        'subs-fallback-forced': 'no',
      });
    });

    test("a film's own subtitle styles and fonts stay", () {
      expectOptions(options(), {
        'sub-ass-override': 'scale',
        'embeddedfonts': 'yes',
        // Told at the start, so that an mpv without it says so.
        'sub-margin-right': '19',
      });
    });

    test('signs that were drawn are not kept for ever', () {
      expectOptions(options(), {'sub-bitmap-max-size': '64'});
    });

    test('a server is checked, waited for only so long, and keeps nothing', () {
      expectOptions(options(), {
        'tls-verify': 'yes',
        'curl-connect-timeout': '10',
        'curl-max-retries': '5',
        'network-timeout': '15',
        'curl-patience': 'yes',
        'curl-silence-timeout': '15',
        'cookies': 'no',
      });
      // Only an mpv that knows this one is told of the screens.
      expectOptions(options(), {'vid-max-height': '0'});
      // mpv turns it off by itself where it could crash.
      expect(options(), isNot(contains('curl-enabled')));
    });

    test('what was read stays in memory, to seek in', () {
      expectOptions(options(), {
        'cache': 'auto',
        'cache-on-disk': 'no',
        'demuxer-seekable-cache': 'yes',
        'demuxer-donate-buffer': 'yes',
        'cache-pause': 'yes',
      });
    });

    test('what the machine needs wins over the defaults', () {
      final all = startupOptions(
        const MpvEngineConfig(),
        wayland,
        platformOptions: {
          'gpu-context': 'x11egl',
          'tls-ca-file': '/etc/ssl/certs/ca-certificates.crt',
        },
      );
      expectOptions(all, {
        'gpu-context': 'x11egl',
        'tls-ca-file': '/etc/ssl/certs/ca-certificates.crt',
      });
    });

    test('the log level never goes beyond info', () {
      const asked = ['info', 'v', 'debug', 'trace'];
      expect(asked.map(mpvLogLevel).toSet(), {'info'});
      // Nor below the lines that say why a stream failed.
      const less = ['no', 'fatal', 'error', 'warn'];
      expect(less.map(mpvLogLevel).toSet(), {'warn'});
    });
  });

  group('engine options', () {
    test('the decoder mode maps to hwdec', () {
      expect(
        {
          for (final mode in DecoderMode.values)
            mode: engineOptionSets(EngineOptions(decoderMode: mode))['hwdec'],
        },
        {
          DecoderMode.auto: 'auto-safe',
          DecoderMode.hwPlusSw: 'auto-safe',
          DecoderMode.swPlusHw: 'no',
          DecoderMode.hwOnly: 'auto-safe',
          DecoderMode.hwPreferSwAudio: 'auto-safe',
          DecoderMode.hwPreferHwAudio: 'auto-safe',
        },
      );
    });

    test("tone mapping names match mpv's", () {
      expect(
        {
          for (final curve in ToneMapping.values)
            curve: engineOptionSets(
              EngineOptions(toneMapping: curve),
            )['tone-mapping'],
        },
        {
          ToneMapping.auto: 'auto',
          ToneMapping.bt2390: 'bt.2390',
          ToneMapping.spline: 'spline',
          ToneMapping.hable: 'hable',
          ToneMapping.mobius: 'mobius',
          ToneMapping.reinhard: 'reinhard',
          ToneMapping.bt2446a: 'bt.2446a',
        },
      );
    });

    test('deinterlacing can be forced on and off', () {
      expect(
        {
          for (final mode in DeinterlaceMode.values)
            mode: engineOptionSets(
              EngineOptions(deinterlace: mode),
            )['deinterlace'],
        },
        {
          DeinterlaceMode.auto: 'auto',
          DeinterlaceMode.on: 'yes',
          DeinterlaceMode.off: 'no',
        },
      );
    });

    String? filters(AudioCompressor? compressor) =>
        engineOptionSets(EngineOptions(compressor: compressor))['af'];

    test('the compressor becomes one lavfi filter', () {
      expect(
        filters(const AudioCompressor()),
        'lavfi=[acompressor=threshold=-24.00dB:ratio=8.00:attack=5.00:'
        'release=400.00:makeup=12.00dB]',
      );
      expect(filters(null), '', reason: 'this takes it away again');
    });

    test('a compressor stays inside what FFmpeg takes', () {
      // Beyond its limits FFmpeg refuses the filter, and nothing is compressed.
      expect(
        filters(
          const AudioCompressor(
            thresholdDb: -90,
            ratio: 0.5,
            attackMs: 0,
            releaseMs: 60000,
            makeupDb: -3,
          ),
        ),
        'lavfi=[acompressor=threshold=-60.00dB:ratio=1.00:attack=0.01:'
        'release=9000.00:makeup=0.00dB]',
      );
      expect(
        filters(
          const AudioCompressor(
            thresholdDb: 3,
            ratio: 50,
            attackMs: 5000,
            releaseMs: 0,
            makeupDb: 60,
          ),
        ),
        'lavfi=[acompressor=threshold=0.00dB:ratio=20.00:attack=2000.00:'
        'release=0.01:makeup=36.00dB]',
      );
    });

    test('options of other engines write nothing', () {
      final others = EngineOptions(
        passthrough: PassthroughMode.off,
        tunneling: true,
        frameRateMatching: FrameRateMatching.always,
        dohUrl: Uri.parse('https://dns.example/dns-query'),
        dohAddresses: const ['192.0.2.1'],
        seekPreviews: true,
      );
      expect(engineOptionSets(others).keys, [
        'hwdec',
        'tone-mapping',
        'deinterlace',
        'af',
      ]);
      expect(engineOptionSets(others), engineOptionSets(const EngineOptions()));
    });

    test('mpv starts as the default options have it', () {
      final started = startupOptions(const MpvEngineConfig(), x11);
      final written = engineOptionSets(const EngineOptions());
      for (final name in ['hwdec', 'tone-mapping']) {
        expect(started[name], isNotNull);
        expect(started[name], written[name]);
      }
    });
  });

  group('an open', () {
    const film = BufferBudget(
      maxBytes: 512 << 20,
      minBuffer: Duration(seconds: 15),
      maxBuffer: Duration(seconds: 180),
      startBuffer: Duration(seconds: 1),
      afterRebuffer: Duration(seconds: 3),
      backBuffer: Duration(seconds: 30),
      diskCacheBytes: 0,
    );

    MpvOpenAnswer answerFor(
      PlaybackSource source, {
      MpvHostInfo host = x11,
      Duration? start,
      TrackPreferences preferences = const TrackPreferences(),
      int? startBitrate,
      QualityLimit? limit,
    }) => openPlan(
      source,
      host,
      start: start,
      budget: film,
      preferences: preferences,
      startBitrate: startBitrate,
      limit: limit,
    );

    MpvOpenPlan planFor(
      PlaybackSource source, {
      MpvHostInfo host = x11,
      Duration? start,
      TrackPreferences preferences = const TrackPreferences(),
      int? startBitrate,
      QualityLimit? limit,
    }) => answerFor(
      source,
      host: host,
      start: start,
      preferences: preferences,
      startBitrate: startBitrate,
      limit: limit,
    ) as MpvOpenPlan;

    RemoteSource remote({
      String address = 'https://a.example/film.mkv',
      MediaType mediaType = MediaType.progressive,
      Map<String, String> headers = const {},
      Map<String, String> clearKeys = const {},
      bool? isLiveHint,
    }) => RemoteSource(
      uri: Uri.parse(address),
      mediaType: mediaType,
      headers: headers,
      clearKeys: clearKeys,
      isLiveHint: isLiveHint,
    );

    final torrent = TorrentSource(Uri.parse('http://127.0.0.1:8090/stream'));
    final file = LocalSource(Uri.parse('file:///films/a.mkv'));

    test('a torrent may be silent for three minutes', () {
      expect(planFor(torrent).options['curl-silence-timeout'], '180');
      for (final source in [remote(), file]) {
        expect(
          planFor(source).options,
          isNot(contains('curl-silence-timeout')),
        );
      }
    });

    test('a stream that is a plain list is opened as anything it may be', () {
      final source = remote(mediaType: MediaType.hls);
      final options = switch (openPlan(
        source,
        x11,
        budget: film,
        openAs: OpenAs.list,
      )) {
        MpvOpenPlan(:final options) => options,
        MpvOpenRefused() => fail('It may be opened.'),
      };
      expect(options, planFor(remote()).options);
      expect(planFor(source).options['demuxer'], 'lavf');
    });

    test('a playlist whose name and type say nothing is read as HLS', () {
      for (final mediaType in [MediaType.progressive, MediaType.hls]) {
        final source = remote(mediaType: mediaType);
        final options = switch (openPlan(
          source,
          x11,
          budget: film,
          openAs: OpenAs.hls,
        )) {
          MpvOpenPlan(:final options) => options,
          MpvOpenRefused() => fail('It may be opened.'),
        };
        expect(options, {
          ...planFor(remote(mediaType: MediaType.hls)).options,
          'demuxer-lavf-format': 'hls',
        });
        expect(planFor(source).options, isNot(contains('demuxer-lavf-format')));
      }
    });

    group('headers:', () {
      Map<String, String> optionsFor(Map<String, String> headers) =>
          planFor(remote(mediaType: MediaType.hls, headers: headers)).options;

      /// The header fields mpv makes of [headers].
      List<String> fieldsOf(Map<String, String> headers) =>
          readAsMpv(optionsFor(headers)['http-header-fields']!);

      test('a comma in a header value survives', () {
        expect(
          optionsFor({'X-Probe': 'a, b'})['http-header-fields'],
          r'X-Probe: a\, b',
        );
        expect(fieldsOf({'X-Probe': 'a, b', 'X-Next': 'c'}), [
          'X-Probe: a, b',
          'X-Next: c',
        ]);
      });

      test('every other odd value survives too', () {
        const odd = [
          ',',
          'a,,b',
          r'a\,b',
          r'a\\,b',
          r'C:\films\',
          r'\',
          r',\',
          '"a, b"',
          "'a'",
          '%5%abc, 100%',
          '[a=b:c;d]',
          'ü, हिन्दी, 😀',
        ];
        final fields = fieldsOf({
          for (final (n, value) in odd.indexed) 'X-Probe-$n': value,
        });
        // A space behind a value isn't part of it in HTTP.
        expect(
          [for (final field in fields) field.trimRight()],
          [for (final (n, value) in odd.indexed) 'X-Probe-$n: $value'],
        );
      });

      test('a header with a line break is left out', () {
        expect(
          fieldsOf({
            'X-First': 'a',
            'X-Both': 'a\r\nX-Smuggled: b',
            'X-Feed': 'a\nX-Smuggled: b',
            'X-Return': 'a\rb',
            'X-Nul': 'a\x00b',
            'X-Name: a\r\nX-Smuggled': 'b',
            'X-Last': 'c',
          }),
          ['X-First: a', 'X-Last: c'],
        );
        final options = optionsFor({
          'User-Agent': 'a\nX-Smuggled: b',
          'Referer': 'https://a.example/\r\nX-Smuggled: b',
        });
        expect(options, isNot(contains('user-agent')));
        expect(options['referrer'], '');
      });

      test('a header whose name is none in HTTP is left out', () {
        expect(
          fieldsOf({
            'X-First': 'a',
            '': 'b',
            'X Space': 'b',
            'X-Colon:': 'b',
            'X-Ü': 'b',
            // All of this is allowed, though rare.
            r"!#$%&'*+-.^_`|~1a": 'c',
          }),
          ['X-First: a', r"!#$%&'*+-.^_`|~1a: c"],
        );
      });

      test('user agent and referrer use their own options', () {
        final options = optionsFor({
          'user-agent': r'Probe/1.0 (a, b\)',
          'X-Probe': 'a',
          'REFERER': 'https://a.example/x,y',
        });
        expectOptions(options, {
          'user-agent': r'Probe/1.0 (a, b\)',
          'referrer': 'https://a.example/x,y',
          'http-header-fields': 'X-Probe: a',
        });
      });

      test('a source without headers leaves the user agent to mpv and clears '
          'the rest', () {
        for (final options in [
          optionsFor(const {}),
          optionsFor({'User-Agent': ' ', 'Referer': '', 'X-Probe': ''}),
          planFor(torrent).options,
          planFor(file).options,
        ]) {
          expectOptions(options, {'referrer': '', 'http-header-fields': ''});
          expect(options, isNot(contains('user-agent')));
        }
      });

      test('mpv keeps the cookies of a request, but not beside one of the '
          "source's own", () {
        // It would send two Cookie headers, and some servers read only one.
        expect(optionsFor({'X-Probe': 'a'})['cookies'], 'yes');
        expect(optionsFor({'cookie': 'a=1'}), isNot(contains('cookies')));
        // It can't be sent, so there is none.
        expect(optionsFor({'Cookie': ''})['cookies'], 'yes');
        expect(planFor(file).options, isNot(contains('cookies')));
      });

      test('a film in one file is asked for uncompressed', () {
        // Some servers answer a request that takes compression with the whole
        // file, whatever part it asks for. Then no seek lands.
        List<String> asked(MediaType type) => readAsMpv(
          planFor(remote(mediaType: type, headers: {'X-Probe': 'a'}))
              .options['http-header-fields']!,
        );
        expect(asked(MediaType.progressive), [
          'Accept-Encoding: identity',
          'X-Probe: a',
        ]);
        // A playlist may well be compressed.
        expect(asked(MediaType.hls), ['X-Probe: a']);
        expect(asked(MediaType.dash), ['X-Probe: a']);
      });

      test('a cookie is a header like any other', () {
        final fields = fieldsOf({'Cookie': 'a=1; b=2, 3'});
        expect(
          fields.length == 1 && fields.single == 'Cookie: a=1; b=2, 3',
          isTrue,
          reason: 'the cookie differs',
        );
      });

      test(
        'what mpv says in each request itself never comes from a source',
        () {
          // With a range of the source's, every seek would get the wrong bytes.
          expect(
            fieldsOf({
              'X-First': 'a',
              'Range': 'bytes=0-',
              'If-Match': 'b',
              'If-None-Match': 'b',
              'If-Range': 'b',
              'If-Modified-Since': 'b',
              'If-Unmodified-Since': 'b',
              'host': 'b.example',
              'Content-Length': '0',
              'CONNECTION': 'close',
              'Accept-Encoding': 'br',
              'X-Last': 'c',
            }),
            ['X-First: a', 'X-Last: c'],
          );
        },
      );

      test('of two spellings of one header the later counts', () {
        expect(fieldsOf({'origin': 'a', 'X-Probe': 'b', 'Origin': 'c'}), [
          'Origin: c',
          'X-Probe: b',
        ]);
      });

      test('they go only with http and https', () {
        const headers = {
          'User-Agent': 'Probe/1.0',
          'Referer': 'https://a.example/',
          'X-Probe': 'a',
        };
        for (final address in ['http://a.example/a', 'https://a.example/a']) {
          final options = planFor(
            remote(
              address: address,
              mediaType: MediaType.hls,
              headers: headers,
            ),
          ).options;
          expectOptions(options, {
            'user-agent': 'Probe/1.0',
            'referrer': 'https://a.example/',
            'http-header-fields': 'X-Probe: a',
          });
        }
        final live = planFor(
          remote(address: 'rtmp://a.example/live', headers: headers),
        ).options;
        expectOptions(live, {'referrer': '', 'http-header-fields': ''});
        expect(live, isNot(contains('user-agent')));
      });
    });

    test('HLS and DASH go to lavf, a file does not', () {
      for (final type in [MediaType.hls, MediaType.dash]) {
        expectOptions(planFor(remote(mediaType: type)).options, {
          'demuxer': 'lavf',
        });
      }
      for (final source in [remote(), torrent, file]) {
        expect(planFor(source).options, isNot(contains('demuxer')));
      }
    });

    group('clear keys:', () {
      // Made up. A test that fails must not print them, so they are compared
      // out of sight.
      final ids = ['0a' * 16, '0b' * 16];
      final keys = ['1a' * 16, '1b' * 16];
      const lists =
          'seg_max_retry=3,http_multiple=0,fpsprobesize=3,protocol_whitelist='
          '[http,https,tls,rtp,tcp,udp,crypto,httpproxy,data]';

      MpvOpenPlan planWith(Map<String, String> clearKeys) =>
          planFor(remote(mediaType: MediaType.dash, clearKeys: clearKeys));

      String lavfFor(Map<String, String> clearKeys) =>
          planWith(clearKeys).options['demuxer-lavf-o']!;

      test('clear keys travel only in the loadfile options', () {
        expect(lavfFor(const {}), lists);
        expect(
          lavfFor({ids[0]: keys[0]}) == '$lists,cenc_decryption_key=${keys[0]}',
          isTrue,
          reason: 'one key',
        );
        expect(
          lavfFor({ids[0]: keys[0], ids[1]: keys[1]}) ==
              '$lists,cenc_decryption_key=${keys[0]},'
                  'cenc_decryption_keys=${ids[0]}=${keys[0]}'
                  ':${ids[1]}=${keys[1]}',
          isTrue,
          reason: 'two keys',
        );
        final plan = planWith({ids[0]: keys[0]});
        expect(
          [
            for (final MapEntry(key: name, :value) in plan.options.entries)
              if (value.contains(keys[0])) name,
          ],
          ['demuxer-lavf-o'],
        );
        expect(plan.address.contains(keys[0]), isFalse, reason: 'the address');
      });

      test('what is no key adds no option', () {
        final odd = {
          ids[0]: 'a,protocol_whitelist=file',
          'a=b:c': keys[0],
          '0c' * 15: keys[0],
          'x${ids[0]}': keys[0],
          '${ids[0]}x': keys[0],
          ids[1]: keys[1],
        };
        expect(
          lavfFor(odd) == '$lists,cenc_decryption_key=${keys[1]}',
          isTrue,
          reason: 'only the real one counts',
        );
        final capitals = keys[0].toUpperCase();
        expect(
          lavfFor({ids[0].toUpperCase(): capitals}) ==
              '$lists,cenc_decryption_key=$capitals',
          isTrue,
          reason: 'capital letters are digits too',
        );
      });

      test('a plan never shows what it holds', () {
        final plan = planFor(
          remote(
            address: 'https://a.example/film.mpd?pass=abc',
            headers: {'Cookie': 'c=def'},
            clearKeys: {ids[0]: keys[0]},
          ),
        );
        for (final (what, hidden) in [
          ('the host', 'a.example'),
          ('the query', 'abc'),
          ('the cookie', 'def'),
          ('the key', keys[0]),
        ]) {
          expect('$plan'.contains(hidden), isFalse, reason: 'it shows $what');
        }
      });
    });

    test('mpv is told of a start only where it has to go there', () {
      expect(planFor(remote()).options, isNot(contains('start')));
      String? start(Duration at) =>
          planFor(remote(), start: at).options['start'];
      expect(start(Duration.zero), isNull, reason: 'it begins there anyway');
      expect(
        start(const Duration(minutes: 90, microseconds: 40)),
        '5400.000040',
      );
      expect(start(const Duration(seconds: -5)), isNull);
    });

    test('mpv reads ahead as the source says it is', () {
      for (final (type, isLiveHint) in [
        (MediaType.progressive, null),
        (MediaType.hls, false),
        (MediaType.hls, true),
        (MediaType.dash, null),
        (MediaType.dash, true),
      ]) {
        final plan = planFor(remote(mediaType: type, isLiveHint: isLiveHint));
        final cache = MpvCachePlan(
          film,
          isDash: type == MediaType.dash,
          isLive: isLiveHint ?? false,
        );
        expect(
          (plan.cache.budget, plan.cache.isDash, plan.cache.isLive),
          (film, cache.isDash, cache.isLive),
        );
        expectOptions(plan.options, {
          ...cache.readAhead,
          'cache-pause-initial': 'yes',
          'cache-pause-wait': cache.startWait,
        });
      }
    });

    test('mpv makes a first guess at the tracks', () {
      final plan = planFor(
        remote(),
        preferences: const TrackPreferences(
          audioLanguages: ['ja', 'en'],
          subtitleLanguages: ['pt-BR', 'en'],
        ),
      );
      expectOptions(plan.options, {
        'vid': 'auto',
        'aid': 'auto',
        'sid': 'auto',
        'secondary-sid': 'no',
        'alang': 'ja,en',
        'slang': 'pt-BR,en',
        'subs-fallback': 'default',
        'subs-with-matching-audio': 'yes',
      });
      // An empty text would be a list with an empty language in it.
      expect(planFor(remote()).options, isNot(contains('alang')));
      expect(planFor(remote()).options, isNot(contains('slang')));
    });

    test(
      'without subtitles, or with forced ones only, none shows at first',
      () {
        expect(
          {
            for (final subtitles in SubtitleSelection.values)
              subtitles: planFor(
                remote(),
                preferences: TrackPreferences(subtitles: subtitles),
              ).options['sid'],
          },
          {
            SubtitleSelection.auto: 'auto',
            SubtitleSelection.off: 'no',
            SubtitleSelection.forcedOnly: 'no',
          },
        );
      },
    );

    test('the first quality goes by the start bitrate', () {
      String? bitrate(int? startBitrate) =>
          planFor(remote(), startBitrate: startBitrate).options['hls-bitrate'];
      expect(bitrate(5600000), '5600000');
      expect(bitrate(null), isNull, reason: 'the best one');
      // mpv takes no larger number. This one means the best too.
      expect(bitrate(9000000000), '2147483647');
    });

    test('and by the tallest picture that may play, and the screens', () {
      const names = {'vid-max-height', 'vid-enough'};
      Map<String, String> limits(QualityLimit? limit) => {
        for (final MapEntry(key: name, :value) in planFor(
          remote(),
          limit: limit,
        ).options.entries)
          if (names.contains(name)) name: value,
      };
      expect(limits(null), isEmpty);
      expect(limits(const QualityLimit(maxHeight: null, enough: [])), {
        'vid-max-height': '0',
        'vid-enough': '',
      });
      expect(
        limits(
          const QualityLimit(maxHeight: 720, enough: [(1535, 864), (90, 160)]),
        ),
        {'vid-max-height': '720', 'vid-enough': '1535x864,90x160'},
      );
    });

    final isRefused = isA<MpvOpenRefused>()
        .having((answer) => answer.kind, 'kind', FailureKind.unsupported)
        .having((answer) => answer.message, 'message', isNotEmpty);

    test('only files and network addresses reach mpv', () {
      for (final address in [
        'http://a.example/film.mkv',
        'https://a.example/film.mkv?a=b%2Cc',
        'rtmp://a.example/live',
        'rtmpe://a.example/live',
        'rtmps://a.example/live',
        'rtmpt://a.example/live',
        'rtmpte://a.example/live',
        'rtmpts://a.example/live',
        'rtsp://a.example/live',
        'rtsps://a.example/live',
        'mms://a.example/live',
        'rtp://239.0.0.1:5004',
        'udp://239.0.0.1:1234',
        // It listens on this port.
        'udp://:1234',
      ]) {
        expect(planFor(remote(address: address)).address, address);
        final local = LocalSource(Uri.parse(address));
        expect(answerFor(local), isRefused, reason: 'no file: $address');
      }
      expect(planFor(torrent).address, 'http://127.0.0.1:8090/stream');
      expect(planFor(file).address, '/films/a.mkv');

      for (final address in [
        'edl://!no_chapters;/films/a.mkv',
        'memory://a',
        'hex://61',
        'lavf://http://a.example/film.mkv',
        'av://lavfi/testsrc',
        'fd://0',
        'slice://0-9@/films/a.mkv',
        'archive:///films/a.zip',
        'mf:///films/*.png',
        'bd://',
        'dvd://',
        'cdda://',
        'dvb://a',
        'smb://a.example/film.mkv',
        'ftp://a.example/film.mkv',
        // Our own libmpv is built without it.
        'srt://a.example:9000?mode=caller',
        'ytdl://a',
        'data:video/mp4;base64,AAAA',
        'content://media/1',
        'magnet:?xt=urn:btih:a',
        // Without "//" mpv takes these for names of files.
        'film.mkv',
        '/films/a.mkv',
        'http:film.mkv',
        'https:/film.mkv',
      ]) {
        final uri = Uri.parse(address);
        expect(answerFor(remote(address: address)), isRefused, reason: address);
        expect(answerFor(TorrentSource(uri)), isRefused, reason: address);
        expect(answerFor(LocalSource(uri)), isRefused, reason: address);
      }
    });

    test('a file comes only from a local source', () {
      // On Windows the second one lies on another computer, and the viewer's
      // login goes there with the question for it.
      for (final address in ['file:///films/a.mkv', 'file://nas/films/a.mkv']) {
        final uri = Uri.parse(address);
        expect(planFor(LocalSource(uri), host: windows).address, isNotEmpty);
        expect(answerFor(remote(address: address), host: windows), isRefused);
        expect(answerFor(TorrentSource(uri), host: windows), isRefused);
      }
    });

    test('an HLS stream loads one segment of a quality at a time', () {
      final hls = planFor(remote(mediaType: MediaType.hls));
      expect(
        pairsAsMpv(hls.options['demuxer-lavf-o']!),
        containsPair('http_multiple', '0'),
      );
    });

    test('a stream in several qualities opens with three pictures of each', () {
      for (final (type, count) in [
        (MediaType.hls, '3'),
        (MediaType.dash, '3'),
        (MediaType.progressive, null),
      ]) {
        final plan = planFor(remote(mediaType: type));
        final asked = pairsAsMpv(plan.options['demuxer-lavf-o']!);
        expect(asked['fpsprobesize'], count, reason: type.name);
      }
    });

    test('whoever names a place in a film has it opened at its first part', () {
      for (final (start, index) in [
        (Duration.zero, '0'),
        (const Duration(minutes: 40), '0'),
        // At the edge of a channel.
        (null, null),
      ]) {
        final plan = planFor(remote(mediaType: MediaType.hls), start: start);
        final asked = pairsAsMpv(plan.options['demuxer-lavf-o']!);
        expect(asked['live_start_index'], index, reason: '$start');
        // It is there already, and a seek costs time.
        final hasPlace = start != null && start > Duration.zero;
        expect(plan.options.containsKey('start'), hasPlace, reason: '$start');
      }
    });

    test('a playlist from the network names no file', () {
      for (final source in [
        for (final type in MediaType.values) remote(mediaType: type),
        remote(address: 'rtsp://a.example/live'),
        remote(address: 'rtmp://a.example/live'),
        torrent,
      ]) {
        final reader = pairsAsMpv(planFor(source).options['demuxer-lavf-o']!);
        // What FFmpeg itself allows to a playlist that it fetched over HTTP.
        expect(
          reader['protocol_whitelist'],
          'http,https,tls,rtp,tcp,udp,crypto,httpproxy,data',
        );
        expect(reader, isNot(contains('allowed_extensions')));
      }
    });

    test('a playlist on this computer names its files as it likes', () {
      // Without "ALL" FFmpeg refuses a key called `k.key` and parts called
      // `.bin` or nothing: the film doesn't open, or falls into its parts.
      final reader = pairsAsMpv(planFor(file).options['demuxer-lavf-o']!);
      expect(reader, containsPair('allowed_extensions', 'ALL'));
      expect(reader, isNot(contains('protocol_whitelist')));
    });

    test('a file is opened by its path', () {
      String path(String address, MpvHostInfo host) =>
          planFor(LocalSource(Uri.parse(address)), host: host).address;
      expect(
        path('file:///films/a%20b,%25%23%C3%BC.mkv', x11),
        '/films/a b,%#ü.mkv',
      );
      expect(path('file:///C:/films/a%20b.mkv', windows), r'C:\films\a b.mkv');
      expect(path('file://nas/films/a.mkv', windows), r'\\nas\films\a.mkv');
    });

    test('a file address that names no path is refused', () {
      for (final address in [
        'file://nas/films/a.mkv',
        'file:///films/a%FF.mkv',
        'file:///films/a%2Fb.mkv',
        'file:///films/a.mkv?b',
        // mpv would open what stands before the zero byte.
        'file:///films/a%00.mkv',
      ]) {
        expect(
          answerFor(LocalSource(Uri.parse(address))),
          isRefused,
          reason: address,
        );
      }
    });

    test('a refusal does not say what was refused', () {
      final refused = answerFor(
        remote(address: 'a.example:8080/film.mkv?pass=abc'),
      ) as MpvOpenRefused;
      expect(refused.message, isNot(contains('a.example')));
      expect(refused.message, isNot(contains('abc')));
    });
  });
}

/// What mpv makes of a list that comes as one text (options/m_option.c:
/// get_nextsep). A comma ends an item, but for one with a backslash right
/// before it. That backslash goes. Every other one stays, and no quote or
/// percent sign means anything.
List<String> readAsMpv(String text) {
  final items = [''];
  for (var i = 0; i < text.length; i++) {
    if (text.startsWith(r'\,', i)) {
      items.last += ',';
      i++;
    } else if (text[i] == ',') {
      items.add('');
    } else {
      items.last += text[i];
    }
  }
  return items;
}

/// What mpv makes of names and values that come as one text (options/
/// m_option.c: read_subparam). A comma ends a value, but for one in brackets.
Map<String, String> pairsAsMpv(String text) => {
  for (final pair in RegExp(
    r'([^=]+)=(?:\[([^\]]*)\]|([^,]*))(?:,|$)',
  ).allMatches(text))
    pair[1]!: pair[2] ?? pair[3]!,
};
