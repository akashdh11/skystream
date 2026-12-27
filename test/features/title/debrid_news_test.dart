// Plan 6G, R16: when a play or a save finds out that debrid no longer takes the
// code, the title page says so, once for each time, with a button to where the
// code is entered.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/features/title/presentation/debrid_refused.dart';
import 'package:skystream/features/title/presentation/title_screen.dart';

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

class _Standing extends DebridStandingNotifier {
  _Standing(this._first);

  final DebridStanding _first;

  @override
  DebridStanding build() => _first;

  void turnTo(DebridStanding standing) => state = standing;
}

const _refused = DebridRefused(DebridProvider.realDebrid);
const _accepted = DebridConnected(DebridProvider.realDebrid);

final _says = find.text("Real-Debrid doesn't accept the code any more");

Future<(OpenPage, _Standing)> _open(
  WidgetTester tester, {
  FormFactorPreset? preset,
  DebridStanding first = _accepted,
}) async {
  final standing = _Standing(first);
  final page = await openTitle(
    tester,
    tmdbLoaded(),
    preset: preset,
    more: [debridStandingProvider.overrideWith(() => standing)],
  );
  await page.land();
  await tester.pump(const Duration(seconds: 1));
  return (page, standing);
}

/// Lets a toast come in, or go once its time is over.
Future<void> _wait(WidgetTester tester, int seconds) async {
  await tester.pump();
  for (var i = 0; i < seconds * 2; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('the page says it once each time, and its button goes to '
      "debrid's row in Settings", (tester) async {
    final (page, standing) = await _open(tester);
    expect(_says, findsNothing);
    standing.turnTo(_refused);
    await _wait(tester, 1);
    expect(_says, findsOneWidget);
    await _wait(tester, 8);
    expect(_says, findsNothing);
    // Another play finds the same out: it has been said.
    standing.turnTo(_refused);
    await _wait(tester, 1);
    expect(_says, findsNothing);
    // The code was taken since, and now it isn't again.
    standing
      ..turnTo(_accepted)
      ..turnTo(_refused);
    await _wait(tester, 1);
    expect(_says, findsOneWidget);
    expect(page.navigator.pages, isEmpty);
    await tester.tap(find.text('Settings'));
    await _wait(tester, 8);
    expect(page.navigator.pages, [SettingsPage.accountsDebrid]);
  });

  testWidgets('it waits for the player to close, on every kind of screen', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      await _open(tester, preset: preset);
      final toast = debridRefusedToast(
        tester.element(find.byType(TitleScreen)),
        DebridProvider.allDebrid,
        openSettings: () {},
      );
      expect(toast.waits, isTrue);
      expect(toast.action == null, preset.isTv);
    }
  });

  testWidgets('of two title pages one says it', (tester) async {
    final (page, standing) = await _open(tester);
    final under = tester.element(find.byType(TitleScreen));
    unawaited(
      Navigator.of(under).push<void>(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) =>
              TitleScreen(target: targetOf(page.loaded).target),
        ),
      ),
    );
    await _wait(tester, 1);
    expect(find.byType(TitleScreen, skipOffstage: false), findsNWidgets(2));
    standing.turnTo(_refused);
    await _wait(tester, 1);
    expect(_says, findsOneWidget);
    await _wait(tester, 7);
    expect(_says, findsNothing, reason: 'no second one stood behind it');
  });

  testWidgets('one that was found out before the page opened is not its news', (
    tester,
  ) async {
    await _open(tester, first: _refused);
    await _wait(tester, 1);
    expect(_says, findsNothing);
  });

  testWidgets('a TV names the way: its toast has no button', (tester) async {
    final (page, standing) = await _open(tester, preset: FormFactorPreset.tv);
    standing.turnTo(_refused);
    await _wait(tester, 1);
    expect(find.text('Real-Debrid refuses the code'), findsOneWidget);
    expect(
      find.text('Enter it again under Settings, Accounts, Debrid.'),
      findsOneWidget,
    );
    await _wait(tester, 9);
    expect(page.navigator.pages, isEmpty);
  });
}
