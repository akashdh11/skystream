import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'parts.dart';
import 'session.dart';
import 'test_server.dart';
import 'typed.dart';
import 'words.dart';

/// What a film can be, as the port tells it apart.
enum _Kind { progressive, hls, dash, torrent }

/// The film to open, all that goes with it, and the films of the test server.
class WhatToPlay extends StatefulWidget {
  const WhatToPlay(this.session, {super.key});
  final PlayerSession session;

  @override
  State<WhatToPlay> createState() => _WhatToPlayState();
}

class _WhatToPlayState extends State<WhatToPlay> {
  final _address = TextEditingController();
  final _headers = TextEditingController();
  final _start = TextEditingController();
  final _buffer = TextEditingController(text: '60');
  final _keys = TextEditingController();
  final _subtitles = TextEditingController();
  final _soundLanguages = TextEditingController();
  final _subtitleLanguages = TextEditingController();
  var _kind = _Kind.progressive;
  bool? _isLive;
  var _subtitleMode = SubtitleSelection.auto;
  bool _avoidsCommentary = true;
  int? _maxHeight;

  /// The film of the test server in the form, if the live hint and the keys are
  /// its own.
  TestFilm? _testFilm;

  PlayerSession get _session => widget.session;

  @override
  void dispose() {
    for (final field in [
      _address,
      _headers,
      _start,
      _buffer,
      _keys,
      _subtitles,
      _soundLanguages,
      _subtitleLanguages,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  PlaybackSource _source() {
    final uri = addressOf(_address.text);
    final subtitles = [
      for (final line in _subtitles.text.split('\n'))
        if (line.trim().isNotEmpty) ExternalSubtitle(uri: addressOf(line)),
    ];
    if (uri.isScheme('file')) return LocalSource(uri, subtitles: subtitles);
    if (_kind == _Kind.torrent) {
      return TorrentSource(uri, subtitles: subtitles);
    }
    final keys = pairsOf(
      'ClearKey keys',
      _keys.text.trim().split(RegExp(r'\s+')),
      RegExp(r'^[0-9a-fA-F-]{32,36}$'),
    );
    String hex(String text) => text.replaceAll('-', '').toLowerCase();
    return RemoteSource(
      uri: uri,
      mediaType: MediaType.values.byName(_kind.name),
      headers: pairsOf(
        'headers',
        _headers.text.split('\n'),
        RegExp(r"^[\w!#$%&'*+.^`|~-]+$"),
      ),
      clearKeys: {for (final key in keys.entries) hex(key.key): hex(key.value)},
      drm: keys.isEmpty ? DrmScheme.none : DrmScheme.clearKey,
      isLiveHint: _isLive,
      subtitles: subtitles,
    );
  }

  BufferBudget _budget() {
    final buffer =
        secondsOf('buffer, seconds', _buffer.text) ??
        const Duration(minutes: 1);
    return BufferBudget(
      maxBytes: 150 << 20,
      minBuffer: buffer,
      maxBuffer: buffer,
      startBuffer: const Duration(seconds: 1),
      afterRebuffer: const Duration(seconds: 2),
      backBuffer: const Duration(seconds: 30),
      diskCacheBytes: 0,
    );
  }

  void _open({bool autoPlay = true}) => _session.orNote(
    () => _session.open(
      _source(),
      start: secondsOf('start, seconds', _start.text),
      autoPlay: autoPlay,
      budget: _budget(),
      preferences: TrackPreferences(
        audioLanguages: wordsOf(_soundLanguages.text),
        subtitleLanguages: wordsOf(_subtitleLanguages.text),
        subtitles: _subtitleMode,
        avoidCommentary: _avoidsCommentary,
        maxVideoHeight: _maxHeight,
      ),
    ),
  );

  /// Where the app's window is, as the real app will.
  Future<void> _openInItsPlace() async {
    if (await _session.takeAppsPlace()) _open();
  }

  void _preload() => _session.orNote(() {
    final (source, budget) = (_source(), _budget());
    _session.call(
      'preload(${_session.nameOf(source)})',
      (engine) => engine.preload(source, budget: budget),
    );
  });

  /// Another link to the film that is open.
  void _goOnFrom() => _session.orNote(() {
    final source = _source();
    _session.call(
      'goOnFrom(${_session.nameOf(source)})',
      (engine) => engine.goOnFrom(source),
      answer: (it) => it ? 'goes on from there' : 'stays with the old link',
    );
  });

  void _ask() => _session.orNote(() {
    final source = _source();
    _session.call(
      'capabilitiesFor(${_session.nameOf(source)})',
      (engine) => engine.capabilitiesFor(source),
      answer: (it) {
        final other = describeCapabilities(
          it,
          before: _session.engine.capabilities,
        );
        return [
          describeDelivery(deliveryFor(source, it)),
          if (other.isNotEmpty)
            'other than now: ${other.replaceAll('\n', ', ')}',
        ].join('; ');
      },
    );
  });

  /// Puts [film] into the form, and opens it.
  Future<void> _openTestFilm(TestFilm film) async {
    setState(() {
      _address.text = '${film.address}';
      _kind = _kindOf(film.address);
      _isLive = film.isLive ? true : null;
      _keys.clear();
      _testFilm = film;
    });
    var keys = '';
    try {
      if (film.channel != null) {
        _session.note('The test server starts the channel');
        await startChannel(film);
      }
      if (film.keys != null) keys = await keysOf(film);
    } on Exception catch (error) {
      final why = error is HttpException ? error.message : '$error';
      return _session.note('The test server at $testServer: $why');
    }
    // By now something else can stand in the form.
    if (!mounted || _testFilm != film) return;
    _keys.text = keys;
    _open();
  }

  static _Kind _kindOf(Uri uri) =>
      _Kind.values.byName(inferMediaType(uri: uri).name);

  void _onAddress(String text) => setState(() {
    final uri = Uri.tryParse(text.trim());
    if (uri != null) _kind = _kindOf(uri);
    if (_testFilm == null) return;
    _testFilm = null;
    _isLive = null;
    _keys.clear();
  });

  @override
  Widget build(BuildContext context) {
    final can = _session.engine.capabilities;
    return ScrollingColumn([
      Field(
        'address',
        _address,
        hint: 'https://…, or a file by its path',
        onChanged: _onAddress,
      ),
      Choice(
        null,
        label: 'what it is',
        value: _kind,
        of: _Kind.values.asNameMap(),
        onChanged: (it) => setState(() => _kind = it),
      ),
      Choice<bool?>(
        null,
        label: 'live',
        value: _isLive,
        of: const {'unknown': null, 'yes': true, 'no': false},
        onChanged: (it) => setState(() => _isLive = it),
      ),
      Field('headers', _headers, hint: 'Name: value, one a line', lines: 3),
      Field('start, seconds', _start),
      ExpansionTile(
        title: const Text('more', style: TextStyle(fontSize: 12)),
        dense: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Field('buffer, seconds', _buffer),
              Field(
                'ClearKey keys',
                _keys,
                hint: 'id:key id:key',
                isSecret: true,
              ),
              Field(
                'subtitles',
                _subtitles,
                hint: 'address or path, one a line',
                lines: 2,
              ),
              Field('languages of the sound', _soundLanguages, hint: 'ja en'),
              Field('languages of the subtitles', _subtitleLanguages),
              Choice(
                null,
                label: 'subtitles',
                value: _subtitleMode,
                of: SubtitleSelection.values.asNameMap(),
                onChanged: (it) => setState(() => _subtitleMode = it),
              ),
              Choice<int?>(
                null,
                label: 'highest picture',
                value: _maxHeight,
                of: const {'any': null, '1080': 1080, '720': 720, '480': 480},
                onChanged: (it) => setState(() => _maxHeight = it),
              ),
              Toggle(
                null,
                label: 'avoid commentary',
                value: _avoidsCommentary,
                onChanged: (it) => setState(() => _avoidsCommentary = it),
              ),
            ],
          ),
        ],
      ),
      Controls([
        Press('open', onPressed: _session.can(true) ? _open : null),
        Press(
          'open',
          label: 'open, paused',
          onPressed: _session.can(true) ? () => _open(autoPlay: false) : null,
        ),
        if (_session.appWindow != null)
          Press(
            'open',
            label: "open, in this window's place",
            onPressed: _session.can(can.ownsWindow) ? _openInItsPlace : null,
          ),
        Press(
          'preload',
          onPressed: _session.can(can.preload) ? _preload : null,
        ),
        Press('goOnFrom', onPressed: _session.can(true) ? _goOnFrom : null),
        Press('capabilitiesFor', onPressed: _session.can(true) ? _ask : null),
      ]),
      const Divider(),
      Text('A click opens it, from ${testServer.host}:${testServer.port}'),
      for (final film in [...testFilms, ...acceptanceFilms])
        InkWell(
          onTap: () => _openTestFilm(film),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(film.path),
                Text(
                  film.what,
                  style: TextStyle(color: Theme.of(context).hintColor),
                ),
              ],
            ),
          ),
        ),
    ]);
  }
}
