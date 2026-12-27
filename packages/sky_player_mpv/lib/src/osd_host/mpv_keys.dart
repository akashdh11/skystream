/// mpv's names for the keys and mouse buttons the player uses, as they arrive
/// in `OsdKey.name`.
abstract final class MpvKeys {
  static const playPause = 'SPACE';
  static const fullscreen = 'f';

  /// Leaves fullscreen, then goes back.
  static const back = 'ESC';
  static const mute = 'm';

  static const seekBack = 'LEFT';
  static const seekForward = 'RIGHT';
  static const shortSeekBack = 'Shift+LEFT';
  static const shortSeekForward = 'Shift+RIGHT';
  static const longSeekBack = 'Ctrl+LEFT';
  static const longSeekForward = 'Ctrl+RIGHT';

  static const volumeUp = 'UP';
  static const volumeDown = 'DOWN';

  static const slower = '[';
  static const faster = ']';
  static const normalSpeed = '=';

  /// The next and the previous episode.
  static const next = 'n';
  static const previous = 'p';

  static const subtitleTrack = 'v';
  static const audioTrack = 'b';
  static const subtitleEarlier = 'g';
  static const subtitleLater = 'h';
  static const audioEarlier = 'j';
  static const audioLater = 'k';

  static const frameStep = 'e';
  static const showTime = 't';

  static const enter = 'ENTER';
  static const keypadEnter = 'KP_ENTER';
  static const tab = 'TAB';
  static const backspace = 'BS';
  static const delete = 'DEL';
  static const home = 'HOME';
  static const end = 'END';
  static const pageUp = 'PGUP';
  static const pageDown = 'PGDWN';

  static const mouseLeft = 'MBTN_LEFT';

  /// Comes between the second press of the left button and its release.
  static const mouseLeftDouble = 'MBTN_LEFT_DBL';
  static const mouseRight = 'MBTN_RIGHT';
  static const mouseMiddle = 'MBTN_MID';
  static const mouseBack = 'MBTN_BACK';
  static const mouseForward = 'MBTN_FORWARD';
  static const wheelUp = 'WHEEL_UP';
  static const wheelDown = 'WHEEL_DOWN';
  static const wheelLeft = 'WHEEL_LEFT';
  static const wheelRight = 'WHEEL_RIGHT';

  // The keys of a remote or a media keyboard.
  static const mediaPlay = 'PLAY';
  static const mediaPause = 'PAUSE';
  static const mediaPlayPause = 'PLAYPAUSE';
  static const mediaStop = 'STOP';
  static const mediaNext = 'NEXT';
  static const mediaPrevious = 'PREV';
  static const mediaForward = 'FORWARD';
  static const mediaRewind = 'REWIND';
  static const mediaMute = 'MUTE';
  static const mediaVolumeUp = 'VOLUME_UP';
  static const mediaVolumeDown = 'VOLUME_DOWN';

  /// Whether the key called [name] is [key], one of these names. A single
  /// letter counts in both cases, since Shift and F arrive as `F`.
  static bool matches(String name, String key) =>
      name == key || name.length == 1 && name.toLowerCase() == key;
}
