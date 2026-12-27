// Plan 5B, 5B-R18: the question before a title's download is deleted, to the
// end: the file goes, or stays and only the entry goes. What Library asks about
// several is in test/features/library/downloads_delete_test.dart.
import 'dart:async' show Completer, unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfToastHost;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/delete_question.dart';
import 'package:skystream/common/downloads/title_downloads.dart';

import '../../support/app_golden.dart';
import '../../support/fake_title_downloads.dart';

const _id = DownloadId('https://site.test/ash');
const _done = DownloadState(phase: DownloadPhase.done);

/// A page whose one stop asks.
class _Page {
  _Page(this.tester);

  final WidgetTester tester;
  final downloads = FakeTitleDownloads()..put(_id, _done);
  final answers = <bool>[];

  Future<void> open({
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    String name = 'The Ash Road',
    int? bytes = 1420000000,
    bool isReachable = true,
  }) async {
    await pumpAppScreen(
      tester,
      NfToastHost(
        suppressed: const AlwaysStoppedAnimation(false),
        child: Builder(
          builder: (context) => Center(
            child: TestStop(
              'ask',
              autofocus: true,
              onActivate: () => unawaited(
                deleteDownload(
                  context,
                  downloads,
                  _id,
                  name: name,
                  bytes: bytes,
                  isReachable: isReachable,
                ).then(answers.add),
              ),
            ),
          ),
        ),
      ),
      preset: preset,
    );
    await tester.pump();
    await press(tester, 'O');
    await rest();
  }

  /// Lets the dialog come, and its buttons take a press.
  Future<void> rest() async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> tap(String label) async {
    await tester.tap(find.widgetWithText(NfButton, label));
    await rest();
  }

  bool get isThere => downloads.stateOf(_id) != null;
}

Finder _says(String text) => find.textContaining(text);

void main() {
  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets(
      'it says what goes and how much it frees, starts on Cancel, and '
      'a no leaves everything ($preset)',
      (tester) async {
        final page = _Page(tester);
        await page.open(preset: preset);
        expect(find.text('Delete this download?'), findsOneWidget);
        expect(
          _says(
            'The Ash Road\u2069 will be deleted from this device. That frees '
            '1.4 GB.',
          ),
          findsOneWidget,
        );
        expectFocus('confirm.cancel');
        await press(tester, 'O');
        await page.rest();
        expect(page.answers, [false]);
        expect(page.isThere, isTrue);
        expectFocus('ask');
      },
    );
  }

  testWidgets('a second quick press is no yes', (tester) async {
    final page = _Page(tester);
    await page.open();
    await page.tap('Cancel');
    await press(tester, 'O');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'), warnIfMissed: false);
    await page.rest();
    expect(page.isThere, isTrue);
    await page.tap('Delete');
    expect(page.isThere, isFalse);
    expect(page.answers, [false, true]);
  });

  testWidgets('with no name and no size it still asks', (tester) async {
    final page = _Page(tester);
    await page.open(name: ' ', bytes: null);
    expect(find.text('It will be deleted from this device.'), findsOneWidget);
  });

  testWidgets('a file the system keeps: a second question offers to remove the '
      'entry alone', (tester) async {
    final page = _Page(tester);
    page.downloads.keepsFiles = true;
    await page.open();
    await page.tap('Delete');
    expect(page.answers, isEmpty);
    expect(_says("Couldn't delete"), findsOneWidget);
    expectFocus('confirm.cancel');
    await page.tap('Keep');
    expect(page.answers, [false]);
    expect(page.isThere, isTrue);

    await press(tester, 'O');
    await page.rest();
    await page.tap('Delete');
    await page.tap('Remove');
    expect(page.answers, [false, true]);
    expect(page.isThere, isFalse);
  });

  testWidgets('with its card out it offers the entry alone at once', (
    tester,
  ) async {
    final page = _Page(tester);
    // Asked to delete the file as well, it would refuse.
    page.downloads.keepsFiles = true;
    await page.open(isReachable: false);
    expect(find.text('Remove from the list?'), findsOneWidget);
    expect(
      find.text("Its file can't be reached now, so it stays where it is."),
      findsOneWidget,
    );
    await page.tap('Remove');
    expect(page.answers, [true]);
    expect(page.isThere, isFalse);
  });

  testWidgets('when not even the entry goes, a toast says so', (tester) async {
    final page = _Page(tester);
    await page.open(isReachable: false);
    // It has gone meanwhile, and nothing is there to remove.
    page.downloads.put(_id, null);
    await tester.tap(find.text('Remove'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_says("That can't be removed yet"), findsOneWidget);
    expect(page.answers, [false]);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('a page that is left while it deletes hears of a refusal in a '
      'toast', (tester) async {
    final page = _Page(tester);
    final slow = Completer<void>();
    page.downloads
      ..keepsFiles = true
      ..deleting = slow.future;
    await page.open();
    await page.tap('Delete');
    expect(page.answers, isEmpty);
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            PageRouteBuilder<void>(
              opaque: false,
              pageBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          ),
    );
    await page.rest();
    slow.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_says("couldn't be deleted and stays in the list"), findsOneWidget);
    expect(_says('from the list only'), findsNothing);
    expect(page.answers, [false]);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });
}
