import 'package:material_ui/material_ui.dart' show IconData, Icons;

/// The kit's icon catalogue: one semantic name for each glyph a Nightfall
/// control, row or screen draws (Kit-Cards-5).
///
/// Kit components and screens ask for a glyph by name and never spell
/// `Icons.`, which only this file may do. The names are the contract. The
/// values are Material stand-ins, and a line-icon font can replace them
/// without touching a caller.
///
/// Kit-Cards-5 wants line glyphs, one drawing for each idea and no filled
/// variants, so each value is the outlined variant Material draws for the idea,
/// or the plain glyph where the drawing has no fill to take away. Two are filled:
/// [bookmarked], because a saved title has to look different from an unsaved one,
/// and [starFilled], the stars that somebody gives. [play] is the prototype's solid
/// triangle (1C Ruling 36).
///
/// [back], [chevronBack], [chevronForward], [backspace], [send] and [external]
/// already mirror in right-to-left, because Material sets `matchTextDirection`
/// on them, so a caller never wraps them. [fill] mirrors too: Material sets
/// nothing on its arrow, so the catalogue does. [chevronDown] points down in
/// either direction, and does not.
abstract final class NfIcons {
  /// The Home destination: [Icons.home_outlined], a house.
  static const IconData home = Icons.home_outlined;

  /// The Explore destination: [Icons.explore_outlined], a compass.
  static const IconData explore = Icons.explore_outlined;

  /// The Library destination: [Icons.video_library_outlined], stacked clips.
  static const IconData library = Icons.video_library_outlined;

  /// The Settings destination: [Icons.settings_outlined], a gear.
  static const IconData settings = Icons.settings_outlined;

  /// Search, in the nav and in fields: [Icons.search], a magnifier.
  static const IconData search = Icons.search;

  /// Putting a search away: [Icons.search_off], a crossed-out magnifier.
  static const IconData searchOff = Icons.search_off;

  /// A search by hand: a lens over a list to choose from.
  static const IconData searchByHand = Icons.manage_search_outlined;

  /// Back on a pushed page: [Icons.arrow_back], a left arrow that points right
  /// in right-to-left.
  static const IconData back = Icons.arrow_back;

  /// A step forward in reading order, behind a heading or on a row that opens:
  /// [Icons.chevron_right], a chevron that points left in right-to-left.
  static const IconData chevronForward = Icons.chevron_right;

  /// A step back in reading order, on a rail's start arrow:
  /// [Icons.chevron_left], a chevron that points right in right-to-left.
  static const IconData chevronBack = Icons.chevron_left;

  /// Close and dismiss: [Icons.close_outlined], a cross.
  static const IconData close = Icons.close_outlined;

  /// More options: [Icons.more_horiz], three dots in a row.
  static const IconData more = Icons.more_horiz;

  /// Selected, done and installed: [Icons.check_outlined], a tick.
  static const IconData check = Icons.check_outlined;

  /// Play: [Icons.play_arrow], a triangle pointing forward, solid as the
  /// prototype draws it (1C Ruling 36). Playback glyphs do not mirror, so it
  /// points right in right-to-left too.
  static const IconData play = Icons.play_arrow;

  /// Pause: [Icons.pause_outlined], two bars.
  static const IconData pause = Icons.pause_outlined;

  /// Download: [Icons.download_outlined], an arrow into a tray.
  static const IconData download = Icons.download_outlined;

  /// A title that is not saved: [Icons.bookmark_border], a ribbon outline.
  ///
  /// It pairs with [bookmarked] as Material's own unfilled and filled bookmark,
  /// which share one outline, so saving a title changes only the fill. Material
  /// draws `bookmark_outlined` solid, so that is not the unfilled one.
  static const IconData bookmark = Icons.bookmark_border;

  /// A saved title: [Icons.bookmark], the same ribbon filled.
  static const IconData bookmarked = Icons.bookmark;

  /// Refresh and retry: [Icons.refresh_outlined], a circular arrow.
  static const IconData refresh = Icons.refresh_outlined;

  /// Remove and delete: [Icons.delete_outlined], a bin.
  static const IconData trash = Icons.delete_outlined;

  /// Something went wrong or needs attention: [Icons.warning_amber_outlined],
  /// a triangle outline with an exclamation mark. A triangle reads apart from
  /// [info]'s circle. Material draws `warning_outlined` and `error_outlined`
  /// solid, so the amber one is the line version.
  static const IconData alert = Icons.warning_amber_outlined;

  /// More about this: [Icons.info_outlined], a circle with an i.
  static const IconData info = Icons.info_outlined;

