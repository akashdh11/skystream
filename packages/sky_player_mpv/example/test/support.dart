import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_player_mpv_example/log_view.dart';
import 'package:sky_player_mpv_example/parts.dart';
import 'package:sky_player_mpv_example/player_screen.dart';
import 'package:sky_player_mpv_example/what_it_says.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

/// What the desktop engine will be able to do, and all the rest besides.
final desktop = FakePlayerEngine.everything.copyWith(
  ownsWindow: true,
  controlsDrawnByEngine: true,
);

/// The names of the methods of [interface], read from the port's own [file].
List<String> methodsOfPort(String file, String interface) {
  final code = File('../../sky_player_platform_interface/lib/src/$file')
      .readAsStringSync();
  final body = RegExp(
    'abstract interface class $interface \\{\n(.*?)\n\\}',
    dotAll: true,
  ).firstMatch(code)![1]!;
  // A member stands two spaces from the edge. A getter has no bracket.
  return [
    for (final method in RegExp(
      r'^  (?! )[\w<>?, ]+ (\w+)\(',
      multiLine: true,
    ).allMatches(body))
      method[1]!,
  ];
}

/// The port's fake, noting which methods of the port are called on it.
final class RecordingEngine implements PlayerEngine {
  RecordingEngine([EngineCapabilities? capabilities])
    : fake = FakePlayerEngine(capabilities: capabilities ?? desktop);

  final FakePlayerEngine fake;

  /// The names of the methods called.
  final called = <Symbol>{};

  /// What every method throws, if anything. Showing the picture goes on.
  Object? error;

  @override
  late final EngineWindow? window = switch (fake.window) {
    final window? => RecordingWindow(window, called),
    null => null,
  };

  late final _members = <Symbol, Function>{
    #capabilities: () => fake.capabilities,
    #snapshots: () => fake.snapshots,
    #current: () => fake.current,
    #events: () => fake.events,
    #tracks: () => fake.tracks,
    #osd: () => fake.osd,
    #capabilitiesFor: fake.capabilitiesFor,
    #configure: fake.configure,
    #open: fake.open,
    #preload: fake.preload,
    #goOnFrom: fake.goOnFrom,
    #stop: fake.stop,
    #play: fake.play,
    #pause: fake.pause,
    #seekTo: fake.seekTo,
    #seekToLiveEdge: fake.seekToLiveEdge,
    #setScrubbing: fake.setScrubbing,
    #seekPreview: fake.seekPreview,
    #frameStep: fake.frameStep,
    #setRate: fake.setRate,
    #setVolume: fake.setVolume,
    #selectTrack: fake.selectTrack,
    #selectSecondarySubtitle: fake.selectSecondarySubtitle,
    #addSubtitle: fake.addSubtitle,
    #setSubtitleStyle: fake.setSubtitleStyle,
    #setSubtitleInsets: fake.setSubtitleInsets,
    #setSubtitleEncoding: fake.setSubtitleEncoding,
    #setDelays: fake.setDelays,
    #setVideoFit: fake.setVideoFit,
    #setVideoTransform: fake.setVideoTransform,
    #enterPictureInPicture: fake.enterPictureInPicture,
    #setAutoPip: fake.setAutoPip,
    #setBackgroundPlayback: fake.setBackgroundPlayback,
    #setMediaMetadata: fake.setMediaMetadata,
    #stats: fake.stats,
    #buildSurface: fake.buildSurface,
    #dispose: fake.dispose,
  };

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final member = invocation.memberName;
    if (!invocation.isGetter) called.add(member);
    if (error case final error?
        when invocation.isMethod && member != #buildSurface) {
      throw error;
    }
    return Function.apply(
      _members[member]!,
      invocation.positionalArguments,
      invocation.namedArguments,
    );
  }
}

/// The fake's window, noting which of its methods are called.
final class RecordingWindow implements EngineWindow {
  RecordingWindow(this.fake, this.called);

  final FakeEngineWindow fake;
  final Set<Symbol> called;

