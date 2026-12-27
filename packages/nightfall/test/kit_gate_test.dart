import 'dart:async' show unawaited;
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
// The barrel only, as the app imports it.
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import 'support/kit_gallery.dart';
import 'support/kit_harness.dart';
import 'support/probes.dart';

/// The kit-wide gate (1C-20): at rest the whole kit draws no frame on any
/// device, under Reduce Motion nothing it draws moves, and the barrel exports
/// the public kit and nothing of its internals.
///
/// What it pumps is `kitGallery()`, one specimen of every public component
/// drawn from the barrel alone, and the overlays and toasts that the app opens
/// over it.
void main() {
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'at rest the kit draws no frame · ${preset.name} · ${direction.name}',
        (tester) async {
          await pumpKit(
            tester,
            kitGallery(),
            preset: preset,
            direction: direction,
          );
          // pumpAndSettle returns only once no frame is scheduled. The wait
          // then advances 5 s of fake time without drawing, so a frame that a
          // timer asks for in that time stays scheduled and is seen; a pump
          // would draw it and hide it. The 10 s timeout fails a looping
          // animation fast. A Tooltip holds a callback that asks for no frame,
          // so the callback count is not read (1C Rulings 110, 145).
          await tester.pumpAndSettle(
            const Duration(milliseconds: 100),
            EnginePhase.sendSemanticsUpdate,
            const Duration(seconds: 10),
          );
          await tester.binding.delayed(const Duration(seconds: 5));
          expect(
            tester.binding.hasScheduledFrame,
            isFalse,
            reason: 'a frame is scheduled at rest',
          );
          await press(tester, 'R');
          await tester.pumpAndSettle(
            const Duration(milliseconds: 100),
            EnginePhase.sendSemanticsUpdate,
            const Duration(seconds: 10),
          );
          await tester.binding.delayed(const Duration(seconds: 5));
          expect(
            [tester.binding.hasScheduledFrame, tester.takeException()],
            [false, null],
            reason:
                'a frame is scheduled after a key, or something threw: '
                '[scheduled, exception]',
          );
        },
      );
    }
  }

  // The same reading with an overlay of each kind open over the gallery, and
  // again once it has closed. The presets are those the kind belongs to.
  for (final overlay in _overlays) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'at rest with a ${overlay.name} open · ${overlay.preset.name} · '
        '${direction.name}',
        (tester) async {
          await pumpKit(
            tester,
            kitGallery(),
            preset: overlay.preset,
            direction: direction,
          );
          await tester.pumpAndSettle();
          unawaited(overlay.open(_pageContext(tester)));
          await expectAtRest(tester, 'the ${overlay.name} is open');
          expect(
            _inOverlay(tester, overlay.surface),
            1,
            reason: 'the ${overlay.name} is up',
          );
          await press(tester, 'B');
          await expectAtRest(tester, 'the ${overlay.name} has closed');
          expect(
            _inOverlay(tester, overlay.surface),
            0,
            reason: 'the ${overlay.name} is gone',
          );
        },
      );
    }
  }

  // And with a toast showing: one with an action and a minute to live, because
  // a toast of the usual 3 s ends inside the 5 s wait, and its own clock then
  // asks for a frame; then the whole life of one that runs out by itself.
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'at rest with a toast showing · ${preset.name} · ${direction.name}',
        (tester) async {
          // The gallery shows this controller, so the test can dismiss its
          // toast without a cast.
          final toasts = NfToastController();
          addTearDown(toasts.dispose);
          await pumpKit(
            tester,
            kitGallery(toasts: toasts),
            preset: preset,
            direction: direction,
          );
          await tester.pumpAndSettle();
          // An app finds the toasts as NfToasts: it is this controller.
          expect(identical(NfToasts.of(_pageContext(tester)), toasts), isTrue);
          toasts.show(
            NfToast(
              'Removed from history',
              title: 'Library',
              action: NfToastAction(label: 'Undo', onPressed: () {}),
              duration: const Duration(minutes: 1),
            ),
          );
          await expectAtRest(tester, 'a toast is showing');
          expect(_toastCard, findsOneWidget);
          toasts.dismissCurrent();
          await expectAtRest(tester, 'the toast was dismissed');
          expect(_toastCard, findsNothing);
          toasts.show(const NfToast('Cache cleared'));
          await tester.pumpAndSettle();
          expect(_toastCard, findsOneWidget);
          // Its 3 s run out in the wait, and the exit is what the next read
          // settles.
          await tester.binding.delayed(const Duration(seconds: 4));
          await expectAtRest(tester, 'the toast ran out');
          expect(_toastCard, findsNothing);
        },
      );
    }
  }

  testWidgets('Reduce Motion: a focus move animates no transform anywhere', (
    tester,
  ) async {
    controllersAtFullLength();
    await pumpKit(
      tester,
      kitGallery(),
      preset: FormFactorPreset.tv,
      reduceMotion: true,
    );
    await press(tester, 'R');
    // Two single presses, never a run: a run always jumps, so it could not
    // show a glide.
    await tester.pump(const Duration(milliseconds: 200));
    await press(tester, 'D');
    // Kit motion is built from its own widgets (1C-15's _Away, 1C-17's
    // _SlideIn and _GrowIn), so counting transition types proves little: read
    // what moves. A jump lands in one frame, and no render box's transform
    // changes after it (1C Ruling 133).
    expect(await movingBoxes(tester), isEmpty);
    expect(find.byType(SlideTransition), findsNothing);
    for (final s in tester.widgetList<ScaleTransition>(
      find.byType(ScaleTransition),
    )) {
      // AnimatedScale builds one, even at zero duration
      expect(s.scale.isAnimating, isFalse);
    }
    for (final s in tester.widgetList<AnimatedScale>(
      find.bySubtype<AnimatedScale>(),
    )) {
      expect(s.duration, Duration.zero);
    }
  });

  testWidgets(
    'Reduce Motion: one press scrolls the page by a jump, not a glide',
    (tester) async {
      // Beyond the brief: the first press of the test above, read on its own.
      // On a TV the empty state's primary takes focus as the gallery mounts,
      // through InitialFocus, which reveals it: the page is scrolled to it
      // (1C Ruling 151). Scrolled back to the top, the button is below the
      // fold, so the press to its neighbour has to scroll the page, which the
      // test checks that it did: a read after a press that moved nothing would
      // pass for a still page.
      controllersAtFullLength();
      await pumpKit(
        tester,
        kitGallery(),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      final page = _page(tester);
      expect(focusedStopId(), 'gallery.empty.primary');
      expect(page.pixels, greaterThan(0));
      page.jumpTo(0);
      await tester.pump();
      await press(tester, 'R');
      expect(focusedStopId(), 'gallery.empty.secondary');
      expect(page.pixels, greaterThan(0));
      expect(await movingBoxes(tester), isEmpty);
    },
  );

  // The kit's own motion widgets are on the path of these three: _SlideIn and
  // _GrowIn in an overlay's entrance, the toast's rise, and _Away in the
  // landscape pill that hides (1C Ruling 146). Each is read while it is still
  // entering, which an assertion says, so that a read after the end would not
  // pass for a still widget.
  for (final overlay in _overlays) {
    testWidgets(
      'Reduce Motion: a ${overlay.name} opens without moving a transform',
      (tester) async {
        controllersAtFullLength();
        await pumpKit(
          tester,
          kitGallery(),
          preset: overlay.preset,
          reduceMotion: true,
        );
        await tester.pumpAndSettle();
        unawaited(overlay.open(_pageContext(tester)));
        await tester.pump(); // the route is pushed
        await tester.pump(const Duration(milliseconds: 16)); // its first frame
        expect(
          _inOverlay(tester, overlay.surface),
          1,
          reason: 'the ${overlay.name} is up',
        );
        expect(
          ModalRoute.of(_overlaySurface(tester, overlay.surface))!
              .animation!
              .status,
          AnimationStatus.forward,
          reason: 'the ${overlay.name} is still entering',
        );
        expect(await movingBoxes(tester), isEmpty);
      },
    );
  }

  testWidgets('Reduce Motion: a toast enters without moving a transform', (
    tester,
  ) async {
    controllersAtFullLength();
    await pumpKit(
      tester,
      kitGallery(),
      preset: FormFactorPreset.phonePortrait,
      reduceMotion: true,
    );
    await tester.pumpAndSettle();
    NfToasts.of(_pageContext(tester)).show(
      const NfToast(
        'Cache cleared',
        title: 'Done',
        duration: Duration(minutes: 1),
      ),
    );
    await tester.pump(); // the host draws the card
    await tester.pump(const Duration(milliseconds: 16));
    expect(_toastCard, findsOneWidget);
    final fade = tester.widget<FadeTransition>(
      find
          .ancestor(of: _toastCard, matching: find.byType(FadeTransition))
          .first,
    );
    expect(
      fade.opacity.value,
      inExclusiveRange(0, 1),
      reason: 'the toast is still entering',
    );
    expect(await movingBoxes(tester), isEmpty);
  });

  testWidgets(
    'Reduce Motion: the landscape pill hides without moving a transform',
    (tester) async {
      controllersAtFullLength();
      final hidden = ValueNotifier<bool>(false);
      addTearDown(hidden.dispose);
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: hidden,
          builder: (context, isHidden, _) => Align(
            alignment: AlignmentDirectional.topCenter,
            child: NfTopPill(
              items: const [
                NfNavItem(id: 'home', icon: NfIcons.home, label: 'Home'),
                NfNavItem(
                  id: 'library',
                  icon: NfIcons.library,
                  label: 'Library',
                ),
              ],
              currentId: 'home',
              onSelect: (_) {},
              search: const NfNavItem(
                id: 'search',
                icon: NfIcons.search,
                label: 'Search',
              ),
              style: NfTopPillStyle.landscape,
              hidden: isHidden,
            ),
          ),
        ),
        preset: FormFactorPreset.phoneLandscape,
        reduceMotion: true,
      );
      await tester.pumpAndSettle();
      hidden.value = true;
      await tester.pump(); // the pill starts to go
      await tester.pump(const Duration(milliseconds: 16));
      final fade = tester.widget<FadeTransition>(
        find
            .descendant(
              of: find.byType(NfTopPill),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(
        fade.opacity.value,
        inExclusiveRange(0, 1),
        reason: 'the pill is still going',
      );
      expect(await movingBoxes(tester), isEmpty);
    },
  );

  // Beyond the brief: what the gate needs of its gallery, so that it cannot be
  // emptied without a test noticing.

  for (final preset in FormFactorPreset.values) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'the gallery fits and scrolls · ${preset.name} · ${direction.name}',
        (tester) async {
          for (final textScale in [1.0, 2.0]) {
            await pumpKit(
              tester,
              kitGallery(),
              preset: preset,
              direction: direction,
              textScale: textScale,
            );
            await tester.pumpAndSettle();
            // An overflow is an exception of the frame that laid it out.
            expect(
              tester.takeException(),
              isNull,
              reason: 'at ${textScale * 100} % text',
            );
            expect(_page(tester).maxScrollExtent, greaterThan(0));
          }
        },
      );
    }
  }

  testWidgets('the gallery keeps a specimen of each component on every preset', (
    tester,
  ) async {
    // The specimen of NfToastClearance is the gallery's own, with every edge
    // zero, so that it owns none: the sheet, side sheet and TV panel specimens
    // are drawn inline and register none (1C Ruling 147), and the bottom pill
    // registers its own on one preset only.
    const always = <Type>[
      NfButton,
      NfIconButton,
      NfChip,
      NfCheck,
      NfCheckRow,
      NfDownloadRing,
      NfPickerPill,
      NfPickerTitle,
      NfInputChip,
      NfStatusChip,
      NfCountBadge,
      NfBadge,
      NfTags,
      NfFactsRow,
      NfFact,
      NfFitLine,
      NfLettersFeet,
      NfWholeWords,
      NfTabs,
      NfTextField,
      NfFieldButton,
      NfLetterGrid,
      NfSpinner,
      NfProgressBar,
      NfUpcoming,
      NfSkeleton,
      NfSectionReveal,
      NfPullToRefresh,
      NfEmptyState,
      NfSectionHeader,
      NfPageHeader,
      NfTitleBackdrop,
      NfTitleGround,
      NfTitleHero,
      NfPosterCard,
      NfWideCard,
      NfCardBadge,
      NfRail,
      NfRailFrame,
      NfCellRow,
      NfSeasonTile,
      NfSourceCard,
      NfPosterGrid,
      NfMediaRow,
      NfMediaRowProgress,
      NfDock,
      NfToolbar,
      NfHero,
      NfHeroQueue,
      NfInteractive,
      NfFocusRing,
      NfTvRail,
      NfSheetSurface,
      NfDialogSurface,
      NfSideSheetSurface,
      NfTvPanelSurface,
      NfPopoverSurface,
      NfFullScreenSurface,
      NfMenuRow,
      NfAlert,
      NfToastHost,
      NfToastClearance,
      NfRow,
      NfExtensionRow,
      NfExtensionTile,
      NfFactList,
      NfRowCaption,
      NfSwitch,
      NfInfoNote,
      NfSlider,
      NfStepperRow,
      NfQrCode,
      NfCodeBox,
      NfFace,
      NfTextPage,
    ];
    // The chrome that belongs to the device: one pill, or the rail on a TV.
    const pills = {
      FormFactorPreset.phonePortrait: NfBottomPill,
      FormFactorPreset.phoneLandscape: NfTopPill,
      FormFactorPreset.tabletLandscape: NfTopPill,
      FormFactorPreset.desktop: NfTopPill,
      FormFactorPreset.tv: null,
    };
    for (final MapEntry(key: preset, value: pill) in pills.entries) {
      await pumpKit(tester, kitGallery(), preset: preset);
      for (final type in always) {
        expect(
          find.byType(type),
          findsWidgets,
          reason: '$type · ${preset.name}',
        );
      }
      // On a TV no card has one.
      expect(
        find.byType(NfCardMore),
        preset == FormFactorPreset.tv ? findsNothing : findsWidgets,
        reason: 'NfCardMore · ${preset.name}',
      );
      for (final type in [NfBottomPill, NfTopPill]) {
        expect(
          find.byType(type),
          type == pill ? findsOneWidget : findsNothing,
          reason: '$type · ${preset.name}',
        );
      }
      // The page's own pill stands beside a top pill.
      expect(
        find.byType(NfPagePill),
        pill == NfTopPill ? findsWidgets : findsNothing,
        reason: 'NfPagePill · ${preset.name}',
      );
    }
  });

  group('the barrel', () {
    final barrel = _exportsOf(File('lib/nightfall.dart').readAsStringSync());

    // The 50 names that the kit keeps to itself (1C Rulings 79, 80, 146 and
    // 158, 1F Ruling 35, plan 3C Rulings 3C-1, 3C-34, 3C-60 and 3C-62, plan 3G
    // Ruling 3G-123, plan 3S's Task 3S-1a, plan 5A-8, plan 6A Rulings 6A-R6 and
    // 6A-R7, and plan 6C's Task 6C-5), by the library that declares them: the
    // controls' internals, the disc that shows a colour (6B-1), the line of
    // buttons that ends a media row and a toolbar, the part of a card that a
    // settings row and an extension's draw, the line of text that a media row
    // and an extension's cut, what the two pills share, the one measure of a
    // label as its `Text` sets it, which the pills' widths read, and of a
    // text's height, which a menu's row that wraps reads, the thumb of a long
    // list, which the picker shows, the golden specimens that 1C-18, 1C-19 and
    // 6A-2 made public, the box a popover opens at, which the picker reads, the
    // artwork's provider, so that app code shows a network image through
    // `NfArtwork` alone, the cards' caption lines, which a rail and a grid tell
    // the cards they build, the hero's slots and the change between them, which
    // the hero's state mixes in, the hero's rotation and its pauses, the widget
    // that reads those pauses, which the hero builds round its band, the hero's
    // layout, its scrim and its meta row, the gaps that this row and a title
    // page's facts share, and what the hero reads of its precache: the key of a
    // decode, and whether it is cached.
    const withheld = <String, List<String>>{
      'src/kit/interaction/nf_touch_target.dart': [
        'NfTouchTarget',
        'RenderNfTouchTarget',
        'NfSurfaceBorder',
      ],
      'src/kit/controls/nf_inset_border.dart': ['NfInsetBorder'],
      'src/kit/controls/nf_badge_dot.dart': ['NfBadgeDot'],
      'src/kit/controls/nf_rim_count.dart': ['NfRimCount'],
      'src/kit/controls/nf_swatch.dart': ['NfSwatch'],
      'src/kit/controls/nf_button_line.dart': ['NfLineButton', 'NfButtonLine'],
      'src/kit/rows/nf_row_card.dart': ['NfRowCard'],
      'src/kit/text/nf_cut_text.dart': ['nfCutText'],
      'src/kit/nav/nf_nav_row.dart': [
        'NfNavRow',
        'NfNavRowParentData',
        'NfNavSlot',
        'RenderNfNavRow',
      ],
      'src/kit/nav/nf_nav_pill.dart': [
        'NfPillLook',
        'NfPillSurface',
        'NfNavGlyph',
        'NfPillItems',
        'nfNavStopId',
        'nfPillInset',
        'nfSearchKey',
      ],
      'src/kit/text/nf_label_width.dart': ['nfLabelWidthOf', 'nfTextHeightOf'],
      'src/kit/text/nf_fact_gaps.dart': ['nfFactGapOf', 'nfFactGlyphGapOf'],
      'src/kit/feedback/nf_scroll_thumb.dart': ['NfScrollThumb'],
      'src/overlays/nf_alert.dart': ['nfAlertButtonStyle'],
      'src/overlays/nf_menu.dart': ['NfMenuList', 'nextMenuMatch'],
      'src/overlays/nf_picker.dart': ['NfPickerList'],
      'src/overlays/nf_presenters.dart': ['popoverAnchorOf'],
      'src/overlays/nf_confirm.dart': ['NfConfirmContent'],
      'src/overlays/nf_toast.dart': ['NfToastCard'],
      'src/artwork/nf_artwork_image.dart': ['NfArtworkImage'],
      'src/kit/cards/nf_caption_lines.dart': ['NfCaptionLines'],
      'src/kit/hero/hero_slots.dart': ['HeroSlots'],
      'src/kit/hero/hero_rotation.dart': ['HeroRotation', 'HeroPause'],
      'src/kit/hero/hero_pauses.dart': ['HeroPauses'],
      'src/kit/hero/hero_layout.dart': [
        'HeroLayout',
        'HeroFrame',
        'HeroDashes',
      ],
      'src/kit/hero/hero_scrim.dart': [
        'HeroScrimStop',
        'HeroSideShade',
        'heroShadeOf',
      ],
      'src/kit/hero/hero_shade.dart': ['HeroShade'],
      'src/kit/hero/hero_meta_row.dart': ['HeroMetaRow'],
      'src/kit/hero/title_shade.dart': [
        'titleShadeDown',
        'titleShadeWords',
        'titleShadeBeside',
        'titleShadeEdge',
        'titleShadeAcross',
      ],
      'src/artwork/precache_artwork.dart': ['artworkKeyOf', 'artworkIsCached'],
    };
    // The libraries the barrel exports for their public names, and so exports
    // with a `show` list: a new public name in one is exported on purpose.
    const mixed = <String>{
      'src/overlays/nf_alert.dart',
      'src/overlays/nf_menu.dart',
      'src/overlays/nf_picker.dart',
      'src/overlays/nf_presenters.dart',
      'src/overlays/nf_confirm.dart',
      'src/overlays/nf_toast.dart',
      'src/overlays/nf_toast_host.dart',
      'src/artwork/precache_artwork.dart',
    };

    test('the list holds 55 names, and each is declared where it says', () {
      expect([for (final names in withheld.values) ...names], hasLength(55));
      for (final MapEntry(key: path, value: names) in withheld.entries) {
        final source = File('lib/$path').readAsStringSync();
        for (final name in names) {
          // A declaration, not a mention: a comment cannot satisfy this.
          expect(
            _declares(source, name),
            isTrue,
            reason: '$path no longer declares $name: update the list above',
          );
        }
      }
    });

    test('it exports the public kit and not one of those 50 names', () {
      // The names next to the withheld ones, so that a barrel this test read
      // wrongly would not pass for exporting nothing.
      for (final (path, name) in [
        ('src/kit/controls/nf_button.dart', 'NfButton'),
        ('src/kit/nav/nf_bottom_pill.dart', 'NfBottomPill'),
        ('src/overlays/nf_menu.dart', 'NfMenuRow'),
        ('src/overlays/nf_menu.dart', 'NfMenuAction'),
        ('src/overlays/nf_menu.dart', 'showNfMenu'),
        ('src/overlays/nf_picker.dart', 'NfPickerOption'),
        ('src/overlays/nf_picker.dart', 'showNfPicker'),
        for (final name in const [
          'showNfDialog',
          'showNfFullScreen',
          'showNfPopover',
          'showNfSheet',
          'showNfSideSheet',
          'showNfTvPanel',
        ])
          ('src/overlays/nf_presenters.dart', name),
        ('src/overlays/nf_confirm.dart', 'confirmNf'),
        ('src/overlays/nf_toast.dart', 'NfToast'),
        ('src/overlays/nf_toast_host.dart', 'NfToastHost'),
        ('src/overlays/nf_surfaces.dart', 'NfSheetSurface'),
      ]) {
        expect(_exports(barrel, path, name), isTrue, reason: '$name is public');
      }
      final leaked = [
        for (final MapEntry(key: path, value: names) in withheld.entries)
          for (final name in names)
            if (_exports(barrel, path, name)) name,
      ];
      expect(
        leaked,
        isEmpty,
        reason: 'the barrel exports ${leaked.join(', ')}',
      );
    });

    test('a library that is withheld whole is not named by any export', () {
      // Whatever its `show` list says: a name of it that this test does not
      // know is a leak too.
      final named = [
        for (final e in barrel)
          if (withheld.containsKey(e.path) && !mixed.contains(e.path)) e.path,
      ];
      expect(named, isEmpty);
    });

    test(
      'a library that holds internal names too is exported with a show list',
      () {
        for (final path in mixed) {
          final exports = barrel.where((e) => e.path == path).toList();
          expect(exports, hasLength(1), reason: '$path is exported once');
          expect(
            exports.single.combinator,
            'show',
            reason: '$path holds internal names, or may come to',
          );
        }
      },
    );

    test(
      'NfToastClearances goes with NfToastPlacement, whose signature names it',
      () {
        const toast = 'src/overlays/nf_toast.dart';
        expect(
          _exports(barrel, toast, 'NfToastPlacement'),
          isTrue,
          reason: 'NfToastPlacement is public',
        );
        expect(
          _exports(barrel, toast, 'NfToastClearances'),
          isTrue,
          reason: 'NfToastPlacement.resolve takes an NfToastClearances',
        );
      },
    );

    test('only the barrel exports: no library of the package does', () {
      // An exported library that re-exported a withheld one would hand it out,
      // and so would a second library at the top of lib/ (1C-20 review).
      final export = RegExp(r'''^\s*export\s*['"]''', multiLine: true);
      final libraries = [
        for (final file in Directory('lib').listSync(recursive: true))
          if (file is File &&
              file.path.endsWith('.dart') &&
              file.path.replaceAll(r'\', '/') != 'lib/nightfall.dart')
            file,
      ];
      // It reads what is beside the barrel too, and not lib/src alone.
      expect(
        libraries.map((f) => f.path.replaceAll(r'\', '/')),
        contains('lib/src/package_info.dart'),
      );
      final exporting = [
        for (final file in libraries)
          if (export.hasMatch(file.readAsStringSync())) file.path,
      ];
      expect(exporting, isEmpty);
    });

    // 1C Ruling 157: what the presenters hand the route, and the route the
    // surfaces, is the kit's plumbing. The barrel exports the classes whole, and
    // these members are marked so the analyzer reports them in any other
    // package.
    test(
      'the route\'s plumbing is marked internal, and its opener is for tests',
      () {
        final route = _withoutComments(
          File('lib/src/overlays/nf_overlay_route.dart').readAsStringSync(),
        );
        for (final (type, name) in [
          ('Rect?', 'anchorRect'),
          ('EdgeInsetsGeometry?', 'padding'),
          ('EdgeInsetsDirectional?', 'bleed'),
        ]) {
          final field = RegExp.escape('final $type $name;');
          expect(
            RegExp('@internal\\s+$field').hasMatch(route),
            isTrue,
            reason: 'the field $name',
          );
          expect(
            RegExp('@internal\\s+this\\.$name\\b').hasMatch(route),
            isTrue,
            reason: 'the parameter $name',
          );
        }
        expect(
          RegExp(r'@visibleForTesting\s+FocusNode\? get debugOpener\b')
              .hasMatch(route),
          isTrue,
          reason: 'debugOpener',
        );
      },
    );

    test('a surface\'s drag is the route\'s: the public constructors take no controller, and draw the surface statically', () {
      final surfaces = _withoutComments(
        File('lib/src/overlays/nf_surfaces.dart').readAsStringSync(),
      );
      for (final surface in ['NfSheetSurface', 'NfSideSheetSurface']) {
        expect(
          RegExp('@internal\\s+const $surface\\.routed\\(').hasMatch(surfaces),
          isTrue,
          reason: '$surface.routed',
        );
        final public = RegExp(
          'const $surface\\(\\{([^}]*)\\}\\)\\s*:\\s*'
          'animationController = null,\\s*onClosing = null;',
        ).firstMatch(surfaces);
        expect(public, isNotNull, reason: surface);
        expect(public![1], isNot(contains('animationController')));
        expect(public[1], isNot(contains('onClosing')));
      }
      expect(
        RegExp(r'@internal\s+final AnimationController\? animationController;')
            .allMatches(surfaces),
        hasLength(2),
      );
      expect(
        RegExp(r'@internal\s+final Future<bool> Function\(\)\? onClosing;')
            .allMatches(surfaces),
        hasLength(2),
      );
    });

    test('NfInteractionKind is control, row and artwork: nothing used the field kind (1C Ruling 157)', () {
      expect(NfInteractionKind.values.map((k) => k.name), [
        'control',
        'row',
        'artwork',
      ]);
    });

    test('a declaration is read, and a mention is not', () {
      for (final declared in [
        'class NfToastCard extends StatefulWidget {}',
        '@internal\nclass NfToastCard extends StatefulWidget {}',
        'abstract final class NfToastCard {}',
        'enum NfToastCard { a }',
        'typedef NfToastCard = int;',
        "int? NfToastCard(\n  List<int> a,\n) => null;",
        'const ValueKey<String> NfToastCard = ValueKey<String>(\'k\');',
        "String NfToastCard(String id) => 'nav.\$id';",
        'Future<T?> NfToastCard<T>(BuildContext c) => x;',
      ]) {
        expect(_declares(declared, 'NfToastCard'), isTrue, reason: declared);
      }
      for (final mentioned in [
        '/// A NfToastCard is drawn.\nclass Other {}',
        '// class NfToastCard {}',
        '/* class NfToastCard {} */',
        'class NfToastCardX {}',
        'class Other {\n  NfToastCard(this.a);\n}',
        'final x = NfToastCard();',
        "const k = 'class NfToastCard';",
      ]) {
        expect(_declares(mentioned, 'NfToastCard'), isFalse, reason: mentioned);
      }
    });

    test('the reading of the barrel takes any form of an export', () {
      // The forms the test must read the same (1C Ruling 146).
      const source = '''
export 'src/a.dart';
export "src/b.dart" show B;
export 'package:nightfall/src/c.dart' hide C;
export './src/d/../e.dart' show E, F; // export 'src/never.dart';
/* export 'src/never.dart'; */
''';
      expect(
        [
          for (final e in _exportsOf(source))
            '${e.path} ${e.combinator ?? 'all'} ${e.names.join(',')}',
        ],
        [
          'src/a.dart all ',
          'src/b.dart show B',
          'src/c.dart hide C',
          'src/e.dart show E,F',
        ],
      );
    });
  });
}

/// The context of the gallery's page, from which an app opens an overlay or
/// shows a toast: below the navigator and the toast host.
BuildContext _pageContext(WidgetTester tester) =>
    tester.element(find.byType(NfButton).first);

/// The surfaces of [type] that an overlay route holds, which are not the
/// gallery's own specimens of them: those are in its page.
int _inOverlay(WidgetTester tester, Type type) => find
    .byType(type)
    .evaluate()
    .where((e) => ModalRoute.of(e) is NfOverlayRoute)
    .length;

/// The surface of [type] that an overlay route holds.
Element _overlaySurface(WidgetTester tester, Type type) => find
    .byType(type)
    .evaluate()
    .singleWhere((e) => ModalRoute.of(e) is NfOverlayRoute);

/// The card of the toast that is showing.
final Finder _toastCard = find.byKey(const ValueKey('nf.toast'));

/// Where the gallery's page is scrolled to: the position of the scroll view
/// that [kitGalleryPage] keys, which is the first scrollable below it.
ScrollPosition _page(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(kitGalleryPage),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// Waits for the page to settle, then lets 5 s of fake time pass without
/// drawing a frame, and says there is no frame scheduled after it and nothing
/// thrown (1C Ruling 145).
Future<void> expectAtRest(WidgetTester tester, String when) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 10),
  );
  await tester.binding.delayed(const Duration(seconds: 5));
  expect(
    [tester.binding.hasScheduledFrame, tester.takeException()],
    [false, null],
    reason:
        'a frame is scheduled while $when, or something threw: '
        '[scheduled, exception]',
  );
}

/// An overlay as an app opens it: what it is called, the preset it belongs to,
/// how it opens over a page, and the surface that comes up.
typedef _Overlay = ({
  String name,
  FormFactorPreset preset,
  Type surface,
  Future<Object?> Function(BuildContext) open,
});

/// What an overlay holds: two buttons.
Widget _content(BuildContext context) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    NfButton(label: 'One', stopId: 'overlay.one', onPressed: () {}),
    NfButton(label: 'Two', stopId: 'overlay.two', onPressed: () {}),
  ],
);

