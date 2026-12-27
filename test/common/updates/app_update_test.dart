// What the app knows of a newer version, across starts (plan 6F, ruling R14).
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppChannel;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/background/background_updates_provider.dart'
    show backgroundUpdatesWantedProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/updates/app_update.dart';
import 'package:skystream/common/updates/update_check.dart';

import '../../app/support/test_preferences.dart';

ScriptedAnswer _release(String tag) => ScriptedAnswer.json({
  'tag_name': tag,
  'html_url': 'https://github.example/releases/$tag',
});

void main() {
  late ScriptedAdapter adapter;
  late Preferences prefs;
  late DateTime now;

  setUp(() async {
    adapter = ScriptedAdapter();
    prefs = await testPreferences();
    now = DateTime(2026, 12, 22, 9);
  });

  /// A start of the app at version [own], over the same settings.
  ProviderContainer start({String own = '3.0.0 +120'}) {
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        keptAppVersionProvider.overrideWith((ref) async => own),
        skyDioProvider.overrideWith((ref) {
          final dio = Dio()..httpClientAdapter = adapter;
          ref.onDispose(dio.close);
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<T> at<T>(Future<T> Function() work) =>
      withClock(Clock(() => now), work);

  Future<void> due(ProviderContainer app) =>
      at(() => app.read(appUpdateProvider.notifier).checkIfDue());

  test('a first start asks, and the next one knows what it found', () async {
    final first = start();
    expect(first.read(appUpdateProvider), const UpdateState());
    adapter.enqueue(_release('v3.1.0'));
    await due(first);
    final found = first.read(appUpdateProvider);
    expect(
      [found.checking, found.checkedAt, found.newer, found.release?.tag],
      [false, now, 'v3.1.0', 'v3.1.0'],
    );

    final second = start().read(appUpdateProvider);
    expect([second.checkedAt, second.newer], [now, 'v3.1.0']);
    expect(second.release, isNull, reason: 'a check brings its files');
  });

  test('once a day, across starts', () async {
    adapter.enqueue(_release('v3.0.0'));
    await due(start());
    final next = nextUpdateCheck(now);
    now = next.subtract(const Duration(minutes: 1));
    await due(start());
    expect(adapter.calls, hasLength(1));
    now = next;
    adapter.enqueue(_release('v3.0.0'));
    await due(start());
    expect(adapter.calls, hasLength(2));
  });

  test('a clock that was set back is no reason to wait for years', () async {
    adapter.enqueue(_release('v3.0.0'));
    await due(start());
    now = now.subtract(const Duration(days: 400));
    adapter.enqueue(_release('v3.0.0'));
    await due(start());
    expect(adapter.calls, hasLength(2));
  });

  test('a check that failed leaves what was known, and is due again', () async {
    final app = start();
    adapter.enqueue(_release('v3.1.0'));
    await due(app);
    final checked = now;
    now = nextUpdateCheck(now);
    adapter.enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
    await due(app);
    final state = app.read(appUpdateProvider);
    expect(
      [state.checkedAt, state.newer, state.release?.tag, state.problem],
      [checked, 'v3.1.0', 'v3.1.0', UpdateProblem.noNetwork],
    );
    adapter.enqueue(_release('v3.2.0'));
    await due(app);
    final after = app.read(appUpdateProvider);
    expect([after.newer, after.problem], ['v3.2.0', null]);
  });

  test('a person who asks is answered at any time, and two questions at once '
      'are one', () async {
    final app = start();
    adapter.enqueue(_release('v3.0.0'));
    await due(app);
    final gate = Completer<ScriptedAnswer>();
    adapter.enqueue(ScriptedAnswer.hold(gate));
    final notifier = app.read(appUpdateProvider.notifier);
    final both = Future.wait([notifier.check(), notifier.check()]);
    await pumpEventQueue();
    expect(app.read(appUpdateProvider).checking, isTrue);
    gate.complete(_release('v3.1.0'));
    expect(await both, everyElement(isA<NewerRelease>()));
    expect(app.read(appUpdateProvider).checking, isFalse);
    expect(adapter.calls, hasLength(2));
  });

  test('an update that has been installed is no news any more', () async {
    adapter.enqueue(_release('v3.1.0'));
    await due(start());
    final updated = start(own: '3.1.0 +121');
    updated.read(appUpdateProvider);
    await pumpEventQueue();
    final state = updated.read(appUpdateProvider);
    expect([state.newer, state.checkedAt], [null, now]);
    expect(prefs.peek(PrefKeys.updateFoundTag), isNull);
    // One that hasn't stays.
    adapter.enqueue(_release('v3.2.0'));
    await at(() => updated.read(appUpdateProvider.notifier).check());
    final later = start(own: '3.1.0 +121');
    later.read(appUpdateProvider);
    await pumpEventQueue();
    expect(later.read(appUpdateProvider).newer, 'v3.2.0');
  });

  test('nor is it when the first check after it fails', () async {
    adapter.enqueue(_release('v3.1.0'));
    await due(start());
    now = nextUpdateCheck(now);
    final updated = start(own: '3.1.0 +121');
    final gate = Completer<ScriptedAnswer>();
    adapter.enqueue(ScriptedAnswer.hold(gate));
    final asked = due(updated);
    await pumpEventQueue();
    gate.complete(ScriptedAnswer.error(DioExceptionType.connectionError));
    await asked;
    final state = updated.read(appUpdateProvider);
    expect([state.newer, state.problem], [null, UpdateProblem.noNetwork]);
  });

  test('a stored time that is none is a check that never was', () async {
    await prefs.set(PrefKeys.updateCheckedAt, 9000000000000000);
    final app = start();
    expect(app.read(appUpdateProvider), const UpdateState());
    adapter.enqueue(_release('v3.0.0'));
    await due(app);
    expect(adapter.calls, hasLength(1));
    expect(prefs.peek(PrefKeys.updateCheckedAt), now.millisecondsSinceEpoch);
  });

  test("a version of its own that can't be read is a check without an answer, "
      'and asks nobody', () async {
    final app = start(own: 'dev');
    await due(app);
    expect(app.read(appUpdateProvider).problem, UpdateProblem.unreadable);
    expect(adapter.calls, isEmpty);
  });

  test('a start that is over while a check is out keeps still', () async {
    final app = start();
    final gate = Completer<ScriptedAnswer>();
    adapter.enqueue(ScriptedAnswer.hold(gate));
    final asked = app.read(appUpdateProvider.notifier).check();
    await pumpEventQueue();
    app.dispose();
    gate.complete(_release('v3.1.0'));
    await asked;
    expect(prefs.peek(PrefKeys.updateCheckedAt), 0);
  });

  test("nothing is offered where the build's packager brings the updates", () {
    bool offered({required bool wanted}) {
      final container = ProviderContainer(
        overrides: [backgroundUpdatesWantedProvider.overrideWithValue(wanted)],
      );
      addTearDown(container.dispose);
      return container.read(appUpdatesOfferedProvider);
    }

    expect([offered(wanted: true), offered(wanted: false)], [true, false]);
  });

  test('a preview asks nothing', () {
    expect(
      {for (final at in AppChannel.values) at: channelHasUpdates(at)},
      {for (final at in AppChannel.values) at: at == AppChannel.production},
    );
    expect(channelHasUpdates(AppChannel.preview), isFalse);
  });
}
