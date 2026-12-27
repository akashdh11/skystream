// The news that a sign-in at a tracker has ended (plan 6E, Ruling 6E-R2; task
// 6E-5b): one toast, on whatever screen shows, once in the life of that
// sign-in, and never while nobody could see it.
//
// The sessions are the app's own over stores in memory, so a sign-in ends here
// as it does in the app: the service refuses it, and nothing renews it. The
// app's toast host stands above the navigator, as the app puts it.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfTheme, NfToastHost, loadNfFonts;
import 'package:sky_data/sky_data.dart' show TrackerRefused;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNf;
import 'package:skystream/app/shell/tracker_news.dart';
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/common/tracking/kept_tracker_session.dart'
    show TrackerLink;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../common/tracking/support/session_rig.dart' show secretNames;
import '../../support/memory_secure_store.dart';
import '../../support/memory_tracker_sync_store.dart';

const _trakt = 'Your sign-in to Trakt has ended.';
const _simkl = 'Your sign-in to Simkl has ended.';
const _way = 'Sign in again under Settings, Accounts.';

/// The app with its toasts, on one device over as many launches as a test
/// needs.
final class _App {
  _App(this.tester);

  final WidgetTester tester;

  /// What the device keeps: somebody is signed in at every service.
  final marks = MemoryTrackerSyncStore({
    for (final tracker in Tracker.values)
      (tracker.storedName, 'account'): 'connected',
  });
  final secrets = MemorySecureStore({
    for (final names in secretNames.values) names.access: 'first',
  });

  final playerOnTop = ValueNotifier<bool>(false);
  final foreground = ValueNotifier<bool>(true);

  /// Whether the root navigator is there to show on.
  bool screen = true;
  int settingsOpened = 0;

  late BuildContext navigator;
  late TrackerSessions sessions;
  TrackerNews? _news;

  /// The app starts, or starts again: nothing it had in memory is left.
  Future<void> launch() async {
    _news?.dispose();
    await marks.warm();
    sessions = TrackerSessions(
      marks: marks,
      secrets: secrets,
      links: {
        for (final MapEntry(key: tracker, value: names) in secretNames.entries)
          tracker: TrackerLink(accessName: names.access),
      },
      appVersion: () async => '3.0.0 +50',
      dropReports: (_) async {},
      askOwner: (_) async {},
    );
    _news = TrackerNews(
      sessions: sessions,
      context: () => screen ? navigator : null,
      playerOnTop: playerOnTop,
      foreground: foreground,
      openSettings: () => settingsOpened++,
    );
  }

  /// The service refuses [tracker]'s sign-in, which nothing renews, and what
  /// that brings on the screen comes.
  Future<void> end(Tracker tracker) async {
    await refuse(tracker);
    await settle();
  }

  Future<void> refuse(Tracker tracker) => expectLater(
    sessions.of(tracker).call((_) async => throw const TrackerRefused()),
    throwsA(anything),
  );

  /// Lets a toast come in, or go.
  Future<void> settle() async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// The word the device keeps of [tracker]'s sign-in.
  String? marked(Tracker tracker) =>
      marks.values[(tracker.storedName, 'account')];

  void dispose() {
    _news?.dispose();
    playerOnTop.dispose();
    foreground.dispose();
  }
}

/// Mounts an app laid out like [preset], in [locale], and launches it.
Future<_App> _mount(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale locale = const Locale('en'),
}) async {
  final app = _App(tester);
  addTearDown(app.dispose);
  await pumpNf(
    tester,
    const SizedBox.expand(),
    preset: preset,
    theme: NfTheme.build(device: preset.device),
    locale: locale,
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    around: (navigator) =>
        NfToastHost(suppressed: app.playerOnTop, child: navigator),
  );
  app.navigator = tester.state<NavigatorState>(find.byType(Navigator)).context;
  await app.launch();
  return app;
}

