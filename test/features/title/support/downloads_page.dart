// A title's page over downloads that a test drives, and presses on its download
// (plan 4E, Tasks 4E-7 and 4E-8).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfAlert, NfButton;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadStop;

import '../../../support/fake_title_downloads.dart';
import 'page_view_support.dart';
import 'watch_fakes.dart';

/// The button called [label].
Finder buttonCalled(String label) => find.widgetWithText(NfButton, label);

/// The label of each button of the alert, in the order they are read, with a
/// star on one that is busy.
List<String> alertButtons(WidgetTester tester) => [
  for (final button in tester.widgetList<NfButton>(
    find.descendant(of: find.byType(NfAlert), matching: find.byType(NfButton)),
  ))
    '${button.label}${button.busy ? '*' : ''}',
];

/// The page of a title, and presses on its downloads.
final class DownloadsPage {
  DownloadsPage(this.tester, this.page, this.downloads);

  final WidgetTester tester;
  final OpenPage page;
  final FakeTitleDownloads downloads;

  static Future<DownloadsPage> open(
    WidgetTester tester,
    LoadedTitle title, {
    FakeTitleDownloads? downloads,
    FormFactorPreset preset = FormFactorPreset.desktop,
    Size? window,
    double textScale = 1,
    Locale? locale,
    FakeHistory? history,
    List<Override> more = const [],
  }) async {
    final given = downloads ?? FakeTitleDownloads();
    final page = await openTitle(
      tester,
      title,
      downloads: given,
      preset: preset,
      window:
          window ??
          (preset == FormFactorPreset.phonePortrait
              ? const Size(390, 1600)
              : null),
      textScale: textScale,
      locale: locale,
      history: history,
      more: more,
    );
    await page.land();
    final opened = DownloadsPage(tester, page, given);
    await opened.rest();
    return opened;
  }

  /// Lets answers in and the dialogs come to rest, and their buttons take a
  /// press again. Never `pumpAndSettle`: a spinner is never still.
  Future<void> rest() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Puts the focus on the title's own download and presses it.
  Future<void> pressTitle() async {
    final node = FocusManager.instance.rootScope.descendants.firstWhere(
      (node) => stopIdOf(node) == titleDownloadStop,
    );
    node.requestFocus();
    await tester.pump();
    expectFocus(titleDownloadStop);
    await press(tester, 'O');
    await rest();
  }

  /// The provider sends [links].
  Future<void> send(List<StreamResult> links) async {
    page.calls.providerCalls.last.answer(links);
    await rest();
  }

  /// Presses the title's download, whose provider has [links].
  Future<void> begin(List<StreamResult> links) async {
    await pressTitle();
    await send(links);
  }

  /// Presses the button called [label], as a finger does, and lets go on what it
  /// does.
  Future<void> tap(String label) async {
    await tester.tap(buttonCalled(label));
    await rest();
  }

  bool get isOpen => find.byType(NfAlert).evaluate().isNotEmpty;
}
