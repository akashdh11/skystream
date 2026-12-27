import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfTheme;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/nav/nf_bottom_pill.dart';
import 'package:nightfall/src/kit/nav/nf_nav_item.dart';
import 'package:nightfall/src/overlays/nf_presenters.dart'
    show showNfSheet, showNfSideSheet, showNfTvPanel;
import 'package:nightfall/src/overlays/nf_surfaces.dart'
    show NfSheetSurface, NfSideSheetSurface, NfTvPanelSurface;
import 'package:nightfall/src/overlays/nf_toast.dart';
import 'package:nightfall/src/overlays/nf_toast_host.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/toast_harness.dart';

/// The edges that the kit's own pill, sheets, side sheets and panels register
/// with the toast host, and that the host's other owners follow: each is read from
/// where it is drawn, and only while it is onstage (1C Rulings 142 and 147). The
/// placement they feed is in `nf_toast_clearances_test.dart`, and the pure rules
/// in `nf_toast_placement_test.dart`.
const _barKey = ValueKey<String>('bar');

void main() {
  setUp(() => suppressed.value = false);

  group(
    'the kit\'s own edge owners register their clearances (1C Ruling 142)',
    () {
      testWidgets(
        'a bottom pill owns the bottom of the window up to its top edge, and the toast follows it as it shrinks',
        (tester) async {
          addTearDown(tester.view.resetPadding);
          final compact = ValueNotifier<bool>(false);
          addTearDown(compact.dispose);
          await host(
            tester,
            child: ValueListenableBuilder<bool>(
              valueListenable: compact,
              builder: (context, on, _) => NfBottomPill(
                items: _pillItems,
                currentId: 'home',
                onSelect: (_) {},
                search: _pillSearch,
                compact: on,
              ),
            ),
          );
          tester.view.padding = const FakeViewPadding(bottom: 3 * 34);
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          final pill = find.byKey(const ValueKey('nf.pill'));
          // The pill's 60 on the 34 of inset.
          expect(tester.getRect(pill).top, 844 - 34 - 60);
          expect(card(tester).bottom, tester.getRect(pill).top - 12);
          compact.value = true;
          final bottoms = <double>[];
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            bottoms.add(card(tester).bottom);
          }
          await tester.pumpAndSettle();
          expect(tester.getSize(pill).height, 44);
          expect(card(tester).bottom, tester.getRect(pill).top - 12);
          // It came down with the pill: no step back, and some of the way.
          expect(bottoms, orderedEquals([...bottoms]..sort()));
          expect(bottoms.first, lessThan(card(tester).bottom));
          expect(bottoms.toSet().length, greaterThan(3));
        },
      );
      testWidgets(
        'a bar over the bottom pill stands 8 dp over it, goes down with it as it shrinks, and the toast keeps clear of it',
        (tester) async {
          final compact = ValueNotifier<bool>(false);
          addTearDown(compact.dispose);
          final above = ValueNotifier<bool>(false);
          addTearDown(above.dispose);
          await host(
            tester,
            child: ListenableBuilder(
              listenable: Listenable.merge([compact, above]),
              builder: (context, _) => NfBottomPill(
                items: _pillItems,
                currentId: 'home',
                onSelect: (_) {},
                search: _pillSearch,
                compact: compact.value,
                above: above.value
                    ? const SizedBox(key: _barKey, width: 320, height: 60)
                    : null,
              ),
            ),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          final pill = find.byKey(const ValueKey('nf.pill'));
          final alone = tester.getRect(pill);
          final pair = tester.element(pill);
          above.value = true;
          await tester.pumpAndSettle();
          expect(tester.getRect(pill), alone);
          expect(tester.element(pill), same(pair));
          Rect bar() => tester.getRect(find.byKey(_barKey));
          expect(bar().bottom, alone.top - 8);
          expect(bar().center.dx, 390 / 2);
          expect(card(tester).bottom, bar().top - 12);
          compact.value = true;
          await tester.pumpAndSettle();
          // Search's box of 48 dp is 2 dp higher than the pill of 44.
          expect(bar().bottom, tester.getRect(pill).top - 8 - 2);
          expect(card(tester).bottom, bar().top - 12);
          above.value = false;
          await tester.pumpAndSettle();
          expect(card(tester).bottom, tester.getRect(pill).top - 12);
        },
      );
      testWidgets(
        'a bottom sheet owns the bottom of the window up to its top edge, the keyboard under it included',
        (tester) async {
          addTearDown(tester.view.resetViewInsets);
          await mountApp(tester, page: const SizedBox.expand(key: appKey));
          unawaited(
            showNfSheet<void>(
              tester.element(find.byKey(appKey)),
              title: 'Sort',
              builder: (context) =>
                  const SizedBox(height: 120, child: Text('Sheet body')),
            ),
          );
          await tester.pumpAndSettle();
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          final sheet = find.byType(NfSheetSurface);
          expect(card(tester).bottom, tester.getRect(sheet).top - 12);
          expect(tester.getRect(sheet).top, lessThan(844 - 120));
          // The sheet rises above the keyboard, and the toast with it.
          tester.view.viewInsets = const FakeViewPadding(bottom: 3 * 300);
          await tester.pumpAndSettle();
          expect(tester.getRect(sheet).bottom, 844 - 300);
          expect(card(tester).bottom, tester.getRect(sheet).top - 12);
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          // It goes when the sheet does.
          Navigator.of(tester.element(find.byKey(appKey))).pop();
          await tester.pumpAndSettle();
          expect(find.byType(NfSheetSurface), findsNothing);
          expect(card(tester).bottom, 844 - 16);
        },
      );
      testWidgets(
        'a sheet that takes more than 60 % of the height sends the toast to the top',
        (tester) async {
          await mountApp(tester, page: const SizedBox.expand(key: appKey));
          unawaited(
            showNfSheet<void>(
              tester.element(find.byKey(appKey)),
              title: 'Sort',
              builder: (context) => const SizedBox(height: 560),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getSize(find.byType(NfSheetSurface)).height,
            greaterThan(.6 * 844),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester).top, 8);
        },
      );
      testWidgets(
        'a side sheet owns the end of the window by its width: the toast is centred in the room left of it, and right of it in right-to-left text',
        (tester) async {
          for (final direction in TextDirection.values) {
            await mountApp(
              tester,
              preset: FormFactorPreset.desktop,
              direction: direction,
              page: const SizedBox.expand(key: appKey),
            );
            unawaited(
              showNfSideSheet<void>(
                tester.element(find.byKey(appKey)),
                title: 'Filters',
                builder: (context) => const Text('Side body'),
              ),
            );
            await tester.pumpAndSettle();
            toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
            await tester.pumpAndSettle();
            const room = (1440 - 400) / 2;
            expect(
              card(tester).center.dx,
              direction == TextDirection.ltr ? room : 400 + room,
              reason: direction.name,
            );
            Navigator.of(tester.element(find.byKey(appKey))).pop();
            await tester.pumpAndSettle();
            expect(
              card(tester).center.dx,
              720,
              reason: '${direction.name}: closed',
            );
          }
        },
      );
      testWidgets(
        'a TV panel owns the end of the window by its width: the toast keeps 24 dp from it',
        (tester) async {
          await mountApp(
            tester,
            preset: FormFactorPreset.tv,
            page: const SizedBox.expand(key: appKey),
          );
          unawaited(
            showNfTvPanel<void>(
              tester.element(find.byKey(appKey)),
              title: 'Sources',
              builder: (context) =>
                  NfButton(label: 'First', autofocus: true, onPressed: () {}),
            ),
          );
          await tester.pumpAndSettle();
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester).right, 960 - 360 - 24);
        },
      );
      testWidgets(
        'a clearance at the bottom that is drawn reaches from the window\'s edge to where its child is, and follows the child when something else moves it',
        (tester) async {
          final lift = ValueNotifier<double>(50);
          addTearDown(lift.dispose);
          await host(
            tester,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ValueListenableBuilder<double>(
                valueListenable: lift,
                builder: (context, v, _) => Padding(
                  padding: EdgeInsets.only(bottom: v),
                  // 100 high, and 50 up: it reaches 150, not 100.
                  child: const NfToastClearance.drawnBottom(
                    child: SizedBox(width: 100, height: 100),
                  ),
                ),
              ),
            ),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester).bottom, 844 - 150 - 12);
          // The child is not laid out again when its parent moves it.
          lift.value = 80;
          await tester.pumpAndSettle();
          expect(card(tester).bottom, 844 - 180 - 12);
          lift.value = 0;
          await tester.pumpAndSettle();
          expect(card(tester).bottom, 844 - 100 - 12);
        },
      );
      testWidgets(
        'a clearance that is moving to a height reaches where the top will stand, from where the bottom is drawn',
        (tester) async {
          await host(
            tester,
            child: const Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.only(bottom: 20),
                child: NfToastClearance.drawnBottom(
                  restHeight: 100,
                  child: SizedBox(width: 100, height: 60),
                ),
              ),
            ),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester).bottom, 844 - 120 - 12);
        },
      );
      testWidgets(
        'a clearance at the end that is drawn reaches from the window\'s end edge to where its child is, in both directions',
        (tester) async {
          for (final direction in TextDirection.values) {
            await host(
              tester,
              preset: FormFactorPreset.desktop,
              direction: direction,
              child: const Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(end: 30),
                  child: NfToastClearance.drawnEnd(
                    child: SizedBox(width: 200, height: 100),
                  ),
                ),
              ),
            );
            toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
            await tester.pumpAndSettle();
            // 230 from the end edge: the room is what is left of it.
            const room = (1440 - 230) / 2;
            expect(
              card(tester).center.dx,
              direction == TextDirection.ltr ? room : 230 + room,
              reason: direction.name,
            );
          }
        },
      );
      testWidgets(
        'a clearance that is drawn above the keyboard leaves the keyboard out of its reach, and the placement adds it',
        (tester) async {
          addTearDown(tester.view.resetViewInsets);
          await host(
            tester,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Builder(
                builder: (context) => Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: const NfToastClearance.drawnBottom(
                    aboveKeyboard: true,
                    child: SizedBox(width: 100, height: 150),
                  ),
                ),
              ),
            ),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester).bottom, 844 - 150 - 12);
          tester.view.viewInsets = const FakeViewPadding(bottom: 3 * 300);
          await tester.pumpAndSettle();
          expect(card(tester).bottom, 844 - 300 - 150 - 12);
        },
      );
      testWidgets(
        'with no host above them the surfaces and the pill register nothing and break nothing',
        (tester) async {
          await pumpKit(
            tester,
            Stack(
              children: [
                const SizedBox.expand(key: appKey),
                Align(
                  alignment: AlignmentDirectional.bottomCenter,
                  child: NfBottomPill(
                    items: _pillItems,
                    currentId: 'home',
                    onSelect: (_) {},
                    search: _pillSearch,
                  ),
                ),
              ],
            ),
          );
          expect(tester.takeException(), isNull);
          unawaited(
            showNfSheet<void>(
              tester.element(find.byKey(appKey)),
              builder: (context) => const SizedBox(height: 100),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(NfSheetSurface), findsOneWidget);
          Navigator.of(tester.element(find.byKey(appKey))).pop();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final (preset, show)
              in <(FormFactorPreset, Future<void> Function(BuildContext))>[
                (
                  FormFactorPreset.desktop,
                  (context) => showNfSideSheet<void>(
                    context,
                    builder: (context) => const Text('Side'),
                  ),
                ),
                (
                  FormFactorPreset.tv,
                  (context) => showNfTvPanel<void>(
                    context,
                    builder: (context) => NfButton(
                      label: 'First',
                      autofocus: true,
                      onPressed: () {},
                    ),
                  ),
                ),
              ]) {
            await pumpKit(
              tester,
              const SizedBox.expand(key: appKey),
              preset: preset,
            );
            unawaited(show(tester.element(find.byKey(appKey))));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: preset.name);
          }
        },
      );
    },
  );

  // 1C-19 review (backlog c18).
  group('the card in a room narrower than itself, and under the status bar', () {
    for (final (width, scale) in [(600.0, 2.0), (520.0, 1.0)]) {
      testWidgets(
        'beside a side sheet in a $width dp window at ${(scale * 100).round()} % the card keeps its least width, overlaps the sheet, and does not overflow',
        (tester) async {
          toasts = NfToastController();
          addTearDown(toasts.dispose);
          await pumpKit(
            tester,
            const SizedBox.expand(key: appKey),
            preset: FormFactorPreset.desktop,
            textScale: scale,
            around: (navigator) => NfToastHost(
              suppressed: suppressed,
              controller: toasts,
              child: navigator,
            ),
          );
          tester.view.physicalSize =
              Size(width, 900) * tester.view.devicePixelRatio;
          await tester.pumpAndSettle();
          unawaited(
            showNfSideSheet<void>(
              tester.element(find.byKey(appKey)),
              title: 'Details',
              builder: (context) => const SizedBox(height: 100),
            ),
          );
          await tester.pumpAndSettle();
          toasts.show(
            NfToast(
              'Removed Glass Harbor from history',
              title: 'Watch History',
              duration: const Duration(minutes: 1),
              action: NfToastAction(label: 'Undo', onPressed: () {}),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final box = card(tester);
          // The desktop's least width, 280: in the window less its side
          // clearances, and over the sheet where the room is narrower.
          expect(box.width, 280);
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(width));
        },
      );
    }

    testWidgets(
      'a phone toast above a tall sheet with the keyboard up lands 8 dp under the status bar, not on it (P13)',
      (tester) async {
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.view.resetPadding);
        for (final height in [380.0, 600.0]) {
          toasts = NfToastController();
          addTearDown(toasts.dispose);
          await pumpKit(
            tester,
            const SizedBox.expand(key: appKey),
            around: (navigator) => NfToastHost(
              suppressed: suppressed,
              controller: toasts,
              child: navigator,
            ),
          );
          tester.view.padding = const FakeViewPadding(
            top: 3 * 47,
            bottom: 3 * 34,
          );
          tester.view.viewInsets = const FakeViewPadding(bottom: 3 * 336);
          await tester.pumpAndSettle();
          unawaited(
            showNfSheet<void>(
              tester.element(find.byKey(appKey)),
              title: 'Add repository',
              builder: (context) => SizedBox(height: height),
            ),
          );
          await tester.pumpAndSettle();
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester).top, 47 + 8, reason: 'content $height');
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
        }
      },
    );
  });

  group('registrations follow what is drawn (1C Ruling 147)', () {
    // A page that covers what is under it.
    PageRouteBuilder<void> coverPage() => PageRouteBuilder<void>(
      opaque: true,
      pageBuilder: (context, animation, secondary) => const ColoredBox(
        color: Color(0xFF000000),
        child: SizedBox.expand(key: _coverKey),
      ),
    );

    testWidgets(
      'a pill that a page covers registers nothing: a toast on the page is at rest, and the pill takes the toast back when it is uncovered',
      (tester) async {
        addTearDown(tester.view.resetPadding);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        await pumpKit(
          tester,
          Stack(
            children: [
              const SizedBox.expand(key: appKey),
              Align(
                alignment: AlignmentDirectional.bottomCenter,
                child: NfBottomPill(
                  items: _pillItems,
                  currentId: 'home',
                  onSelect: (_) {},
                  search: _pillSearch,
                ),
              ),
            ],
          ),
          around: (navigator) => NfToastHost(
            suppressed: suppressed,
            controller: toasts,
            child: navigator,
          ),
        );
        tester.view.padding = const FakeViewPadding(bottom: 3 * 34);
        await tester.pumpAndSettle();
        toasts.show(
          const NfToast('On the shell', duration: Duration(minutes: 1)),
        );
        await tester.pumpAndSettle();
        final pill = find.byKey(const ValueKey('nf.pill'));
        expect(card(tester).bottom, tester.getRect(pill).top - 12);
        unawaited(
          Navigator.of(tester.element(find.byKey(appKey))).push(coverPage()),
        );
        await tester.pumpAndSettle();
        // The pill is still mounted under the page, and nobody draws it.
        expect(find.byType(NfBottomPill), findsNothing);
        expect(find.byType(NfBottomPill, skipOffstage: false), findsOneWidget);
        expect(card(tester).bottom, 844 - 34 - 16);
        Navigator.of(tester.element(find.byKey(_coverKey))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(NfBottomPill), findsOneWidget);
        expect(card(tester).bottom, tester.getRect(pill).top - 12);
      },
    );
    testWidgets(
      'a sheet that a page covers registers nothing, and one that is on top does',
      (tester) async {
        await mountApp(tester, page: const SizedBox.expand(key: appKey));
        unawaited(
          showNfSheet<void>(
            tester.element(find.byKey(appKey)),
            title: 'Sort',
            builder: (context) => const SizedBox(
              height: 200,
              child: SizedBox.expand(key: _sheetBody),
            ),
          ),
        );
        await tester.pumpAndSettle();
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        final sheet = find.byType(NfSheetSurface);
        expect(card(tester).bottom, tester.getRect(sheet).top - 12);
        unawaited(
          Navigator.of(tester.element(find.byKey(_sheetBody)))
              .push(coverPage()),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NfSheetSurface), findsNothing);
        expect(card(tester).bottom, 844 - 16);
        Navigator.of(tester.element(find.byKey(_coverKey))).pop();
        await tester.pumpAndSettle();
        expect(card(tester).bottom, tester.getRect(sheet).top - 12);
      },
    );
    testWidgets(
      'a pill inside a SafeArea registers what it covers, the inset that the SafeArea takes included, and follows the inset when it changes',
      (tester) async {
        addTearDown(tester.view.resetPadding);
        for (final safe in [false, true]) {
          final pill = Align(
            alignment: AlignmentDirectional.bottomCenter,
            child: NfBottomPill(
              items: _pillItems,
              currentId: 'home',
              onSelect: (_) {},
              search: _pillSearch,
            ),
          );
          await host(tester, child: safe ? SafeArea(child: pill) : pill);
          tester.view.padding = const FakeViewPadding(bottom: 3 * 34);
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          final top = tester.getRect(find.byKey(const ValueKey('nf.pill'))).top;
          // On the inset. Inside a SafeArea it sees none, and keeps its least 8.
          final lift = safe ? 8 : 0;
          expect(top, 844 - 34 - lift - 60, reason: 'safe area: $safe');
          expect(card(tester).bottom, top - 12, reason: 'safe area: $safe');
          if (safe) {
            // The inset goes, and the pill and the toast with it.
            tester.view.padding = FakeViewPadding.zero;
            await tester.pumpAndSettle();
            final low = tester.getRect(find.byKey(const ValueKey('nf.pill')));
            expect(low.top, 844 - 8 - 60);
            expect(card(tester).bottom, low.top - 12);
          }
        }
      },
    );
    testWidgets(
      'on iOS the pill lies partly in the safe area, and the toast keeps clear of it there',
      (tester) async {
        addTearDown(tester.view.resetPadding);
        await host(
          tester,
          child: NfBottomPill(
            items: _pillItems,
            currentId: 'home',
            onSelect: (_) {},
            search: _pillSearch,
          ),
        );
        tester.view.padding = const FakeViewPadding(bottom: 3 * 34);
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        final pill = tester.getRect(find.byKey(const ValueKey('nf.pill')));
        expect(pill.bottom, 844 - 21);
        expect(card(tester).bottom, pill.top - 12);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
    testWidgets(
      'a surface drawn on its own registers nothing: the toast stays at rest beside a sheet, a side sheet and a panel that no route presents',
      (tester) async {
        for (final (preset, surface, align, atRest)
            in <(FormFactorPreset, Widget, AlignmentGeometry, Matcher)>[
              (
                FormFactorPreset.phonePortrait,
                const NfSheetSurface(
                  title: 'Sort',
                  child: SizedBox(height: 200),
                ),
                AlignmentDirectional.bottomCenter,
                predicate<Rect>((r) => r.bottom == 844 - 16, 'rests at 828'),
              ),
              (
                FormFactorPreset.desktop,
                const NfSideSheetSurface(
                  title: 'Filters',
                  child: SizedBox(height: 200),
                ),
                AlignmentDirectional.centerEnd,
                predicate<Rect>((r) => r.center.dx == 720, 'is centred'),
              ),
              (
                FormFactorPreset.tv,
                const NfTvPanelSurface(
                  title: 'Sources',
                  child: SizedBox(height: 200),
                ),
                AlignmentDirectional.centerEnd,
                predicate<Rect>((r) => r.right == 960 - 48, 'rests at 48'),
              ),
            ]) {
          await host(
            tester,
            preset: preset,
            child: Align(alignment: align, child: surface),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester), atRest, reason: preset.name);
        }
      },
    );
    testWidgets(
      'a clearance holds only while its owner is onstage, whatever it is given',
      (tester) async {
        final onstage = ValueNotifier<bool>(false);
        addTearDown(onstage.dispose);
        await host(
          tester,
          child: ValueListenableBuilder<bool>(
            valueListenable: onstage,
            builder: (context, on, _) => TickerMode(
              enabled: on,
              child: const NfToastClearance(
                bottom: 96,
                child: SizedBox.expand(),
              ),
            ),
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 16);
        onstage.value = true;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 96 - 12);
        onstage.value = false;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 16);
      },
    );
    testWidgets(
      'a keyboard that rises under an open sheet never pushes the toast onto it: the gap is 12 dp on every frame',
      (tester) async {
        addTearDown(tester.view.resetViewInsets);
        await mountApp(tester, page: const SizedBox.expand(key: appKey));
        unawaited(
          showNfSheet<void>(
            tester.element(find.byKey(appKey)),
            title: 'Sort',
            builder: (context) => const SizedBox(height: 120),
          ),
        );
        await tester.pumpAndSettle();
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        final sheet = find.byType(NfSheetSurface);
        for (var i = 1; i <= 15; i++) {
          tester.view.viewInsets = FakeViewPadding(bottom: 3.0 * 20 * i);
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            tester.getRect(sheet).top - card(tester).bottom,
            closeTo(12, 1e-6),
            reason: 'frame $i',
          );
        }
        await tester.pumpAndSettle();
        expect(
          tester.getRect(sheet).top - card(tester).bottom,
          closeTo(12, 1e-6),
        );
      },
    );
    testWidgets(
      'the pill and the toast never overlap while the pill grows and shrinks',
      (tester) async {
        addTearDown(tester.view.resetPadding);
        final compact = ValueNotifier<bool>(true);
        addTearDown(compact.dispose);
        await host(
          tester,
          child: ValueListenableBuilder<bool>(
            valueListenable: compact,
            builder: (context, on, _) => Align(
              alignment: AlignmentDirectional.bottomCenter,
              child: NfBottomPill(
                items: _pillItems,
                currentId: 'home',
                onSelect: (_) {},
                search: _pillSearch,
                compact: on,
              ),
            ),
          ),
        );
        tester.view.padding = const FakeViewPadding(bottom: 3 * 34);
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        final pill = find.byKey(const ValueKey('nf.pill'));
        for (final grow in [false, true]) {
          compact.value = grow;
          var tightest = double.infinity;
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            tightest = math.min(
              tightest,
              tester.getRect(pill).top - card(tester).bottom,
            );
          }
          await tester.pumpAndSettle();
          expect(
            tightest,
            greaterThanOrEqualTo(0),
            reason: grow ? 'the pill shrinks' : 'the pill grows',
          );
          expect(
            tester.getRect(pill).top - card(tester).bottom,
            closeTo(12, 1e-6),
          );
        }
      },
    );
    testWidgets(
      'off a TV the layer never reads what has focus: the value its layout holds stays empty, and on a TV it holds the box',
      (tester) async {
        for (final (preset, watched) in <(FormFactorPreset, bool)>[
          (FormFactorPreset.phonePortrait, false),
          (FormFactorPreset.tabletPortrait, false),
          (FormFactorPreset.desktop, false),
          (FormFactorPreset.tv, true),
        ]) {
          final under = FocusNode(debugLabel: 'under');
          final away = FocusNode(debugLabel: 'away');
          addTearDown(under.dispose);
          addTearDown(away.dispose);
          await host(
            tester,
            preset: preset,
            child: Stack(
              children: [
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  child: NfButton(
                    label: 'Retry',
                    focusNode: under,
                    onPressed: () {},
                  ),
                ),
                PositionedDirectional(
                  start: 40,
                  top: 40,
                  child: NfButton(
                    label: 'Menu',
                    focusNode: away,
                    autofocus: true,
                    onPressed: () {},
                  ),
                ),
              ],
            ),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          under.requestFocus();
          await tester.pumpAndSettle();
          final layout =
              tester
                      .widget<CustomSingleChildLayout>(
                        find.ancestor(
                          of: toastCard,
                          matching: find.byType(CustomSingleChildLayout),
                        ),
                      )
                      .delegate
                  as dynamic;
          final Rect? read = layout.focus.value as Rect?;
          expect(read != null, watched, reason: preset.name);
        }
      },
    );
    testWidgets(
      'a toast that comes in the frame that brings an owner, or takes one away, is placed with what is there, and nothing is read from an owner that has no size yet or is going',
      (tester) async {
        final owned = ValueNotifier<bool>(false);
        addTearDown(owned.dispose);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        // The builder is above the host, so it is built first: the owner is
        // made, or taken out of the tree, before the layer of the toast is. A
        // new owner has no size until it is laid out, and one that has been
        // taken out waits for the end of the frame to be disposed.
        await pumpKit(
          tester,
          const SizedBox.expand(),
          around: (navigator) => ValueListenableBuilder<bool>(
            valueListenable: owned,
            builder: (context, on, _) => NfToastHost(
              suppressed: suppressed,
              controller: toasts,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  navigator,
                  if (on)
                    const Align(
                      alignment: AlignmentDirectional.bottomCenter,
                      child: NfToastClearance.drawnBottom(
                        child: SizedBox(width: 120, height: 96),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        owned.value = true;
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'brought');
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 96 - 12);
        toasts.dismissCurrent();
        await tester.pumpAndSettle();
        expect(toastCard, findsNothing);
        owned.value = false;
        toasts.show(const NfToast('Again', duration: Duration(minutes: 1)));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'taken away');
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 16);
      },
    );
    testWidgets(
      'an owner that is drawn outside the host registers nothing, and nothing is thrown',
      (tester) async {
        final portal = OverlayPortalController();
        await host(
          tester,
          child: OverlayPortal(
            controller: portal,
            // Drawn by the overlay of the navigator, which lies above the host,
            // and not by the host.
            overlayChildBuilder: (context) => const Align(
              alignment: AlignmentDirectional.bottomCenter,
              child: NfToastClearance.drawnBottom(
                child: SizedBox(key: _portalBody, width: 120, height: 96),
              ),
            ),
            child: const SizedBox.expand(),
          ),
        );
        portal.show();
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byKey(_portalBody)).bottom, 844);
        expect(card(tester).bottom, 844 - 16);
      },
    );
    testWidgets(
      'a clearance that a tab or a Visibility hides registers nothing, and takes the toast back when it is shown',
      (tester) async {
        final shown = ValueNotifier<int>(0);
        addTearDown(shown.dispose);
        await host(
          tester,
          child: ValueListenableBuilder<int>(
            valueListenable: shown,
            builder: (context, on, _) => Stack(
              fit: StackFit.expand,
              children: [
                IndexedStack(
                  index: on == 1 ? 1 : 0,
                  children: const [
                    NfToastClearance(bottom: 200, child: SizedBox.expand()),
                    NfToastClearance(bottom: 96, child: SizedBox.expand()),
                  ],
                ),
                // Hidden, laid out, and with its tickers on.
                Visibility.maintain(
                  visible: on == 2,
                  child: const NfToastClearance(
                    bottom: 300,
                    child: SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 200 - 12, reason: 'the first tab');
        shown.value = 1;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 96 - 12, reason: 'the second tab');
        shown.value = 2;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 300 - 12, reason: 'shown');
        shown.value = 0;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 200 - 12, reason: 'hidden again');
      },
    );
    testWidgets(
      'a sheet under an app that keeps the keyboard out of its media: the toast clears the sheet by the keyboard that the placement sees',
      (tester) async {
        addTearDown(tester.view.resetViewInsets);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        await pumpKit(
          tester,
          const SizedBox.expand(key: appKey),
          around: (navigator) => Builder(
            builder: (context) => MediaQuery.removeViewInsets(
              context: context,
              removeBottom: true,
              child: NfToastHost(
                suppressed: suppressed,
                controller: toasts,
                child: navigator,
              ),
            ),
          ),
        );
        unawaited(
          showNfSheet<void>(
            tester.element(find.byKey(appKey)),
            title: 'Sort',
            builder: (context) => const SizedBox(height: 120),
          ),
        );
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 3 * 300);
        await tester.pumpAndSettle();
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        final sheet = tester.getRect(find.byType(NfSheetSurface));
        // The keyboard is not in the media, so the sheet lies on the bottom of
        // the window, and the toast lies 12 dp above it.
        expect(sheet.bottom, 844);
        expect(sheet.top - card(tester).bottom, closeTo(12, 1e-6));
      },
    );
    testWidgets(
      'a toast that comes while a sheet is open is above it from its first frame',
      (tester) async {
        await mountApp(tester, page: const SizedBox.expand(key: appKey));
        unawaited(
          showNfSheet<void>(
            tester.element(find.byKey(appKey)),
            title: 'Sort',
            builder: (context) => const SizedBox(height: 200),
          ),
        );
        await tester.pumpAndSettle();
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pump();
        final first = placed(tester);
        await tester.pumpAndSettle();
        expect(placed(tester), first);
        expect(
          card(tester).bottom,
          tester.getRect(find.byType(NfSheetSurface)).top - 12,
        );
      },
    );
    testWidgets(
      'a toast and a sheet that come in the same frame: the toast finds its place in the frames after, and does not glide to it',
      (tester) async {
        await mountApp(tester, page: const SizedBox.expand(key: appKey));
        unawaited(
          showNfSheet<void>(
            tester.element(find.byKey(appKey)),
            title: 'Sort',
            builder: (context) => const SizedBox(height: 200),
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        final seen = <double>[];
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          seen.add(placed(tester).dy);
        }
        await tester.pumpAndSettle();
        final end = placed(tester).dy;
        expect(
          end,
          lessThan(844 - 16 - card(tester).height),
          reason: 'lifted by the sheet',
        );
        // The frame that lays the layer out has not seen the sheet; the next one
        // has, and from there the card is where it will stay.
        expect(seen.skip(1), everyElement(end), reason: '$seen');
      },
    );
    testWidgets(
      'the owners are read on every frame while a toast is up, and on none when it is not',
      (tester) async {
        final reads = _Reads();
        await host(
          tester,
          child: _ReadsCounted(
            reads: reads,
            child: const Align(
              alignment: AlignmentDirectional.bottomCenter,
              child: NfToastClearance.drawnBottom(
                child: SizedBox(width: 120, height: 96),
              ),
            ),
          ),
        );
        // A test pumps a frame only when one is wanted, as an app at rest draws
        // none; these are frames that something else asked for.
        Future<void> frames(int count) async {
          for (var i = 0; i < count; i++) {
            tester.binding.scheduleFrame();
            await tester.pump(const Duration(milliseconds: 16));
          }
        }

        await frames(3);
        expect(reads.count, 0, reason: 'no toast has been shown');
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        var seen = reads.count;
        expect(seen, greaterThan(0));
        for (var i = 0; i < 3; i++) {
          await frames(1);
          expect(reads.count, greaterThan(seen), reason: 'frame $i');
          seen = reads.count;
        }
        toasts.dismissCurrent();
        await tester.pumpAndSettle();
        expect(toastCard, findsNothing);
        seen = reads.count;
        await frames(3);
        expect(reads.count, seen, reason: 'the toast has gone');
      },
    );
    testWidgets(
      'a window that changes size moves an owner and the toast with it: the correction after the frame is the place found again, with no glide',
      (tester) async {
        await host(
          tester,
          child: const Align(
            alignment: Alignment(0, 0.5),
            child: NfToastClearance.drawnBottom(
              child: SizedBox(width: 120, height: 100),
            ),
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        // The owner lies at three quarters of the room above it, so its top is
        // at 558 and the reach is 286.
        expect(card(tester).bottom, 844 - 286 - 12);
        tester.view.physicalSize = const Size(390, 600) * 3;
        await tester.pump();
        await tester.pump();
        // Now its top is at 375, and the reach is 225.
        expect(card(tester).bottom, 600 - 225 - 12);
        expect(tester.hasRunningAnimations, isFalse);
      },
    );
    testWidgets(
      'a layer that was on a TV and is not any more stops reading what has focus',
      (tester) async {
        final under = FocusNode(debugLabel: 'under');
        addTearDown(under.dispose);
        final device = ValueNotifier<DeviceClass>(DeviceClass.tv);
        addTearDown(device.dispose);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        await pumpKit(
          tester,
          const SizedBox.expand(),
          preset: FormFactorPreset.tv,
          // The device class changes under a layer that stays.
          around: (navigator) => ValueListenableBuilder<DeviceClass>(
            valueListenable: device,
            builder: (context, on, _) => Theme(
              data: NfTheme.build(device: on),
              child: NfToastHost(
                suppressed: suppressed,
                controller: toasts,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    navigator,
                    PositionedDirectional(
                      end: 0,
                      bottom: 0,
                      child: NfButton(
                        label: 'Retry',
                        focusNode: under,
                        onPressed: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        Rect? read() =>
            (tester
                            .widget<CustomSingleChildLayout>(
                              find.ancestor(
                                of: toastCard,
                                matching: find.byType(CustomSingleChildLayout),
                              ),
                            )
                            .delegate
                        as dynamic)
                    .focus
                    .value
                as Rect?;
        // Frames that something else asks for: a test pumps one only when one
        // is wanted, and the layer reads the focus after a frame.
        Future<void> frames() async {
          for (var i = 0; i < 3; i++) {
            tester.binding.scheduleFrame();
            await tester.pump(const Duration(milliseconds: 16));
          }
        }

        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        under.requestFocus();
        await tester.pumpAndSettle();
        await frames();
        expect(read(), isNotNull, reason: 'on a TV');
        device.value = DeviceClass.desktop;
        await frames();
        expect(toastCard, findsOneWidget);
        expect(read(), isNull, reason: 'the TV is gone');
        under.unfocus();
        await frames();
        under.requestFocus();
        await frames();
        expect(read(), isNull, reason: 'a move of focus off a TV');
      },
    );
    testWidgets(
      'beside an end clearance a tablet and a desktop toast is no wider than the room that is left, less its side clearance at each side, and never narrower than its least width (1C-19 review)',
      (tester) async {
        const long =
            'A message that is long enough to take every dp the card may have, '
            'and then to wrap onto a second line, and a third';
        // The room is 300 dp, and the side clearance 24 at each side of it:
        // 252 dp, which a tablet's card fits, and a desktop's, at least 280,
        // does not. That card keeps its least width and overlaps the side
        // clearance, inside the room.
        for (final (preset, scale, width)
            in <(FormFactorPreset, double, double)>[
              (FormFactorPreset.desktop, 1, 280),
              (FormFactorPreset.tabletPortrait, 2, 252),
            ]) {
          for (final direction in TextDirection.values) {
            await host(
              tester,
              preset: preset,
              direction: direction,
              child: const NfToastClearance(end: 400, child: SizedBox.expand()),
            );
            // A window of 700 dp, with 400 dp of it taken.
            tester.view.physicalSize = Size(700 * scale, 600 * scale);
            toasts.show(const NfToast(long, duration: Duration(minutes: 1)));
            await tester.pumpAndSettle();
            final box = card(tester);
            final reason = '${preset.name} ${direction.name}: $box';
            expect(box.width, width, reason: reason);
            final room = direction == TextDirection.ltr
                ? const Rect.fromLTRB(0, 0, 300, 600)
                : const Rect.fromLTRB(400, 0, 700, 600);
            final side = (300 - width) / 2;
            expect(
              box.left,
              greaterThanOrEqualTo(room.left + side),
              reason: reason,
            );
            expect(
              box.right,
              lessThanOrEqualTo(room.right - side),
              reason: reason,
            );
          }
        }
        // A TV places the toast by the end clearance, and a phone not by it at
        // all: neither narrows the card.
        for (final (preset, end, width) in <(FormFactorPreset, double, double)>[
          (FormFactorPreset.tv, 700, 240),
          (FormFactorPreset.phonePortrait, 300, 200),
        ]) {
          await host(
            tester,
            preset: preset,
            child: NfToastClearance(end: end, child: const SizedBox.expand()),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          expect(card(tester).width, width, reason: preset.name);
        }
      },
    );
  });
}

/// The content of the page that covers another.
const ValueKey<String> _coverKey = ValueKey<String>('cover');

/// The body of the sheet that a test presents.
const ValueKey<String> _sheetBody = ValueKey<String>('sheetBody');

/// The box that an owner is drawn in, outside the host.
const ValueKey<String> _portalBody = ValueKey<String>('portalBody');

/// The destinations of the pill that a test draws.
const List<NfNavItem> _pillItems = [
  NfNavItem(id: 'home', icon: NfIcons.home, label: 'Home'),
  NfNavItem(id: 'explore', icon: NfIcons.explore, label: 'Explore'),
  NfNavItem(id: 'library', icon: NfIcons.library, label: 'Library'),
];

/// The Search button of that pill.
const NfNavItem _pillSearch = NfNavItem(
  id: 'search',
  icon: NfIcons.search,
  label: 'Search',
);

/// How many times a position was worked out through a box.
class _Reads {
  int count = 0;
}

/// A box that counts the positions that are worked out through it: the host reads
/// where an owner is drawn by asking each box above the owner where it puts its
/// child.
class _ReadsCounted extends SingleChildRenderObjectWidget {
  const _ReadsCounted({required this.reads, required super.child});

  final _Reads reads;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReadsCounted(reads);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderReadsCounted renderObject,
  ) {
    renderObject.reads = reads;
  }
}

class _RenderReadsCounted extends RenderProxyBox {
  _RenderReadsCounted(this.reads);

  _Reads reads;

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    reads.count++;
    super.applyPaintTransform(child, transform);
  }
}
