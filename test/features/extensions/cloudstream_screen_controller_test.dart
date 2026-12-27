// The state of the frame round one CloudStream screen, and its ways out (plan
// 6D-R10, `CloudStreamScreenController`): × asks the whole screen to close and
// waits, "Force close" ends it whether the engine answers or not, and Back is
// the plugin's own Back while there is something for it to go back to, and the
// frame's button otherwise. In the full screen, where a page may keep every key
// but Back, two Backs are always enough. No widget is built here: the frame that
// calls it is the kit's, and `cloudstream_screen_test.dart` tests the two
// together.
import 'package:fake_async/fake_async.dart' show FakeAsync, fakeAsync;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        CloudStreamUiSession,
        CloudStreamUiWindow,
        ExtensionFailed,
        ExtensionTimedOut;
import 'package:skystream/features/extensions/application/cloudstream_screen_controller.dart';
import 'package:skystream/features/extensions/application/cloudstream_screen_state.dart';

import 'support/cloudstream_ui_fakes.dart';

const _plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Verse');

/// One screen's frame, in fake time.
final class _Frame {
  _Frame(this._time, List<Map<String, Object?>> windows) {
    session = CloudStreamUiSession.test(
      api,
      plugin: _plugin,
      name: 'Made-up Films',
      windows: [for (final json in windows) CloudStreamUiWindow.fromJson(json)],
    );
    _container.listen(
      cloudStreamScreenControllerProvider(session),
      (_, next) => _states.add(next),
    );
  }

  final FakeAsync _time;
  final FakeUiApi api = FakeUiApi();
  final ProviderContainer _container = ProviderContainer();
  final List<CloudStreamScreenState> _states = [];
  late final CloudStreamUiSession session;

  CloudStreamScreenController get _controller =>
      _container.read(cloudStreamScreenControllerProvider(session).notifier);

  CloudStreamScreenState get state =>
      _container.read(cloudStreamScreenControllerProvider(session));

  /// What reached the engine.
  List<String> get sent => api.sent;

  void close() => _then(_controller.close);
  void force() => _then(_controller.force);

  /// Whether the frame has the whole screen: on a TV every window has it, and
  /// elsewhere those that ask for it.
  bool onTv = false;

  /// Whether the person uses keys, or else a finger, which reaches ×.
  bool byKeys = true;

  /// Whether the Back went to a window.
  bool back() => _then(
    () => _controller.back(
      fullScreen: onTv || session.windows.any((window) => window.fullScreen),
      byKeys: byKeys,
    ),
  );

  T _then<T>(T Function() what) {
    final result = what();
    _time.flushMicrotasks();
    return result;
  }

  void shows(List<Map<String, Object?>> windows) =>
      _then(() => session.receive(uiEvent(1, windows)));

  void waits(Duration time) => _time.elapse(time);

  void _dispose() {
    _container.dispose();
    session.dispose();
  }
}

/// Runs [body] on the frame of a screen that shows [windows], in fake time, and
/// sees to it that the frame leaves no clock behind.
void _frame(
  String name,
  List<Map<String, Object?>> windows,
  void Function(_Frame frame) body,
) => test(
  name,
  () => fakeAsync((time) {
    final frame = _Frame(time, windows);
    body(frame);
    frame._dispose();
    time.elapse(Duration.zero);
    expect(time.pendingTimers, isEmpty, reason: 'no clock outlives the frame');
  }),
);

Map<String, Object?> _window(String id, int node, {bool full = false}) =>
    windowJson(id, textNode(node, id), fullScreen: full);

const _second = Duration(seconds: 1);

