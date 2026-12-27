// Esc leaves the app's full screen on a computer, and only where nothing is left to
// go back: with nothing open, at a tab's root, no text to clear (the owner, 29
// December 2026). Until then a press closes one thing, as ever. Not where Full
// screen mode is on, and not for the Back of a phone that steers the computer, which
// presses Esc too, nor for the other two ways back.
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/services.dart'
    show
        LogicalKeyboardKey,
        MethodCall,
        MethodChannel,
        PlatformException,
        TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show showDialog;
import 'package:nightfall/nightfall.dart' show NfPosterCard;
import 'package:sky_data/sky_data.dart' show BookmarkStore;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:skystream/features/remote/data/key_presser.dart';
import 'package:skystream/features/search/presentation/search_panel.dart'
    show SearchPanel;
import 'package:talker/talker.dart' as talker_api show LogLevel;
import 'package:window_manager/window_manager.dart'
    show kWindowEventLeaveFullScreen;

import '../../features/extensions/support/extension_page_fakes.dart'
    show pageOverrides;
import '../../features/extensions/support/hub_showcase.dart' show showcase;
import '../../features/search/support/held_screen.dart' show madeUpProviders;
import '../../features/search/support/held_search.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../../support/test_logging.dart';

const _window = MethodChannel('window_manager');
var _isFullScreen = true;

const _computers = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
  TargetPlatform.macOS,
});
final _onWindows = TargetPlatformVariant.only(TargetPlatform.windows);

