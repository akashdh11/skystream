import 'dart:io' show File;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';

/// The glyphs from the one called [first] up to the one before [end], or all
/// that follow, in the order of [NfIcons.all]. By name, because the places move
/// whenever a glyph is added.
Iterable<MapEntry<String, IconData>> _between(String first, String? end) =>
    NfIcons.all.entries
        .skipWhile((e) => e.key != first)
        .takeWhile((e) => e.key != end);

void main() {
  test('semantic names map to line-style Material glyphs', () {
    expect(
      [
        NfIcons.home,
        NfIcons.explore,
        NfIcons.library,
        NfIcons.settings,
        NfIcons.search,
        NfIcons.searchOff,
      ],
      const [
        Icons.home_outlined,
        Icons.explore_outlined,
        Icons.video_library_outlined,
        Icons.settings_outlined,
        Icons.search,
        Icons.search_off,
      ],
    );
    expect(
      [
        NfIcons.puzzle,
        NfIcons.imageOff,
        NfIcons.imageBroken,
        NfIcons.film,
        NfIcons.more,
      ],
      const [
        Icons.extension_outlined,
        Icons.hide_image_outlined,
        Icons.broken_image_outlined,
        Icons.movie_outlined,
        Icons.more_horiz,
      ],
    );
    // Plan 3T (Ruling 3T-3) adds the letter grid's three, plan 3I (Task 3I-6)
    // the site checks' two, plan 4A (Task 4A-3) the server of a link and
    // (Task 4A-8b) putting a search away, plan 4B
    // (Task 4B-3) the three of a title's facts and of what is still to come,
    // plan 4E (Task 4E-1) the three of a mark and of taking one back, plan 6A
    // (Task 6A-1) the settings rows' eleven, plan 5A (Task 5A-8) the dash, plan
    // 3S (Task 3S-6) anime, plan 6B (Task 6B-1) the thirty of the player, the
    // subtitles and the network, plan 4C (Task 4C-4) the microphone, plan 3I
    // (Task 3I-5) live channels, plan 6E the one that copies and the key,
    // plan 4D (Task 4D-9) the search by hand,
    // plan 6F the hammer of the licences and the broom of the cache, and the
    // owner's word of 26 December (point 5) the grip a row is moved by, and
    // batch 1 the face, the lock, the pencil and the two arrows of the profiles
    // and the sync.
    expect(NfIcons.all, hasLength(108));
    for (final e in NfIcons.all.entries) {
      expect(e.value.fontFamily, 'MaterialIcons', reason: e.key);
    }
  });
  test('directional glyphs mirror in RTL', () {
    expect(
      [
        NfIcons.back.matchTextDirection,
        NfIcons.chevronForward.matchTextDirection,
        NfIcons.chevronBack.matchTextDirection,
        NfIcons.fill.matchTextDirection,
        // Plan 3T (Ruling 3T-3, M8): Material sets it on backspace_outlined.
        NfIcons.backspace.matchTextDirection,
      ],
      [true, true, true, true, true],
    );
  });
  test('the stand-ins of Rulings 35 and 36, and the pairs the doc names', () {
    expect(
      [
        NfIcons.select,
        NfIcons.play,
        NfIcons.filter,
        NfIcons.sort,
        NfIcons.chevronBack,
        NfIcons.bookmark,
        NfIcons.bookmarked,
        NfIcons.alert,
      ],
      const [
        Icons.check_box_outlined,
        Icons.play_arrow,
        Icons.tune_outlined,
        Icons.swap_vert,
        Icons.chevron_left,
        Icons.bookmark_border,
        Icons.bookmark,
        Icons.warning_amber_outlined,
      ],
    );
  });
  test('every glyph the catalogue declares is in all, and nothing else is', () {
    // Read from the source, which a test cannot reflect on: each
    // `static const IconData <name>` of the class.
    final source = File('lib/src/kit/icons/nf_icons.dart').readAsStringSync();
    final declared = [
      for (final m in RegExp(
        r'static const IconData (\w+) =',
      ).allMatches(source))
        m[1]!,
    ];
    expect(declared, hasLength(greaterThan(30)));
    expect(NfIcons.all.keys.toList(), declared);
  });
  // The tests above pin the glyphs that the rulings name and the count. These
  // pin the rest of what the catalogue promises: `all` is keyed by each name
  // exactly as its field is spelled, every name reads as its own glyph (so a
  // saved title looks different from an unsaved one), and `sort`, two arrows
  // up and down, carries no reading direction (1C Ruling 36).
  test('all maps each name, spelled as its field, to that field', () {
    expect(NfIcons.all, {
      'home': NfIcons.home,
      'explore': NfIcons.explore,
      'library': NfIcons.library,
      'settings': NfIcons.settings,
      'search': NfIcons.search,
      'searchOff': NfIcons.searchOff,
      'searchByHand': NfIcons.searchByHand,
      'back': NfIcons.back,
      'chevronForward': NfIcons.chevronForward,
      'chevronBack': NfIcons.chevronBack,
      'close': NfIcons.close,
      'more': NfIcons.more,
      'check': NfIcons.check,
      'play': NfIcons.play,
      'pause': NfIcons.pause,
      'download': NfIcons.download,
      'bookmark': NfIcons.bookmark,
      'bookmarked': NfIcons.bookmarked,
      'refresh': NfIcons.refresh,
      'trash': NfIcons.trash,
      'alert': NfIcons.alert,
      'info': NfIcons.info,
      'imageOff': NfIcons.imageOff,
      'imageBroken': NfIcons.imageBroken,
      'film': NfIcons.film,
      // Plan 3S (Task 3S-6).
      'anime': NfIcons.anime,
      'live': NfIcons.live,
      'person': NfIcons.person,
      'mic': NfIcons.mic,
      'puzzle': NfIcons.puzzle,
      'bug': NfIcons.bug,
      'cloudOff': NfIcons.cloudOff,
      'wifiOff': NfIcons.wifiOff,
      'filter': NfIcons.filter,
      'sort': NfIcons.sort,
      'sortAscending': NfIcons.sortAscending,
      'sortDescending': NfIcons.sortDescending,
      'select': NfIcons.select,
      'paste': NfIcons.paste,
      'add': NfIcons.add,
      // Plan 3C (Ruling 3C-19).
      'history': NfIcons.history,
      'star': NfIcons.star,
      'starFilled': NfIcons.starFilled,
      'chevronDown': NfIcons.chevronDown,
      'grid': NfIcons.grid,
      // Plan 3G (Task 3G-14).
      'fill': NfIcons.fill,
      // Plan 3T (Ruling 3T-3).
      'backspace': NfIcons.backspace,
      'keyboard': NfIcons.keyboard,
      // Plan 4A (Task 4A-3).
      'server': NfIcons.server,
      // Plan 4B (Task 4B-3).
      'calendar': NfIcons.calendar,
      'clock': NfIcons.clock,
      'timer': NfIcons.timer,
      // Plan 4E (Task 4E-1).
      'eye': NfIcons.eye,
      'eyeOff': NfIcons.eyeOff,
      'undo': NfIcons.undo,
      // Plan 3I (Task 3I-6).
      'shieldCheck': NfIcons.shieldCheck,
      'chevronUp': NfIcons.chevronUp,
      // Plan 6A (Task 6A-1).
      'globe': NfIcons.globe,
      'monitor': NfIcons.monitor,
      'poster': NfIcons.poster,
      'cloud': NfIcons.cloud,
      'nodes': NfIcons.nodes,
      'addons': NfIcons.addons,
      'storage': NfIcons.storage,
      'code': NfIcons.code,
      'chat': NfIcons.chat,
      'send': NfIcons.send,
      'external': NfIcons.external,
      // Plan 5A (Task 5A-8).
      'dash': NfIcons.dash,
      // Plan 6B (Task 6B-1).
      'playCircle': NfIcons.playCircle,
      'slideVertical': NfIcons.slideVertical,
      'tap': NfIcons.tap,
      'swipe': NfIcons.swipe,
      'cloudDownload': NfIcons.cloudDownload,
      'corners': NfIcons.corners,
      'music': NfIcons.music,
      'chip': NfIcons.chip,
      'volume': NfIcons.volume,
      'wifi': NfIcons.wifi,
      'signal': NfIcons.signal,
      'funnel': NfIcons.funnel,
      'pictureInPicture': NfIcons.pictureInPicture,
      'aspectRatio': NfIcons.aspectRatio,
      'rotate': NfIcons.rotate,
      'speed': NfIcons.speed,
      'skipNext': NfIcons.skipNext,
      'captions': NfIcons.captions,
      'textSize': NfIcons.textSize,
      'contrast': NfIcons.contrast,
      'layers': NfIcons.layers,
      'gradient': NfIcons.gradient,
      'outline': NfIcons.outline,
      'raise': NfIcons.raise,
      'bold': NfIcons.bold,
      'font': NfIcons.font,
      'drop': NfIcons.drop,
      'translate': NfIcons.translate,
      'reset': NfIcons.reset,
      'branch': NfIcons.branch,
      // Plan 6E (Task 6E-1).
      'copy': NfIcons.copy,
      'key': NfIcons.key,
      // Batch 1.
      'face': NfIcons.face,
      'sync': NfIcons.sync,
      'lock': NfIcons.lock,
      'edit': NfIcons.edit,
      // Plan 6F.
      'gavel': NfIcons.gavel,
      'broom': NfIcons.broom,
      'dragHandle': NfIcons.dragHandle,
    });
  });
  test('no two names share a glyph, the bookmark states included', () {
    final namesOf = <IconData, List<String>>{};
    for (final e in NfIcons.all.entries) {
      (namesOf[e.value] ??= []).add(e.key);
    }
    expect(namesOf.values.where((names) => names.length > 1), isEmpty);
  });
  test('sort does not mirror in RTL, and nor do select, play and filter', () {
    expect(
      [
        NfIcons.sort.matchTextDirection,
        NfIcons.select.matchTextDirection,
        NfIcons.play.matchTextDirection,
        NfIcons.filter.matchTextDirection,
      ],
      [false, false, false, false],
    );
  });

  // Plan 3C, Task 3C-4 (Ruling 3C-19): the four glyphs 3C's parts draw.
  test('history, star, chevronDown and grid do not mirror in RTL', () {
    expect(
      [
        NfIcons.history.matchTextDirection,
        NfIcons.star.matchTextDirection,
        NfIcons.chevronDown.matchTextDirection,
        NfIcons.grid.matchTextDirection,
      ],
      [false, false, false, false],
    );
  });
  // Plan 3I, Task 3I-6: the box of the site checks.
  test("shieldCheck and chevronUp are Material's verified_user_outlined and expand_less, and mirror not in RTL", () {
    expect(
      [NfIcons.shieldCheck, NfIcons.chevronUp],
      const [Icons.verified_user_outlined, Icons.expand_less],
    );
    expect(
      [
        NfIcons.shieldCheck.matchTextDirection,
        NfIcons.chevronUp.matchTextDirection,
      ],
      [false, false],
    );
  });
  // Plan 3G, Task 3G-14: a suggestion's fill arrow.
  test("fill is Material's north-west arrow, set to mirror in RTL as "
      'Material does not set it', () {
    expect(NfIcons.fill.codePoint, Icons.north_west.codePoint);
    expect(NfIcons.fill.fontFamily, Icons.north_west.fontFamily);
    expect(NfIcons.fill.fontPackage, Icons.north_west.fontPackage);
    expect(Icons.north_west.matchTextDirection, isFalse);
    expect(NfIcons.fill.matchTextDirection, isTrue);
  });
  test("history, star, chevronDown and grid are Material's history, star_border, expand_more and grid_view_outlined", () {
    expect(
      [NfIcons.history, NfIcons.star, NfIcons.chevronDown, NfIcons.grid],
      const [
        Icons.history,
        Icons.star_border,
        Icons.expand_more,
        Icons.grid_view_outlined,
      ],
    );
  });
  // Plan 3T, Task 3T-1 (Ruling 3T-3): the letter grid's action keys.
  test("the letter grid's backspace and keyboard are outlined Material glyphs, each its own", () {
    // Material's glyphs as they are, so backspace keeps Material's
    // matchTextDirection, and keyboard none.
    expect(
      [NfIcons.backspace, NfIcons.keyboard],
      const [Icons.backspace_outlined, Icons.keyboard_outlined],
    );
    expect(NfIcons.keyboard.matchTextDirection, isFalse);
    // Each its own: no other name of the catalogue draws it.
    for (final (name, glyph) in [
      ('backspace', NfIcons.backspace),
      ('keyboard', NfIcons.keyboard),
    ]) {
      expect(
        [
          for (final e in NfIcons.all.entries)
            if (e.value == glyph) e.key,
        ],
        [name],
        reason: name,
      );
    }
  });

  // Plan 4A, Task 4A-3: where a link comes from.
  test("server is Material's dns_outlined, and does not mirror in RTL", () {
    expect(NfIcons.server, Icons.dns_outlined);
    expect(NfIcons.server.matchTextDirection, isFalse);
  });

  // Plan 4B, Task 4B-3: a title's year, what is still to come, and a runtime.
  test('calendar, clock and timer are outlined Material glyphs, and none '
      'mirrors in RTL: a clock turns the same way in every language', () {
    expect(
      [NfIcons.calendar, NfIcons.clock, NfIcons.timer],
      const [
        Icons.calendar_today_outlined,
        Icons.schedule_outlined,
        Icons.timer_outlined,
      ],
    );
    expect(
      [
        NfIcons.calendar.matchTextDirection,
        NfIcons.clock.matchTextDirection,
        NfIcons.timer.matchTextDirection,
      ],
      [false, false, false],
    );
  });

  // Plan 4E, Task 4E-1: a mark, and taking one back.
  test('eye, eyeOff and undo are outlined Material glyphs, and undo alone '
      'mirrors in RTL: back is the other way there', () {
    expect(
      [NfIcons.eye, NfIcons.eyeOff, NfIcons.undo],
      const [
        Icons.visibility_outlined,
        Icons.visibility_off_outlined,
        Icons.undo_outlined,
      ],
    );
    expect(
      [
        NfIcons.eye.matchTextDirection,
        NfIcons.eyeOff.matchTextDirection,
        NfIcons.undo.matchTextDirection,
      ],
      [false, false, true],
    );
  });

  // Plan 6A, Task 6A-1: what the settings rows and the sections draw.
  test("the settings rows' eleven are Material's outlined glyphs, the nearest to the boards' drawings", () {
    expect(
      [
        NfIcons.globe,
        NfIcons.monitor,
        NfIcons.poster,
        NfIcons.cloud,
        NfIcons.nodes,
        NfIcons.addons,
        NfIcons.storage,
        NfIcons.code,
        NfIcons.chat,
        NfIcons.send,
        NfIcons.external,
      ],
      const [
        Icons.language_outlined,
        Icons.desktop_windows_outlined,
        Icons.call_to_action_outlined,
        Icons.cloud_outlined,
        Icons.hub_outlined,
        Icons.dashboard_customize_outlined,
        Icons.storage_outlined,
        Icons.developer_mode_outlined,
        Icons.forum_outlined,
        Icons.send_outlined,
        Icons.open_in_new_outlined,
      ],
    );
  });
  test('of those only send and external mirror in RTL', () {
    expect(
      [
        for (final e in _between('globe', 'dash'))
          if (e.value.matchTextDirection) e.key,
      ],
      ['send', 'external'],
    );
  });

  // Plan 5A, Task 5A-8: a check that is partly ticked.
  test("dash is Material's remove_outlined, and does not mirror in RTL", () {
    expect(NfIcons.dash, Icons.remove_outlined);
    expect(NfIcons.dash.matchTextDirection, isFalse);
  });

  // Plan 6B, Task 6B-1: what the rows of the player, the subtitles and the
  // network draw.
  test("the player's, the subtitles' and the network's are Material's outlined glyphs, the nearest to the boards' drawings", () {
    expect(
      [
        NfIcons.playCircle,
        NfIcons.slideVertical,
        NfIcons.tap,
        NfIcons.swipe,
        NfIcons.cloudDownload,
        NfIcons.corners,
        NfIcons.music,
        NfIcons.chip,
        NfIcons.volume,
        NfIcons.wifi,
        NfIcons.signal,
        NfIcons.funnel,
        NfIcons.pictureInPicture,
        NfIcons.aspectRatio,
        NfIcons.rotate,
        NfIcons.speed,
        NfIcons.skipNext,
        NfIcons.captions,
        NfIcons.textSize,
        NfIcons.contrast,
        NfIcons.layers,
        NfIcons.gradient,
        NfIcons.outline,
        NfIcons.raise,
        NfIcons.bold,
        NfIcons.font,
        NfIcons.drop,
        NfIcons.translate,
        NfIcons.reset,
        NfIcons.branch,
      ],
      const [
        Icons.play_circle_outlined,
        Icons.height_outlined,
        Icons.touch_app_outlined,
        Icons.swipe_outlined,
        Icons.cloud_download_outlined,
        Icons.crop_free_outlined,
        Icons.music_note_outlined,
        Icons.memory_outlined,
        Icons.volume_up_outlined,
        Icons.wifi_outlined,
        Icons.signal_cellular_alt_outlined,
        Icons.filter_alt_outlined,
        Icons.picture_in_picture_alt_outlined,
        Icons.aspect_ratio_outlined,
        Icons.screen_rotation_outlined,
        Icons.speed_outlined,
        Icons.skip_next_outlined,
        Icons.closed_caption_outlined,
        Icons.text_format_outlined,
        Icons.contrast_outlined,
        Icons.filter_none_outlined,
        Icons.gradient_outlined,
        Icons.border_style_outlined,
        Icons.upload_outlined,
        Icons.format_bold_outlined,
        Icons.font_download_outlined,
        Icons.opacity_outlined,
        Icons.translate_outlined,
        Icons.replay_outlined,
        Icons.fork_right_outlined,
      ],
    );
  });
  test('two sheets copy a text, and a key is one (plan 6E)', () {
    expect(NfIcons.copy, Icons.content_copy_outlined);
    expect(NfIcons.key, Icons.key_outlined);
  });
  test('the profiles\' face, lock and pencil, and the sync\'s arrows', () {
    expect(NfIcons.face, Icons.face_outlined);
    expect(NfIcons.lock, Icons.lock_outlined);
    expect(NfIcons.edit, Icons.edit_outlined);
    expect(NfIcons.sync, Icons.sync_outlined);
  });
  test('a hammer is the licences\' (plan 6F)', () {
    expect(NfIcons.gavel, Icons.gavel_outlined);
  });
  test('a broom is the cache\'s (plan 6F)', () {
    expect(NfIcons.broom, Icons.cleaning_services_outlined);
  });
  test('two lines are the grip of a row that can be moved', () {
    expect(NfIcons.dragHandle, Icons.drag_handle_outlined);
  });
  test('and none of them mirrors in RTL', () {
    expect([
      for (final e in _between('playCircle', null))
        if (e.value.matchTextDirection) e.key,
    ], isEmpty);
  });
}
