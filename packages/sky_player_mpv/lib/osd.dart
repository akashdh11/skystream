/// The toolkit that draws a player's controls on mpv's picture.
///
/// A scene (`OsdScene`) says what a layer of the screen shows. An `OsdSurface`
/// draws scenes and tells what the viewer does with them. The engine's
/// `setSubtitleInsets` keeps the film's own lines clear of them.
library;

export 'src/engine/mpv_subtitles.dart' show lineLift;
export 'src/osd/hit_test.dart';
export 'src/osd/osd_surface.dart';
export 'src/osd/renderer.dart';
export 'src/osd/scene.dart';
export 'src/osd/text_editing.dart';
export 'src/osd/text_measurer.dart';
export 'src/osd_host/mpv_keys.dart' show MpvKeys;
