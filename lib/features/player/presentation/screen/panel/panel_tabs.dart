import '../../../application/panel_data.dart' show PlayerPanelTab;
import 'audio_tab.dart' show audioTab;
import 'episodes_tab.dart' show episodesTab;
import 'files_tab.dart' show filesTab;
import 'panel_host.dart' show PanelTabBuilder;
import 'quality_tab.dart' show qualityTab;
import 'sources_tab.dart' show sourcesTab;
import 'subtitles_tab.dart' show subtitlesTab;

/// What each tab of the options panel shows.
const Map<PlayerPanelTab, PanelTabBuilder> panelTabs = {
  PlayerPanelTab.sources: sourcesTab,
  PlayerPanelTab.quality: qualityTab,
  PlayerPanelTab.audio: audioTab,
  PlayerPanelTab.subtitles: subtitlesTab,
  PlayerPanelTab.episodes: episodesTab,
  PlayerPanelTab.files: filesTab,
};
