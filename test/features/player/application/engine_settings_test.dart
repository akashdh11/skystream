import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show DohProvider;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/application/engine_choices.dart'
    show EngineChoices;
import 'package:skystream/features/player/application/engine_settings.dart';
import 'package:skystream/features/player/domain/subtitle_style.dart'
    show subtitleFontFamily;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

void main() {
  const both = EngineCapabilities(
    name: 'x',
    decoderModes: {DecoderMode.auto, DecoderMode.swPlusHw},
  );

  test('each choice reaches an engine that has the thing, and no other', () {
    const picked = EngineChoices(
      decoderMode: DecoderMode.swPlusHw,
      passthrough: PassthroughMode.off,
      toneMapping: ToneMapping.hable,
      deinterlace: DeinterlaceMode.on,
      nightMode: true,
    );
    expect(
      engineOptionsFrom(
        picked,
        both.copyWith(
          audioPassthrough: true,
          audioCompressor: true,
          toneMapping: true,
          deinterlace: true,
        ),
      ),
      const EngineOptions(
        decoderMode: DecoderMode.swPlusHw,
        passthrough: PassthroughMode.off,
        toneMapping: ToneMapping.hable,
        deinterlace: DeinterlaceMode.on,
        compressor: AudioCompressor(),
      ),
    );
    expect(
      engineOptionsFrom(picked, const EngineCapabilities(name: 'y')),
      const EngineOptions(),
    );
    // A mode of another engine.
    expect(
      engineOptionsFrom(
        const EngineChoices(decoderMode: DecoderMode.hwOnly),
        both,
      ),
      const EngineOptions(),
    );
  });

  test('an engine that can use it gets the DNS-over-HTTPS service', () {
    final service = Uri.parse('https://dns.test/dns-query');
    Uri? given(EngineCapabilities to) =>
        engineOptionsFrom(const EngineChoices(), to, dohUrl: service).dohUrl;
    expect(given(both.copyWith(dnsOverHttps: true)), service);
    expect(given(both), isNull);
  });

  test(
    'a service that is known goes with the addresses it can be reached at',
    () {
      List<String> given(EngineCapabilities to, String? service) =>
          engineOptionsFrom(
            const EngineChoices(),
            to,
            dohUrl: service == null ? null : Uri.parse(service),
          ).dohAddresses;
      final able = both.copyWith(dnsOverHttps: true);
      for (final provider in DohProvider.values) {
        final service = provider.endpoint('https://dns.test/dns-query');
        expect(given(able, service), provider.addresses, reason: provider.name);
        expect(given(both, service), isEmpty, reason: provider.name);
      }
      expect(given(able, null), isEmpty);
    },
  );

  test('pictures for the seek bar are asked for where it shows them, of an '
      'engine that has them', () {
    final has = both.copyWith(seekPreviews: true);
    bool asked(EngineCapabilities of, {required bool shown}) =>
        engineOptionsFrom(
          const EngineChoices(),
          of,
          seekPreviews: shown,
        ).seekPreviews;
    expect(asked(has, shown: true), isTrue);
    expect(asked(has, shown: false), isFalse);
    expect(asked(both, shown: true), isFalse);
  });

  test('the subtitle settings become the port style', () {
    final s = engineSubtitleStyleFrom(
      const PlayerSettings(
        subtitleSize: 44,
        subtitleBold: true,
        subtitleColor: 0xFFFFEE00,
        subtitleTextOpacity: 0.5,
        subtitleBackgroundColor: 0xFF101010,
        subtitleBackgroundOpacity: 0,
        subtitleOutline: SubtitleOutline.thin,
      ),
    );
    expect(s.fontScale, 2.0);
    expect(s.bold, isTrue);
    expect(s.textArgb, 0x80FFEE00);
    expect(s.backgroundArgb >> 24, 0);
    expect(s.edge, SubtitleEdge.outline);
    expect(
      engineSubtitleStyleFrom(const PlayerSettings()).edge,
      SubtitleEdge.none,
    );
    expect(engineSubtitleStyleFrom(const PlayerSettings()).fontScale, 1.0);
  });

  test('the resize setting becomes a fit', () {
    expect(videoFitFromSetting('Fit'), VideoFit.fit);
    expect(videoFitFromSetting('Zoom'), VideoFit.crop);
    expect(videoFitFromSetting('stretch'), VideoFit.stretch);
    expect(videoFitFromSetting('anything else'), VideoFit.fit);
  });

  test('the outline, the lift and the font go along', () {
    const plain = SubtitleStyle();
    final fresh = engineSubtitleStyleFrom(const PlayerSettings());
    // The port's own default is the app's.
    expect(fresh, plain.copyWith(edgeSize: 0));
    final set = engineSubtitleStyleFrom(
      const PlayerSettings(
        subtitleOutline: SubtitleOutline.thick,
        subtitleRaise: 0.1,
        subtitleFont: SubtitleFont.serif,
      ),
    );
    expect(set.edgeSize, 5);
    expect(
      set.bottomOffsetFraction,
      closeTo(plain.bottomOffsetFraction + 0.1, 1e-9),
    );
    expect(set.fontFamily, subtitleFontFamily(SubtitleFont.serif));
  });

  test(
    'a stored size nobody can pick is held as in the subtitles SkyStream draws',
    () {
      double scale(double size) =>
          engineSubtitleStyleFrom(PlayerSettings(subtitleSize: size)).fontScale;
      expect(scale(0), 1, reason: 'no size is the default size');
      expect(scale(80), closeTo(80 / 22, 1e-9));
      expect(scale(500), scale(80));
    },
  );
}
