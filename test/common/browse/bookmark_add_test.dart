// Plan 3E (Ruling 3E-44, M3): one helper for a browse surface's bookmark
// add, addBookmarkWithToast, which the grid page's cards, Home's hero and
// Home's rails add through: the toggle's add under the caller's scope, and a
// toast that says a failed add failed, once.
//
// The toggle is faked: its own rules are bookmark_toggle_test.dart's. The
// title and its address are made up.
import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfToastHost;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, ProviderTitle;
import 'package:sky_data/sky_data.dart' show Bookmark;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart';
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';

import '../../support/app_golden.dart';

/// The address the title is listed by.
const _address = 'https://listing.test/title/1';

/// A provider's title, listed by [_address].
const _item = BrowseItem(
  title: 'A Title',
  target: ProviderTitle(
    ExtensionId(ExtensionSystem.skystream, 'dev.skystream.listing'),
    _address,
    name: 'A Title',
  ),
);

/// What a failed add says.
const _failed = "Couldn't add to bookmarks";

/// The toggle, faked: each add is noted with the scope its load runs under,
/// and answered when the case completes it.
final class _Toggle implements BookmarkToggle {
  final adds = <({BrowseItem item, String madeFrom, CallScope scope})>[];
  final answers = <Completer<bool>>[];

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) {
    adds.add((item: item, madeFrom: madeFrom, scope: scope));
    final answer = Completer<bool>();
    answers.add(answer);
    return answer.future;
  }

  @override
  Future<void> remove(Bookmark bookmark) async {}
}

/// Pumps a page under a toast host, as the app's, shown while [shown] says
/// so; gives the page's context.
Future<BuildContext> _pump(
  WidgetTester tester, {
  ValueListenable<bool>? shown,
}) async {
  late BuildContext page;
  Widget child = Builder(
    builder: (context) {
      page = context;
      return const SizedBox.expand();
    },
  );
  if (shown != null) {
    child = ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, page) => on ? page! : const SizedBox.shrink(),
      child: child,
    );
  }
  await pumpAppScreen(
    tester,
    NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: child,
    ),
  );
  return page;
}

void main() {
  testWidgets('it toasts a failed add once and nothing on success, its load '
      "under the caller's scope (Ruling 3E-44, M3)", (tester) async {
    final context = await _pump(tester);
    final toggle = _Toggle();
    final parent = CallScope();

    // An add that succeeds: added, and nothing said.
    final added = addBookmarkWithToast(
      context,
      toggle,
      _item,
      madeFrom: _address,
      parent: parent,
    );
    expect(toggle.adds.single.item, _item);
    expect(toggle.adds.single.madeFrom, _address);
    final scope = toggle.adds.single.scope;
    expect(scope.isCancelled, isFalse);
    toggle.answers.single.complete(true);
    expect(await added, isTrue);
    await tester.pump();
    expect(find.text(_failed), findsNothing);
    // The load for its key runs on for as long as the caller is there.
    parent.cancel();
    expect(scope.isCancelled, isTrue);

    // An add that fails: one toast says so.
    final another = CallScope();
    final failed = addBookmarkWithToast(
      context,
      toggle,
      _item,
      madeFrom: _address,
      parent: another,
    );
    toggle.answers.last.complete(false);
    expect(await failed, isFalse);
    await tester.pump();
    expect(find.text(_failed), findsOneWidget);
    // Gone after its dwell, as an error toast goes.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(_failed), findsNothing);

    // A load the caller no longer wants is cancelled with the caller's
    // scope, as a page's adds are as it goes.
    final third = CallScope();
    unawaited(
      addBookmarkWithToast(
        context,
        toggle,
        _item,
        madeFrom: _address,
        parent: third,
      ),
    );
    third.cancel();
    expect(toggle.adds.last.scope.isCancelled, isTrue);
    toggle.answers.last.complete(true);
    await tester.pump();
    expect(find.text(_failed), findsNothing);
  });

  testWidgets('an add that fails once its page has gone says nothing, and '
      'nothing throws', (tester) async {
    final shown = ValueNotifier<bool>(true);
    addTearDown(shown.dispose);
    final context = await _pump(tester, shown: shown);
    final toggle = _Toggle();
    final failed = addBookmarkWithToast(
      context,
      toggle,
      _item,
      madeFrom: _address,
    );
    shown.value = false;
    await tester.pump();
    toggle.answers.single.complete(false);
    expect(await failed, isFalse);
    await tester.pump();
    expect(find.text(_failed), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
