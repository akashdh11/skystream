/// Tokens, theme, kit components, overlay presenters, the focus engine, input,
/// form factor, artwork.
library;

// What the kit keeps to itself, and so does not export (1C Rulings 79, 80, 146
// and 158, 1F Ruling 35, plan 3C Rulings 3C-1, 3C-34, 3C-60 and 3C-62, plan 3G
// Ruling 3G-123, plan 3S's Task 3S-1a, plan 5A-8, plan 6A Rulings 6A-R6 and
// 6A-R7, and plan 6C's Task 6C-5):
// - the controls' internals: `NfTouchTarget` (with `RenderNfTouchTarget` and
//   `NfSurfaceBorder`) and `NfBadgeDot`;
// - the disc that shows a colour, `NfSwatch` (6B-1), which a settings row, a
//   stepper and a menu's row draw: each takes the colour;
// - a round button's count on its rim, `NfRimCount`, which an icon button and an
//   action of a page's pill draw;
// - `NfInsetBorder`, the ink shape of the pills' items, inside their slots (it
//   lives with the controls, and the pills use it);
// - what a media row's actions and a toolbar's share: `nf_button_line.dart`,
//   whole;
// - what a settings row and an extension's share, their part of the group's
//   card, `NfRowCard`, and what a media row and an extension's do, a line that
//   is cut to its height, `nfCutText` (Task 6C-5);
// - what the two pills share: `nf_nav_row.dart` and `nf_nav_pill.dart`, whole;
// - the one measure of a label as its `Text` sets it, `nfLabelWidthOf`, which
//   a labelled nav pill's width, the picker pill's (`NfPickerPill.widthOf`), a
//   button's (`NfButton.widthOf`), a stepper's slot and the room for a toolbar's
//   labels read, and of a text's height, `nfTextHeightOf`, which a menu's row
//   that wraps reads (`NfMenuRow.heightIn`), and a note (`NfInfoNote.heightIn`);
// - the thumb beside a long list, `NfScrollThumb`, which the picker shows
//   (6A-2, after its review);
// - the golden specimens that 1C-18 and 1C-19 made public: `NfMenuList` (with
//   `nextMenuMatch`), `NfConfirmContent` and `NfToastCard`, and the picker's,
//   `NfPickerList` (6A-2);
// - how a button of an alert or a form looks, `nfAlertButtonStyle` (6B-7);
// - the box that a popover opens at, `popoverAnchorOf`, which the picker reads,
//   behind the presenters' `show`;
// - the artwork's provider, `NfArtworkImage` (1F Ruling 35): app code shows a
//   network image through `NfArtwork` alone;
// - the cards' caption lines, `NfCaptionLines` (Ruling 3C-34): a rail or a grid
//   tells the cards it builds how many lines to draw;
// - the hero's slots and the change between them, `HeroSlots` (Ruling 3C-60),
//   which the hero's state mixes in;
// - the hero's rotation and its pauses, `HeroRotation` and `HeroPause`
//   (Ruling 3C-1), which the hero's state drives;
// - the widget that reads those pauses, `HeroPauses` (Ruling 3C-62), which the
//   hero builds round its band;
// - the hero's layout, `HeroLayout` (with `HeroFrame` and `HeroDashes`), its
//   shade, `heroShadeOf` (with `HeroScrimStop` and `HeroSideShade`), which
//   `HeroShade` paints, and the row under its title, `HeroMetaRow`
//   (Task 3S-1a);
// - the shade of a title's picture, `titleShadeDown`, `titleShadeWords`,
//   `titleShadeBeside`, `titleShadeEdge` and `titleShadeAcross`, which its hero
//   and its backdrop share;
// - what the hero reads of its precache, `artworkKeyOf` and `artworkIsCached`
//   (Ruling 3C-33), behind `precacheArtwork`'s `show`.
// A file that holds public and internal names together is exported with a
// `show` list, so that a new public name in it is exported on purpose.
// `test/kit_gate_test.dart` pins the 55 names that these files declare, one by
// one (the pills' two shared files hold 11 of them).
//
// Some public classes carry members that are the kit's plumbing, marked
// `@internal`, which the analyzer reports in any other package (1C Ruling
// 157): `NfOverlayRoute`'s `anchorRect`, `padding` and `bleed`, and its statics
// `open`, which every presenter pushes it with, and `openCount`, which the hero
// pauses on (plan 3C, Ruling 3C-5); the routed constructors of `NfSheetSurface` and `NfSideSheetSurface`, with their
// `animationController` and `onClosing`;
// `NfToastClearance.drawnBottom` and `.drawnEnd`; and `NfHeroQueue`'s statics
// `thumbnail`, `upNext`, `fitting` and `heightsOf`, which the hero lays it out
// and evicts its pictures by (Ruling 3C-62). `NfOverlayRoute.debugOpener` is for
// tests.

