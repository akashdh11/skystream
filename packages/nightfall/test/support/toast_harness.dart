import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show BoxParentData, RenderShiftedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/overlays/nf_toast_host.dart';
import 'package:sky_test/sky_test.dart';

import 'kit_harness.dart';

/// What the toast tests share. `nf_toast_test.dart` holds the brief's own
/// helpers, which are the first four of these.

late NfToastController toasts;
final suppressed = ValueNotifier(false);
Future<void> host(
  WidgetTester t, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  Widget child = const SizedBox.expand(),
  bool reduceMotion = false,
  double textScale = 1.0,
}) async {
  // pumpKit owns the text scale (1C Ruling 107)
  toasts = NfToastController();
  addTearDown(
    toasts.dispose,
  ); // the host never disposes a controller it was given
  await pumpKit(
    t,
    NfToastHost(suppressed: suppressed, controller: toasts, child: child),
    preset: preset,
    direction: direction,
    reduceMotion: reduceMotion,
    textScale: textScale,
  );
}

Rect card(WidgetTester t) => t.getRect(find.byKey(const ValueKey('nf.toast')));

/// The toast card.
final Finder toastCard = find.byKey(const ValueKey('nf.toast'));

/// The key of the widget a test puts in the host as the app, so that the cost
/// of the host is what is not under it.
const ValueKey<String> appKey = ValueKey<String>('app');

/// The nearest [T] above [of].
T above<T extends Widget>(WidgetTester tester, Finder of) =>
    tester.widget<T>(find.ancestor(of: of, matching: find.byType(T)).first);

/// How opaque the toast card is.
double fade(WidgetTester tester) =>
    above<FadeTransition>(tester, toastCard).opacity.value;

/// The elements and the render objects the host adds to the app: all that are
/// under it, but the app, which is the widget keyed [appKey].
(int, int) hostCost(WidgetTester tester) {
  var elements = 0, renders = 0;
  void visit(Element element) {
    if (element.widget.key == appKey) return;
    elements++;
    if (element is RenderObjectElement) renders++;
    element.visitChildren(visit);
  }

  visit(tester.element(find.byType(NfToastHost)));
  return (elements, renders);
}

/// Mounts the host as the app does: above the navigator, in the `around` of
/// `pumpKit`, so there is no `Overlay` and no `Material` above the toast layer.
/// [page] is the home of the navigator.
Future<void> mountApp(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  Widget page = const SizedBox.expand(),
}) async {
  toasts = NfToastController();
  addTearDown(toasts.dispose);
  await pumpKit(
    tester,
    page,
    preset: preset,
    direction: direction,
    around: (navigator) => NfToastHost(
      suppressed: suppressed,
      controller: toasts,
      child: navigator,
    ),
  );
}

/// Where the layer has put the card in the layer, before the card rises: the
/// part that a move of the toast changes.
Offset placed(WidgetTester tester) {
  final layer = tester.renderObject<RenderShiftedBox>(
    find.ancestor(
      of: toastCard,
      matching: find.byType(CustomSingleChildLayout),
    ),
  );
  return (layer.child!.parentData! as BoxParentData).offset;
}
