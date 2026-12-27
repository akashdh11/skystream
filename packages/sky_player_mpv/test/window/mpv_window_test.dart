import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/client/mpv_error.dart';
import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/ffi/win32_window.dart';
import 'package:sky_player_mpv/src/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/window/mpv_window.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'fake_win32_window.dart';
import 'windowed_mpv.dart';

const _frame = WindowFrame(x: 320, y: 156, width: 1280, height: 720);

/// What mpv is told for [_frame] on Windows 11.
const _geometry = 'geometry=1264x711+327+156';

/// Somewhere else on the same monitor, and what mpv is told for it.
const _elsewhere = WindowFrame(x: 100, y: 60, width: 900, height: 600);
const _geometryElsewhere = 'geometry=884x591+107+60';

/// The whole of the monitor.
const _wholeScreen = WindowFrame(x: 0, y: 0, width: 1920, height: 1080);

/// Where Windows keeps a minimised window.
const _minimized = WindowFrame(x: -32000, y: -32000, width: 160, height: 28);

/// A second monitor, to the left of the first.
const _leftScreen = Win32Monitor(
  area: WindowFrame(x: -1920, y: 0, width: 1920, height: 1080),
  workArea: WindowFrame(x: -1920, y: 0, width: 1920, height: 1032),
  borders: (left: 8, top: 31, right: 8, bottom: 8),
);