void main() {
  setUpAll(loadNfFonts);

  testWidgets(
    'a sign-in that ends is told in a toast, with a button that opens '
    'the settings',
    (tester) async {
      final app = await _mount(tester);
      await app.settle();
      expect(find.byType(NfButton), findsNothing, reason: 'nothing has ended');

      await app.end(Tracker.trakt);
      expect(find.text(_trakt), findsOneWidget);
      await tester.tap(find.widgetWithText(NfButton, 'Settings'));
      await app.settle();
      expect(app.settingsOpened, 1);
      expect(app.marked(Tracker.trakt), 'told');
    },
  );

  testWidgets('it is told once: not again when more is asked of it, and not '
      'after a restart', (tester) async {
    final app = await _mount(tester);
    await app.end(Tracker.trakt);
    await tester.pump(const Duration(seconds: 10));
    await app.settle();
    expect(find.text(_trakt), findsNothing, reason: 'its time is over');
    expect(app.marked(Tracker.trakt), 'told');

    await app.end(Tracker.trakt);
    expect(find.text(_trakt), findsNothing);
    await app.launch();
    await app.end(Tracker.trakt);
    expect(find.text(_trakt), findsNothing);
    expect(app.sessions.of(Tracker.trakt).account, TrackerAccount.ended);
  });

  testWidgets('an app that was closed before it could tell does so on its next '
      "launch's first screen", (tester) async {
    final app = await _mount(tester)
      ..playerOnTop.value = true;
    await app.end(Tracker.trakt);
    expect(app.marked(Tracker.trakt), 'ended');

    app.screen = false;
    app.playerOnTop.value = false;
    await app.launch();
    await app.settle();
    expect(find.text(_trakt), findsNothing);
    expect(app.marked(Tracker.trakt), 'ended', reason: 'no screen yet');

    app.screen = true;
    tester.binding.scheduleFrame();
    await app.settle();
    expect(find.text(_trakt), findsOneWidget);
    expect(app.marked(Tracker.trakt), 'ended', reason: 'it could end here');
    await tester.pump(const Duration(seconds: 10));
    expect(app.marked(Tracker.trakt), 'told');
  });

  for (final away in ['a film opens over it', 'the app is left']) {
    testWidgets('it comes again when $away before its time is over', (
      tester,
    ) async {
      final app = await _mount(tester);
      final seen = away.contains('film') ? app.playerOnTop : app.foreground;
      final before = seen.value;
      await app.end(Tracker.trakt);
      await tester.pump(const Duration(seconds: 2));
      seen.value = !before;
      await tester.pump(const Duration(minutes: 1));
      expect(app.marked(Tracker.trakt), 'ended');
      seen.value = before;
      await app.settle();
      expect(find.text(_trakt), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await app.settle();
      expect(app.marked(Tracker.trakt), 'told');
      expect(find.text(_trakt), findsNothing);
    });
  }

  testWidgets('while the player is open it waits, however long that is, and '
      "comes with the player's closing", (tester) async {
    final app = await _mount(tester)
      ..playerOnTop.value = true;
    await app.end(Tracker.trakt);
    await tester.pump(const Duration(hours: 2));
    expect(app.marked(Tracker.trakt), 'ended');

    app.playerOnTop.value = false;
    await app.settle();
    expect(find.text(_trakt), findsOneWidget);
  });

  testWidgets('in the background it waits for the app to come back', (
    tester,
  ) async {
    final app = await _mount(tester)
      ..foreground.value = false;
    await app.end(Tracker.trakt);
    expect(find.text(_trakt), findsNothing);
    expect(app.marked(Tracker.trakt), 'ended');

    app.foreground.value = true;
    await app.settle();
    expect(find.text(_trakt), findsOneWidget);
  });

  testWidgets('two that end together are told one after the other, and the '
      'film that opens meanwhile costs neither', (tester) async {
    final app = await _mount(tester);
    await app.refuse(Tracker.simkl);
    await app.end(Tracker.trakt);
    expect(find.text(_simkl), findsOneWidget);
    expect(find.text(_trakt), findsNothing);
    expect(app.marked(Tracker.trakt), 'ended', reason: 'nobody saw it yet');

    app.playerOnTop.value = true;
    await tester.pump(const Duration(seconds: 30));
    expect(app.marked(Tracker.trakt), 'ended');
    app.playerOnTop.value = false;
    await app.settle();
    // Both are still owed, and go by the services' order now.
    expect(app.marked(Tracker.simkl), 'ended', reason: 'cut off by the film');
    expect(find.text(_trakt), findsOneWidget);
    expect(find.text(_simkl), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await app.settle();
    expect(app.marked(Tracker.trakt), 'told');
    expect(find.text(_simkl), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(app.marked(Tracker.simkl), 'told');
  });

  testWidgets('a sign-out before it could be told leaves nothing to tell', (
    tester,
  ) async {
    final app = await _mount(tester)
      ..playerOnTop.value = true;
    await app.end(Tracker.trakt);
    await app.sessions.of(Tracker.trakt).signOut();
    app.playerOnTop.value = false;
    await app.settle();
    expect(find.text(_trakt), findsNothing);
  });

  testWidgets('on a TV the toast has no button, names the way, and stays long '
      'enough to read from the sofa', (tester) async {
    final app = await _mount(tester, preset: FormFactorPreset.tv);
    await app.end(Tracker.trakt);
    expect(find.text(_trakt), findsOneWidget);
    expect(find.text(_way), findsOneWidget);
    expect(find.byType(NfButton), findsNothing);
    await tester.pump(const Duration(seconds: 7));
    expect(find.text(_way), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await app.settle();
    expect(find.text(_way), findsNothing);
  });

  testWidgets("no word is cut on a small phone, nor on a TV, whatever the "
      "service's name", (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      final app = await _mount(tester, preset: preset);
      if (preset == FormFactorPreset.phonePortrait) {
        tester.view.physicalSize = const Size(360, 780) * 3;
      }
      for (final tracker in Tracker.values) {
        await app.end(tracker);
        final words = find.text('Your sign-in to ${tracker.title} has ended.');
        expect(words, findsOneWidget, reason: '$preset');
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: words, matching: find.byType(RichText)),
        )) {
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: '${tracker.title} on $preset',
          );
        }
        await tester.pump(const Duration(seconds: 10));
      }
    }
  });

  testWidgets('it speaks Hindi and Kannada', (tester) async {
    for (final (language, words) in [
      ('hi', 'Trakt में आपका लॉग इन समाप्त हो गया है।'),
      ('kn', 'Trakt ನಲ್ಲಿನ ನಿಮ್ಮ ಲಾಗಿನ್ ಮುಕ್ತಾಯಗೊಂಡಿದೆ.'),
    ]) {
      final app = await _mount(tester, locale: Locale(language));
      await app.end(Tracker.trakt);
      expect(find.text(words), findsOneWidget, reason: language);
      await tester.pump(const Duration(seconds: 10));
    }
  });
}