  /// Artwork that failed to load or has no image: [Icons.hide_image_outlined],
  /// a picture crossed out.
  static const IconData imageOff = Icons.hide_image_outlined;

  /// An image that is broken: [Icons.broken_image_outlined], a picture with a
  /// jagged break through it.
  static const IconData imageBroken = Icons.broken_image_outlined;

  /// A film or a trailer: [Icons.movie_outlined], a clapperboard.
  static const IconData film = Icons.movie_outlined;

  /// Anime: [Icons.animation_outlined], three frames of a drawing that moves
  /// (plan 3S, decision 10). The boards' glyph, a sparkle, says "made by AI" in
  /// today's apps.
  static const IconData anime = Icons.animation_outlined;

  /// Live channels: [Icons.sensors_outlined], a dot with waves on both sides.
  static const IconData live = Icons.sensors_outlined;

  /// A person or an account: [Icons.person_outlined], a head and shoulders.
  static const IconData person = Icons.person_outlined;

  /// Who speaks a character: [Icons.mic_outlined], a microphone.
  static const IconData mic = Icons.mic_outlined;

  /// A provider or an extension: [Icons.extension_outlined], a puzzle piece
  /// (Kit-Cards-5: one puzzle drawing). Material names it "extension".
  static const IconData puzzle = Icons.extension_outlined;

  /// A debug item: [Icons.bug_report_outlined], a bug.
  static const IconData bug = Icons.bug_report_outlined;

  /// The service cannot be reached: [Icons.cloud_off_outlined], a cloud
  /// crossed out.
  static const IconData cloudOff = Icons.cloud_off_outlined;

  /// There is no connection: [Icons.wifi_off_outlined], wifi arcs crossed out.
  static const IconData wifiOff = Icons.wifi_off_outlined;

  /// Filter a list: [Icons.tune_outlined], sliders, the Filters button's glyph
  /// in the prototype and a pure stroke (1C Ruling 36). Sliders are not
  /// [sort]'s arrows, so the two read apart in one toolbar.
  static const IconData filter = Icons.tune_outlined;

  /// Sort a list: [Icons.swap_vert], two arrows, up and down (1C Ruling 36). It
  /// carries no reading direction, so it does not mirror in right-to-left.
  static const IconData sort = Icons.swap_vert;

  /// A list sorted from its first to its last: [Icons.arrow_upward], as file
  /// managers show it. It doesn't mirror.
  static const IconData sortAscending = Icons.arrow_upward;

  /// A list sorted from its last to its first: [Icons.arrow_downward]. It
  /// doesn't mirror.
  static const IconData sortDescending = Icons.arrow_downward;

  /// Select several: [Icons.check_box_outlined], a ticked box (1C Ruling 35).
  /// A checklist is a text-like glyph that would have to mirror, and no
  /// glyph of it does; a box reads the same either way.
  static const IconData select = Icons.check_box_outlined;

  /// Paste from the clipboard: [Icons.content_paste_outlined], a clipboard.
  static const IconData paste = Icons.content_paste_outlined;

  /// Add: [Icons.add_outlined], a plus.
  static const IconData add = Icons.add_outlined;

  // The four glyphs of plan 3C (Ruling 3C-19). None mirrors in right-to-left.

  /// A history and recent searches: [Icons.history], a clock face with an
  /// arrow round it. A clock turns the same way in every language, so it does
  /// not mirror in right-to-left.
  static const IconData history = Icons.history;

  /// A rating, as the hero's after its badges (R3-18): [Icons.star_border], a
  /// star's outline.
  static const IconData star = Icons.star_border;

  /// One of the stars that somebody gives, or could give: [Icons.star], filled. It is
  /// the colour that says whether they did.
  static const IconData starFilled = Icons.star;

  /// A choice that opens below, as the picker pill's: [Icons.expand_more], a
  /// chevron that points down, in right-to-left too.
  static const IconData chevronDown = Icons.expand_more;

  /// A grid of titles: [Icons.grid_view_outlined], four squares' outlines.
  static const IconData grid = Icons.grid_view_outlined;

  // The glyph of plan 3G (Task 3G-14).

  /// A suggestion's fill arrow, which puts its title in the search field:
  /// [Icons.north_west], an arrow up and to the start, that points up and to
  /// the right in right-to-left. Material sets no `matchTextDirection` on it,
  /// so this is its code point with that set.
  static const IconData fill = IconData(
    0xe444,
    fontFamily: 'MaterialIcons',
    matchTextDirection: true,
  );