/// The six kinds of overlay, and the three compositions that put rows and an
/// alert's buttons in them: a menu, a picker, whose list is lazy, and a
/// confirmation.
final List<_Overlay> _overlays = [
  (
    name: 'sheet',
    preset: FormFactorPreset.phonePortrait,
    surface: NfSheetSurface,
    open: (c) => showNfSheet<void>(c, title: 'Sheet', builder: _content),
  ),
  (
    name: 'dialog',
    preset: FormFactorPreset.tabletLandscape,
    surface: NfDialogSurface,
    open: (c) => showNfDialog<void>(c, title: 'Dialog', builder: _content),
  ),
  (
    name: 'side sheet',
    preset: FormFactorPreset.desktop,
    surface: NfSideSheetSurface,
    open: (c) =>
        showNfSideSheet<void>(c, title: 'Side sheet', builder: _content),
  ),
  (
    name: 'TV panel',
    preset: FormFactorPreset.tv,
    surface: NfTvPanelSurface,
    open: (c) => showNfTvPanel<void>(
      c,
      title: 'Panel',
      subtitle: 'A line under the title',
      builder: _content,
    ),
  ),
  (
    name: 'popover',
    preset: FormFactorPreset.desktop,
    surface: NfPopoverSurface,
    open: (c) => showNfPopover<void>(c, builder: _content),
  ),
  (
    name: 'full screen',
    preset: FormFactorPreset.tv,
    surface: NfFullScreenSurface,
    open: (c) => showNfFullScreen<void>(c, builder: _content),
  ),
  (
    name: 'menu',
    preset: FormFactorPreset.desktop,
    surface: NfPopoverSurface,
    open: (c) => showNfMenu<int>(
      c,
      title: 'Menu',
      actions: const [
        NfMenuAction(label: 'View details', value: 1, icon: NfIcons.info),
        NfMenuAction(label: 'Mark watched', value: 2, current: true),
        NfMenuAction(
          label: 'Remove from history',
          value: 3,
          danger: true,
          icon: NfIcons.trash,
        ),
      ],
    ),
  ),
  (
    name: 'picker',
    preset: FormFactorPreset.tabletLandscape,
    surface: NfDialogSurface,
    open: (c) => showNfPicker(
      c,
      title: 'Picker',
      options: [
        for (var i = 1; i <= 43; i++)
          NfPickerOption('Option $i', line: 'A line under the option'),
      ],
      current: 20,
    ),
  ),
  (
    name: 'confirmation',
    preset: FormFactorPreset.phonePortrait,
    surface: NfDialogSurface,
    open: (c) => confirmNf(
      c,
      title: 'Delete the download?',
      body: 'It cannot be undone.',
      confirmLabel: 'Delete',
      danger: true,
    ),
  ),
  (
    name: 'window',
    preset: FormFactorPreset.desktop,
    surface: NfDialogSurface,
    open: (c) => showNfWindow<void>(
      c,
      title: 'Window',
      exit: NfWindowExit(
        label: 'Close',
        forceLabel: 'Force close',
        closing: _notClosing,
        forceAfter: const Duration(seconds: 3),
        onClose: () => Navigator.of(c, rootNavigator: true).pop(),
        onForce: () {},
      ),
      builder: _content,
    ),
  ),
];

