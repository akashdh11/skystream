/// v2's `AddonStreamConverter` (plan 2I, Task 2I-5; Rulings 2I-3, 2I-6 and
/// 2I-8): an add-on's links as the player's results, through the one mapping
/// 2J's sources panel uses too, with the player's language table.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/extensions/stremio_play.dart'
    show stremioPlayResults;

import '../../domain/track_language.dart' show languageNameOf;
import 'addon_stream_source.dart';

part 'addon_playback_launcher.g.dart';

/// The app's [AddonStreamConverter].
@Riverpod(keepAlive: true)
AddonStreamConverter addonStreamConverter(Ref ref) =>
    const AddonStreamConverter();

/// Maps an add-on's links onto the player's [StreamResult]s.
class AddonStreamConverter {
  const AddonStreamConverter();

  /// [sources] as the player's results, [selected] first, so the player
  /// starts on it: `stremioPlayResults` with the player's own table
  /// ([languageNameOf]). So a retry or a next episode names its subtitles as
  /// the sources panel's first play does (Ruling 2I-6).
  List<StreamResult> toStreamResults(
    List<AddonStreamSource> sources, {
    AddonStreamSource? selected,
  }) => stremioPlayResults(
    sources,
    selected: selected,
    languageName: languageNameOf,
  );
}