  // The glyphs of plan 3T (Ruling 3T-3): the letter grid's action keys.

  /// Delete the last character, the letter grid's Backspace:
  /// [Icons.backspace_outlined], a key's outline with a cross in it, pointing
  /// to the start. Material sets `matchTextDirection` on it, so it mirrors in
  /// right-to-left: under the grid's own left-to-right `Directionality` it
  /// points left in either direction.
  static const IconData backspace = Icons.backspace_outlined;

  /// The system keyboard, the letter grid's Keyboard key:
  /// [Icons.keyboard_outlined], a keyboard's outline. It does not mirror in
  /// right-to-left.
  static const IconData keyboard = Icons.keyboard_outlined;

  /// A place that a link comes from: [Icons.dns_outlined], two units of a rack
  /// (plan 4A, Task 4A-3). It does not mirror in right-to-left.
  static const IconData server = Icons.dns_outlined;

  // The glyphs of plan 4B (Task 4B-3). None mirrors in right-to-left.

  /// A year of release, ahead of it: [Icons.calendar_today_outlined], a
  /// calendar page's outline.
  static const IconData calendar = Icons.calendar_today_outlined;

  /// What is still to come: [Icons.schedule_outlined], a clock face.
  static const IconData clock = Icons.schedule_outlined;

  /// How long something runs, and how long it still takes to air:
  /// [Icons.timer_outlined], a stopwatch.
  static const IconData timer = Icons.timer_outlined;

  // The glyphs of plan 4E (Task 4E-1).

  /// Seen: [Icons.visibility_outlined], an open eye.
  static const IconData eye = Icons.visibility_outlined;

  /// Not seen: [Icons.visibility_off_outlined], an eye with a line through it.
  static const IconData eyeOff = Icons.visibility_off_outlined;

  /// Undo: [Icons.undo_outlined], an arrow that turns back. Material mirrors it
  /// in right-to-left, where back is the other way.
  static const IconData undo = Icons.undo_outlined;

  // The glyphs of plan 3I (Task 3I-6): the box of the site checks. Neither
  // mirrors in right-to-left.

  /// A site's bot check: [Icons.verified_user_outlined], a shield's outline
  /// with a tick in it.
  static const IconData shieldCheck = Icons.verified_user_outlined;

  /// What stands open below and closes, as [chevronDown] opens it:
  /// [Icons.expand_less], a chevron that points up.
  static const IconData chevronUp = Icons.expand_less;

  // The glyphs of plan 6A (Task 6A-1): the settings rows' and the sections'.
  // Each is the outlined drawing nearest to the boards'. [send] and [external]
  // mirror in right-to-left, and the others do not.

  /// The app's language: [Icons.language_outlined], a globe with its lines.
  static const IconData globe = Icons.language_outlined;

  /// Full screen mode: [Icons.desktop_windows_outlined], a monitor on its
  /// stand.
  static const IconData monitor = Icons.desktop_windows_outlined;

  /// Where a poster's title goes: [Icons.call_to_action_outlined], a picture
  /// with a line along its foot. The boards draw the line under the picture;
  /// Material's nearest to that is a phone in its dock, and looks like one.
  static const IconData poster = Icons.call_to_action_outlined;

  /// CloudStream's extensions: [Icons.cloud_outlined], a cloud.
  static const IconData cloud = Icons.cloud_outlined;

  /// Nuvio's plugins: [Icons.hub_outlined], a ring of points joined to one in
  /// their middle.
  static const IconData nodes = Icons.hub_outlined;

  /// Stremio's add-ons: [Icons.dashboard_customize_outlined], three squares
  /// and a plus where the fourth would be.
  static const IconData addons = Icons.dashboard_customize_outlined;

  /// The app's data: [Icons.storage_outlined], three drives in a stack. The
  /// boards draw no glyph for that section, so it is Material's own for the
  /// idea.
  static const IconData storage = Icons.storage_outlined;

  /// Emptying the cache: [Icons.cleaning_services_outlined], a broom.
  static const IconData broom = Icons.cleaning_services_outlined;

  /// Developer options: [Icons.developer_mode_outlined], angle brackets on a
  /// phone.
  static const IconData code = Icons.developer_mode_outlined;

  /// Chat, the Discord server's row: [Icons.forum_outlined], two speech
  /// bubbles.
  static const IconData chat = Icons.forum_outlined;

  /// Send, the Telegram channel's row: [Icons.send_outlined], a paper plane
  /// with its fold. It flies right, and left in right-to-left.
  static const IconData send = Icons.send_outlined;

