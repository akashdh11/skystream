import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/testing.dart';

/// An mpv with a window, which comes and goes as mpv 0.42's
/// `handle_force_window` has it: while `force-window` is on, or once a film has
/// its first picture. Without either it goes.
final class WindowedMpv {
  WindowedMpv({this.window = 42, this.isSlow = false, FakeMpvClient? client})
    : client = client ?? FakeMpvClient() {
    this.client
      // What `MpvOsd` asks for in the engine.
      ..observeProperty('osd-dimensions')
      ..observeProperty('display-hidpi-scale')
      // At every write, also at two that end where they began: `no` closes the
      // window at once, and `immediate` opens another.
      ..reactions['force-window'] = _force;
    this.client.events.listen((event) {
      if (event case MpvPropertyChange(name: 'vo-configured', value: true)) {
        this.client.properties['window-id'] = window;
      }
    });
  }

  /// Its window's number.
  final int window;

  /// Whether `force-window` alone brings no window yet: a test calls [open].
  bool isSlow;

  /// Whether it says that the window is up before it says its number, which can
  /// be read by then.
  bool tellsNumberLast = false;

  /// How big its content is when it comes up. Null when a test says so itself,
  /// with [resize].
  (int width, int height)? size;

  final FakeMpvClient client;
  bool _isForced = false;

  /// Whether it is there.
  bool get isUp => client.properties['vo-configured'] == true;
  bool _hasPicture = false;

  void _force(Object value) {
    _isForced = value == 'immediate';
    if (_isForced && !isSlow) open();
    if (!_isForced && !_hasPicture) close();
  }

  /// The film has its first picture.
  void picture() {
    _hasPicture = true;
    open();
  }

  /// Nothing plays any more: the film ended, or was stopped.
  void stop() {
    _hasPicture = false;
    if (!_isForced) close();
  }

  void open() {
    if (!tellsNumberLast) client.change('window-id', window);
    client.change('vo-configured', true);
    if (size case (final width, final height)) resize(width, height);
  }

  void close() {
    client
      ..change('window-id', null)
      ..change('vo-configured', false);
    if (size != null) resize(0, 0);
  }

  /// The window's content is this big now, in the screen's own pixels.
  void resize(int width, int height) =>
      client.change('osd-dimensions', {'w': width, 'h': height});
}