void main() {
  late WindowedMpv mpv;
  late FakeWin32Window win32;
  late MpvWindow window;

  /// What the engine and the app hear, in order: `failed` when what is open has
  /// failed, `stop` when mpv has to leave the film, `let go` when the mouse
  /// button has to be let go of, and the window's events.
  late List<Object> heard;

  /// What the engine does when it is told to stop the film.
  late Future<void> Function() stopFilm;

  /// What the controls do when they have to let go of the mouse button.
  late void Function() letGoOfButton;

  /// Has [next] take the place of the mpv before, and says when it is lost, as
  /// the engine does.
  void start(WindowedMpv next) {
    mpv = next;
    next.client.events.listen((event) {
      if (event is MpvShutdown) window.detach();
    });
    window.attach(next.client);
  }

  /// Runs [body] on a clock of its own. What goes wrong unseen fails the test
  /// too.
  void run(
    void Function(FakeAsync async) body, {
    MpvWindowSystem system = MpvWindowSystem.windows,
    MpvTitleBar titleBar = MpvTitleBar.none,
    bool attached = true,
    int? edge,
  }) {
    fakeAsync((async) {
      win32 = FakeWin32Window()..frames[42] = _frame;
      heard = [];
      stopFilm = () async => mpv.stop();
      letGoOfButton = () => heard.add('let go');
      window = MpvWindow(
        system: system,
        appName: 'An app',
        titleBar: titleBar,
        windowsEdge: edge,
        win32: system == MpvWindowSystem.windows ? win32 : null,
        stopPlaying: () {
          heard.add('stop');
          return stopFilm();
        },
        failPlaying: () => heard.add('failed'),
        letGo: () => letGoOfButton(),
        onX11Window: (window) => heard.add('X11 window $window'),
      );
      window.events.listen(heard.add);
      mpv = WindowedMpv();
      if (attached) start(mpv);
      async.elapse(Duration.zero);
      body(async);
    });
  }

  /// What mpv was told since the last look, as `name=value`.
  List<String> told() {
    final sets = [for (final (name, value) in mpv.client.sets) '$name=$value'];
    mpv.client.sets.clear();
    return sets;
  }

  /// A look at whether [call] has ended.
  bool Function() ended(Future<Object?> call) {
    var isOver = false;
    unawaited(call.then((_) => isOver = true));
    return () => isOver;
  }

  /// Places the window and has it come up.
  Future<void> show({
    WindowFrame? frame,
    bool? fullscreen,
    bool? maximized,
    String? title,
  }) {
    unawaited(
      window.place(
        frame: frame,
        fullscreen: fullscreen,
        maximized: maximized,
        title: title,
      ),
    );
    return window.show();
  }

  /// Has the window up at [_frame], with nothing told or heard yet.
  void bringUp(
    FakeAsync async, {
    bool fullscreen = false,
    bool maximized = false,
  }) {
    unawaited(
      show(
        frame: _frame,
        fullscreen: fullscreen,
        maximized: maximized,
        title: 'A film',
      ),
    );
    async.elapse(Duration.zero);
    expect(window.isVisible, true);
    told();
    heard.clear();
    win32.calls.clear();
  }

  /// Hides the window, with nothing told or heard yet.
  void takeAway(FakeAsync async) {
    unawaited(window.hide());
    async.elapse(Duration.zero);
    expect(window.isVisible, false);
    told();
    heard.clear();
    win32.calls.clear();
  }

  /// What mpv is told as the window comes up again, and nothing else is asked.
  List<String> toldForNext(FakeAsync async) {
    unawaited(window.show());
    async.elapse(Duration.zero);
    expect(window.isVisible, true);
    return told();
  }

  /// Where the window says it is.
  WindowFrame? frame(FakeAsync async) {
    WindowFrame? frame = const WindowFrame(x: 1, y: 2, width: 3, height: 4);
    unawaited(window.frame().then((value) => frame = value));
    async.elapse(Duration.zero);
    return frame;
  }

  group('place and show', () {
    test('place sets title, geometry and fullscreen', () {
      run((async) {
        final placed = ended(
          window.place(frame: _frame, fullscreen: true, title: 'A film'),
        );
        async.elapse(Duration.zero);
        expect(placed(), true);
        expect(mpv.client.requests, isEmpty, reason: 'there is no window yet');

        final shown = ended(window.show());
        async.elapse(Duration.zero);
        expect(told(), [
          r'title=$>A film',
          'screen=0',
          _geometry,
          'window-minimized=false',
          'window-maximized=false',
          'fullscreen=true',
          'ontop=false',
          'force-window=immediate',
        ]);
        expect(shown(), true);
        expect((window.isVisible, window.isFullscreen), (true, true));
        expect(heard, [const WindowFullscreenChanged(true)]);
      });
    });

    test('show brings it up without a picture', () {
      run((async) {
        final shown = ended(window.show());
        async.elapse(Duration.zero);
        expect((shown(), window.isVisible), (true, true));
        // A film without a title has the app's name on its window.
        expect(told().first, r'title=$>An app');
      });
    });

    // mpv may carry two requests out in either order. A window that comes up
    // before mpv has its place would jump.
    test('mpv has the one before it hears the next', () {
      run((async) {
        final letGo = mpv.client.hold('geometry');
        unawaited(show(frame: _frame, title: 'A film'));
        async.elapse(Duration.zero);
        expect(told().last, _geometry);

        letGo();
        async.elapse(Duration.zero);
        expect(told().last, 'force-window=immediate');
      });
    });

    test('an mpv that starts shows no window by itself', () {
      run((async) {
        expect(mpv.client.requests, isEmpty);
        expect(window.isVisible, false);
      });
    });

    test('show gives up after five seconds and does not throw', () {
      run((async) {
        mpv.isSlow = true;
        final shown = ended(show(frame: _frame));
        async.elapse(const Duration(milliseconds: 4999));
        expect(shown(), false);

        async.elapse(const Duration(milliseconds: 1));
        expect((shown(), window.isVisible), (true, false));
      });
    });

    test('a window that comes too late goes again', () {
      run((async) {
        mpv.isSlow = true;
        unawaited(show(frame: _frame));
        async.elapse(const Duration(seconds: 5));
        expect(told().last, 'force-window=no');

        mpv.open();
        async.elapse(Duration.zero);
        expect(win32.calls.last, 'hide 42');
        expect(window.isVisible, false);
        expect(heard, isEmpty);
      });
    });

    test('also when mpv tells its number last', () {
      run((async) {
        mpv
          ..isSlow = true
          ..tellsNumberLast = true;
        unawaited(show(frame: _frame));
        async.elapse(const Duration(seconds: 5));
        mpv.open();
        async.elapse(Duration.zero);
        mpv.client.change('window-id', 42);
        async.elapse(Duration.zero);
        expect(win32.calls, ['hide 42']);
        expect(window.isVisible, false);
      });
    });

    test('a show that ran out of time leaves the window to a newer one', () {
      run((async) {
        mpv.isSlow = true;
        final first = ended(show(frame: _frame));
        async.elapse(const Duration(seconds: 4));
        final second = ended(show(title: 'The next film'));
        async.elapse(const Duration(seconds: 1));
        expect((first(), second()), (true, false));

        mpv.open();
        async.elapse(Duration.zero);
        expect((second(), window.isVisible), (true, true));
        expect(win32.calls, isNot(contains('hide 42')));
      });
    });

    test('show ends in time with an mpv that says nothing', () {
      run((async) {
        mpv.client.hold('title');
        final shown = ended(show(frame: _frame));
        async.elapse(const Duration(seconds: 5));
        expect((shown(), window.isVisible), (true, false));
      });
    });

    // mpv turns the option off again, and tells nobody: playloop.c:1108.
    test('show ends at once when mpv has no window to give', () {
      run((async) {
        mpv.isSlow = true;
        final letGo = mpv.client.hold('force-window');
        final shown = ended(show(frame: _frame));
        async.elapse(Duration.zero);
        letGo();
        mpv.client.properties['force-window'] = false;
        async.elapse(Duration.zero);
        expect((shown(), window.isVisible), (true, false));
        expect(heard, isEmpty, reason: 'there was no window to lose');

        // The next one is tried anew. (Only the stand-in has to hear of it.)
        mpv.client.change('force-window', false);
        async.elapse(Duration.zero);
        mpv.isSlow = false;
        unawaited(window.show());
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
      });
    });

    test('a window that is up keeps its place when frame is null', () {
      run((async) {
        bringUp(async, fullscreen: true);
        final placed = ended(window.place(title: 'The next film'));
        async.elapse(Duration.zero);
        expect(told(), [r'title=$>The next film']);
        expect(placed(), true);
        expect(win32.calls, isEmpty);
      });
    });

    test(
      'place without a frame, a title or fullscreen changes none of them',
      () {
        run((async) {
          bringUp(async, fullscreen: true);
          final calls = [ended(window.place()), ended(window.show())];
          async.elapse(Duration.zero);
          expect(told(), isEmpty);
          expect([for (final hasEnded in calls) hasEnded()], [true, true]);
          expect(window.isFullscreen, true);
        });
      },
    );

    test('a new window without them stands where the system puts it', () {
      for (final frame in [null, _minimized]) {
        run((async) {
          unawaited(show(frame: frame));
          async.elapse(Duration.zero);
          expect(
            told(),
            containsAllInOrder([
              'screen=default',
              'geometry=',
              'window-maximized=false',
              'fullscreen=false',
            ]),
          );
          expect(
            win32.calls.where((call) => call.startsWith('place')),
            isEmpty,
          );
        });
      }
    });

    test('of two in a row the last one counts', () {
      run((async) {
        final first = ended(
          show(frame: _frame, fullscreen: true, title: 'One'),
        );
        final second = ended(show(fullscreen: false, title: 'Two'));
        async.elapse(Duration.zero);

        expect((first(), second(), window.isVisible), (true, true, true));
        final properties = mpv.client.properties;
        expect(properties['title'], r'$>Two');
        expect(properties['fullscreen'], false);
        expect('geometry=${properties['geometry']}', _geometry);
        expect(told().where((set) => set.startsWith('force-window')), [
          'force-window=immediate',
        ]);
      });
    });

    test('the title shows as it was given, on one line', () {
      for (final (title, shown) in [
        (r'50% ${path} $>', r'$>50% ${path} $>'),
        ('Two\r\nlines\tand\u0000more\u2028', r'$>Two lines and more'),
        (' \n', r'$>An app'),
      ]) {
        run((async) {
          unawaited(show(title: title));
          async.elapse(Duration.zero);
          expect(told().first, 'title=$shown');
        });
      }
    });

    test('what was asked for while no mpv runs waits for one', () {
      run(attached: false, (async) {
        final asked = [
          ended(show(frame: _frame, title: 'A film')),
          ended(window.setFullscreen(true)),
          ended(window.setStayOnTop(true)),
        ];
        async.elapse(Duration.zero);
        expect([for (final hasEnded in asked) hasEnded()], everyElement(true));
        expect(window.isVisible, false);

        start(mpv);
        async.elapse(Duration.zero);
        expect(
          told(),
          containsAllInOrder([
            r'title=$>A film',
            _geometry,
            'fullscreen=true',
            'ontop=true',
            'force-window=immediate',
          ]),
        );
        expect(window.isVisible, true);
      });
    });

    test('the app\'s icon is on it from the start', () {
      run((async) {
        mpv.isSlow = true;
        unawaited(window.show());
        async.elapse(Duration.zero);
        // mpv has the window, but doesn't show it yet.
        mpv.client.change('window-id', 42);
        async.elapse(Duration.zero);
        expect(win32.calls, ['icon 42 101']);
      });
    });

    test('its fine line has the app\'s colour, where the app gives one', () {
      run((async) {
        unawaited(window.show());
        async.elapse(Duration.zero);
        mpv.client.change('window-id', 42);
        async.elapse(Duration.zero);
        expect(win32.calls, contains('edge 42 2e2e2e'));
      }, edge: 0x2E2E2E);
    });
  });

  group('with the first picture', () {
    test('the window comes up with the first picture', () {
      run((async) {
        unawaited(
          window.place(frame: _frame, fullscreen: true, title: 'A film'),
        );
        final ready = ended(window.comeWithPicture());
        async.elapse(Duration.zero);
        expect(told(), [
          r'title=$>A film',
          'screen=0',
          _geometry,
          'window-minimized=false',
          'window-maximized=false',
          'fullscreen=true',
          'ontop=false',
        ]);
        expect((ready(), window.isVisible), (true, false));

        mpv.picture();
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
        final shown = ended(window.show());
        async.elapse(Duration.zero);
        expect(shown(), true);
      });
    });

    // The first film after an install has to compile its shaders: a second.
    test('Windows shows the window once there is something in it', () {
      run((async) {
        unawaited(window.place(frame: _frame, title: 'A film'));
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        win32.cloaked.add(42);
        mpv.picture();
        async.elapse(const Duration(milliseconds: 900));
        expect(window.isVisible, false);
        win32.cloaked.clear();
        async.elapse(const Duration(milliseconds: 20));
        expect(window.isVisible, true);
        expect(async.pendingTimers.where((it) => it.isPeriodic), isEmpty);
      });
    });

    test('nobody looks any more at one that goes before that', () {
      run((async) {
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        win32.cloaked.add(42);
        mpv.picture();
        async.elapse(const Duration(milliseconds: 100));
        unawaited(window.hide());
        mpv.stop();
        async.elapse(const Duration(minutes: 1));
        expect(window.isVisible, false);
        expect(win32.calls, contains('hide 42'));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('a source that dies shows no window', () {
      run((async) {
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        mpv.stop();
        async.elapse(const Duration(minutes: 1));
        unawaited(window.hide());
        async.elapse(Duration.zero);
        expect(told(), isNot(contains('force-window=immediate')));
        expect(heard, ['stop']);
      });
    });

    test('sound without a picture brings it up', () {
      run((async) {
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        final shown = ended(window.show());
        async.elapse(Duration.zero);
        expect(told().last, 'force-window=immediate');
        expect((shown(), window.isVisible), (true, true));
      });
    });

    test('the next film keeps the window', () {
      run((async) {
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        mpv.picture();
        async.elapse(Duration.zero);
        expect(told().last, 'force-window=immediate');

        mpv.stop();
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
        expect(heard, isEmpty);

        final ready = ended(window.comeWithPicture());
        async.elapse(Duration.zero);
        expect(ready(), true);
        expect(told(), isEmpty);
      });
    });

    test('the film waits until mpv knows where its window goes', () {
      run((async) {
        final letGo = mpv.client.hold('geometry');
        unawaited(window.place(frame: _frame));
        final ready = ended(window.comeWithPicture());
        async.elapse(const Duration(seconds: 1));
        expect(ready(), false);
        letGo();
        async.elapse(Duration.zero);
        expect(ready(), true);
      });
    });

    test('show waits until the window is in its place', () {
      run((async) {
        unawaited(window.place(frame: _frame));
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        final letGo = mpv.client.hold('focused');
        win32.frames[42] = _elsewhere;
        mpv.picture();
        final shown = ended(window.show());
        async.elapse(Duration.zero);
        expect((shown(), window.isVisible), (false, true));
        letGo();
        async.elapse(Duration.zero);
        expect(shown(), true);
        expect(win32.calls, contains('place 42 1280x720+320+156'));
      });
    });

    test('a film that ends with its first picture loses nothing', () {
      run((async) {
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        final letGo = mpv.client.hold('force-window');
        mpv.picture();
        async.elapse(Duration.zero);
        mpv.stop();
        async.elapse(Duration.zero);
        expect(window.isVisible, false);

        letGo();
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
        expect(heard, isEmpty);
      });
    });

    // mpv may say that the window is up before it says how.
    test('nothing flickers while it comes up', () {
      run((async) {
        unawaited(window.place(maximized: true));
        final letGo = mpv.client.hold('window-maximized');
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        heard.clear();
        mpv.picture();
        letGo();
        async.elapse(Duration.zero);
        expect((window.isVisible, window.isMaximized), (true, true));
        expect(heard, isEmpty);
      });
    });

    test('a system that won\'t have it maximised is believed', () {
      run((async) {
        mpv.isSlow = true;
        unawaited(show(maximized: true));
        async.elapse(Duration.zero);
        expect(heard, [const WindowMaximizedChanged(true)]);
        heard.clear();
        mpv.open();
        mpv.client.change('window-maximized', false);
        async.elapse(Duration.zero);
        expect(window.isMaximized, false);
        expect(heard, [const WindowMaximizedChanged(false)]);
        expect(told(), isNot(contains('window-maximized=false')));
      });
    });
  });

  group('the place', () {
    test('a window on the second monitor comes up there', () {
      run((async) {
        win32.screens = [...win32.screens, _leftScreen];
        const frame = WindowFrame(x: -1600, y: 156, width: 1280, height: 720);
        win32.frames[42] = frame;
        unawaited(show(frame: frame));
        async.elapse(Duration.zero);
        expect(told(), containsAllInOrder(['screen=1', _geometry]));
      });
    });

    test('Windows corrects the frame once by what it measured', () {
      run((async) {
        win32.frames[42] = const WindowFrame(
          x: 320,
          y: 156,
          width: 1280,
          height: 719,
        );
        final shown = ended(show(frame: _frame));
        async.elapse(Duration.zero);
        expect(win32.calls, contains('place 42 1280x720+320+156'));
        expect(shown(), true);

        // The viewer moves it. That is not ours to correct.
        win32.calls.clear();
        win32.frames[42] = _elsewhere;
        unawaited(show(title: 'The next film'));
        async.elapse(Duration.zero);
        expect(win32.calls, isEmpty);
      });
    });

    // mpv tells what changed together in any order.
    test('also when mpv tells its number last', () {
      run((async) {
        mpv.tellsNumberLast = true;
        win32.frames[42] = _elsewhere;
        unawaited(show(frame: _frame));
        async.elapse(Duration.zero);
        expect(win32.calls, ['icon 42 101', 'place 42 1280x720+320+156']);
      });
    });

    test('one that is where it should be isn\'t touched', () {
      run((async) {
        unawaited(show(frame: _frame));
        async.elapse(Duration.zero);
        expect(win32.calls.where((call) => call.startsWith('place')), isEmpty);
      });
    });

    test('nor is one in full screen or maximised', () {
      for (final (fullscreen, maximized) in [(true, false), (false, true)]) {
        run((async) {
          win32.frames[42] = _wholeScreen;
          unawaited(
            show(frame: _frame, fullscreen: fullscreen, maximized: maximized),
          );
          async.elapse(Duration.zero);
          expect(window.isVisible, true);
          expect(
            win32.calls.where((call) => call.startsWith('place')),
            isEmpty,
          );
        });
      }
    });

    test('a window that is up moves where it is told', () {
      run((async) {
        bringUp(async);
        // It has a thread of its own, and is there once that answers.
        final letGo = mpv.client.hold('focused');
        final placed = ended(window.place(frame: _elsewhere));
        async.elapse(Duration.zero);
        expect(win32.calls, ['place 42 900x600+100+60']);
        expect(told(), isEmpty);
        expect(placed(), false);
        letGo();
        async.elapse(Duration.zero);
        expect(placed(), true);
        expect(frame(async), _elsewhere);
      });
    });

    // Any geometry would end the maximised state: w32_common.c:2370,
    // x11_common.c:2138.
    test('one that isn\'t plain stays so, and moves once it is', () {
      for (final state in [
        'window-maximized',
        'fullscreen',
        'window-minimized',
      ]) {
        for (final (system, toldLater, calls, geometry) in [
          (
            MpvWindowSystem.windows,
            <String>[],
            ['place 42 900x600+100+60'],
            _geometryElsewhere,
          ),
          (
            MpvWindowSystem.x11,
            // One that is up keeps its place there.
            ['geometry=900x600'],
            <String>[],
            'geometry=900x600+100+60',
          ),
        ]) {
          for (final comesBack in [true, false]) {
            run(system: system, (async) {
              bringUp(async);
              mpv.client.change(state, true);
              async.elapse(const Duration(seconds: 1));
              told();
              final placed = ended(window.place(frame: _elsewhere));
              async.elapse(const Duration(seconds: 2));
              expect(placed(), true);
              expect(told(), isEmpty, reason: '$system, $state');
              expect(win32.calls, isEmpty);

              if (comesBack) {
                mpv.client.change(state, false);
                async.elapse(Duration.zero);
                expect(told(), toldLater);
                expect(win32.calls, calls);
              } else {
                takeAway(async);
                expect(toldForNext(async), contains(geometry));
              }
            });
          }
        }
      }
    });

    test('unless it is to be smaller again at the same time', () {
      for (final isMaximized in [true, false]) {
        run((async) {
          bringUp(async, maximized: isMaximized, fullscreen: !isMaximized);
          final before = mpv.client.requests.length;
          unawaited(
            window.place(
              frame: _elsewhere,
              maximized: false,
              fullscreen: false,
            ),
          );
          async.elapse(Duration.zero);
          expect(told(), [
            'screen=0',
            _geometryElsewhere,
            'window-maximized=false',
            'fullscreen=false',
          ]);
          // The window's thread drops what changes along with the geometry, so
          // it has to answer before the next change.
          expect(mpv.client.requests.skip(before), [
            'set screen',
            'set geometry',
            'get focused',
            'set window-maximized',
            'get focused',
            'set fullscreen',
            'get focused',
            // This Windows didn't move it along with that.
            'get focused',
          ]);
          expect(win32.calls, ['place 42 900x600+100+60']);
        });
      }
    });

    test('also on another monitor, where mpv would leave it on this one', () {
      for (final state in ['window-maximized', 'fullscreen']) {
        run((async) {
          const left = WindowFrame(x: -1500, y: 80, width: 900, height: 600);
          win32.screens = [...win32.screens, _leftScreen];
          bringUp(async);
          mpv.client.change(state, true);
          async.elapse(const Duration(seconds: 1));
          // It takes a moment to leave that state.
          final letGo = mpv.client.hold(state);
          unawaited(
            window.place(frame: left, maximized: false, fullscreen: false),
          );
          async.elapse(const Duration(seconds: 1));
          expect(win32.calls, isEmpty);
          expect(frame(async), left, reason: 'It is on its way there.');
          letGo();
          async.elapse(Duration.zero);
          expect(win32.calls, ['place 42 900x600+-1500+80'], reason: state);
          expect(frame(async), left);
          // That was it: from now on the window is the viewer's.
          win32.frames[42] = _elsewhere;
          mpv.client.change('focused', true);
          async.elapse(const Duration(seconds: 1));
          expect(win32.calls, hasLength(1));
          expect(frame(async), _elsewhere);
        });
      }
    });

    test('is its place for whoever asks while it still fills the screen', () {
      run((async) {
        const left = WindowFrame(x: -1500, y: 80, width: 900, height: 600);
        win32.screens = [...win32.screens, _leftScreen];
        bringUp(async, maximized: true);
        win32.frames[42] = _elsewhere;
        // mpv has answered before its window has changed.
        const state = 'window-maximized';
        mpv.client.reactions[state] = (_) => mpv.client.change(state, true);
        unawaited(window.place(frame: left, maximized: false));
        async.elapse(const Duration(seconds: 1));
        expect(win32.calls, isEmpty);
        expect(frame(async), left);
        mpv.client.change(state, false);
        async.elapse(const Duration(seconds: 1));
        expect(win32.calls, ['place 42 900x600+-1500+80']);
        expect(frame(async), left);
      });
    });

    test('on Wayland it hears at once what it goes back to', () {
      run(system: MpvWindowSystem.wayland, (async) {
        bringUp(async, maximized: true);
        unawaited(window.place(frame: _elsewhere));
        async.elapse(Duration.zero);
        expect(told(), ['geometry=900x600']);
      });
    });

    test('the place of an app that is minimised moves nothing', () {
      run((async) {
        bringUp(async);
        unawaited(window.place(frame: _minimized));
        async.elapse(Duration.zero);
        expect(told(), isEmpty);
        expect(win32.calls, isEmpty);
        expect(frame(async), _frame);

        takeAway(async);
        unawaited(window.place(frame: _minimized));
        expect(toldForNext(async), contains(_geometry));
      });
    });

    test('X11 has each new window told by its number, once', () {
      run(system: MpvWindowSystem.x11, (async) {
        unawaited(show(frame: _frame));
        async.elapse(Duration.zero);
        expect(heard, contains('X11 window 42'));

        heard.clear();
        unawaited(show(frame: _elsewhere, title: 'Another film'));
        async.elapse(const Duration(minutes: 1));
        expect(heard, isNot(contains('X11 window 42')));

        takeAway(async);
        toldForNext(async);
        expect(heard, contains('X11 window 42'));
      });
      for (final system in [MpvWindowSystem.windows, MpvWindowSystem.wayland]) {
        run(system: system, (async) {
          unawaited(show(frame: _frame));
          async.elapse(const Duration(minutes: 1));
          expect(heard, isNot(contains('X11 window 42')), reason: '$system');
        });
      }
    });

    test('X11 clears the geometry once the window is up', () {
      run(system: MpvWindowSystem.x11, (async) {
        unawaited(show(frame: _frame));
        async.elapse(Duration.zero);
        expect(told(), containsAllInOrder(['geometry=1280x720+320+156']));
        expect(window.isVisible, true);

        async.elapse(const Duration(seconds: 1));
        expect(told(), ['geometry=']);
        async.elapse(const Duration(minutes: 1));
        expect(told(), isEmpty);
      });
    });

    test('a second place gets its own second', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async);
        async.elapse(const Duration(milliseconds: 500));
        unawaited(window.place(frame: _elsewhere));
        async.elapse(const Duration(milliseconds: 999));
        expect(told(), ['geometry=900x600']);
        async.elapse(const Duration(milliseconds: 1));
        expect(told(), ['geometry=']);
      });
    });

    // With the geometry the window would lose its maximised state: mpv,
    // x11_common.c:2141.
    test('a maximised one keeps it until the viewer makes it smaller', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async, maximized: true);
        // Right after it came up the window manager hasn't got round to it.
        mpv.client.change('window-maximized', false);
        async.elapse(const Duration(milliseconds: 100));
        mpv.client.change('window-maximized', true);
        async.elapse(const Duration(minutes: 1));
        expect(told(), isEmpty);

        mpv.client.change('window-maximized', false);
        async.elapse(Duration.zero);
        expect(told(), ['geometry=']);
      });
    });

    // GNOME takes the title bar's height off a window that came up in full
    // screen, once it leaves that.
    test('one that came up in full screen is told its size as it leaves', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async, fullscreen: true);
        async.elapse(const Duration(minutes: 1));
        told();

        mpv.client.change('fullscreen', false);
        mpv.resize(1280, 683);
        async.elapse(Duration.zero);
        expect(told(), ['geometry=1280x720']);
        mpv.resize(1280, 720);
        async.elapse(const Duration(seconds: 1));
        expect(told(), ['geometry=']);

        // From then on it is as large as the viewer makes it.
        mpv.resize(1000, 600);
        mpv.client.change('fullscreen', true);
        async.elapse(const Duration(seconds: 2));
        mpv.client.change('fullscreen', false);
        async.elapse(const Duration(seconds: 2));
        expect(told(), isEmpty);
      });
    });

    test('elsewhere it stays, since clearing it would resize the window', () {
      for (final system in [MpvWindowSystem.windows, MpvWindowSystem.wayland]) {
        run(system: system, (async) {
          bringUp(async);
          async.elapse(const Duration(minutes: 1));
          expect(told(), isEmpty);
        });
      }
    });

    test('on Wayland only the size goes over', () {
      run(system: MpvWindowSystem.wayland, (async) {
        unawaited(show(frame: _frame));
        async.elapse(Duration.zero);
        final sets = told();
        expect(sets, contains('geometry=1280x720'));
        expect(sets.where((set) => set.startsWith('screen')), isEmpty);
      });
    });

    // The app counts with 200 % on a screen at 125 %. mpv says the true scale,
    // but only once it has a window.
    test('on Wayland the first window gets its true size right after', () {
      run(system: MpvWindowSystem.wayland, (async) {
        bringUp(async);
        mpv.client.change('display-hidpi-scale', 1.25);
        async.elapse(Duration.zero);
        expect(told(), ['geometry=800x450']);

        // Later it is the viewer who takes it to another screen.
        async.elapse(const Duration(seconds: 1));
        mpv.client.change('display-hidpi-scale', 1.5);
        async.elapse(const Duration(minutes: 1));
        expect(told(), isEmpty);

        takeAway(async);
        expect(toldForNext(async), contains('geometry=960x540'));
      });
    });

    test('or even before, if mpv knows it by then', () {
      run(system: MpvWindowSystem.wayland, (async) {
        mpv.isSlow = true;
        unawaited(show(frame: _frame));
        async.elapse(const Duration(seconds: 2));
        told();
        mpv.client.change('display-hidpi-scale', 1.25);
        async.elapse(Duration.zero);
        expect(told(), ['geometry=800x450']);
      });
    });

    test('one that the system has placed keeps its size', () {
      run(system: MpvWindowSystem.wayland, (async) {
        unawaited(window.show());
        async.elapse(Duration.zero);
        told();
        mpv.client.change('display-hidpi-scale', 1.25);
        async.elapse(Duration.zero);
        expect(told(), isEmpty);
      });
    });

    test('elsewhere the app and mpv count alike', () {
      for (final (system, geometry) in [
        (MpvWindowSystem.windows, _geometry),
        (MpvWindowSystem.x11, 'geometry=1280x720+320+156'),
      ]) {
        run(system: system, (async) {
          bringUp(async);
          mpv.client.change('display-hidpi-scale', 1.25);
          async.elapse(Duration.zero);
          expect(told(), isEmpty);
          takeAway(async);
          expect(toldForNext(async), contains(geometry));
        });
      }
    });

    test('frame says where the window is', () {
      run((async) {
        expect(frame(async), null);

        bringUp(async);
        win32.frames[42] = _elsewhere;
        expect(frame(async), _elsewhere);

        // A minimised window has a place far off the desktop.
        mpv.client.change('window-minimized', true);
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
        expect(frame(async), null);

        takeAway(async);
        expect(frame(async), null);
      });
    });

    // The app's own window takes that place when the player goes.
    test('or goes back to while it fills the screen', () {
      run((async) {
        bringUp(async, fullscreen: true);
        win32.frames[42] = _wholeScreen;
        expect(frame(async), _frame, reason: 'it came up so');

        // Windows knows where it was before the viewer maximised it, but not
        // where it was before full screen.
        unawaited(window.setFullscreen(false));
        async.elapse(Duration.zero);
        win32.frames[42] = _elsewhere;
        mpv.client.change('window-maximized', true);
        async.elapse(Duration.zero);
        expect(frame(async), _elsewhere);
        unawaited(window.setFullscreen(true));
        async.elapse(Duration.zero);
        win32.frames[42] = _wholeScreen;
        expect(frame(async), _elsewhere);

        // The app wants it to go back to another place.
        unawaited(window.place(frame: _frame));
        expect(frame(async), _frame);
      });
    });

    test('one that has only been as big as the screen goes to its middle', () {
      run((async) {
        unawaited(show(frame: _wholeScreen, fullscreen: true));
        async.elapse(Duration.zero);
        win32.frames[42] = _wholeScreen;
        const middle = WindowFrame(x: 320, y: 172, width: 1280, height: 688);
        expect(frame(async), middle);
      });
    });

    // mpv's window has no invisible borders there, but the app's has.
    test('and on Windows 10 where the app\'s would be', () {
      run((async) {
        win32.isWindows11 = false;
        win32.frames[42] = const WindowFrame(
          x: 327,
          y: 156,
          width: 1266,
          height: 713,
        );
        bringUp(async);
        expect(frame(async), _frame);
      });
    });

    test('Linux does not say where it is', () {
      for (final system in [MpvWindowSystem.x11, MpvWindowSystem.wayland]) {
        run(system: system, (async) {
          bringUp(async);
          expect(frame(async), null);
        });
      }
    });
  });

  group('hide', () {
    test('hide stops what plays and drops the window', () {
      run((async) {
        bringUp(async);
        mpv.picture();
        async.elapse(Duration.zero);

        final hidden = ended(window.hide());
        async.elapse(Duration.zero);
        expect(told(), ['force-window=no']);
        expect(heard, ['stop']);
        expect((hidden(), window.isVisible), (true, false));
      });
    });

    // Stopped while it has to keep its window, mpv would fill it with black.
    test('the film stops only once mpv may let its window go', () {
      run((async) {
        bringUp(async);
        final letGo = mpv.client.hold('force-window');
        unawaited(window.hide());
        async.elapse(const Duration(seconds: 1));
        expect(heard, isEmpty);

        letGo();
        async.elapse(Duration.zero);
        expect(heard, ['stop']);
      });
    });

    test('hide ends when the window has gone', () {
      run((async) {
        bringUp(async);
        mpv.picture();
        stopFilm = () async {};
        final hidden = ended(window.hide());
        async.elapse(const Duration(seconds: 1));
        expect(hidden(), false);

        mpv.stop();
        async.elapse(Duration.zero);
        expect(hidden(), true);
      });
    });

    test('on Windows the window goes before anything waits', () {
      run((async) {
        bringUp(async);
        mpv.client.hold('force-window');
        final hidden = ended(window.hide());
        expect(win32.calls, ['hide 42']);
        expect(window.isVisible, false);
        expect(frame(async), null);

        // mpv never answers. The film is told to stop all the same.
        async.elapse(const Duration(seconds: 5));
        expect((hidden(), window.isVisible), (true, false));
        expect(heard, ['stop']);
      });
    });

    // Windows shows a window that goes back to being maximised. mpv may be at
    // that when the window is hidden, or its window may.
    test('and what it was told just before doesn\'t bring it back', () {
      for (final waitsFor in ['fullscreen', 'focused']) {
        run((async) {
          bringUp(async, fullscreen: true);
          final letGo = mpv.client.hold(waitsFor);
          unawaited(window.setFullscreen(false));
          async.elapse(Duration.zero);
          unawaited(window.hide());
          expect(win32.calls, ['hide 42'], reason: waitsFor);

          letGo();
          async.elapse(Duration.zero);
          expect(win32.calls, ['hide 42', 'hide 42'], reason: waitsFor);
          expect(told(), ['fullscreen=false', 'force-window=no']);
          expect((window.isVisible, heard.last), (false, 'stop'));
        });
      }
    });

    test('nor does an mpv that was just about to show it', () {
      run((async) {
        mpv.isSlow = true;
        unawaited(show(frame: _frame));
        async.elapse(Duration.zero);
        mpv.client.change('window-id', 42);
        async.elapse(Duration.zero);
        win32.calls.clear();
        final letGo = mpv.client.hold('force-window');
        unawaited(window.hide());
        async.elapse(Duration.zero);
        expect(win32.calls, ['hide 42']);
        // That was too early: mpv shows it only now.
        mpv.open();
        async.elapse(Duration.zero);
        expect(win32.calls, ['hide 42', 'hide 42']);
        expect(window.isVisible, false);
        letGo();
        async.elapse(Duration.zero);
        expect(mpv.isUp, false);
      });
    });

    test('while it goes it is not there, whatever mpv tells first', () {
      run((async) {
        bringUp(async);
        final seen = <bool>[];
        mpv.client.events.listen((event) {
          if (event is MpvPropertyChange) {
            scheduleMicrotask(() => seen.add(window.isVisible));
          }
        });
        unawaited(window.hide());
        async.elapse(Duration.zero);
        expect(mpv.isUp, false);
        expect(seen, isNotEmpty);
        expect(seen, everyElement(false));
      });
    });

    test('hide ends an open that waits', () {
      run((async) {
        mpv.isSlow = true;
        final shown = ended(show(frame: _frame));
        async.elapse(Duration.zero);
        told();

        final hidden = ended(window.hide());
        async.elapse(Duration.zero);
        expect((shown(), hidden()), (true, true));
        expect(told(), ['force-window=no']);

        // It came up all the same, just before mpv heard of it.
        mpv.open();
        async.elapse(Duration.zero);
        expect(win32.calls.last, 'hide 42');
        expect(window.isVisible, false);
        mpv.close();
        async.elapse(Duration.zero);
        expect(heard, ['stop']);
      });
    });

    test('hide while mpv is being told to open the window', () {
      run((async) {
        final letGo = mpv.client.hold('force-window');
        final shown = ended(show(frame: _frame));
        async.elapse(Duration.zero);
        final hidden = ended(window.hide());
        async.elapse(Duration.zero);
        expect((shown(), hidden()), (true, false));

        letGo();
        async.elapse(Duration.zero);
        expect(hidden(), true);
        expect(told().last, 'force-window=no');
        expect(window.isVisible, false);
        expect(heard, ['stop']);
      });
    });

    test('hide stops what plays without a window too', () {
      for (final attached in [true, false]) {
        run(attached: attached, (async) {
          final hidden = ended(window.hide());
          async.elapse(Duration.zero);
          expect(hidden(), true);
          expect(heard, ['stop']);
        });
      }
      run((async) {
        bringUp(async);
        takeAway(async);
        final hidden = ended(window.hide());
        async.elapse(Duration.zero);
        expect(hidden(), true);
        expect(heard, ['stop'], reason: 'something may be opening again');
      });
    });

    // The engine asks at once, and again when the calls before it are through.
    test('a second hide during the first', () {
      run((async) {
        bringUp(async);
        mpv.picture();
        final stopping = Completer<void>();
        stopFilm = () => stopping.future;
        final first = ended(window.hide());
        async.elapse(Duration.zero);
        final second = ended(window.hide());
        async.elapse(Duration.zero);
        expect((first(), second()), (false, false));

        mpv.stop();
        stopping.complete();
        async.elapse(Duration.zero);
        expect((first(), second(), window.isVisible), (true, true, false));
        expect(told(), ['force-window=no']);
        expect(win32.calls, ['hide 42']);
        expect(toldForNext(async), contains('force-window=immediate'));
      });
    });

    test('a requested hide does not', () {
      run((async) {
        bringUp(async);
        unawaited(window.hide());
        async.elapse(Duration.zero);
        mpv.client.emit(const MpvShutdown());
        async.elapse(Duration.zero);
        expect(heard, isNot(contains(const WindowLost())));
      });
    });

    test(
      'a show during a hide opens a new window once the old one has gone',
      () {
        run((async) {
          bringUp(async, fullscreen: true);
          mpv.picture();
          final stopping = Completer<void>();
          stopFilm = () => stopping.future;
          final hidden = ended(window.hide());
          async.elapse(Duration.zero);
          final shown = ended(
            show(frame: _elsewhere, fullscreen: false, title: 'Another'),
          );
          async.elapse(const Duration(seconds: 1));
          expect(told(), ['force-window=no']);
          expect((hidden(), shown()), (false, false));

          stopping.complete();
          async.elapse(Duration.zero);
          expect(shown(), false, reason: 'the old window is still there');

          win32.frames[42] = _elsewhere;
          mpv.stop();
          async.elapse(Duration.zero);
          expect((hidden(), shown(), window.isVisible), (true, true, true));
          expect(
            told(),
            containsAllInOrder([
              r'title=$>Another',
              _geometryElsewhere,
              'fullscreen=false',
              'force-window=immediate',
            ]),
          );
          expect(win32.calls.where((call) => call.startsWith('hide')), [
            'hide 42',
          ]);
        });
      },
    );

    test(
      'a film that was left doesn\'t show its picture in the next window',
      () {
        run((async) {
          unawaited(window.comeWithPicture());
          async.elapse(Duration.zero);
          final stopping = Completer<void>();
          stopFilm = () => stopping.future;
          unawaited(window.hide());
          final ready = ended(window.comeWithPicture());
          async.elapse(Duration.zero);
          expect(ready(), false);

          // It gets as far as its first picture before it stops.
          mpv.picture();
          async.elapse(Duration.zero);
          expect(window.isVisible, false);
          expect(win32.calls.last, 'hide 42');

          mpv.stop();
          async.elapse(Duration.zero);
          expect(ready(), false, reason: 'the engine is still at it');
          stopping.complete();
          async.elapse(Duration.zero);
          expect((ready(), window.isVisible), (true, false));
        });
      },
    );
  });

  group('a hidden window', () {
    test('a hidden window comes up as it was', () {
      run((async) {
        bringUp(async);
        // The viewer moves it, and then it is maximised.
        win32.frames[42] = _elsewhere;
        unawaited(window.setMaximized(true));
        unawaited(window.setStayOnTop(true));
        unawaited(window.minimize());
        async.elapse(Duration.zero);
        takeAway(async);
        expect(toldForNext(async), [
          r'title=$>A film',
          'screen=0',
          _geometryElsewhere,
          'window-minimized=false',
          'window-maximized=true',
          'fullscreen=false',
          'ontop=true',
          'force-window=immediate',
        ]);
        expect(heard, isEmpty);
      });
    });

    test('also as the viewer had it', () {
      run((async) {
        bringUp(async, fullscreen: true);
        win32.frames[42] = _elsewhere;
        mpv.client.change('fullscreen', false);
        async.elapse(Duration.zero);
        takeAway(async);
        expect(
          toldForNext(async),
          containsAllInOrder([_geometryElsewhere, 'fullscreen=false']),
        );

        // Moved back, and then maximised: Windows knows where it was before.
        win32.frames[42] = _frame;
        mpv.client.change('window-maximized', true);
        async.elapse(Duration.zero);
        takeAway(async);
        expect(
          toldForNext(async),
          containsAllInOrder([_geometry, 'window-maximized=true']),
        );
      });
    });

    test('it goes back from full screen to where it was before', () {
      run((async) {
        bringUp(async);
        win32.frames[42] = _elsewhere;
        unawaited(window.setFullscreen(true));
        async.elapse(Duration.zero);
        win32.frames[42] = _wholeScreen;
        takeAway(async);
        expect(
          toldForNext(async),
          containsAllInOrder([_geometryElsewhere, 'fullscreen=true']),
        );
      });
    });

    test('on Linux it comes up as big as the viewer left it', () {
      for (final (system, geometry) in [
        (MpvWindowSystem.x11, 'geometry=1000x600+320+156'),
        (MpvWindowSystem.wayland, 'geometry=1000x600'),
      ]) {
        for (final end in ['plain', 'minimised', 'full', 'plain again']) {
          run(system: system, (async) {
            bringUp(async);
            mpv.client.change('display-hidpi-scale', 1.25);
            async.elapse(const Duration(seconds: 2));
            mpv.resize(1000, 600);
            async.elapse(Duration.zero);
            if (end == 'minimised') {
              mpv.client.change('window-minimized', true);
              async.elapse(Duration.zero);
            }
            if (end == 'full' || end == 'plain again') {
              unawaited(window.setFullscreen(true));
              async.elapse(Duration.zero);
              mpv.resize(1920, 1080);
              async.elapse(Duration.zero);
            }
            if (end == 'plain again') {
              // It goes before mpv has said how big it is by then.
              unawaited(window.setFullscreen(false));
              async.elapse(Duration.zero);
            }
            takeAway(async);
            expect(toldForNext(async), contains(geometry), reason: end);
          });
        }
      }
    });

    // The size mpv told last is still that of before.
    test('and as big as it was told, if that came last', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async);
        mpv.resize(1280, 720);
        async.elapse(Duration.zero);
        unawaited(window.place(frame: _elsewhere));
        async.elapse(Duration.zero);
        takeAway(async);
        expect(toldForNext(async), contains('geometry=900x600+100+60'));
      });
    });

    test('a place it hadn\'t come to yet is not forgotten', () {
      // mpv hangs before it was told, and before the window has moved.
      for (final held in ['title', 'focused']) {
        run((async) {
          bringUp(async);
          win32.isSlow = true;
          mpv.client.hold(held);
          unawaited(window.place(frame: _elsewhere, title: 'Another'));
          async.elapse(Duration.zero);
          unawaited(window.hide());
          async.elapse(Duration.zero);

          window.detach();
          start(WindowedMpv());
          expect(
            toldForNext(async),
            containsAllInOrder([r'title=$>Another', _geometryElsewhere]),
          );
        });
      }
    });

    test('nor is a full screen it hasn\'t left yet taken for its place', () {
      // As above.
      for (final held in ['title', 'focused']) {
        run((async) {
          bringUp(async, fullscreen: true);
          win32.frames[42] = _wholeScreen;
          mpv.client.hold(held);
          unawaited(window.place(fullscreen: false, title: 'Another'));
          expect(frame(async), _frame);
          unawaited(window.hide());
          async.elapse(Duration.zero);

          window.detach();
          start(WindowedMpv());
          expect(
            toldForNext(async),
            containsAllInOrder([_geometry, 'fullscreen=false']),
          );
        });
      }
    });

    test('it says how it will come up, and tells of each change once', () {
      for (final attached in [true, false]) {
        run(attached: attached, (async) {
          unawaited(window.place(fullscreen: true, maximized: false));
          expect((window.isFullscreen, window.isMaximized), (true, false));
          unawaited(window.setMaximized(true));
          expect((window.isFullscreen, window.isMaximized), (true, true));
          unawaited(window.setFullscreen(false));
          unawaited(window.setFullscreen(false));
          async.elapse(Duration.zero);
          expect((window.isFullscreen, window.isMaximized), (false, true));
          expect(heard, [
            const WindowFullscreenChanged(true),
            const WindowMaximizedChanged(true),
            const WindowFullscreenChanged(false),
          ]);

          // Then it does, and goes again. Nothing of that is news.
          heard.clear();
          if (!attached) start(mpv);
          unawaited(window.show());
          async.elapse(Duration.zero);
          expect((window.isVisible, window.isMaximized), (true, true));
          unawaited(window.hide());
          expect(window.isMaximized, true);
          async.elapse(Duration.zero);
          expect(window.isMaximized, true);
          expect(heard, ['stop']);
        });
      }
    });

    test('nothing can be done to a window that isn\'t there', () {
      run((async) {
        void nothingHappens() {
          final calls = [
            ended(window.focus()),
            ended(window.minimize()),
            ended(window.beginDrag()),
          ];
          async.elapse(Duration.zero);
          expect(
            [for (final hasEnded in calls) hasEnded()],
            [true, true, true],
          );
          expect(told(), isEmpty);
          expect(mpv.client.commands, isEmpty);
          expect(win32.calls, isEmpty);
          expect(heard, isEmpty);
        }

        nothingHappens();
        // Nor to one that waits for its first picture.
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        told();
        nothingHappens();

        // The next one doesn't have it either.
        mpv.picture();
        async.elapse(Duration.zero);
        expect(told(), ['force-window=immediate']);
        expect(win32.calls, ['icon 42 101']);

        takeAway(async);
        nothingHappens();
        expect(toldForNext(async), contains('window-minimized=false'));
      });
    });
  });

  group('lost', () {
    test('an unasked shutdown sends WindowLost once', () {
      run((async) {
        bringUp(async);
        mpv.client.emit(const MpvShutdown());
        async.elapse(Duration.zero);
        window.detach();
        async.elapse(Duration.zero);
        expect(heard, [const WindowLost()]);
        expect(window.isVisible, false);
      });
    });

    test('a window that goes away by itself sends WindowLost and stops the '
        'film', () {
      run((async) {
        bringUp(async);
        mpv.close();
        async.elapse(Duration.zero);
        expect(heard, unorderedEquals(['failed', const WindowLost(), 'stop']));
        expect(heard.first, 'failed', reason: 'the app finds it so');
        expect(window.isVisible, false);

        // mpv must not bring it back by itself, but the app may.
        expect(told(), ['force-window=no']);
        heard.clear();
        unawaited(window.show());
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
        expect(heard, isEmpty);
      });
    });

    test('and it too comes up as it was', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async);
        async.elapse(const Duration(seconds: 1));
        mpv.resize(1000, 600);
        async.elapse(Duration.zero);
        mpv.close();
        async.elapse(Duration.zero);
        told();
        expect(
          toldForNext(async),
          containsAllInOrder([r'title=$>A film', 'geometry=1000x600+320+156']),
        );
      });
    });

    test('one that came with the picture and that mpv won\'t keep is lost', () {
      run((async) {
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        mpv.client.errors['force-window'] = MpvError.optionError;
        mpv.picture();
        async.elapse(Duration.zero);
        expect(heard, unorderedEquals(['failed', const WindowLost(), 'stop']));
        expect(window.isVisible, false);
      });
    });

    test('the window of a lost mpv is hidden, and the next one opens at its '
        'place', () {
      run((async) {
        bringUp(async);
        win32.frames[42] = _elsewhere;
        window.detach();
        expect(win32.calls, ['hide 42']);
        async.elapse(Duration.zero);
        expect(heard, [const WindowLost()]);

        start(WindowedMpv(window: 43));
        win32.frames[43] = _elsewhere;
        async.elapse(Duration.zero);
        expect(told(), isEmpty, reason: 'nobody has asked for it yet');
        expect(
          toldForNext(async),
          containsAllInOrder([
            r'title=$>A film',
            _geometryElsewhere,
            'force-window=immediate',
          ]),
        );
      });
    });

    test('one lost in full screen comes back in full screen, and from there '
        'to its old place', () {
      run((async) {
        bringUp(async);
        unawaited(window.setFullscreen(true));
        async.elapse(Duration.zero);
        win32.frames[42] = _wholeScreen;
        window.detach();
        expect(window.isFullscreen, true);

        start(WindowedMpv());
        expect(
          toldForNext(async),
          containsAllInOrder([_geometry, 'fullscreen=true']),
        );
      });
    });

    test('one that was moved to the other monitor comes back there', () {
      for (final staysFull in [true, false]) {
        run((async) {
          win32.screens = [...win32.screens, _leftScreen];
          bringUp(async);
          unawaited(window.setFullscreen(true));
          async.elapse(Duration.zero);
          win32.frames[42] = _leftScreen.area;
          window.detach();

          start(WindowedMpv());
          if (!staysFull) unawaited(window.setFullscreen(false));
          // It has no place of its own there. So it gets the middle.
          expect(
            toldForNext(async),
            containsAllInOrder([
              'screen=1',
              'geometry=1264x679+327+172',
              'fullscreen=$staysFull',
            ]),
          );
        });
      }
    });

    // The window has gone with it, so nobody can say where it was.
    test('after a crash it comes back where it was asked to be', () {
      run((async) {
        bringUp(async);
        win32.frames.remove(42);
        mpv.client.emit(const MpvShutdown());
        async.elapse(Duration.zero);

        start(WindowedMpv());
        expect(toldForNext(async), contains(_geometry));
      });
    });

    test('an mpv lost while the window opens ends the wait', () {
      run((async) {
        mpv.isSlow = true;
        final shown = ended(show(frame: _frame));
        async.elapse(Duration.zero);
        window.detach();
        async.elapse(Duration.zero);
        expect((shown(), window.isVisible), (true, false));
        expect(heard, isEmpty, reason: 'there was no window to lose');

        // The place is kept for the next.
        start(WindowedMpv());
        expect(toldForNext(async), contains(_geometry));
      });
    });

    test('one that goes just as mpv is to keep its window is lost once', () {
      run((async) {
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        mpv.client.hold('force-window');
        mpv.picture();
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
        mpv.client.emit(const MpvShutdown());
        async.elapse(Duration.zero);
        expect(heard, [const WindowLost()], reason: 'and nothing plays on');
      });
    });

    test('an mpv lost while the window goes ends the wait too', () {
      run((async) {
        bringUp(async);
        mpv.client.hold('force-window');
        final hidden = ended(window.hide());
        async.elapse(Duration.zero);
        window.detach();
        async.elapse(Duration.zero);
        expect(hidden(), true);
        expect(heard, ['stop']);
      });
    });

    test('what a lost mpv still says changes nothing', () {
      run((async) {
        bringUp(async);
        final lost = mpv.client;
        window.detach();
        async.elapse(Duration.zero);
        heard.clear();

        start(WindowedMpv(isSlow: true));
        unawaited(window.show());
        async.elapse(Duration.zero);
        lost
          ..change('fullscreen', true)
          ..change('vo-configured', false)
          ..change('vo-configured', true);
        async.elapse(Duration.zero);
        expect((window.isVisible, window.isFullscreen), (false, false));
        expect(heard, isEmpty);
      });
    });

    test('an mpv that has gone before it was attached is none', () {
      run(attached: false, (async) {
        unawaited(mpv.client.destroy());
        window.attach(mpv.client);
        final shown = ended(show(frame: _frame));
        async.elapse(Duration.zero);
        expect((shown(), window.isVisible), (true, false));

        start(WindowedMpv());
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
      });
    });
  });

  group('when another mpv takes over', () {
    test('the app hears nothing, and the window is back at once', () {
      // The next one is there already, or has yet to start.
      for (final isThere in [true, false]) {
        run((async) {
          bringUp(async);
          win32.frames[42] = _elsewhere;
          if (!isThere) {
            window.detach(isSilent: true);
            async.elapse(const Duration(seconds: 1));
            expect(window.isVisible, false);
          }
          win32.frames[43] = _elsewhere;
          start(WindowedMpv(window: 43));
          expect(win32.calls, ['hide 42']);
          async.elapse(Duration.zero);
          expect(window.isVisible, true);
          expect(
            told(),
            containsAllInOrder([
              r'title=$>A film',
              _geometryElsewhere,
              'force-window=immediate',
            ]),
          );
          expect(heard, isEmpty);
        });
      }
    });

    test('a window that waits for its picture goes on waiting', () {
      run((async) {
        unawaited(window.place(frame: _frame));
        unawaited(window.comeWithPicture());
        async.elapse(Duration.zero);
        start(WindowedMpv());
        async.elapse(Duration.zero);
        final sets = told();
        expect(sets, contains(_geometry));
        expect(sets, isNot(contains('force-window=immediate')));
        mpv.picture();
        async.elapse(Duration.zero);
        expect(window.isVisible, true);
      });
    });

    test('a minimised one stays so, and takes the keyboard from nobody', () {
      run((async) {
        bringUp(async);
        unawaited(window.minimize());
        async.elapse(Duration.zero);
        start(WindowedMpv());
        mpv.client.properties['focused'] = false;
        async.elapse(Duration.zero);
        expect(told(), contains('window-minimized=true'));
        expect(window.isVisible, true);
        expect(win32.calls, isNot(contains('focus 42')));
      });
    });

    test('and that one is lost too, or none comes: then the app hears it', () {
      for (final (what, happens) in <(String, void Function(FakeAsync async))>[
        ('none comes', (_) => window.detach()),
        (
          'it goes before its window is up',
          (async) {
            start(WindowedMpv(isSlow: true));
            async.elapse(Duration.zero);
            window.detach();
          },
        ),
        (
          'it goes before it has told anything',
          (_) {
            start(WindowedMpv());
            window.detach();
          },
        ),
        (
          'it has no window to give',
          (_) {
            final next = WindowedMpv();
            next.client.errors['force-window'] = MpvError.propertyUnavailable;
            start(next);
          },
        ),
      ]) {
        run((async) {
          bringUp(async);
          window.detach(isSilent: true);
          async.elapse(Duration.zero);
          expect(heard, isEmpty, reason: what);
          happens(async);
          async.elapse(Duration.zero);
          expect(heard.whereType<WindowLost>(), hasLength(1), reason: what);
          expect(window.isVisible, false);
          window.detach();
          async.elapse(const Duration(minutes: 1));
          expect(heard.whereType<WindowLost>(), hasLength(1), reason: what);
        });
      }
    });

    test('but not once the app has hidden it meanwhile', () {
      run((async) {
        bringUp(async);
        window.detach(isSilent: true);
        unawaited(window.hide());
        async.elapse(Duration.zero);
        window.detach();
        async.elapse(Duration.zero);
        expect(heard, ['stop']);
      });
    });

    test('a hidden one stays hidden', () {
      run((async) {
        bringUp(async);
        takeAway(async);
        start(WindowedMpv());
        async.elapse(const Duration(minutes: 1));
        expect(window.isVisible, false);
        expect(mpv.client.requests, isEmpty);
      });
    });

    test('the one before is asked for nothing more', () {
      run((async) {
        final lost = mpv.client;
        final letGo = lost.hold('geometry');
        unawaited(show(frame: _frame));
        async.elapse(Duration.zero);
        final before = lost.requests.length;

        start(WindowedMpv());
        unawaited(window.show());
        letGo();
        async.elapse(Duration.zero);
        expect(lost.requests, hasLength(before));
        expect(window.isVisible, true);
      });
    });
  });

  group('dispose', () {
    test('nothing is heard after dispose, and everything ends', () {
      run((async) {
        bringUp(async);
        var isClosed = false;
        window.events.listen(null, onDone: () => isClosed = true);
        mpv.isSlow = true;
        unawaited(window.dispose());
        expect(win32.calls, ['hide 42']);
        mpv.client.emit(const MpvShutdown());
        async.elapse(Duration.zero);
        expect(heard, isEmpty);
        expect(isClosed, true);

        final late = [
          ended(show(frame: _frame, fullscreen: true)),
          ended(window.comeWithPicture()),
          ended(window.hide()),
          ended(window.setMaximized(true)),
          ended(window.setStayOnTop(true)),
          ended(window.focus()),
          ended(window.minimize()),
          ended(window.beginDrag()),
        ];
        async.elapse(Duration.zero);
        expect([for (final hasEnded in late) hasEnded()], everyElement(true));
        expect((window.isFullscreen, window.isMaximized), (false, false));
        expect(frame(async), null);
        expect(async.pendingTimers, isEmpty);

        // An mpv that was still starting.
        start(WindowedMpv());
        async.elapse(Duration.zero);
        expect(mpv.client.requests, isEmpty);
        expect(window.isVisible, false);
      });
    });

    test('nor does a clock run on after it', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async);
        unawaited(window.dispose());
        async.elapse(Duration.zero);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('it ends a hide that waits, and leaves the film to the engine', () {
      run((async) {
        bringUp(async);
        mpv.client.hold('force-window');
        final hidden = ended(window.hide());
        async.elapse(Duration.zero);
        unawaited(window.dispose());
        async.elapse(Duration.zero);
        expect(hidden(), true);
        expect(heard, isEmpty);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('and a show that waits', () {
      run((async) {
        mpv.isSlow = true;
        final shown = ended(window.show());
        async.elapse(Duration.zero);
        unawaited(window.dispose());
        async.elapse(Duration.zero);
        expect(shown(), true);
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  group('while it is up', () {
    test('isFullscreen says what mpv says, not what was asked for', () {
      run((async) {
        bringUp(async);
        final letGo = mpv.client.hold('fullscreen');
        final asked = ended(window.setFullscreen(true));
        async.elapse(Duration.zero);
        expect((window.isFullscreen, asked()), (false, false));
        expect(heard, isEmpty);

        letGo();
        async.elapse(Duration.zero);
        expect((window.isFullscreen, asked()), (true, true));
        expect(heard, [const WindowFullscreenChanged(true)]);
      });
    });

    test('the viewer\'s own way into full screen is told, and left alone', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async);
        async.elapse(const Duration(seconds: 1));
        told();
        mpv.client.change('fullscreen', true);
        async.elapse(const Duration(minutes: 1));
        expect(window.isFullscreen, true);
        expect(heard, [const WindowFullscreenChanged(true)]);
        expect(told(), isEmpty);
      });
    });

    test('a full screen change by the viewer at the same moment as one by the '
        'app', () {
      run((async) {
        bringUp(async);
        final letGo = mpv.client.hold('fullscreen');
        unawaited(window.setFullscreen(true));
        async.elapse(Duration.zero);
        // The viewer goes in and out again before mpv gets round to the app.
        mpv.client.change('fullscreen', true);
        async.elapse(Duration.zero);
        mpv.client.change('fullscreen', false);
        async.elapse(Duration.zero);
        expect(window.isFullscreen, false);

        letGo();
        async.elapse(const Duration(minutes: 1));
        expect(window.isFullscreen, true);
        expect(told(), ['fullscreen=true'], reason: 'asked for once');

        // And the viewer has the last word again.
        mpv.client.change('fullscreen', false);
        async.elapse(const Duration(minutes: 1));
        expect(window.isFullscreen, false);
        expect(told(), isEmpty);
        expect(heard, [
          const WindowFullscreenChanged(true),
          const WindowFullscreenChanged(false),
          const WindowFullscreenChanged(true),
          const WindowFullscreenChanged(false),
        ]);
      });
    });

    test(
      'one the app asked for while mpv was busy isn\'t forgotten over it',
      () {
        run((async) {
          bringUp(async);
          final letGo = mpv.client.hold('title');
          unawaited(window.place(fullscreen: true, title: 'The next film'));
          async.elapse(Duration.zero);
          mpv.client.change('fullscreen', true);
          async.elapse(Duration.zero);
          mpv.client.change('fullscreen', false);
          async.elapse(Duration.zero);

          letGo();
          async.elapse(Duration.zero);
          expect(told(), [r'title=$>The next film', 'fullscreen=true']);
          expect(window.isFullscreen, true);
        });
      },
    );

    test('of quick changes mpv gets the last', () {
      run((async) {
        bringUp(async);
        final letGo = mpv.client.hold('fullscreen');
        final asked = [
          ended(window.setFullscreen(true)),
          ended(window.setFullscreen(false)),
          ended(window.setFullscreen(true)),
          ended(window.setFullscreen(false)),
        ];
        async.elapse(Duration.zero);
        letGo();
        async.elapse(Duration.zero);
        expect(told(), ['fullscreen=true', 'fullscreen=false']);
        expect(window.isFullscreen, false);
        expect([for (final hasEnded in asked) hasEnded()], everyElement(true));
      });
    });

    test(
      'maximising and minimising go to mpv, and what it says comes back',
      () {
        run((async) {
          bringUp(async);
          unawaited(window.setMaximized(true));
          async.elapse(Duration.zero);
          expect(told(), ['window-maximized=true']);
          expect(window.isMaximized, true);
          expect(heard, [const WindowMaximizedChanged(true)]);

          // The viewer makes it smaller with the keyboard.
          mpv.client.change('window-maximized', false);
          async.elapse(Duration.zero);
          expect(window.isMaximized, false);
          expect(heard.last, const WindowMaximizedChanged(false));

          unawaited(window.minimize());
          async.elapse(Duration.zero);
          expect(told(), ['window-minimized=true']);
          expect(window.isVisible, true);
          final shown = ended(window.show());
          async.elapse(Duration.zero);
          expect(shown(), true);
          expect(told(), isEmpty, reason: 'only focus brings it back');

          // Brought back from the taskbar, it can be minimised once more.
          mpv.client.change('window-minimized', false);
          async.elapse(Duration.zero);
          unawaited(window.minimize());
          async.elapse(Duration.zero);
          expect(told(), ['window-minimized=true']);
        });
      },
    );

    test('stay on top maps to ontop', () {
      run((async) {
        unawaited(window.setStayOnTop(true));
        bringUp(async);
        expect(mpv.client.properties['ontop'], true);
        unawaited(window.setStayOnTop(false));
        async.elapse(Duration.zero);
        expect(told(), ['ontop=false']);
        unawaited(window.setStayOnTop(true));
        async.elapse(Duration.zero);
        told();

        window.detach();
        start(WindowedMpv());
        expect(toldForNext(async), contains('ontop=true'));
      });
    });

    test('beginDrag hands the pointer to mpv', () {
      run((async) {
        bringUp(async);
        // mpv lets the button go by itself then. The controls would take that
        // for a click if they hadn't let go before.
        letGoOfButton = () {
          expect(mpv.client.commands, isEmpty);
          heard.add('let go');
        };
        // Even while mpv takes its time with something else.
        mpv.client
          ..hold('title')
          ..hold('begin-vo-dragging');
        unawaited(window.place(title: 'Another'));
        final dragged = ended(window.beginDrag());
        expect(mpv.client.commands, [
          ['begin-vo-dragging'],
        ]);
        expect(heard, ['let go']);
        async.elapse(Duration.zero);
        expect(dragged(), true, reason: 'there is nothing to wait for');
      });
    });

    test('the close button reaches Dart and mpv keeps running', () {
      run((async) {
        bringUp(async);
        window.reportCloseRequest();
        async.elapse(Duration.zero);
        expect(heard, [const WindowCloseRequested()]);
        expect(window.isVisible, true);
        expect(told(), isEmpty);

        // On its way out it may still be there for a second click.
        heard.clear();
        mpv.client.hold('force-window');
        unawaited(window.hide());
        async.elapse(Duration.zero);
        window.reportCloseRequest();
        async.elapse(const Duration(seconds: 6));
        expect(heard, ['stop']);
      });
    });
  });

  group('the keyboard', () {
    test('a new window that didn\'t get it asks for it', () {
      run((async) {
        mpv.client.properties['focused'] = false;
        unawaited(window.show());
        async.elapse(Duration.zero);
        expect(win32.calls.last, 'focus 42');

        // And so does the one after it.
        takeAway(async);
        unawaited(window.show());
        async.elapse(Duration.zero);
        expect(win32.calls.last, 'focus 42');
      });
      run((async) {
        mpv.client.properties['focused'] = true;
        unawaited(window.show());
        async.elapse(Duration.zero);
        expect(win32.calls, isNot(contains('focus 42')));
      });
    });

    test('on Windows a minimised window comes back and to the front', () {
      run((async) {
        bringUp(async);
        unawaited(window.focus());
        async.elapse(Duration.zero);
        expect(told(), isEmpty);
        expect(win32.calls, ['focus 42']);

        unawaited(window.minimize());
        async.elapse(Duration.zero);
        told();
        win32.calls.clear();
        final letGo = mpv.client.hold('window-minimized');
        final focused = ended(window.focus());
        async.elapse(Duration.zero);
        expect(win32.calls, isEmpty);
        letGo();
        async.elapse(Duration.zero);
        expect(told(), ['window-minimized=false']);
        expect(focused(), true);
        expect(win32.calls, ['focus 42']);
      });
    });

    test('also when it was the viewer who minimised it', () {
      run((async) {
        bringUp(async);
        mpv.client.change('window-minimized', true);
        async.elapse(Duration.zero);
        final before = mpv.client.requests.length;
        unawaited(window.focus());
        async.elapse(Duration.zero);
        // The question in between is for the window's own thread: it is through
        // with the first once it answers.
        expect(mpv.client.requests.skip(before), [
          'set window-minimized',
          'get focused',
        ]);
        expect(told(), ['window-minimized=false']);
        expect(win32.calls, ['focus 42']);
      });
    });

    test('on X11 mpv asks for it along with an empty geometry', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async);
        async.elapse(const Duration(seconds: 1));
        told();
        final before = mpv.client.requests.length;
        final focused = ended(window.focus());
        async.elapse(Duration.zero);
        // Without the question the window's thread may see only the last word.
        expect(mpv.client.requests.skip(before), [
          'set focus-on',
          'set geometry',
          'get focused',
          'set focus-on',
        ]);
        expect(told(), ['focus-on=all', 'geometry=', 'focus-on=open']);
        expect(focused(), true);

        unawaited(window.minimize());
        async.elapse(Duration.zero);
        told();
        unawaited(window.focus());
        async.elapse(Duration.zero);
        expect(told(), ['window-minimized=false']);
      });
    });

    // A geometry would end the maximised state.
    test('and a maximised one by going down and up again', () {
      run(system: MpvWindowSystem.x11, (async) {
        bringUp(async, maximized: true);
        final before = mpv.client.requests.length;
        unawaited(window.focus());
        async.elapse(Duration.zero);
        // Without the question in between mpv would see no change at all.
        expect(mpv.client.requests.skip(before), [
          'set window-minimized',
          'get focused',
          'set window-minimized',
        ]);
        expect(told(), ['window-minimized=true', 'window-minimized=false']);
      });
    });

    test('Wayland gives it to nobody who asks', () {
      run(system: MpvWindowSystem.wayland, (async) {
        bringUp(async);
        mpv.client.change('window-minimized', true);
        async.elapse(Duration.zero);
        final focused = ended(window.focus());
        async.elapse(Duration.zero);
        expect(told(), isEmpty);
        expect(focused(), true);
      });
    });
  });

  test('a wait can be ended, and the window comes all the same', () {
    run((async) {
      mpv.isSlow = true;
      final shown = ended(show(frame: _frame));
      async.elapse(const Duration(seconds: 1));
      expect(shown(), false);

      // An open ends it, which wants the window as well, however long it takes.
      window.endWaits();
      unawaited(window.comeWithPicture());
      async.elapse(Duration.zero);
      expect((shown(), window.isVisible), (true, false));
      async.elapse(const Duration(minutes: 1));
      mpv.open();
      async.elapse(Duration.zero);
      expect(window.isVisible, true);
    });
  });

  test('a window that is on its way can be called off', () {
    run((async) {
      mpv.isSlow = true;
      final shown = ended(show(frame: _frame));
      async.elapse(Duration.zero);
      window.callOff();
      async.elapse(Duration.zero);
      expect(shown(), true);
      expect(told().last, 'force-window=no');
      // It was too late to stop it.
      mpv.open();
      async.elapse(Duration.zero);
      expect(window.isVisible, false);
      expect(win32.calls.last, 'hide 42');
      mpv.close();
      async.elapse(Duration.zero);
      expect(heard, isEmpty);

      // The next film brings it up where it should be.
      unawaited(window.comeWithPicture());
      async.elapse(Duration.zero);
      expect(told(), contains(_geometry));
      mpv.picture();
      async.elapse(Duration.zero);
      expect(window.isVisible, true);
    });
  });

  test('one that is up, or that waits for its picture, is not', () {
    run((async) {
      unawaited(window.comeWithPicture());
      window.callOff();
      async.elapse(Duration.zero);
      mpv.picture();
      async.elapse(Duration.zero);
      expect(window.isVisible, true);
      window.callOff();
      async.elapse(Duration.zero);
      expect(window.isVisible, true);
      expect(heard, isEmpty);

      // Nor is one that another mpv is to bring back.
      window
        ..detach(isSilent: true)
        ..callOff();
      start(WindowedMpv());
      async.elapse(Duration.zero);
      expect(window.isVisible, true);
    });
  });

  test('hasTitleBar says whether the app has to draw one', () {
    for (final (system, titleBar, border, expected) in [
      (MpvWindowSystem.windows, MpvTitleBar.none, null, false),
      (MpvWindowSystem.windows, MpvTitleBar.system, null, true),
      // A window without one can't be resized there.
      (MpvWindowSystem.x11, MpvTitleBar.none, null, true),
      (MpvWindowSystem.x11, MpvTitleBar.system, null, true),
      (MpvWindowSystem.wayland, MpvTitleBar.none, null, false),
      (MpvWindowSystem.wayland, MpvTitleBar.system, null, true),
      // GNOME draws none, whatever the app would like.
      (MpvWindowSystem.wayland, MpvTitleBar.system, false, false),
      (MpvWindowSystem.wayland, MpvTitleBar.system, true, true),
    ]) {
      run(system: system, titleBar: titleBar, (async) {
        if (border != null) mpv.client.change('border', border);
        async.elapse(Duration.zero);
        expect(
          window.hasTitleBar,
          expected,
          reason: '$system, $titleBar, mpv says $border',
        );
      });
    }
  });
}
