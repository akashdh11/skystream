// The stand-ins the page view's tests share (plan 2F-11): a page that loads
// nothing, the engine's side of what pages report, and the platform's side of
// a platform view and of challenge_browser's pages.
//
// v2's fake_page_browser.dart was the model: sky_extensions' own tests port
// it whole (packages/sky_extensions/test/cloudstream/fake_page_browser.dart),
// and these keep what a widget test needs.
import 'dart:async';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show CloudStreamPageBrowser;

/// A page that loads nothing: it records what it was asked, and its events
/// are the test's. [challenge] is a page of the platform's browser when a test
/// gives one, for `ChallengeBrowserView` to show.
final class FakePage implements CloudStreamPageBrowser {
  FakePage({this.challenge});

  @override
  final ChallengeBrowser? challenge;

  final controller = StreamController<BrowserEvent>.broadcast();
  final scripts = <String>[];
  final evaluated = <String>[];
  final answered = <({int id, bool accept, String? text})>[];
  bool disposed = false;

  /// What [evaluate] answers: JSON, as a browser's are.
  String answer = '"done"';

  @override
  Stream<BrowserEvent> get events => controller.stream;

  @override
  String get postScript => 'POST';

  @override
  Future<void> setUserAgent(String agent) async {}

  @override
  Future<void> addDocumentStartScript(String script) async =>
      scripts.add(script);

  @override
  Future<void> load(
    String url, {
    Map<String, String> headers = const {},
  }) async {}

  @override
  Future<String> evaluate(String script) async {
    evaluated.add(script);
    return answer;
  }

  @override
  Future<List<({String name, String value, String domain, bool secure})>>
  cookies(String url) async => const [];

  @override
  Future<String?> title() async => null;

  @override
  Future<String> serveFolder(String name, String folder) async =>
      throw UnsupportedError('it serves no folder');

  @override
  Future<void> holdDialogs() async {}

  @override
  Future<void> answerDialog(
    int id, {
    required bool accept,
    String? text,
  }) async => answered.add((id: id, accept: accept, text: text));

  @override
  Future<void> dispose() async {
    disposed = true;
    await controller.close();
  }
}

/// What the pages told the engine, by type, and what the engine answers, by
/// type: a page dialog's answer, say. Every other report answers nothing.
final class FakePageReports {
  final types = <String>[];
  final answers = <String, Map<String, dynamic>>{};

  Future<Map<String, dynamic>> call(
    int rid,
    String type,
    Map<String, Object?> fields,
  ) async {
    types.add(type);
    return answers[type] ?? const {};
  }
}

/// The engine's `webRequest` for page [rid] at node [node] of screen
/// [session], in a window that asks for the whole screen when [fullScreen].
Map<String, dynamic> pageOp({
  int rid = 3,
  int session = 1,
  int node = 7,
  bool fullScreen = false,
}) => {
  'event': 'webRequest',
  'op': 'page',
  'rid': rid,
  'session': session,
  'node': node,
  'url': 'https://site.test/login',
  if (fullScreen) 'fullScreen': true,
};

/// Answers the platform views channel as a platform would, and records each
/// view made: its creation's arguments, its params decoded. Put back after the
/// test.
List<Map<String, Object?>> recordPlatformViews(WidgetTester tester) {
  final made = <Map<String, Object?>>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
    call,
  ) async {
    if (call.method == 'create') {
      final arguments = Map<String, Object?>.from(call.arguments as Map);
      final params = arguments['params'];
      made.add({
        ...arguments,
        'params': params is Uint8List
            ? const StandardMessageCodec().decodeMessage(
                ByteData.sublistView(params),
              )
            : null,
      });
    }
    return null;
  });
  addTearDown(
    () =>
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null),
  );
  return made;
}

/// The methods of challenge_browser's host that a page calls as it opens,
/// shows and goes.
const _hostMethods = [
  'create',
  'setUserAgent',
  'addDocumentStartScript',
  'holdDialogs',
  'load',
  'evaluate',
  'setFrame',
  'setGround',
  'focus',
  'blur',
  'answerDialog',
  'dispose',
];

/// Answers challenge_browser's host as a platform would: `create` makes pages
/// numbered from 1, a script evaluates to nothing, and the rest answer nothing.
/// Returns the methods called, in order. Put back after the test, a widget
/// test's or a plain one's.
List<String> answerChallengeHost() {
  final called = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var pages = 0;
  for (final method in _hostMethods) {
    final channel = 'dev.flutter.pigeon.challenge_browser.PageHostApi.$method';
    // Its replies are a list of one value, which the standard codec writes as
    // challenge_browser's own does for a number, a text or nothing.
    messenger.setMockMessageHandler(channel, (_) async {
      called.add(method);
      return const StandardMessageCodec().encodeMessage([
        switch (method) {
          'create' => ++pages,
          'evaluate' => 'null',
          _ => null,
        },
      ]);
    });
    addTearDown(() => messenger.setMockMessageHandler(channel, null));
  }
  return called;
}
