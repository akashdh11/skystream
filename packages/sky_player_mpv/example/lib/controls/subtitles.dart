import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../parts.dart';
import '../session.dart';
import '../test_server.dart';
import '../typed.dart';
import '../words.dart';

/// From `addSubtitle` to `setDelays`.
class SubtitleControls extends StatefulWidget {
  const SubtitleControls(this.session, {super.key});
  final PlayerSession session;

  @override
  State<SubtitleControls> createState() => _SubtitleControlsState();
}

class _SubtitleControlsState extends State<SubtitleControls> {
  final _address = TextEditingController();
  final _language = TextEditingController();
  double _inset = 0;
  String? _charset;
  double _soundDelay = 0;
  double _subtitleDelay = 0;

  PlayerSession get _session => widget.session;

  @override
  void dispose() {
    _address.dispose();
    _language.dispose();
    super.dispose();
  }

  void _add(Uri uri, String? language) => _session.call(
    'addSubtitle(${[shownAddress(uri), ?language].join(', ')})',
    (engine) =>
        engine.addSubtitle(ExternalSubtitle(uri: uri, language: language)),
    answer: (isAdded) => isAdded ? 'added' : 'not added',
  );

  void _setDelays(VoidCallback change) {
    setState(change);
    Duration seconds(double it) => Duration(milliseconds: (it * 1000).round());
    final (audio, subtitles) = (seconds(_soundDelay), seconds(_subtitleDelay));
    _session.call(
      'setDelays(audio ${time(audio)}, subtitles ${time(subtitles)})',
      (engine) => engine.setDelays(audio: audio, subtitles: subtitles),
    );
  }

  @override
  Widget build(BuildContext context) {
    final can = _session.engine.capabilities;
    bool on(bool capability) => _session.can(capability);
    String seconds(double it) => '${it.toStringAsFixed(1)} s';
    return Group('subtitles', [
      Field('subtitle', _address, hint: 'address, or a file by its path'),
      Field('its language', _language, hint: 'en'),
      Controls([
        Press(
          'addSubtitle',
          onPressed: on(can.externalSubtitles)
              ? () => _session.orNote(
                  () => _add(addressOf(_address.text), textOf(_language.text)),
                )
              : null,
        ),
        for (final MapEntry(key: path, value: language)
            in testSubtitles.entries)
          Press(
            'addSubtitle',
            label: path,
            onPressed: on(can.externalSubtitles)
                ? () => _add(testServer.resolve('/$path'), textOf(language))
                : null,
          ),
      ]),
      StyleControls(_session),
      Dial(
        'setSubtitleInsets',
        value: _inset,
        min: 0,
        max: 0.5,
        words: percent,
        onDone: on(true)
            ? (it) {
                setState(() => _inset = it);
                _session.call(
                  'setSubtitleInsets(${percent(it)})',
                  (engine) => engine.setSubtitleInsets(bottomFraction: it),
                );
              }
            : null,
      ),
      Choice<String?>(
        'setSubtitleEncoding',
        value: _charset,
        of: const {
          'detect': null,
          'utf-8': 'utf-8',
          'windows-1250': 'windows-1250',
          'windows-1251': 'windows-1251',
          'windows-1252': 'windows-1252',
          'windows-1256': 'windows-1256',
          'gb18030': 'gb18030',
          'shift_jis': 'shift_jis',
        },
        onChanged: on(can.subtitleEncoding)
            ? (it) {
                setState(() => _charset = it);
                _session.call(
                  'setSubtitleEncoding(${it ?? 'detect'})',
                  (engine) => engine.setSubtitleEncoding(it),
                );
              }
            : null,
      ),
      Dial(
        'setDelays',
        label: 'setDelays, audio',
        value: _soundDelay,
        min: -5,
        max: 5,
        words: seconds,
        onDone: on(can.audioDelay)
            ? (it) => _setDelays(() => _soundDelay = it)
            : null,
      ),
      Dial(
        'setDelays',
        label: 'setDelays, subtitles',
        value: _subtitleDelay,
        min: -5,
        max: 5,
        words: seconds,
        onDone: on(can.subtitleDelay)
            ? (it) => _setDelays(() => _subtitleDelay = it)
            : null,
      ),
    ]);
  }
}

/// `setSubtitleStyle`, with each of its fields.
class StyleControls extends StatefulWidget {
  const StyleControls(this.session, {super.key});
  final PlayerSession session;

  @override
  State<StyleControls> createState() => _StyleControlsState();
}

class _StyleControlsState extends State<StyleControls> {
  static const _colors = {
    'white': 0xFFFFFFFF,
    'half white': 0x80FFFFFF,
    'yellow': 0xFFFFFF00,
    'red': 0xFFFF0000,
    'black': 0xFF000000,
    'three quarters black': 0xBF000000,
    'half black': 0x80000000,
    'none': 0x00000000,
  };