/// A window that closes as soon as it is asked is never on its way out.
final ValueNotifier<bool> _notClosing = ValueNotifier(false);

/// An `export` of the barrel: the library it exports, from `lib/` and
/// whichever way it is written, and the names of its `show` or `hide` list.
typedef _Export = ({String path, String? combinator, List<String> names});

/// The `export` directives of [source], comments left out.
List<_Export> _exportsOf(String source) {
  final code = _withoutComments(source);
  final directive = RegExp(
    r'''export\s+(['"])([^'"]+)\1(?:\s+(show|hide)\s+([^;]+?))?\s*;''',
  );
  return [
    for (final match in directive.allMatches(code))
      (
        path: _fromLib(match[2]!),
        combinator: match[3],
        names: [
          for (final name in (match[4] ?? '').split(','))
            if (name.trim().isNotEmpty) name.trim(),
        ],
      ),
  ];
}

/// [path] as a path below `lib/`: the package form and the relative form of
/// one library are the same library.
String _fromLib(String path) {
  const prefix = 'package:nightfall/';
  final relative = path.startsWith(prefix)
      ? path.substring(prefix.length)
      : path;
  return Uri(path: relative).normalizePath().path;
}

/// Whether [exports] make [name], declared in the library at [path], visible.
bool _exports(List<_Export> exports, String path, String name) => exports.any(
  (e) =>
      e.path == path &&
      switch (e.combinator) {
        'show' => e.names.contains(name),
        'hide' => !e.names.contains(name),
        _ => true,
      },
);

/// [source] with its line and block comments taken out.
String _withoutComments(String source) => source
    .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
    .replaceAll(RegExp('//.*'), '');

/// Whether [source] declares [name] at its top level: a class, an enum, a
/// mixin, an extension or a typedef, or a function or a variable. Comments do
/// not count.
bool _declares(String source, String name) {
  final code = _withoutComments(source);
  final type = RegExp(
    r'^(?:@\w+(?:\([^)]*\))?\s+)*'
    r'(?:(?:abstract|final|base|sealed|interface|mixin)\s+)*'
    '(?:class|enum|mixin|extension type|extension|typedef)\\s+$name\\b',
    multiLine: true,
  );
  // A function or a variable: its type, from the first column, and its name.
  final value = RegExp(
    r'^[A-Za-z][\w<>?,. ]*[ ]'
    '$name\\s*(?:<[^>]*>)?\\s*[=(]',
    multiLine: true,
  );
  return type.hasMatch(code) || value.hasMatch(code);
}