export 'src/adaptive/adaptive_types.dart';
export 'src/adaptive/form_factor.dart';
export 'src/adaptive/form_factor_scope.dart' show FormFactorScope;
export 'src/adaptive/reduce_motion.dart' show reduceMotionOf;
export 'src/artwork/artwork_aspect.dart' show artworkAspectOf;
export 'src/artwork/artwork_ink.dart' show artworkInkOf;
export 'src/artwork/artwork_kind.dart'
    show ArtworkKind, ArtworkUrlResolver, PassThroughArtworkUrlResolver;
export 'src/artwork/artwork_limits.dart'
    show ArtworkRefusals, ArtworkTooLarge, kArtworkMaxBytes;
export 'src/artwork/artwork_memory.dart'
    show ArtworkMemoryPolicy, ArtworkMemoryPressureObserver;
export 'src/artwork/artwork_tint.dart' show artworkTintOf;
export 'src/artwork/decode_audit.dart'
    show ArtworkDecodeAudit, ArtworkDecodeRecord;
export 'src/artwork/decode_target.dart'
    show ArtworkDecodeTarget, artworkDecodeTarget, quantizeDecodeWidth;
export 'src/artwork/default_cache_manager.dart'
    show setDefaultArtworkCacheManager;
export 'src/artwork/nf_artwork.dart' show NfArtwork;
export 'src/artwork/nf_artwork_scope.dart' show NfArtworkScope;
export 'src/artwork/precache_artwork.dart' show precacheArtwork;
export 'src/focus/focus_engine.dart'
    show FocusEngine, FocusEngineController, FocusPressStats, afterFrameFocus;
export 'src/focus/focus_group.dart' show FocusEntry, FocusGroup, FocusGroupKind;
export 'src/focus/focus_memory.dart' show FocusMemory;
export 'src/focus/focus_recovery.dart' show FocusRecovery;
export 'src/focus/focus_stop.dart';
export 'src/focus/initial_focus.dart' show InitialFocus;
export 'src/focus/key_entry_focus.dart' show KeyEntryFocus;
export 'src/focus/page_glide.dart' show PageGlide;
export 'src/focus/reveal_insets.dart' show RevealInsets;
export 'src/focus/reveal_policy.dart'
    show RevealPolicy, kFocusRevealCurve, kFocusRevealDuration, kRepeatWindow;
export 'src/focus/scroll_reveal.dart' show ScrollReveal;
export 'src/focus/spatial_geometry.dart' show pickInDirection;
export 'src/focus/spatial_traversal_policy.dart' show SpatialTraversalPolicy;
export 'src/input/activation_keys.dart' show isActivationKey, nfAppShortcuts;
export 'src/input/input_modality.dart';
export 'src/input/nf_letter_grid.dart' show NfLetterGrid, NfLetterGridLabels;
export 'src/input/options_key_handler.dart';
export 'src/input/options_region.dart';
export 'src/input/system_ime_entry.dart';
export 'src/input/text_field_keys.dart' hide leavesTextAt;
export 'src/input/tv_field_prompt.dart' show TvFieldPrompt;
export 'src/input/tv_text_entry.dart';
export 'src/kit/cards/nf_card.dart';
export 'src/kit/cards/nf_card_badge.dart';
export 'src/kit/cards/nf_card_more.dart';
export 'src/kit/cards/nf_cell_row.dart' show NfCellRow;
export 'src/kit/cards/nf_media_row.dart';
export 'src/kit/cards/nf_poster_grid.dart';
export 'src/kit/cards/nf_rail.dart';
export 'src/kit/cards/nf_section_header.dart';
export 'src/kit/cards/nf_season_tile.dart';
export 'src/kit/cards/nf_source_card.dart';
export 'src/kit/controls/nf_art_ground.dart';
export 'src/kit/controls/nf_badge.dart';
export 'src/kit/controls/nf_button.dart';
export 'src/kit/controls/nf_check.dart';
export 'src/kit/controls/nf_chip.dart';
export 'src/kit/controls/nf_code_box.dart';
export 'src/kit/controls/nf_count_badge.dart';
export 'src/kit/controls/nf_face.dart' show NfFace;
export 'src/kit/controls/nf_field_button.dart';
export 'src/kit/controls/nf_icon_button.dart';
export 'src/kit/controls/nf_input_chip.dart';
export 'src/kit/controls/nf_picker_pill.dart';
export 'src/kit/controls/nf_slider.dart';
export 'src/kit/controls/nf_picker_title.dart';
export 'src/kit/controls/nf_status_chip.dart';
export 'src/kit/controls/nf_switch.dart';
export 'src/kit/controls/nf_switch_button.dart';
export 'src/kit/controls/nf_tabs.dart';
export 'src/kit/controls/nf_tags.dart';
export 'src/kit/controls/nf_text_field.dart';
export 'src/kit/feedback/nf_download_ring.dart';
export 'src/kit/feedback/nf_empty_state.dart';
export 'src/kit/feedback/nf_info_note.dart';
export 'src/kit/feedback/nf_progress_bar.dart';
export 'src/kit/feedback/nf_pull_to_refresh.dart';
export 'src/kit/feedback/nf_qr_code.dart';
export 'src/kit/feedback/nf_skeleton.dart';
export 'src/kit/feedback/nf_spinner.dart';
export 'src/kit/feedback/nf_upcoming.dart';
export 'src/kit/hero/nf_hero.dart';
export 'src/kit/hero/nf_hero_queue.dart';
export 'src/kit/hero/nf_hero_slide.dart';
export 'src/kit/hero/nf_pull_fill.dart' show NfPullFill;
export 'src/kit/hero/nf_title_backdrop.dart';
export 'src/kit/hero/nf_title_ground.dart';
export 'src/kit/hero/nf_title_hero.dart';
export 'src/kit/icons/nf_icons.dart';
export 'src/kit/interaction/nf_focus_ring.dart';
export 'src/kit/interaction/nf_interactive.dart';
export 'src/kit/interaction/nf_state_layer.dart';
export 'src/kit/nav/nf_bottom_pill.dart';
export 'src/kit/nav/nf_dock.dart';
export 'src/kit/nav/nf_nav_item.dart';
export 'src/kit/nav/nf_page_header.dart';
export 'src/kit/nav/nf_page_pill.dart';
export 'src/kit/nav/nf_pill_away.dart';
export 'src/kit/nav/nf_toolbar.dart';
export 'src/kit/nav/nf_top_pill.dart';
export 'src/kit/nav/nf_tv_rail.dart';
export 'src/kit/rows/nf_extension_row.dart';
export 'src/kit/rows/nf_extension_tile.dart';
export 'src/kit/rows/nf_row.dart';
export 'src/kit/rows/nf_row_caption.dart';
export 'src/kit/rows/nf_row_frame.dart';
export 'src/kit/rows/nf_stepper_row.dart';
export 'src/kit/text/nf_fact_list.dart';
export 'src/kit/text/nf_facts_row.dart';
export 'src/kit/text/nf_fit_line.dart';
export 'src/kit/text/nf_letters_feet.dart';
export 'src/kit/text/nf_own_way.dart';
export 'src/kit/text/nf_text_page.dart';
export 'src/kit/text/nf_whole_words.dart';
export 'src/overlays/nf_adaptive.dart';
export 'src/overlays/nf_alert.dart'
    show NfAlert, NfAlertAction, NfAlertRole, showNfAlert;