  /// Leaves the app, at the end of a row that opens the browser:
  /// [Icons.open_in_new_outlined], an arrow out of a box, up and to the right,
  /// and up and to the left in right-to-left.
  static const IconData external = Icons.open_in_new_outlined;

  // The glyph of plan 5A (Task 5A-8). It doesn't mirror in right-to-left.

  /// Partly ticked, some of a show's episodes, and one step less beside a
  /// slider, where [add] is one more: [Icons.remove_outlined], a dash.
  static const IconData dash = Icons.remove_outlined;

  // The glyphs of plan 6B (Task 6B-1): the rows of the player, the subtitles
  // and the network. Each is the outlined drawing nearest to the boards'. None
  // mirrors in right-to-left.

  /// The player: [Icons.play_circle_outlined], a play sign in a ring.
  static const IconData playCircle = Icons.play_circle_outlined;

  /// A finger that slides so over the picture: [Icons.height_outlined], an
  /// arrow up and down.
  static const IconData slideVertical = Icons.height_outlined;

  /// [Icons.touch_app_outlined], a finger that taps.
  static const IconData tap = Icons.touch_app_outlined;

  /// [Icons.swipe_outlined], a finger that swipes from side to side.
  static const IconData swipe = Icons.swipe_outlined;

  /// The network buffer: [Icons.cloud_download_outlined], a cloud with an
  /// arrow down.
  static const IconData cloudDownload = Icons.cloud_download_outlined;

  /// How the picture fills the screen: [Icons.crop_free_outlined], four
  /// corners.
  static const IconData corners = Icons.crop_free_outlined;

  /// The language of the sound: [Icons.music_note_outlined], a note.
  static const IconData music = Icons.music_note_outlined;

  /// Hardware decoding: [Icons.memory_outlined], a chip.
  static const IconData chip = Icons.memory_outlined;

  /// [Icons.volume_up_outlined], a loudspeaker.
  static const IconData volume = Icons.volume_up_outlined;

  /// [Icons.wifi_outlined], wi-Fi, and a wired network with it.
  static const IconData wifi = Icons.wifi_outlined;

  /// [Icons.signal_cellular_alt_outlined], the bars of a mobile network.
  static const IconData signal = Icons.signal_cellular_alt_outlined;

  /// What the quality filter hides: [Icons.filter_alt_outlined], a funnel.
  /// [filter] is the sliders' sign.
  static const IconData funnel = Icons.filter_alt_outlined;

  /// [Icons.picture_in_picture_alt_outlined], a small picture in a large one.
  static const IconData pictureInPicture =
      Icons.picture_in_picture_alt_outlined;

  /// The button that resizes the picture: [Icons.aspect_ratio_outlined], a
  /// frame with two corners in it.
  static const IconData aspectRatio = Icons.aspect_ratio_outlined;

  /// [Icons.screen_rotation_outlined], a phone that turns.
  static const IconData rotate = Icons.screen_rotation_outlined;

  /// The playback speed: [Icons.speed_outlined], a dial.
  static const IconData speed = Icons.speed_outlined;

  /// [Icons.skip_next_outlined], the sign for the next episode.
  static const IconData skipNext = Icons.skip_next_outlined;

  /// Subtitles: [Icons.closed_caption_outlined], CC.
  static const IconData captions = Icons.closed_caption_outlined;

  /// The size of a text: [Icons.text_format_outlined], an A over a line.
  static const IconData textSize = Icons.text_format_outlined;

  /// The colour of a text: [Icons.contrast_outlined], a disc, half of it
  /// filled.
  static const IconData contrast = Icons.contrast_outlined;

  /// The background behind a text: [Icons.filter_none_outlined], two squares,
  /// one behind the other.
  static const IconData layers = Icons.filter_none_outlined;

  /// How opaque that background is: [Icons.gradient_outlined], a square that
  /// fades.
  static const IconData gradient = Icons.gradient_outlined;

  /// The outline round a text: [Icons.border_style_outlined], a square with a
  /// dotted edge.
  static const IconData outline = Icons.border_style_outlined;

  /// How high a text stands: [Icons.upload_outlined], an arrow up from a line.
  static const IconData raise = Icons.upload_outlined;

  /// [Icons.format_bold_outlined], a bold B.
  static const IconData bold = Icons.format_bold_outlined;

  /// The typeface: [Icons.font_download_outlined], an A in a box.
  static const IconData font = Icons.font_download_outlined;

  /// How opaque a text is: [Icons.opacity_outlined], a drop, half full.
  static const IconData drop = Icons.opacity_outlined;

