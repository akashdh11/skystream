import 'dart:async' show unawaited;
import 'dart:io' show Directory, File;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';

/// Opens an overlay that holds what the builder builds.
typedef _Opener = Future<void> Function(BuildContext, WidgetBuilder);

/// Every way the kit opens a surface that casts a shadow, with a preset it is
/// made for.
final _presenters =
    <(String, FormFactorPreset, Future<void> Function(BuildContext))>[
      (
        'showNfSheet',
        FormFactorPreset.phonePortrait,
        (c) => showNfSheet<void>(c, builder: body),
      ),
      (
        'showNfDialog',
        FormFactorPreset.desktop,
        (c) => showNfDialog<void>(c, builder: body),
      ),
      (
        'showNfPopover',
        FormFactorPreset.desktop,
        (c) => showNfPopover<void>(c, builder: body),
      ),
      (
        'showNfMenu',
        FormFactorPreset.desktop,
        (c) => showNfMenu<int>(
          c,
          title: 'Menu',
          actions: const [NfMenuAction(value: 1, label: 'First')],
        ),
      ),
      (
        'confirmNf',
        FormFactorPreset.desktop,
        (c) => confirmNf(
          c,
          title: 'Delete?',
          body: 'It goes.',
          confirmLabel: 'Delete',
          cancelLabel: 'Keep',
        ),
      ),
      (
        'showNfAlert',
        FormFactorPreset.desktop,
        (c) => showNfAlert<void>(
          c,
          builder: (_) => NfAlert(
            title: 'No links',
            actions: [
              NfAlertAction(id: 'close', label: 'Close', onPressed: () {}),
            ],
          ),
        ),
      ),
      (
        'showNfPicker',
        FormFactorPreset.desktop,
        (c) => showNfPicker(
          c,
          title: 'Size',
          options: const [NfPickerOption('Small'), NfPickerOption('Large')],
        ),
      ),
    ];

/// The blurred shadows that are drawn anywhere on the screen.
List<BoxShadow> _blurs(WidgetTester tester) => [
  for (final box in tester.widgetList<DecoratedBox>(
    find.byType(DecoratedBox, skipOffstage: false),
  ))
    if (box.decoration case BoxDecoration(:final boxShadow?))
      for (final shadow in boxShadow)
        if (shadow.blurRadius > 0) shadow,
];

/// Pumps a page whose one control opens [open], below an [NfFlatOverlays] when
/// [flat], and presses it.
Future<void> _open(
  WidgetTester tester,
  FormFactorPreset preset,
  Future<void> Function(BuildContext) open, {
  required bool flat,
}) async {
  final button = Builder(
    builder: (c) => NfButton(
      label: 'Open',
      stopId: 'opener',
      autofocus: true,
      onPressed: () => unawaited(open(c)),
    ),
  );
  await pumpKit(
    tester,
    flat ? NfFlatOverlays(child: button) : button,
    preset: preset,
  );
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

void main() {
  test('every overlay of the kit is pushed in one place', () {
    final pushing = [
      for (final file in Directory('lib/src').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (RegExp(r'\.push(<[^>]*>)?\(').hasMatch(file.readAsStringSync()))
            file.uri.pathSegments.last,
    ];
    expect(pushing, ['nf_overlay_route.dart']);
  });

  for (final (name, preset, open) in _presenters) {
    testWidgets(
      '$name casts no blurred shadow over a film, and one elsewhere',
      (tester) async {
        await _open(tester, preset, open, flat: false);
        expect(_blurs(tester), isNotEmpty, reason: 'as ever on a page');

        await _open(tester, preset, open, flat: true);
        expect(find.byType(ModalBarrier), findsWidgets, reason: 'it is open');
        expect(_blurs(tester), isEmpty);
      },
    );
  }

  // A full screen casts no shadow itself, and what it opens must not either.
  for (final (name, first) in <(String, _Opener)>[
    ('a side sheet', (c, b) => showNfSideSheet<void>(c, builder: b)),
    ('a full screen', (c, b) => showNfFullScreen<void>(c, builder: b)),
  ]) {
    testWidgets('what $name opens in its turn is flat too', (tester) async {
      await _open(
        tester,
        FormFactorPreset.desktop,
        (c) => first(
          c,
          (inside) => NfButton(
            label: 'More',
            stopId: 'more',
            autofocus: true,
            onPressed: () =>
                unawaited(showNfPopover<void>(inside, builder: body)),
          ),
        ),
        flat: true,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsOneWidget);
      expect(find.text('More', skipOffstage: false), findsOneWidget);
      expect(_blurs(tester), isEmpty);
    });
  }

  testWidgets('it stays flat when the window changes under it', (tester) async {
    await _open(
      tester,
      FormFactorPreset.phonePortrait,
      (c) => showNfSheet<void>(c, builder: body),
      flat: true,
    );
    final before = tester.getSize(find.byType(NfSheetSurface));
    tester.view.physicalSize = FormFactorPreset.phoneLandscape.physicalSize;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(NfSheetSurface)), isNot(before));
    expect(_blurs(tester), isEmpty);
  });

  testWidgets('a flat surface keeps its hairline', (tester) async {
    await _open(
      tester,
      FormFactorPreset.desktop,
      (c) => showNfPopover<void>(c, builder: body),
      flat: true,
    );
    final surface = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(NfPopoverSurface),
            matching: find.byKey(const ValueKey('nf.surface')),
          )
          .first,
    );
    final border = (surface.decoration as BoxDecoration).border! as Border;
    expect(border.top.width, greaterThan(0));
    expect(border.top.color.a, greaterThan(0));
  });

  testWidgets('a toast below it is flat too', (tester) async {
    Future<void> show({required bool flat}) async {
      final toasts = NfToastController();
      addTearDown(toasts.dispose);
      final held = ValueNotifier(false);
      addTearDown(held.dispose);
      final host = NfToastHost(
        controller: toasts,
        suppressed: held,
        child: const SizedBox.expand(),
      );
      await pumpKit(
        tester,
        flat ? NfFlatOverlays(child: host) : host,
        preset: FormFactorPreset.desktop,
      );
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
    }

    await show(flat: false);
    expect(_blurs(tester), isNotEmpty);
    await show(flat: true);
    expect(_blurs(tester), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