export 'src/overlays/nf_confirm.dart' show confirmNf;
export 'src/overlays/nf_flat_overlays.dart';
export 'src/overlays/nf_form.dart';
export 'src/overlays/nf_menu.dart' show NfMenuAction, NfMenuRow, showNfMenu;
export 'src/overlays/nf_overlay_route.dart';
export 'src/overlays/nf_picker.dart' show NfPickerOption, showNfPicker;
export 'src/overlays/nf_presenters.dart'
    show
        showNfDialog,
        showNfFullScreen,
        showNfPopover,
        showNfSheet,
        showNfSideSheet,
        showNfTvPanel;
export 'src/overlays/nf_surfaces.dart';
// `NfToastClearances` goes with `NfToastPlacement`, whose signature names it.
export 'src/overlays/nf_toast.dart'
    show
        NfToast,
        NfToastAction,
        NfToastClearances,
        NfToastKind,
        NfToastPlacement;
export 'src/overlays/nf_toast_host.dart'
    show
        NfToastClearance,
        NfToastController,
        NfToastHost,
        NfToastRelay,
        NfToasts;
export 'src/overlays/nf_window.dart';
export 'src/package_info.dart';
export 'src/semantics/list_count.dart' show kNoListCount;
export 'src/semantics/nf_live.dart';
export 'src/theme/nf_fonts.dart' show NfFonts, loadNfFonts;
export 'src/theme/nf_page_transitions.dart' show NfPageTransitionsBuilder;
export 'src/theme/nf_scroll_behavior.dart' show NfScrollBehavior;
export 'src/theme/nf_text_scaling.dart' show NfTextScaling;
export 'src/theme/nf_theme.dart' show NfTheme;
export 'src/tokens/nf_caps.dart' show nfCaps;
export 'src/tokens/nf_colors.dart' show NfColors;
export 'src/tokens/nf_elevation.dart' show NfElevation;
export 'src/tokens/nf_face_look.dart' show NfFaceLook;
export 'src/tokens/nf_motion.dart' show NfMotion;
export 'src/tokens/nf_over_art.dart' show NfOverArt;
export 'src/tokens/nf_radii.dart' show NfRadii;
export 'src/tokens/nf_sizes.dart' show NfSizes;
export 'src/tokens/nf_spacing.dart' show NfSpacing;
export 'src/tokens/nf_states.dart' show NfStates;
export 'src/tokens/nf_tinted_ground.dart' show NfTintedGround;
export 'src/tokens/nf_tokens.dart' show NfContext, NfTokens;
export 'src/tokens/nf_type.dart' show NfType;
export 'src/tokens/nf_units.dart' show tvPx;