void main() {
  final page = _window('page', 1, full: true);
  final question = _window('quit?', 9);

  group('× and "Force close"', () {
    _frame(
      '× asks the whole screen to close, once, and it stays until it has '
      'ended',
      [_window('w1', 1), _window('w2', 2)],
      (frame) {
        expect((frame.state.closing, frame.state.ended), (false, false));
        frame.close();
        expect(frame.sent, ['closeUi false']);
        expect((frame.state.closing, frame.state.ended), (true, false));
        expect(frame.state.windows, hasLength(2));
        frame.close();
        expect(frame.sent, ['closeUi false'], reason: 'asked once');
        frame.session.receive(uiClosed(1));
        expect((frame.state.closing, frame.state.ended), (false, true));
        expect(frame.state.windows, isEmpty);
        frame
          ..close()
          ..force();
        expect(frame.back(), isTrue, reason: 'there is nothing left to press');
        expect(frame.sent, ['closeUi false']);
      },
    );

    _frame(
      '"Force close" ends it at once though the engine is silent',
      [_window('w1', 1)],
      (frame) {
        frame.api.holdCloses = true;
        frame.close();
        frame.waits(const Duration(seconds: 30));
        expect(frame.state.ended, isFalse, reason: 'nothing ends it by itself');
        frame.force();
        expect((frame.state.closing, frame.state.ended), (false, true));
        expect(frame.session.closedReason, 'forced');
        expect(frame.sent, ['closeUi false', 'closeUi true']);
        frame.api.releaseCloses();
      },
    );

    _frame(
      'a question that × raises keeps the screen, and the next Back or × is '
      'its yes',
      [_window('w1', 1)],
      (frame) {
        frame.close();
        expect(frame.state.closing, isTrue);
        frame.shows([_window('w1', 1), question]);
        expect(frame.state.closing, isFalse);
        expect(frame.back(), isFalse, reason: 'it is the button');
        expect(frame.sent, ['closeUi false']);
        frame.close();
        expect(frame.sent, ['closeUi false', 'closeUi false']);
        expect(frame.state.closing, isTrue);
      },
    );

    _frame('after a no to it, × asks again', [_window('w1', 1)], (frame) {
      frame
        ..close()
        ..shows([_window('w1', 1), question])
        ..session.act(9, 'click').ignore()
        ..shows([_window('w1', 1)]);
      expect(frame.state.closing, isFalse);
      expect(frame.back(), isFalse, reason: 'one window: the button');
      frame
        ..close()
        ..shows([_window('w1', 1), _window('again?', 10)]);
      expect(frame.sent, ['closeUi false', '9 click null', 'closeUi false']);
      expect(frame.state.closing, isFalse);
    });

    _frame(
      '× waits for no action that the plugin still holds',
      [_window('w1', 1)],
      (frame) {
        frame.api.holdActions = true;
        frame.session.act(1, 'click').ignore();
        frame.close();
        expect(frame.sent, ['1 click null', 'closeUi false']);
        frame.api.releaseActions();
      },
    );

    _frame(
      'a plugin that dies on its way out has ended, and nothing is forced '
      'after',
      [_window('w1', 1, full: true)],
      (frame) {
        frame.api.holdCloses = true;
        frame
          ..back()
          ..back()
          ..close()
          ..waits(_second);
        frame.session.receive({
          'event': 'uiClosed',
          'session': 1,
          'reason': 'crashed',
          'error': 'java.lang.IllegalStateException: made up',
        });
        expect((frame.state.closing, frame.state.ended), (false, true));
        frame.waits(const Duration(seconds: 10));
        expect(frame.session.closedReason, 'crashed');
        expect(frame.sent, ['1 close null', '1 close null', 'closeUi false']);
        frame.api.releaseCloses();
      },
    );
  });

  group('Back in a sheet, a dialog or a panel', () {
    _frame('one window: it is the button', [_window('w1', 1)], (frame) {
      expect(frame.back(), isFalse);
      expect(frame.sent, isEmpty, reason: 'the button does it');
    });

    _frame('no window yet: it is the button', [], (frame) {
      expect(frame.back(), isFalse);
      expect(frame.sent, isEmpty);
    });

    _frame(
      'several: it closes the top one, then the next is the button',
      [_window('w1', 1), _window('w2', 2)],
      (frame) {
        expect(frame.back(), isTrue);
        expect(frame.sent, ['2 close null']);
        expect(frame.state.closing, isFalse);
        frame.shows([_window('w1', 1)]);
        expect(frame.back(), isFalse);
        expect(frame.sent, ['2 close null']);
      },
    );

    _frame(
      'several, and the top one ignores it: a second Back within three '
      'seconds is the button',
      [_window('w1', 1), _window('w2', 2)],
      (frame) {
        expect(frame.back(), isTrue);
        frame.waits(const Duration(milliseconds: 2900));
        expect(frame.back(), isFalse);
        expect(frame.sent, ['2 close null']);
      },
    );

    _frame(
      'several, and the second Back comes later: it asks again',
      [_window('w1', 1), _window('w2', 2)],
      (frame) {
        expect(frame.back(), isTrue);
        frame.waits(const Duration(seconds: 4));
        expect(frame.back(), isTrue);
        expect(frame.sent, ['2 close null', '2 close null']);
        frame.waits(const Duration(seconds: 10));
        expect(
          frame.state.ended,
          isFalse,
          reason: 'only a full screen is forced',
        );
      },
    );

    _frame(
      'a question that Back raised is not sent away by the next one',
      [_window('w1', 1), _window('w2', 2)],
      (frame) {
        expect(frame.back(), isTrue);
        frame.shows([_window('w1', 1), _window('w2', 2), question]);
        expect(frame.back(), isFalse, reason: 'the button: it means it');
        expect(frame.sent, ['2 close null']);
      },
    );

    _frame(
      'once asked to close, it is the button',
      [_window('w1', 1), _window('w2', 2)],
      (frame) {
        frame.close();
        expect(frame.back(), isFalse);
        expect(frame.sent, ['closeUi false']);
      },
    );
  });

  group('Back in a page inside the page', () {
    /// One window, its page [steps] Backs further on than at first.
    Map<String, Object?> inside({required bool takes, int steps = 0}) => {
      ..._window('w1', 1),
      if (takes) 'takesBack': true,
      if (steps > 0) 'stepsBack': steps,
    };

    for (final onTv in [false, true]) {
      _frame(
        'each goes to the page before, however quick, and from the first page '
        'it is the button: ${onTv ? 'a TV' : 'a sheet'}',
        [inside(takes: true)],
        (frame) {
          frame.onTv = onTv;
          for (var step = 1; step <= 3; step++) {
            expect(frame.back(), isTrue);
            frame
              ..waits(const Duration(milliseconds: 100))
              ..shows([inside(takes: step < 3, steps: step)]);
          }
          expect(frame.sent, List.filled(3, '1 close null'));
          frame.waits(const Duration(seconds: 10));
          expect(frame.state.ended, isFalse);
          expect(frame.back(), isFalse);
          expect(frame.sent, hasLength(3), reason: 'the button does it');
        },
      );
    }

    _frame(
      'in a sheet the next Back may come before the page has said a word',
      [inside(takes: true)],
      (frame) {
        expect([frame.back(), frame.back()], [isTrue, isTrue]);
        frame
          ..shows([inside(takes: false, steps: 2)])
          ..waits(const Duration(seconds: 10));
        expect(frame.state.ended, isFalse);
        expect(frame.back(), isFalse);
      },
    );

    _frame(
      'in a sheet a dialog with a key listener hears its last Back too, which '
      'closes it',
      [inside(takes: true)],
      (frame) {
        expect(frame.back(), isTrue);
        frame
          ..waits(_second)
          ..shows([inside(takes: true, steps: 1)]);
        expect(frame.back(), isTrue);
        frame.shows([]);
        expect(frame.sent, List.filled(2, '1 close null'));
      },
    );

    _frame(
      'in a sheet one that leaves Back alone and stays is the button\'s at the '
      'next',
      [inside(takes: true)],
      (frame) {
        expect(frame.back(), isTrue);
        frame
          ..waits(const Duration(milliseconds: 300))
          ..shows([inside(takes: false)]);
        expect(frame.back(), isFalse);
      },
    );

    _frame(
      'one that takes every Back and does nothing by it keeps a sheet until '
      '×, which closes from there too',
      [inside(takes: true)],
      (frame) {
        for (var i = 0; i < 3; i++) {
          expect(frame.back(), isTrue);
          frame.waits(_second);
        }
        frame.waits(const Duration(seconds: 10));
        expect(frame.state.ended, isFalse);
        frame.close();
        expect(frame.sent.last, 'closeUi false');
        expect(frame.back(), isFalse, reason: 'the button, from then on');
      },
    );

    _frame(
      'on a TV two Backs leave such a one, for × may be out of reach',
      [inside(takes: true)],
      (frame) {
        frame.onTv = true;
        expect([frame.back(), frame.back()], [isTrue, isTrue]);
        frame.waits(cloudStreamPatience);
        expect(frame.state.ended, isTrue);
      },
    );
  });

  group(
    'Back in the full screen: twice is enough, whatever the plugin does',
    () {
      _frame('a page that goes back a step by it is left alone', [page], (
        frame,
      ) {
        expect(frame.back(), isTrue);
        expect(frame.sent, ['1 close null'], reason: "the page's own Back");
        frame.waits(const Duration(seconds: 10));
        expect(frame.state.ended, isFalse);
        expect(frame.back(), isTrue);
        frame.waits(const Duration(seconds: 10));
        expect(frame.state.ended, isFalse, reason: 'the two were far apart');
        expect(frame.sent, ['1 close null', '1 close null']);
      });

      _frame(
        'a page that each of two quick Backs takes a step back is left alone, '
        'though it says so only after the second',
        [page],
        (frame) {
          expect(frame.back(), isTrue);
          frame.waits(const Duration(milliseconds: 400));
          expect(frame.back(), isTrue);
          frame
            ..shows([
              {...page, 'stepsBack': 1},
            ])
            ..waits(const Duration(seconds: 10));
          expect(frame.state.ended, isFalse);
          expect(frame.sent, ['1 close null', '1 close null']);
        },
      );

      _frame(
        'a page that goes on again by itself holds nobody: a Back that is no '
        'step counts as before',
        [page],
        (frame) {
          expect(frame.back(), isTrue);
          frame.shows([
            {...page, 'stepsBack': 1},
          ]);
          expect(frame.back(), isTrue);
          frame.waits(_second);
          expect(frame.back(), isTrue);
          frame.waits(const Duration(seconds: 2));
          expect(frame.state.ended, isFalse);
          frame.waits(const Duration(seconds: 2));
          expect(frame.state.ended, isTrue);
        },
      );

      _frame(
        'with a question: the second Back is a yes, and × closes it',
        [page],
        (frame) {
          expect(frame.back(), isTrue);
          frame.shows([page, question]);
          frame.waits(_second);
          expect(
            frame.back(),
            isFalse,
            reason: 'the button asks it all to close',
          );
          frame.close();
          expect(frame.sent, ['1 close null', 'closeUi false']);
          frame.session.receive(uiClosed(1));
          expect(frame.state.ended, isTrue);
          expect(frame.session.closedReason, 'closed', reason: 'by itself');
        },
      );

      _frame(
        'with a question, and a plugin that then hangs: it is ended three '
        'seconds after the yes',
        [page],
        (frame) {
          frame.api.holdCloses = true;
          frame.back();
          frame.shows([page, question]);
          frame.back();
          frame.close();
          frame.waits(const Duration(milliseconds: 2900));
          expect(frame.state.ended, isFalse);
          frame.waits(const Duration(milliseconds: 200));
          expect(frame.state.ended, isTrue);
          expect(frame.session.closedReason, 'forced');
          frame.api.releaseCloses();
        },
      );

      _frame('a question is one however long the person reads it', [page], (
        frame,
      ) {
        frame.back();
        frame.shows([page, question]);
        frame.waits(const Duration(minutes: 1));
        expect(frame.state.ended, isFalse);
        expect(frame.back(), isFalse);
      });

      _frame(
        'without a question: a page that swallows Back is ended three '
        'seconds after the second',
        [page],
        (frame) {
          expect(frame.back(), isTrue);
          frame.waits(_second);
          expect(frame.back(), isTrue, reason: 'it is asked once more');
          expect(frame.sent, ['1 close null', '1 close null']);
          frame.waits(const Duration(milliseconds: 2900));
          expect(
            frame.state.ended,
            isFalse,
            reason: 'it has its three seconds',
          );
          frame.waits(const Duration(milliseconds: 200));
          expect(frame.state.ended, isTrue);
          expect(frame.session.closedReason, 'forced');
        },
      );

      _frame(
        'by touch no Back forces anything, for × is a finger away: who goes '
        'two steps back in a page keeps it',
        [page],
        (frame) {
          frame.byKeys = false;
          for (var i = 0; i < 4; i++) {
            expect(frame.back(), isTrue, reason: 'the page hears each');
            frame.waits(const Duration(milliseconds: 300));
          }
          expect(frame.sent, List.filled(4, '1 close null'));
          frame.waits(const Duration(minutes: 1));
          expect(frame.state.ended, isFalse);
        },
      );

      _frame(
        'by touch, with a page that hangs: × and the way out it gives, and '
        'Back is that button from then on',
        [page],
        (frame) {
          frame
            ..byKeys = false
            ..api.holdCloses = true
            ..back()
            ..close();
          expect(frame.back(), isFalse);
          expect(frame.back(), isFalse);
          frame.waits(const Duration(minutes: 1));
          expect(frame.state.ended, isFalse, reason: 'the button does it');
          frame.force();
          expect(frame.session.closedReason, 'forced');
          frame.api.releaseCloses();
        },
      );

      _frame(
        'a plugin that never answers the first Back is ended all the same',
        [page],
        (frame) {
          frame.api.holdActions = true;
          frame.back();
          frame.back();
          frame.waits(cloudStreamPatience);
          expect(frame.state.ended, isTrue);
          expect(frame.sent, ['1 close null', 'closeUi true']);
          frame.api.releaseActions();
        },
      );

      _frame('more Backs put nothing off', [page], (frame) {
        frame
          ..back()
          ..back();
        for (var i = 0; i < 5; i++) {
          frame
            ..waits(const Duration(milliseconds: 500))
            ..back();
        }
        frame.waits(const Duration(milliseconds: 600));
        expect(frame.state.ended, isTrue);
      });

      _frame(
        'with one that was there before: Back closes that one first, and the '
        'page needs its own two',
        [page, question],
        (frame) {
          expect(frame.back(), isTrue);
          expect(frame.sent, ['9 close null']);
          frame.shows([page]);
          expect(frame.back(), isTrue, reason: 'the first one for the page');
          frame.waits(const Duration(seconds: 10));
          expect(frame.state.ended, isFalse);
          frame
            ..back()
            ..back()
            ..waits(cloudStreamPatience);
          expect(frame.state.ended, isTrue);
        },
      );

      _frame(
        'with one that was there before and stays: two Backs end it all',
        [page, question],
        (frame) {
          expect(frame.back(), isTrue);
          expect(frame.back(), isTrue);
          expect(frame.sent, ['9 close null', '9 close null']);
          frame.waits(cloudStreamPatience);
          expect(frame.state.ended, isTrue);
        },
      );

      _frame(
        'a question that only the second Back raised is an answer: nothing '
        'is forced',
        [page],
        (frame) {
          frame
            ..back()
            ..back()
            ..waits(_second)
            ..shows([page, question])
            ..waits(const Duration(seconds: 10));
          expect(frame.state.ended, isFalse);
          expect(frame.back(), isFalse);
        },
      );

      _frame(
        'the window that two Backs went to is gone: the rest stays',
        [page, question],
        (frame) {
          frame
            ..back()
            ..back()
            ..waits(_second)
            ..shows([page])
            ..waits(const Duration(seconds: 10));
          expect(frame.state.ended, isFalse);
        },
      );

      _frame(
        'a new page after Back is no question once the person used it',
        [page],
        (frame) {
          frame.back();
          frame.waits(const Duration(seconds: 4));
          frame.shows([page, _window('next', 5, full: true)]);
          expect(frame.back(), isTrue, reason: 'it came long after the Back');
          expect(frame.sent, ['1 close null', '5 close null']);
        },
      );
    },
  );

  group(
    'Back on a TV, where a window that asks for nothing is full screen too',
    () {
      _frame(
        'one window: it is the button, and the second Back ends one that '
        'hangs',
        [_window('w1', 1)],
        (frame) {
          frame.onTv = true;
          frame.api.holdCloses = true;
          expect(frame.back(), isFalse);
          frame.close();
          frame.waits(_second);
          expect(frame.back(), isFalse);
          expect(frame.sent, ['closeUi false'], reason: 'asked once');
          frame.waits(const Duration(milliseconds: 2900));
          expect(frame.state.ended, isFalse);
          frame.waits(const Duration(milliseconds: 200));
          expect(frame.state.ended, isTrue);
          frame.api.releaseCloses();
        },
      );

      _frame('one Back forces nothing', [_window('w1', 1)], (frame) {
        frame.onTv = true;
        frame.api.holdCloses = true;
        frame.back();
        frame.close();
        frame.waits(const Duration(minutes: 1));
        expect(
          frame.state.ended,
          isFalse,
          reason: '"Force close" stands there',
        );
        frame.api.releaseCloses();
      });

      _frame('no window ever comes: twice is enough', [], (frame) {
        frame.onTv = true;
        frame.api.holdCloses = true;
        expect(frame.back(), isFalse);
        frame.close();
        expect(frame.back(), isFalse);
        frame.waits(cloudStreamPatience);
        expect(frame.state.ended, isTrue);
        frame.api.releaseCloses();
      });

      _frame(
        'several, and the top one swallows Back: twice is enough',
        [_window('w1', 1), _window('w2', 2)],
        (frame) {
          frame.onTv = true;
          expect(frame.back(), isTrue);
          expect(frame.back(), isTrue);
          frame.waits(cloudStreamPatience);
          expect(frame.state.ended, isTrue);
        },
      );
    },
  );

  group('what went wrong', () {
    _frame(
      "the plugin's own words, redacted, until an action succeeds",
      [_window('w1', 1)],
      (frame) {
        expect((frame.state.fault, frame.state.words), (null, null));
        frame.api.failing = const ExtensionFailed(
          _plugin,
          'GET https://site.test/a?token=supersecret was refused\n'
          '    at load (plugin.js:1:2)',
        );
        frame._then(() => frame.session.act(1, 'click').ignore());
        expect(frame.state.fault?.code, CatalogFaultCode.unexpected);
        expect(frame.state.words, endsWith('was refused'), reason: 'no trace');
        expect(frame.state.words, isNot(contains('supersecret')));
        expect(
          frame._states.map((state) => '$state'),
          everyElement(isNot(contains('refused'))),
          reason: 'a log gets their shape alone',
        );
        frame.api.failing = null;
        frame._then(() => frame.session.act(1, 'click').ignore());
        expect((frame.state.fault, frame.state.words), (null, null));
      },
    );

    _frame(
      "the app's own reason comes as a fault, with no words",
      [_window('w1', 1)],
      (frame) {
        frame.api.failing = const ExtensionTimedOut(_plugin, _second);
        frame._then(() => frame.session.act(1, 'click').ignore());
        expect(frame.state.fault?.code, CatalogFaultCode.timeout);
        expect(frame.state.words, isNull);
        frame.api.failing = const ExtensionFailed(
          _plugin,
          'the engine could not be asked',
          isOurs: true,
        );
        frame._then(() => frame.session.act(1, 'click').ignore());
        expect(frame.state.fault?.code, CatalogFaultCode.unexpected);
        expect(frame.state.words, isNull);
      },
    );
  });
}
