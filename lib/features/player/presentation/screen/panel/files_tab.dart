import 'package:flutter/widgets.dart';

import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/panel_data.dart';
import '../../view_models/player_files.dart';
import 'panel_host.dart';
import 'panel_rows.dart';

/// The Files tab: the videos of a torrent that has several.
Widget filesTab(BuildContext context, PanelHost panel, PanelData data) =>
    PanelRows<PickFile>(
      panel: panel,
      id: 'files',
      content: filesContent(
        data.files,
        playing: data.currentFileIndex,
        l10n: AppLocalizations.of(context)!,
      ),
      onPress: (pick) {
        panel.close();
        if (!pick.playing) panel.parts.onPickFile?.call(pick.file);
      },
    );
