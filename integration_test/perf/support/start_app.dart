/// How the start-up suites start the real app: through bootstrap(), as a
/// launch does, up to its first idle. The kit suites start no app, so this
/// stays apart from `perf_report.dart`, which they import.
library;

import 'dart:async';
import 'dart:developer' show Timeline;

import 'package:flutter/foundation.dart' show DebugPrintCallback;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, StartupTimeline, startupTimelineProvider;

import '../../support/plain_app.dart'
    show
        expectTestApp,
        plainCatalogFetcher,
        withPlainOrigins,
        withRootOverrides;
import 'perf_binding.dart';
import 'perf_report.dart';

/// The app as [startApp] leaves it: at its first idle.
class StartedApp {
  StartedApp._({
    required this.container,
    required this.timeline,
    required this.startedAt,
    required this.quietAt,
    required ErrorWidgetBuilder errorWidgetBuilder,
    required DebugPrintCallback debugPrint,
  }) : _errorWidgetBuilder = errorWidgetBuilder,
       _debugPrint = debugPrint;

  /// The app's provider container, the shell's.
  final ProviderContainer container;

  /// The app's start-up timeline, whose marks count from bootstrap()'s start.
  final StartupTimeline timeline;

  /// `Timeline.now` just before bootstrap() was called: the zero of
  /// [timeline]'s marks, on the clock of frame timings and timeline events.
  final int startedAt;

  /// `Timeline.now` once the shell had asked for no frame for 200 ms.
  final int quietAt;

  final ErrorWidgetBuilder _errorWidgetBuilder;
  final DebugPrintCallback _debugPrint;

  /// Puts back the [ErrorWidget.builder] and [debugPrint] that bootstrap()'s
  /// error capture replaced. A suite calls it as its last statement: in a
  /// debug build the binding checks both as the test body ends, before any
  /// tear-down runs.
  void restore() {
    ErrorWidget.builder = _errorWidgetBuilder;
    debugPrint = _debugPrint;
  }
}

/// Starts the real app through bootstrap(), as the start-up suites do, and
/// waits for its first idle.
///
/// First of all it checks that the build runs as the preview app or as a
/// test's own ([expectTestApp]; plan 3E, M13), and fails at once, writing no
/// file, when it does not: a suite that starts the real app writes the
/// app's own data, and those that install a package or choose a provider more
/// than most. `ci.yml` leaves `integration_test/perf/` out: on Windows and
/// Linux these suites run by hand.
///
/// After that it notes [ErrorWidget.builder] and [debugPrint], which
/// bootstrap()'s error capture replaces, calls bootstrap(), and waits up to
/// 30 s for the shell. Then comes the rest of the start: the shell quiet, with
/// no frame request for 200 ms, then the app's container and start-up
/// timeline, and the first idle mark, waited for up to 25 s. Each wait looks
/// in real time and never pumps, and one that runs out fails the test, naming
/// what it waited for.
///
/// [afterShell], when given, is handed that rest as soon as the shell is up,
/// and must run it, once: ui_isolate_test measures it, and can trace it.
///
/// [plainOrigins], when given, is the set of origins CloudStream's catalog
/// reaches over http: bootstrap()'s root gets the plain catalog fetcher
/// ([plainCatalogFetcher], the one [withPlainOrigins] adds), which reads the
/// set at each request, so a suite may add a server's origin once the app is
/// up (search60).
///
/// [overrides] are a suite's own overrides of the app's providers, such as
/// the trim's proof's grid source (plan 3B, Ruling 3B-27). They must not name
/// a provider bootstrap()'s root overrides ([withRootOverrides]). With either,
/// the root is mounted again through [withRootOverrides], with [overrides]
/// and then the plain fetcher added after its own; with neither, it is
/// mounted as bootstrap() builds it.
///
/// No host test covers this glue: one would need bootstrap() itself. The trim
/// suite proves it on a device: a dropped override leaves its grid on
/// `UnavailableGridSource`, no poster loads, and its 40-poster check fails
/// (Ruling 3B-63, M1).
Future<StartedApp> startApp(
  WidgetTester tester,
  PerfBinding binding, {
  Future<void> Function(Future<void> Function() rest)? afterShell,
  Set<String>? plainOrigins,
  List<Override> overrides = const [],
}) async {
  await expectTestApp();
  final errorWidgetBuilder = ErrorWidget.builder;
  final debugPrintBefore = debugPrint;
  final startedAt = Timeline.now;
  final more = [
    ...overrides,
    if (plainOrigins != null) plainCatalogFetcher(plainOrigins),
  ];
  unawaited(
    more.isEmpty
        ? bootstrap()
        : bootstrap(
            BootstrapDeps(
              run: (root) =>
                  // The root is bootstrap()'s ProviderScope, mounted with
                  // more overrides: a ProviderScope at the root still.
                  // ignore: riverpod_lint/missing_provider_scope
                  runApp(withRootOverrides(root, more)),
            ),
          ),
  );
  await pollUntil(
    () => find.byType(AppShell).evaluate().isNotEmpty,
    within: const Duration(seconds: 30),
    what: 'the shell',
  );
  late final int quietAt;
  late final ProviderContainer container;
  late final StartupTimeline timeline;
  Future<void> rest() async {
    await waitForIdle(binding, quiet: const Duration(milliseconds: 200));
    quietAt = Timeline.now;
    container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    timeline = container.read(startupTimelineProvider);
    await pollUntil(
      () => timeline[StartupMarks.firstIdle] != null,
      within: const Duration(seconds: 25),
      what: 'first idle',
    );
  }

  if (afterShell == null) {
    await rest();
  } else {
    await afterShell(rest);
  }
  return StartedApp._(
    container: container,
    timeline: timeline,
    startedAt: startedAt,
    quietAt: quietAt,
    errorWidgetBuilder: errorWidgetBuilder,
    debugPrint: debugPrintBefore,
  );
}
