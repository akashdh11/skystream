/// The log's page in Settings and the row that writes a report on a TV: what they
/// show, what leaves the app and by which way, and what is said when it doesn't.
/// What is in a report is test/common/diagnostics/'s.
library;

import 'dart:async';

import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfButton,
        NfTextPage,
        NfTextPart,
        NfTextTone,
        NfToastHost,
        tvPx;
import 'package:sky_core/sky_core.dart' show DeviceFacts, LogLevel, LogRing;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/diagnostics/log_tail.dart'
    show LoggedEntry, logTailProvider;
import 'package:skystream/common/diagnostics/report_outlets.dart';
import 'package:skystream/common/diagnostics/report_writer.dart';
import 'package:skystream/common/files/user_files.dart' show FilesNotAllowed;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/rows/diagnostic_rows.dart';
import 'package:skystream/features/settings/settings.dart'
    show SettingsNote, SettingsPlacePage, SettingsScreen;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/fake_report_outlets.dart';
import '../../support/settings_tree_check.dart' show ContainerSettingsScope;

final _l10n = AppLocalizationsEn();

const _page = 'settings-app-developer-logs';

LoggedEntry _entry(
  DateTime time,
  String text, [
  LogLevel level = LogLevel.info,
]) => LoggedEntry(time: time, level: level, text: text);

/// Two days of a log, the newest entry first.
final _log = [
  _entry(DateTime(2026, 12, 22, 21, 5, 3, 120), 'no answer', LogLevel.error),
  _entry(DateTime(2026, 12, 22, 21, 5, 1), 'slow', LogLevel.warning),
  _entry(DateTime(2026, 12, 21, 9), 'started'),
];

