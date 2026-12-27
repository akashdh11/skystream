/// The first run on a device (plan 7B, Task 1): the real app from nothing
/// stored to a filled Home, as somebody goes who has just installed it, by touch
/// on a phone, a tablet and a Mac, and by the keys of a remote alone on a TV.
///
/// It starts through `bootstrap()`, so it runs on the app's own data, and
/// writes nothing unless the build is a test's own (`expectTestApp`) and the
/// extension state is fresh. The one extension is SkyStream's own template,
/// served by the test's process.
///
/// 1. **The first page** asks for nothing: no dialog, no toast, and the app is
///    never sent to the background, as a question of the system does. On a TV
///    the focus stands on "Add repository" by itself, and Back leads to the rail
///    and not out of the app.
/// 2. **Add repository,** first where nothing answers: the form says so and
///    keeps what was typed, and the same button adds it once the server answers.
/// 3. **Install,** by the repository's page.
/// 4. **Home** is filled, and nobody was asked which provider it shows.
///
/// With `FIRST_RUN_LATE=true` the device's facts come 3 s after they are asked
/// for, past start-up's own bound (Ruling 3E-53).
///
/// It prints one line, pass or fail, a figure null while its step was not
/// reached:
///
/// ```
/// FIRST-RUN {"target":…,"page_ms":…,"focus":…,"back":…,"refused":…,"added":…,"installed":…,"home":…,"left_app":…}
/// ```
///
/// Each run needs a fresh install:
///
/// ```sh
/// adb -s SERIAL uninstall dev.akash.skystream.preview
/// flutter test integration_test/first_run/first_run_test.dart -d SERIAL \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
/// ```
// The line is what a round reads.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nightfall/nightfall.dart' show FormFactor, NfAlert, NfButton;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart' show shelfTokenOf;
import 'package:sky_test/sky_test.dart'
    show TestHttpServer, findStop, focusedStopId, press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show readDeviceFacts;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedShown, homeFeedProvider;
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../perf/support/poster_server.dart' show PosterServer;
import '../support/device_steps.dart' show keepAwake, pumpUntil;
import '../support/plain_app.dart'
    show expectFreshExtensionState, expectTestApp;
import '../support/suite_steps.dart' show SuiteSteps;
import '../support/template_repository.dart' show TemplateRepository;

const _isLate = bool.fromEnvironment('FIRST_RUN_LATE');

const _hub = 'settings-skystream';
const _addOnHome = 'home-add-repository';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'from nothing stored to a filled Home, with nothing asked on the way',
    (tester) async {
      final line = <String, Object?>{
        for (final figure in const [
          'target',
          'page_ms',
          'focus',
          'back',
          'refused',
          'added',
          'installed',
          'home',
          'left_app',
        ])
          figure: null,
      };
      // bootstrap()'s error capture replaces both, and the binding checks them
      // as the test's body ends.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      final away = _LeftApp()..begin();
      keepAwake();
      try {
        await expectTestApp();
        final posters = await PosterServer.start(count: 0);
        addTearDown(posters.close);
        final server = await TestHttpServer.start();
        addTearDown(server.close);
        final media = Uri.parse('${posters.baseUrl}/media/silence.wav');
        final template = await TemplateRepository.start(server, media: media);
        await _FirstRun(
          tester,
          template,
          line,
          away,
          // A later route for a path replaces the earlier one.
          stopServing: () => server.route(
            Uri.parse(template.repositoryUrl).path,
            (request) async =>
                (await request.response.detachSocket(writeHeaders: false))
                    .destroy(),
          ),
          serve: () => TemplateRepository.start(server, media: media),
        ).run();
      } finally {
        line['left_app'] = away.times;
        away.end();
        print('FIRST-RUN ${jsonEncode(line)}');
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

/// How often something of the system came before the app, as its questions for a
/// permission do.
final class _LeftApp with WidgetsBindingObserver {
  int times = 0;
  bool _wasInFront = false;

  void begin() => WidgetsBinding.instance.addObserver(this);
  void end() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _wasInFront = true;
    } else if (_wasInFront) {
      _wasInFront = false;
      times++;
    }
  }
}