  /// How a subtitle file is encoded: [Icons.translate_outlined], letters of
  /// two scripts.
  static const IconData translate = Icons.translate_outlined;

  /// Settings that go back to their defaults: [Icons.replay_outlined], an
  /// arrow that turns back. [refresh] turns the other way.
  static const IconData reset = Icons.replay_outlined;

  /// The GitHub proxy: [Icons.fork_right_outlined], a branch.
  static const IconData branch = Icons.fork_right_outlined;

  /// Copies a text: [Icons.content_copy_outlined], two sheets.
  static const IconData copy = Icons.content_copy_outlined;

  /// A key that a service hands out: [Icons.key_outlined].
  static const IconData key = Icons.key_outlined;

  /// The people who use the app, each with a picture: [Icons.face_outlined].
  static const IconData face = Icons.face_outlined;

  /// What is kept the same on several devices: [Icons.sync_outlined], two arrows
  /// that follow each other in a circle.
  static const IconData sync = Icons.sync_outlined;

  /// What asks for a PIN: [Icons.lock_outlined], a closed padlock.
  static const IconData lock = Icons.lock_outlined;

  /// Changes a thing that is there, such as a profile: [Icons.edit_outlined], a
  /// pencil.
  static const IconData edit = Icons.edit_outlined;

  /// The licences: [Icons.gavel_outlined], a judge's hammer.
  static const IconData gavel = Icons.gavel_outlined;

  /// The grip a row is moved by: [Icons.drag_handle_outlined], two lines, one over
  /// the other.
  static const IconData dragHandle = Icons.drag_handle_outlined;

  /// Every glyph, keyed by the name of its field and in declaration order.
  static const Map<String, IconData> all = {
    'home': home,
    'explore': explore,
    'library': library,
    'settings': settings,
    'search': search,
    'searchOff': searchOff,
    'searchByHand': searchByHand,
    'back': back,
    'chevronForward': chevronForward,
    'chevronBack': chevronBack,
    'close': close,
    'more': more,
    'check': check,
    'play': play,
    'pause': pause,
    'download': download,
    'bookmark': bookmark,
    'bookmarked': bookmarked,
    'refresh': refresh,
    'trash': trash,
    'alert': alert,
    'info': info,
    'imageOff': imageOff,
    'imageBroken': imageBroken,
    'film': film,
    'anime': anime,
    'live': live,
    'person': person,
    'mic': mic,
    'puzzle': puzzle,
    'bug': bug,
    'cloudOff': cloudOff,
    'wifiOff': wifiOff,
    'filter': filter,
    'sort': sort,
    'sortAscending': sortAscending,
    'sortDescending': sortDescending,
    'select': select,
    'paste': paste,
    'add': add,
    'history': history,
    'star': star,
    'starFilled': starFilled,
    'chevronDown': chevronDown,
    'grid': grid,
    'fill': fill,
    'backspace': backspace,
    'keyboard': keyboard,
    'server': server,
    'calendar': calendar,
    'clock': clock,
    'timer': timer,
    'eye': eye,
    'eyeOff': eyeOff,
    'undo': undo,
    'shieldCheck': shieldCheck,
    'chevronUp': chevronUp,
    'globe': globe,
    'monitor': monitor,
    'poster': poster,
    'cloud': cloud,
    'nodes': nodes,
    'addons': addons,
    'storage': storage,
    'broom': broom,
    'code': code,
    'chat': chat,
    'send': send,
    'external': external,
    'dash': dash,
    'playCircle': playCircle,
    'slideVertical': slideVertical,
    'tap': tap,
    'swipe': swipe,
    'cloudDownload': cloudDownload,
    'corners': corners,
    'music': music,
    'chip': chip,
    'volume': volume,
    'wifi': wifi,
    'signal': signal,
    'funnel': funnel,
    'pictureInPicture': pictureInPicture,
    'aspectRatio': aspectRatio,
    'rotate': rotate,
    'speed': speed,
    'skipNext': skipNext,
    'captions': captions,
    'textSize': textSize,
    'contrast': contrast,
    'layers': layers,
    'gradient': gradient,
    'outline': outline,
    'raise': raise,
    'bold': bold,
    'font': font,
    'drop': drop,
    'translate': translate,
    'reset': reset,
    'branch': branch,
    'copy': copy,
    'key': key,
    'face': face,
    'sync': sync,
    'lock': lock,
    'edit': edit,
    'gavel': gavel,
    'dragHandle': dragHandle,
  };
}
