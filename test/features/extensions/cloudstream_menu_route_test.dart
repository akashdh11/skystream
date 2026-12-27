// The guard on a dropdown's menu route (plan 2F-10, the review's Minor 1):
// `showNfMenu` returns no route, so a dropdown reads the route on top of the
// root navigator just before and just after it asks for its menu. It keeps the
// one after as its menu's only when that is a new route and not its own, so a
// dropdown that goes never removes a route that is not its menu's.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/extensions/presentation/cloudstream_window_view.dart';

void main() {
  test("a dropdown keeps as its menu's route only a new route on top: never "
      "the one on top before it, nor the dropdown's own", () {
    Route<Object?> route() =>
        PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox());
    final before = route(), own = route(), menu = route();
    expect(
      cloudStreamMenuRoute(before: before, after: menu, own: own),
      same(menu),
    );
    expect(
      cloudStreamMenuRoute(before: before, after: before, own: own),
      isNull,
      reason: 'the menu opened no route',
    );
    expect(
      cloudStreamMenuRoute(before: null, after: own, own: own),
      isNull,
      reason: "the dropdown's own route",
    );
    expect(cloudStreamMenuRoute(before: own, after: null, own: own), isNull);
  });
}