final class _FirstRun with SuiteSteps {
  _FirstRun(
    this.tester,
    this.template,
    this.line,
    this.away, {
    required this.stopServing,
    required this.serve,
  });

  @override
  final WidgetTester tester;
  final TemplateRepository template;
  final Map<String, Object?> line;
  final _LeftApp away;

  /// Has the server drop every request for the repository, and answer again.
  final void Function() stopServing;
  final Future<void> Function() serve;

  late final ProviderContainer container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  late final AppLocalizations l10n = AppLocalizations.of(
    tester.element(find.byType(AppShell)),
  )!;

  bool get _isTv => FormFactor.of(tester.element(find.byType(AppShell))).isTv;

  Future<void> run() async {
    await _start();
    await _firstPage();
    await _addRepository();
    await _install();
    await _filledHome();
    expect(
      away.times,
      0,
      reason: 'something of the system came before the app on the way',
    );
  }

  Future<void> _start() async {
    final clock = Stopwatch()..start();
    unawaited(
      bootstrap(
        BootstrapDeps(
          readDeviceFacts: () async {
            if (_isLate) await Future<void>.delayed(const Duration(seconds: 3));
            return readDeviceFacts();
          },
        ),
      ),
    );
    await pumpUntil(
      tester,
      () => findStop(_addOnHome).evaluate().isNotEmpty,
      reason: 'the first-run page',
      timeout: const Duration(seconds: 60),
    );
    line['page_ms'] = clock.elapsedMilliseconds;
    await expectFreshExtensionState(container);
    if (_isLate) {
      // The layout is the device's own once its facts are here.
      await dwell(const Duration(seconds: 4));
      await until(
        () => findStop(_addOnHome).evaluate().isNotEmpty,
        'the first-run page in its own layout',
      );
    }
    line['target'] = FormFactor.of(tester.element(find.byType(AppShell)))
        .device
        .name;
  }

  Future<void> _firstPage() async {
    expect(container.read(homeChoiceProvider), const HomeUnchosen());
    if (_isTv) {
      await focusOn(
        _addOnHome,
        'on a TV the first page starts on Add repository',
      );
      line['focus'] = focusedStopId();
      await press(tester, 'B');
      await until(onRail, 'Back to lead to the rail');
      line['back'] = focusedStopId();
      await _steer(_addOnHome);
    } else {
      line['focus'] = line['back'] = 'na';
    }
    // Longer than the two seconds of rest after which the app tells things.
    await dwell(const Duration(seconds: 6));
    expect(find.byType(NfAlert), findsNothing, reason: 'a dialog over it');
    expect(findStop(_addOnHome), findsOneWidget);
  }

  /// First with a server that drops every request, then with one that answers.
  Future<void> _addRepository() async {
    stopServing();
    // The form opens by itself, over the providers' page.
    await _press(_addOnHome);
    await _type('form.address', template.repositoryUrl);
    await until(
      () => _labelled(l10n.retry).evaluate().isNotEmpty,
      'the form to say that nothing answers',
      within: const Duration(seconds: 60),
    );
    line['refused'] = true;
    expect(
      find.text(template.repositoryUrl),
      findsWidgets,
      reason: 'what was typed stays',
    );

    await serve();
    await _press('form.add');
    await until(
      () => findStop('form.address').evaluate().isEmpty,
      'the repository to be added',
      within: const Duration(seconds: 60),
    );
    line['added'] = true;
  }

  Future<void> _install() async {
    // The page of what was added opens by itself.
    final token = shelfTokenOf(template.repositoryUrl);
    await _press('$_hub-$token.install-all');
    final plugins = container.read(extensionPluginStoreProvider);
    final clock = Stopwatch()..start();
    while ((await plugins.installed(ExtensionSystem.skystream)).isEmpty) {
      if (clock.elapsed > const Duration(minutes: 2)) {
        fail('the template was not installed within 2 minutes');
      }
      await dwell(const Duration(milliseconds: 200));
    }
    await until(
      () => _labelled(l10n.extAllInstalled).evaluate().isNotEmpty,
      'the page to say that all is installed',
    );
    line['installed'] = true;
  }