/// The app at [location], in a window that is in full screen.
Future<RouterHarness> _open(
  WidgetTester tester,
  String location, {
  List<Override> overrides = const [],
}) async {
  final app = await pumpRouterApp(
    tester,
    preset: FormFactorPreset.desktop,
    location: location,
    overrides: overrides,
  );
  final messenger = tester.binding.defaultBinaryMessenger;
  // The harness puts it back.
  messenger.setMockMethodCallHandler(_window, (call) async {
    switch (call.method) {
      case 'isFullScreen':
        return _isFullScreen;
      case 'setFullScreen':
        _isFullScreen =
            (call.arguments as Map<Object?, Object?>)['isFullScreen']! as bool;
        if (defaultTargetPlatform == TargetPlatform.macOS) {
          // A Mac's window says when it is through, and is waited for.
          unawaited(
            messenger.handlePlatformMessage(
              _window.name,
              _window.codec.encodeMethodCall(
                const MethodCall('onEvent', <String, Object?>{
                  'eventName': kWindowEventLeaveFullScreen,
                }),
              ),
              (_) {},
            ),
          );
        }
    }
    return call.method.startsWith('is') ? false : null;
  });
  await tester.pumpAndSettle();
  return app;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  // The strip's look at the window comes 150 ms after a change of it.
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _esc(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await _settle(tester);
}

String _wordsIn(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).controller.text;

final class _NoBookmarks extends Fake implements BookmarkStore {}

/// One search of before, so that the panel has a row over the results.
final class _OneRecent extends SearchHistory {
  @override
  Stream<List<String>> build() => Stream.value(const ['dune meridian']);

  @override
  Future<void> add(String query) async {}
}

void main() {
  setUp(() {
    talker.cleanHistory();
    _isFullScreen = true;
  });

  for (final tab in ['home', 'explore', 'library', 'settings', 'search']) {
    testWidgets('at the root of $tab it leaves full screen, and stays there', (
      tester,
    ) async {
      final app = await _open(tester, '/$tab');
      await _esc(tester);
      expect(_isFullScreen, isFalse);
      expect(app.location, '/$tab');
      expect(app.exits, 0);
    }, variant: _computers);
  }

  testWidgets('in a window it does nothing there', (tester) async {
    final asked = <String>[];
    await _open(tester, '/home');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_window, (
      call,
    ) async {
      asked.add(call.method);
      return call.method.startsWith('is') ? false : null;
    });
    await _esc(tester);
    expect(asked, isNot(contains('setFullScreen')));
  }, variant: _onWindows);

  testWidgets(
    'a dialog closes first, and a key that is held closes no more than that',
    (tester) async {
      await _open(tester, '/home');
      unawaited(
        showDialog<void>(
          context: rootNavigatorKey.currentContext!,
          builder: (_) => const Center(child: Text('Asked')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
        await tester.pump(const Duration(milliseconds: 80));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(find.text('Asked'), findsNothing);
      expect(_isFullScreen, isTrue);

      await _esc(tester);
      expect(_isFullScreen, isFalse);
    },
    variant: _computers,
  );

  testWidgets('a page above the root goes first, from its field too', (
    tester,
  ) async {
    final app = await _open(tester, '/explore/search');
    await _esc(tester);
    expect(app.location, '/explore');
    expect(_isFullScreen, isTrue);
    await _esc(tester);
    expect(_isFullScreen, isFalse);
  }, variant: _onWindows);

  // Esc clears a text where it does so in a window: here and in the panel of the
  // sources.
  testWidgets('a text in an extension page\'s search is cleared first', (
    tester,
  ) async {
    await _open(
      tester,
      '/settings/skystream',
      overrides: pageOverrides(shelf: showcase()),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'harbor');
    await tester.pumpAndSettle();
    await _esc(tester);
    // The page is still there, with its field, which the next press leaves.
    expect(_wordsIn(tester), isEmpty);
    expect(_isFullScreen, isTrue);
    await _esc(tester);
    expect(_isFullScreen, isTrue);
    await _esc(tester);
    expect(_isFullScreen, isFalse);
  }, variant: _onWindows);

  // In Search it closes the suggestions and leaves the words and what they found
  // (Ruling 3G-98), so there is nothing more to go back from.
  testWidgets('in Search the suggestions over the results close first, and the words and the '
      'results stay as it leaves', (tester) async {
    final providers = madeUpProviders(2);
    await _open(
      tester,
      '/search',
      overrides: [
        ...searchOverrides(
          sources: FakeSearchSources(),
          views: Stream.value(viewOf(providers)),
        ),
        heldSearch,
        searchHistoryProvider.overrideWith(_OneRecent.new),
        bookmarkStoreProvider.overrideWithValue(_NoBookmarks()),
        KeylessTmdb().override,
      ],
    );
    await tester.showKeyboard(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'dune');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await holdSearch(
      tester,
      heldQuery([
        heldSection(providers[0], SearchSectionStatus.results, hits: 3),
      ]),
    );
    await tester.enterText(find.byType(EditableText), 'dune m');
    await tester.pumpAndSettle();
    expect(find.byType(SearchPanel), findsOneWidget);
    await _esc(tester);
    expect(find.byType(SearchPanel), findsNothing);
    expect(_isFullScreen, isTrue);
    await _esc(tester);
    expect(_isFullScreen, isFalse);
    expect(_wordsIn(tester), 'dune m');
    expect(find.byType(NfPosterCard), findsWidgets);
  }, variant: _onWindows);

  testWidgets('not where Full screen mode is on', (tester) async {
    fullScreenModeActive.value = true;
    addTearDown(() => fullScreenModeActive.value = false);
    await _open(tester, '/home');
    await _esc(tester);
    expect(_isFullScreen, isTrue);
  }, variant: _computers);

  testWidgets("the Back of a phone that steers it goes back, and never leaves full screen: "
      "the computer's own Esc still does", (tester) async {
    final app = await _open(tester, '/explore/search');
    final phone = KeyPresser(isTv: false);
    phone.escape();
    await _settle(tester);
    expect(app.location, '/explore');
    phone.escape();
    await _settle(tester);
    expect(app.location, '/explore');
    expect(_isFullScreen, isTrue);
    await _esc(tester);
    expect(_isFullScreen, isFalse);
  }, variant: _computers);

  testWidgets("neither Alt+← nor the mouse's back button leaves it", (
    tester,
  ) async {
    await _open(tester, '/home');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    addTearDown(mouse.removePointer);
    await mouse.down(const Offset(400, 400));
    await mouse.up();
    await _settle(tester);
    expect(_isFullScreen, isTrue);
  }, variant: _onWindows);

  testWidgets('a window manager that fails is said, and no more', (
    tester,
  ) async {
    await _open(tester, '/home');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _window,
      (_) async => throw PlatformException(code: 'gone'),
    );
    await _esc(tester);
    expect(tester.takeException(), isNull);
    expect(loggedMessages(talker_api.LogLevel.warning), [
      'Full screen: the window did not say how it stands (PlatformException)',
    ]);
  }, variant: _onWindows);
}