void main() {
  late FakeReportOutlets outlets;

  /// How often the log was read, and what a reading gives.
  late int read;
  late FutureOr<List<LoggedEntry>> Function() log;

  setUp(() {
    outlets = FakeReportOutlets();
    read = 0;
    log = () => _log;
  });

  final tree = SettingsTree([
    [
      SettingsSection(
        id: 'app',
        title: (_) => 'App',
        line: (_, _) => '',
        icon: logsRow.icon,
        page: SettingsPageSpec(
          id: 'app',
          title: (_) => 'App',
          groups: [
            SettingsGroup(
              id: 'default',
              rows: [
                PageRow(
                  id: 'app.developer',
                  icon: logsRow.icon,
                  title: (_) => 'Developer',
                  line: (_, _) => '',
                  page: SettingsPageSpec(
                    id: 'developer',
                    title: (_) => 'Developer',
                    groups: [
                      SettingsGroup(
                        id: 'default',
                        rows: [logsRow, saveReportRow],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  ]);

  Future<void> pump(
    WidgetTester tester, {
    String place = 'app/developer/logs',
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    double textScale = 1,
    bool settle = true,
    Widget? page,
  }) async {
    final at = SettingsPlace.tryParse(place)!;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpAppScreen(
      tester,
      page ??
          (preset.isTv
              ? SettingsScreen(
                  tree: tree,
                  open: at,
                  twoPanes: true,
                  onGo: (_) {},
                  note: SettingsNote()..leave(at),
                )
              : SettingsPlacePage(tree: tree, place: at, onGo: (_) {})),
      preset: preset,
      locale: locale,
      around: (navigator) => NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: navigator,
      ),
      overrides: [
        logTailProvider.overrideWith((ref) async {
          read++;
          return log();
        }),
        reportOutletsProvider.overrideWithValue(outlets),
        reportWriterProvider.overrideWithValue(
          ReportWriter(
            version: () async => '3.0.0 +50',
            device: const DeviceFacts(
              isTv: false,
              isDesktopOs: false,
              osLowRamFlag: false,
              is32BitUserland: false,
              totalRamMb: 4000,
            ),
            crashes: NoCrashes(),
            ring: LogRing(),
            system: () async => 'a system',
            read: (_) async => _log,
            run: (work) async => work(),
          ),
        ),
      ],
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  /// What goes to the clipboard, in order.
  List<String> clipboard(WidgetTester tester, {bool works = true}) {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          if (!works) throw StateError('no clipboard');
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return copied;
  }

  List<NfTextPart> parts(WidgetTester tester) =>
      tester.widget<NfTextPage>(find.byType(NfTextPage)).parts;

  Finder button(String label) => find.widgetWithText(NfButton, label);
  bool busy(WidgetTester tester, String label) =>
      tester.widget<NfButton>(button(label)).busy;

  group('the text', () {
    testWidgets('has the newest entry first, under the day it is from, after '
        'a word about what it is', (tester) async {
      await pump(tester);
      expect(
        [for (final part in parts(tester)) (part.text, part.tone)],
        [
          (_l10n.settingsLogsNote, NfTextTone.plain),
          ('Tuesday, December 22, 2026', NfTextTone.heading),
          ('21:05:03.120 ERROR no answer', NfTextTone.error),
          ('21:05:01.000 WARNING slow', NfTextTone.warning),
          ('Monday, December 21, 2026', NfTextTone.heading),
          ('09:00:00.000 INFO started', NfTextTone.plain),
        ],
      );
      expect(find.text('21:05:03.120 ERROR no answer'), findsOneWidget);
      expect(find.text('Logs'), findsOneWidget);
    });

    testWidgets('names the days in the language of the app', (tester) async {
      await pump(tester, locale: const Locale('hi'));
      expect(parts(tester)[1].text, contains('दिसंबर'));
      expect(parts(tester)[2].text, '21:05:03.120 ERROR no answer');
    });

    testWidgets('is the same list while it is the same log', (tester) async {
      await pump(tester);
      final before = parts(tester);
      outlets.answer = Completer<String?>();
      await tester.tap(button('Share'));
      await tester.pump();
      expect(parts(tester), same(before));
      (outlets.answer! as Completer<String?>).complete(null);
      await tester.pumpAndSettle();
      expect(read, 1);
    });

    testWidgets("keeps its place through another tab and a tablet's turn", (
      tester,
    ) async {
      log = () => [
        for (var i = 0; i < 400; i++)
          _entry(DateTime(2026, 12, 22, 21, 5, 3, i), 'entry $i'),
      ];
      final at = SettingsPlace.tryParse('app/developer/logs')!;
      // The router hands both layouts the same one.
      final note = SettingsNote();
      addTearDown(note.dispose);
      final onePane = SettingsPlacePage(
        tree: tree,
        place: at,
        onGo: (_) {},
        note: note,
      );
      final show = ValueNotifier<Widget>(onePane);
      addTearDown(show.dispose);
      await pump(
        tester,
        preset: FormFactorPreset.tabletLandscape,
        // The shell keeps a tab's storage while the tab isn't there.
        page: PageStorage(
          bucket: PageStorageBucket(),
          child: ValueListenableBuilder(
            valueListenable: show,
            builder: (context, page, _) => page,
          ),
        ),
      );
      double place() => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(NfTextPage),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;
      await tester.drag(find.byType(NfTextPage), const Offset(0, -900));
      await tester.pumpAndSettle();
      final before = place();
      expect(before, greaterThan(500));

      show.value = const SizedBox.expand();
      await tester.pumpAndSettle();
      expect(find.byType(NfTextPage), findsNothing);
      show.value = onePane;
      await tester.pumpAndSettle();
      expect(place(), before);

      show.value = SettingsScreen(
        tree: tree,
        open: at,
        twoPanes: true,
        onGo: (_) {},
        note: note,
      );
      await tester.pumpAndSettle();
      expect(place(), before);
    });

    testWidgets('says so when there is none', (tester) async {
      log = () => const [];
      await pump(tester);
      expect(
        [for (final part in parts(tester)) part.text],
        [_l10n.settingsLogsNote, _l10n.settingsLogsEmpty],
      );
    });

    testWidgets('can be asked for again when it failed', (tester) async {
      // An Error: Riverpod tries an Exception again by itself.
      log = () => throw StateError('no');
      await pump(tester);
      expect(find.byType(NfTextPage), findsNothing);
      expect(find.text(_l10n.generalError), findsOneWidget);
      log = () => _log;
      await tester.tap(button(_l10n.retry));
      await tester.pumpAndSettle();
      expect(find.byType(NfTextPage), findsOneWidget);
    });

    for (final (preset, locale) in [
      (FormFactorPreset.phonePortrait, const Locale('en')),
      (FormFactorPreset.phoneLandscape, const Locale('kn')),
      (FormFactorPreset.desktopNarrow, const Locale('ar')),
      (FormFactorPreset.tv, const Locale('hi')),
    ]) {
      testWidgets('has room for that at twice the text on ${preset.name} in '
          '${locale.languageCode}', (tester) async {
        log = () => throw StateError('no');
        await pump(tester, preset: preset, locale: locale, textScale: 2);
        expect(tester.takeException(), isNull);
        final again = find.widgetWithText(
          NfButton,
          lookupAppLocalizations(locale).retry,
          skipOffstage: false,
        );
        await tester.ensureVisible(again);
        await tester.pumpAndSettle();
        await tester.tap(again);
        await tester.pumpAndSettle();
        expect(read, 2);
      });
    }

    testWidgets('comes when it is read, and the buttons wait for it', (
      tester,
    ) async {
      final later = Completer<List<LoggedEntry>>();
      log = () => later.future;
      await pump(tester, settle: false);
      expect(find.byType(NfTextPage), findsNothing);
      expect(tester.widget<NfButton>(button('Copy')).onPressed, isNull);
      later.complete(_log);
      await tester.pump();
      await tester.pump();
      expect(find.byType(NfTextPage), findsOneWidget);
      expect(tester.widget<NfButton>(button('Copy')).onPressed, isNotNull);
    });
  });

  group('Copy', () {
    testWidgets('puts the report with the log that is shown on the clipboard', (
      tester,
    ) async {
      final copied = clipboard(tester);
      await pump(tester);
      await tester.tap(button('Copy'));
      await tester.pumpAndSettle();
      expect(copied.single, contains(' 3.0.0 +50\na system\n'));
      expect(copied.single, contains(' E no answer\n'));
      expect(find.text(_l10n.extensionCopied), findsOneWidget);
      expect(busy(tester, 'Copy'), isFalse);
      expect(outlets.sent, isEmpty);
      expect(read, 1);
    });

    testWidgets('leaves the oldest entries out of a long one', (tester) async {
      final copied = clipboard(tester);
      log = () => [
        for (var i = 0; i < 3000; i++)
          _entry(DateTime(2026, 12, 22), 'entry $i of a long log'),
      ];
      await pump(tester);
      await tester.tap(button('Copy'));
      await tester.pumpAndSettle();
      expect(copied.single.length, inInclusiveRange(59000, 60000));
      expect(copied.single, contains('entry 0 of'));
      expect(copied.single, isNot(contains('entry 2999 of')));
    });

    testWidgets('says so when the clipboard fails', (tester) async {
      clipboard(tester, works: false);
      await pump(tester);
      await tester.tap(button('Copy'));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.settingsReportFailed), findsOneWidget);
      expect(busy(tester, 'Copy'), isFalse);
    });
  });

  group('the file', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
    ]) {
      testWidgets('goes to the sheet of the system on ${preset.name}, which '
          'hangs on the button', (tester) async {
        await pump(tester, preset: preset);
        await tester.tap(button('Share'));
        await tester.pumpAndSettle();
        final sent = outlets.sent.single;
        expect(sent.way, 'share');
        expect(sent.name, matches(r'^skystream-report-[\d-]{17}\.txt$'));
        expect(sent.text, contains(' E no answer\n'));
        expect(sent.from, tester.getRect(button('Share')));
        // The sheet has said it.
        expect(find.byWidgetPredicate(_isToast), findsNothing);
      });
    }

    testWidgets('is saved where the person says on a desktop', (tester) async {
      await pump(tester, preset: FormFactorPreset.desktop);
      expect(button('Share'), findsNothing);
      outlets.answer = 'mine.txt';
      await tester.tap(button('Save…'));
      await tester.pumpAndSettle();
      expect(outlets.sent.single.way, 'save');
      expect(outlets.titles, ['Save report']);
      expect(find.text('Saved as mine.txt'), findsOneWidget);
    });

    testWidgets('says nothing when the person leaves the window', (
      tester,
    ) async {
      await pump(tester, preset: FormFactorPreset.desktop);
      outlets.answer = null;
      await tester.tap(button('Save…'));
      await tester.pumpAndSettle();
      expect(outlets.sent, hasLength(1));
      expect(find.byWidgetPredicate(_isToast), findsNothing);
    });

    testWidgets('is made once at a time, and says when it fails', (
      tester,
    ) async {
      final copied = clipboard(tester);
      await pump(tester, preset: FormFactorPreset.desktop);
      final later = Completer<String?>();
      outlets.answer = later;
      await tester.tap(button('Save…'));
      await tester.pump();
      expect(busy(tester, 'Save…'), isTrue);
      await tester.tap(button('Copy'), warnIfMissed: false);
      await tester.pump();
      expect(copied, isEmpty);
      later.completeError(StateError('no room'));
      await tester.pumpAndSettle();
      expect(outlets.sent, hasLength(1));
      expect(busy(tester, 'Save…'), isFalse);
      expect(find.text(_l10n.settingsReportFailed), findsOneWidget);
    });
  });

  group('with keys', () {
    testWidgets('a desktop goes from the header over the buttons into the text '
        'and back', (tester) async {
      await pump(tester, preset: FormFactorPreset.desktop);
      await press(tester, 'D');
      expectFocus('$_page.back');
      await press(tester, 'D');
      expectFocus('$_page.copy');
      await press(tester, 'R');
      expectFocus('$_page.send');
      await press(tester, 'D');
      expectFocus('$_page.text');
      await press(tester, 'U');
      expect(focusedStopId(), startsWith('$_page.'));
      expect(focusedStopId(), isNot('$_page.text'));
    });

    testWidgets('a TV has only the text, which has the focus and scrolls', (
      tester,
    ) async {
      log = () => [
        for (var i = 0; i < 200; i++)
          _entry(DateTime(2026, 12, 22), 'entry $i'),
      ];
      await pump(tester, preset: FormFactorPreset.tv);
      expect(find.byType(NfButton), findsNothing);
      expectFocus('$_page.text');
      final position = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(NfTextPage),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(position.pixels, tvPx(96));
    });
  });

  for (final (preset, locale) in [
    (FormFactorPreset.phonePortrait, const Locale('en')),
    (FormFactorPreset.phoneLandscape, const Locale('kn')),
    (FormFactorPreset.desktopNarrow, const Locale('ar')),
    (FormFactorPreset.tv, const Locale('hi')),
  ]) {
    testWidgets('fits at twice the text on ${preset.name} in '
        '${locale.languageCode}', (tester) async {
      await pump(tester, preset: preset, locale: locale, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(NfTextPage)).height, greaterThan(100));
    });
  }

  group('"Save report"', () {
    test('is a row of a TV alone', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      for (final device in DeviceClass.values) {
        expect(
          saveReportRow.isShown(
            ContainerSettingsScope(container, device: device),
          ),
          device == DeviceClass.tv,
          reason: device.name,
        );
      }
    });

    testWidgets('writes the whole report and says where it is', (tester) async {
      outlets.answer = 'Download/Skystream/report.txt';
      await pump(tester, place: 'app/developer', preset: FormFactorPreset.tv);
      await press(tester, 'D');
      expectFocus('settings-app-developer.report');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      final sent = outlets.sent.single;
      expect(sent.way, 'keep');
      expect(sent.text, contains('\na system\n'));
      expect(
        find.text('Saved as Download/Skystream/report.txt'),
        findsOneWidget,
      );
    });

    for (final (fault, says) in [
      (const FilesNotAllowed(), _l10n.settingsReportNotAllowed),
      (StateError('no room'), _l10n.settingsReportFailed),
    ]) {
      testWidgets('says so when ${fault.runtimeType} keeps it from that', (
        tester,
      ) async {
        outlets.answer = fault;
        await pump(tester, place: 'app/developer', preset: FormFactorPreset.tv);
        await press(tester, 'D');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(find.text(says), findsOneWidget);
      });
    }
  });
}

bool _isToast(Widget widget) =>
    widget.runtimeType.toString().contains('ToastCard');