  Future<void> _filledHome() async {
    if (_isTv) {
      for (var i = 0; i < 6 && !onRail(); i++) {
        await press(tester, 'B');
        await dwell(const Duration(milliseconds: 500));
      }
      expect(onRail(), isTrue, reason: "Back leads to Settings' own rail item");
      // Home stands over Settings there.
      for (var i = 0; i < 6 && focusedStopId() != 'rail.home'; i++) {
        await press(tester, 'U');
        await dwell(const Duration(milliseconds: 250));
      }
      expect(focusedStopId(), 'rail.home');
      await press(tester, 'O');
    } else {
      // A page of Settings can lie over the bar.
      final home = findStop('nav.home').hitTestable();
      for (var i = 0; i < 4 && home.evaluate().isEmpty; i++) {
        await press(tester, 'B');
        await dwell(const Duration(milliseconds: 600));
      }
      await tapStop('nav.home');
    }
    await until(
      () => find.byType(HomeScreen).evaluate().isNotEmpty,
      'Home again',
    );
    await until(
      () => switch (container.read(homeFeedProvider)) {
        HomeFeedShown(:final sections) => sections.isNotEmpty,
        _ => false,
      },
      "the template's rows on Home",
      within: const Duration(seconds: 60),
    );
    expect(
      container.read(homeChoiceProvider),
      HomeChosen(template.plugin.key),
      reason: 'nobody was asked which provider Home shows',
    );
    expect(find.byType(NfAlert), findsNothing);
    expect(findStop(_addOnHome), findsNothing);
    line['home'] = true;
  }

  Finder _labelled(String label) =>
      find.byWidgetPredicate((it) => it is NfButton && it.label == label);

  /// Presses [stop] as the person does: by OK once the arrows have led there, or
  /// by a tap.
  Future<void> _press(String stop) async {
    await until(() => findStop(stop).evaluate().isNotEmpty, 'the stop $stop');
    if (_isTv) {
      await _steer(stop);
      await press(tester, 'O');
      return;
    }
    await tester.ensureVisible(findStop(stop));
    await tester.pump();
    await tapStop(stop);
  }

  /// Leads the focus to [stop] by the arrows alone: each press goes the way the
  /// stop lies, up or down first, and the other way when that moved nothing.
  Future<void> _steer(String stop) async {
    final way = <String>[];
    var isStuck = false;
    for (var presses = 0; presses < 40; presses++) {
      final at = focusedStopId();
      if (at == stop) return;
      way.add(at ?? 'nowhere');
      if (onRail()) {
        await press(tester, 'R');
        await dwell(const Duration(milliseconds: 250));
        continue;
      }
      final from = at == null ? null : findStop(at).evaluate().firstOrNull;
      final to = findStop(stop).evaluate().firstOrNull;
      final gap = from == null || to == null
          ? const Offset(0, 1)
          : _centre(to) - _centre(from);
      final upright = gap.dy > 0 ? 'D' : 'U', aside = gap.dx > 0 ? 'R' : 'L';
      final goesUpright = (gap.dy.abs() > 24) != isStuck;
      await press(tester, goesUpright ? upright : aside);
      await dwell(const Duration(milliseconds: 250));
      isStuck = focusedStopId() == at && !isStuck;
    }
    fail('the arrows never led to $stop: ${way.join(' > ')}');
  }

  Offset _centre(Element element) {
    final box = element.renderObject! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  /// Types [text] into the field [stop] and sends it with the keyboard's Done.
  /// On a TV, OK opens the system's own panel, whose field takes the text.
  Future<void> _type(String stop, String text) async {
    var field = stop;
    await until(() => findStop(stop).evaluate().isNotEmpty, 'the field $stop');
    if (_isTv) {
      await _steer(stop);
      await press(tester, 'O');
      field = 'ime.field';
    } else {
      await tapStop(stop);
    }
    final editable = find.descendant(
      of: findStop(field),
      matching: find.byType(EditableText),
    );
    await until(
      () =>
          editable.evaluate().isNotEmpty &&
          tester.widget<EditableText>(editable).focusNode.hasFocus,
      'the field $field to take what is typed',
    );
    await tester.enterText(editable, text);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
  }
}