  var _style = const SubtitleStyle();

  void _restyle(SubtitleStyle style) {
    setState(() => _style = style);
    widget.session.call(
      'setSubtitleStyle(${describeStyle(style)})',
      (engine) => engine.setSubtitleStyle(style),
    );
  }

  bool _can(SubtitleStyleField field) => widget.session.can(
    widget.session.engine.capabilities.subtitleStyleFields.contains(field),
  );

  Widget _choice<T>(
    SubtitleStyleField field,
    T value,
    Map<String, T> of,
    SubtitleStyle Function(T value) change,
  ) => Choice<T>(
    'setSubtitleStyle',
    label: field.name,
    value: value,
    of: of,
    onChanged: _can(field) ? (it) => _restyle(change(it)) : null,
  );

  Widget _dial(
    SubtitleStyleField field,
    double value,
    double min,
    double max,
    SubtitleStyle Function(double value) change,
  ) => Dial(
    'setSubtitleStyle',
    label: field.name,
    value: value,
    min: min,
    max: max,
    words: (it) => it.toStringAsFixed(2),
    onDone: _can(field) ? (it) => _restyle(change(it)) : null,
  );

  Widget _toggle(
    SubtitleStyleField field,
    bool value,
    SubtitleStyle Function(bool value) change,
  ) => Toggle(
    'setSubtitleStyle',
    label: field.name,
    value: value,
    onChanged: _can(field) ? (it) => _restyle(change(it)) : null,
  );

  @override
  Widget build(BuildContext context) {
    final it = _style;
    final can = widget.session.engine.capabilities;
    return Group('setSubtitleStyle', [
      // A style can't be told to forget its font or its alignment. The button at
      // the end does.
      _choice<String?>(SubtitleStyleField.fontFamily, it.fontFamily, const {
        'serif': 'serif',
        'sans-serif': 'sans-serif',
        'monospace': 'monospace',
      }, (value) => it.copyWith(fontFamily: value)),
      _dial(
        SubtitleStyleField.fontScale,
        it.fontScale,
        0.5,
        3,
        (value) => it.copyWith(fontScale: value),
      ),
      Controls([
        _toggle(
          SubtitleStyleField.bold,
          it.bold,
          (value) => it.copyWith(bold: value),
        ),
        _toggle(
          SubtitleStyleField.italic,
          it.italic,
          (value) => it.copyWith(italic: value),
        ),
      ]),
      _choice(
        SubtitleStyleField.textColor,
        it.textArgb,
        _colors,
        (value) => it.copyWith(textArgb: value),
      ),
      _choice(
        SubtitleStyleField.edge,
        it.edge,
        SubtitleEdge.values.asNameMap(),
        (value) => it.copyWith(edge: value),
      ),
      _choice(
        SubtitleStyleField.edgeColor,
        it.edgeArgb,
        _colors,
        (value) => it.copyWith(edgeArgb: value),
      ),
      _dial(
        SubtitleStyleField.edgeSize,
        it.edgeSize,
        0,
        8,
        (value) => it.copyWith(edgeSize: value),
      ),
      _choice(
        SubtitleStyleField.background,
        it.backgroundArgb,
        _colors,
        (value) => it.copyWith(backgroundArgb: value),
      ),
      _dial(
        SubtitleStyleField.backgroundRadius,
        it.backgroundRadius,
        0,
        24,
        (value) => it.copyWith(backgroundRadius: value),
      ),
      _choice(
        SubtitleStyleField.window,
        it.windowArgb,
        _colors,
        (value) => it.copyWith(windowArgb: value),
      ),
      _choice<SubtitleAlignment?>(
        SubtitleStyleField.alignment,
        it.alignment,
        SubtitleAlignment.values.asNameMap(),
        (value) => it.copyWith(alignment: value),
      ),
      _dial(
        SubtitleStyleField.bottomOffset,
        it.bottomOffsetFraction,
        0,
        0.5,
        (value) => it.copyWith(bottomOffsetFraction: value),
      ),
      Choice<AssRendering>(
        'setSubtitleStyle',
        label: 'assRendering',
        value: it.assRendering,
        of: AssRendering.values.asNameMap(),
        onChanged: widget.session.can(can.assStyleOverride)
            ? (value) => _restyle(it.copyWith(assRendering: value))
            : null,
      ),
      Press(
        'setSubtitleStyle',
        label: 'setSubtitleStyle, as usual',
        onPressed: widget.session.can(true)
            ? () => _restyle(const SubtitleStyle())
            : null,
      ),
    ]);
  }
}
