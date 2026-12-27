import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../parts.dart';
import '../session.dart';
import '../typed.dart';
import '../words.dart';

/// `configure`, with each of its options.
class OptionsControls extends StatefulWidget {
  const OptionsControls(this.session, {super.key});
  final PlayerSession session;

  @override
  State<OptionsControls> createState() => _OptionsControlsState();
}

class _OptionsControlsState extends State<OptionsControls> {
  var _decoderMode = DecoderMode.auto;
  var _passthrough = PassthroughMode.auto;
  bool _tunneling = false;
  var _frameRateMatching = FrameRateMatching.seamlessOnly;
  var _toneMapping = ToneMapping.auto;
  var _deinterlace = DeinterlaceMode.auto;
  bool _compresses = false;
  bool _seekPreviews = false;
  final _resolver = TextEditingController();
  final _resolverAddresses = TextEditingController();

  @override
  void dispose() {
    _resolver.dispose();
    _resolverAddresses.dispose();
    super.dispose();
  }

  void _configure([VoidCallback? change]) => widget.session.orNote(() {
    setState(change ?? () {});
    final resolver = textOf(_resolver.text);
    final options = EngineOptions(
      decoderMode: _decoderMode,
      passthrough: _passthrough,
      tunneling: _tunneling,
      frameRateMatching: _frameRateMatching,
      toneMapping: _toneMapping,
      deinterlace: _deinterlace,
      compressor: _compresses ? const AudioCompressor() : null,
      dohUrl: resolver == null ? null : addressOf(resolver),
      dohAddresses: wordsOf(_resolverAddresses.text),
      seekPreviews: _seekPreviews,
    );
    widget.session.call(
      'configure(${describeOptions(options)})',
      (engine) => engine.configure(options),
    );
  });

  @override
  Widget build(BuildContext context) {
    final can = widget.session.engine.capabilities;
    bool on(bool capability) => widget.session.can(capability);
    return Group('configure', [
      Choice<DecoderMode>(
        'configure',
        label: 'decoderMode',
        value: _decoderMode,
        of: DecoderMode.values.asNameMap(),
        can: (it) => on(can.decoderModes.contains(it)),
        onChanged: on(true)
            ? (it) => _configure(() => _decoderMode = it)
            : null,
      ),
      Choice<ToneMapping>(
        'configure',
        label: 'toneMapping',
        value: _toneMapping,
        of: ToneMapping.values.asNameMap(),
        onChanged: on(can.toneMapping)
            ? (it) => _configure(() => _toneMapping = it)
            : null,
      ),
      Choice<DeinterlaceMode>(
        'configure',
        label: 'deinterlace',
        value: _deinterlace,
        of: DeinterlaceMode.values.asNameMap(),
        onChanged: on(can.deinterlace)
            ? (it) => _configure(() => _deinterlace = it)
            : null,
      ),
      Choice<FrameRateMatching>(
        'configure',
        label: 'frameRateMatching',
        value: _frameRateMatching,
        of: FrameRateMatching.values.asNameMap(),
        onChanged: on(can.frameRateMatching)
            ? (it) => _configure(() => _frameRateMatching = it)
            : null,
      ),
      Controls([
        Toggle(
          'configure',
          label: 'seekPreviews',
          value: _seekPreviews,
          onChanged: on(can.seekPreviews)
              ? (it) => _configure(() => _seekPreviews = it)
              : null,
        ),
        Toggle(
          'configure',
          label: 'compressor',
          value: _compresses,
          onChanged: on(can.audioCompressor)
              ? (it) => _configure(() => _compresses = it)
              : null,
        ),
        Toggle(
          'configure',
          label: 'passthrough',
          value: _passthrough == PassthroughMode.auto,
          onChanged: on(can.audioPassthrough)
              ? (it) => _configure(
                  () => _passthrough = it
                      ? PassthroughMode.auto
                      : PassthroughMode.off,
                )
              : null,
        ),
        Toggle(
          'configure',
          label: 'tunneling',
          value: _tunneling,
          onChanged: on(can.tunneling)
              ? (it) => _configure(() => _tunneling = it)
              : null,
        ),
      ]),
      Field('DNS over HTTPS', _resolver, hint: 'https://…/dns-query'),
      Field('its IP addresses', _resolverAddresses, hint: '1.1.1.1 1.0.0.1'),
      Press(
        'configure',
        label: 'configure, with this resolver',
        onPressed: on(can.dnsOverHttps) ? _configure : null,
      ),
    ]);
  }
}
