import 'package:flutter/widgets.dart';

import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/panel_data.dart';
import '../../view_models/player_quality.dart';
import '../../select.dart';
import 'panel_host.dart';
import 'panel_rows.dart';

/// The Quality tab: the heights a stream comes in.
Widget qualityTab(BuildContext context, PanelHost panel, PanelData data) =>
    Select(
      to: panel.parts.playback,
      select: () => panel.parts.playback.value.videoSize?.height,
      builder: (context, height) => PanelRows<PickQuality>(
        panel: panel,
        id: 'quality',
        content: qualityContent(
          data,
          videoHeight: height,
          l10n: AppLocalizations.of(context)!,
        ),
        // Closes first: the stream may open again, which is to be seen.
        onPress: (pick) {
          panel.close();
          panel.parts.onPickQuality?.call(pick.height);
        },
      ),
    );
