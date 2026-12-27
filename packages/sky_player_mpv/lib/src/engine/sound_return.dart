/// Sound that comes back once there is something to play it.
///
/// A television that is switched off, or a headset that is unplugged, takes the
/// computer's only sound output with it. mpv then plays into nothing, as its
/// option `audio-fallback-to-null` says, so that the film goes on. But it stays
/// there when the television is back.
final class SoundReturn {
  /// What mpv tells of it from the start.
  static const watched = [_chosen, _driver];

  /// What it has to tell once there is no output: it begins to look for them
  /// with the first question.
  static const devices = 'audio-device-list';

  /// The outputs that mpv was told to use. Tests have it use none.
  static const _chosen = 'ao';
  static const _driver = 'current-ao';

  bool _isChosen = false;
  bool _isSilent = false;
  List<String> _names = const [];

  /// How many of the [_tries] were made since the outputs changed, and when that
  /// was.
  int _tried = _tries.length;
  int _changedAt = 0;

  /// Whether mpv has to tell of the [devices] now.
  bool get wantsDevices => _isSilent && !_isChosen;

  /// Whether [isDue] has to be asked again.
  bool get isTrying => wantsDevices && _tried < _tries.length;

  /// Another mpv begins.
  void begin() {
    _isChosen = _isSilent = false;
    _names = const [];
    _tried = _tries.length;
  }

  /// Takes in a property's new value at [now], in microseconds.
  void hear(String property, Object? value, int now) {
    switch (property) {
      case _chosen:
        _isChosen = value is List && value.isNotEmpty;
      case _driver:
        _isSilent = value == 'null';
      case devices when value is List:
        final names = [
          for (final device in value)
            if (device case {'name': final String name} when name != 'auto')
              name,
        ];
        final isNew = names.any((name) => !_names.contains(name));
        _names = names;
        if (!isNew) return;
        _tried = 0;
        _changedAt = now;
    }
  }

  /// Whether mpv has to open its output again now. True once for each try.
  bool isDue(int now) {
    if (!isTrying || now - _changedAt < _tries[_tried]) return false;
    _tried++;
    return true;
  }

  /// A device is told of a moment before it can be used.
  static const _tries = [
    0,
    1 * Duration.microsecondsPerSecond,
    4 * Duration.microsecondsPerSecond,
  ];
}
