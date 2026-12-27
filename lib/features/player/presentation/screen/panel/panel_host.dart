import 'package:flutter/foundation.dart'
    show ValueChanged, ValueListenable, immutable;
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter/widgets.dart' show BuildContext, Widget;
import 'package:sky_core/sky_core.dart';

import '../../../application/device_subtitle.dart';
import '../../../application/panel_data.dart';
import '../../../application/playback_notifier.dart';
import '../../../application/player_track_actions.dart';
import '../../../application/second_subtitle.dart';
import '../../../domain/side_car_subtitles.dart';
import '../../../domain/torrent_files.dart';
import '../../view_models/player_metrics.dart' show DeviceClass;

/// Builds what a tab shows under the strip, from what the player tells now.
///
/// It is built again with each new [data], and asked for nothing while another
/// tab is open. What it needs to remember is the widget's own state, which
/// lasts until another tab is opened, also under a page.
typedef PanelTabBuilder = Widget Function(
  BuildContext context,
  PanelHost panel,
  PanelData data,
);

/// The options panel, as a tab or a page in it sees it.
abstract interface class PanelHost {
  /// What the player gave the panel to work with.
  PanelParts get parts;

  DeviceClass get device;

  /// The room round the rows. A list scrolls through it, so it is the list's
  /// own padding and not one round it.
  EdgeInsets get padding;

  /// The room round chips over them, and beside whatever else stands there.
  EdgeInsets get chips;

  /// Closes the panel, from a page too. What takes the picture away or changes
  /// it, as another source does, closes first and picks then.
  void close();

  /// Shows [page] in the place of the tabs.
  void openPage(PanelPage page);

  /// Goes back to the tab, with the focus on the row it was on.
  void closePage();

  /// What Back does first while a page is open, for one that has a step of its
  /// own. It says whether there was anything to go back from.
  abstract bool Function()? stepBack;
}

/// A page of the panel, behind a row of a tab.
@immutable
final class PanelPage {
  const PanelPage({required this.title, required this.builder});

  /// What the row that opened it is called.
  final String title;

  /// Builds what is under the title. The focus comes to its first stop, unless
  /// something in it has taken it by then.
  final Widget Function(BuildContext context, PanelHost panel) builder;
}

/// What the player hands to the options panel, all of it as [showPlayerPanel]
/// takes it.
@immutable
final class PanelParts {
  const PanelParts({
    required this.playback,
    required this.actions,
    required this.data,
    this.onPickSource,
    this.onPickQuality,
    this.onPickEpisode,
    this.onPickFile,
    this.episodeProgress,
    this.sideCars,
    this.secondSubtitle,
    this.pickSubtitleFile = pickDeviceSubtitle,
    this.weak = false,
  });

  /// Read, and never asked for anything: that is what [actions] is for.
  final PlaybackNotifier playback;
  final PlayerTrackActions actions;

  /// A page listens to it itself. A tab gets each value.
  final ValueListenable<PanelData> data;

  final ValueChanged<int>? onPickSource;

  /// Told a height, or null for Auto.
  final ValueChanged<int?>? onPickQuality;
  final ValueChanged<Episode>? onPickEpisode;
  final ValueChanged<TorrentFile>? onPickFile;

  /// Which episodes have been seen: asked for one row at a time, as it is built.
  final EpisodeProgressLookup? episodeProgress;

  /// The subtitle files that the app draws itself.
  final SideCarSubtitles? sideCars;

  /// The one beside it. Null where nobody remembers it.
  final SecondSubtitle? secondSubtitle;
  final PickDeviceSubtitle pickSubtitleFile;

  /// Whether the device has better things to do than to move anything.
  final bool weak;
}