  late final _members = <Symbol, Function>{
    #isVisible: () => fake.isVisible,
    #isFullscreen: () => fake.isFullscreen,
    #isMaximized: () => fake.isMaximized,
    #hasTitleBar: () => fake.hasTitleBar,
    #events: () => fake.events,
    #place: fake.place,
    #show: fake.show,
    #hide: fake.hide,
    #focus: fake.focus,
    #minimize: fake.minimize,
    #setMaximized: fake.setMaximized,
    #setFullscreen: fake.setFullscreen,
    #setStayOnTop: fake.setStayOnTop,
    #beginDrag: fake.beginDrag,
    #frame: fake.frame,
  };

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (!invocation.isGetter) called.add(invocation.memberName);
    return Function.apply(
      _members[invocation.memberName]!,
      invocation.positionalArguments,
      invocation.namedArguments,
    );
  }
}

/// A test server that answers every request with [body], as soon as it is [up].
final class FakeTestServer extends HttpOverrides {
  FakeTestServer(this.body);

  final String body;
  final up = Completer<void>();

  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeClient(this);
}

final class _FakeClient extends Fake implements HttpClient {
  _FakeClient(this.server);
  final FakeTestServer server;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeRequest(server);

  @override
  void close({bool force = false}) {}
}

final class _FakeRequest extends Fake implements HttpClientRequest {
  _FakeRequest(this.server);
  final FakeTestServer server;

  @override
  Future<HttpClientResponse> close() async {
    await server.up.future;
    return _FakeResponse(Stream.value(utf8.encode(server.body)));
  }
}

final class _FakeResponse extends StreamView<List<int>>
    with Fake
    implements HttpClientResponse {
  _FakeResponse(super.stream);

  @override
  int get statusCode => HttpStatus.ok;
}

extension AppTester on WidgetTester {
  /// Shows the app in a window of [size], with an engine from [create].
  Future<void> showApp(
    PlayerEngineFactory create, {
    Size size = const Size(1280, 800),
  }) async {
    view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(view.reset);
    await pumpWidget(ExampleApp(create));
  }

  /// The log as it is shown.
  String get log => widget<LogView>(find.byType(LogView)).text;

  /// The value beside [name] in the state.
  String fact(String name) => widget<Fact>(
    find.byWidgetPredicate((it) => it is Fact && it.name == name),
  ).value;

  /// Lets what was asked for happen, and shows it. The app has a clock that
  /// never settles.
  Future<void> settle() async {
    await pump();
    await pump(const Duration(milliseconds: 400));
  }

  /// Uses the first control for [method], as a hand would.
  Future<void> use(String method) async {
    final control = find.byWidgetPredicate(
      (it) => it is Control && it.method == method,
      description: 'a control for $method',
    );
    expect(control, findsWidgets);
    await ensureVisible(control.first);
    await settle();
    Finder inside(bool Function(Widget it) test) => find.descendant(
      of: control.first,
      matching: find.byWidgetPredicate(test),
    );
    switch (widget(control.first)) {
      case Dial():
        await drag(inside((it) => it is Slider), const Offset(30, 0));
      case Choice(:final of):
        await tap(inside((it) => it is DropdownButton));
        await settle();
        await tap(find.text(of.keys.last).last);
      default:
        await tap(control.first);
    }
    await settle();
  }

  /// Clicks on what is called [label].
  Future<void> click(String label) async {
    await ensureVisible(find.text(label));
    await settle();
    await tap(find.text(label));
    await settle();
  }

  /// Types [text] into the field called [label].
  Future<void> type(String label, String text) async {
    final field = find.byWidgetPredicate(
      (it) => it is Field && it.label == label,
      description: 'a field called $label',
    );
    await ensureVisible(field);
    await enterText(field, text);
    await pump();
  }

  /// Presses the button called [label] and returns what it put into the
  /// clipboard.
  Future<String> copyWith(String label) async {
    var copied = '';
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await click(label);
    return copied;
  }
}
