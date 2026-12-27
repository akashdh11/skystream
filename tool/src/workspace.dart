/// The pub workspace members: the packages the root `pubspec.yaml` lists under
/// `workspace:`. Each one has `resolution: workspace`.
const List<String> kWorkspacePackages = [
  'nightfall',
  'sky_core',
  'sky_net',
  'sky_data',
  'sky_extensions',
  'sky_downloads',
  'sky_player_platform_interface',
  'sky_test',
];

/// The player's engines, one package for each way to play. They are no workspace
/// members, since each resolves its own native plugins. `tool/check.sh` formats,
/// analyses and tests them by name.
const List<String> kPlayerEnginePackages = [
  'sky_player_android',
  'sky_player_darwin',
  'sky_player_mpv',
];

/// The local packages that stay path dependencies of the root and are not
/// workspace members: they keep their own resolution, tests and examples.
const List<String> kKeptPackages = [
  'flutter_torrent_server',
  'cs3_engine',
  'flutter_js_ng',
  'challenge_browser',
  'device_levels',
];
